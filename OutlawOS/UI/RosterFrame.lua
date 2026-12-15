----------------------------------------------------------------------
-- Guild OS - Roster Frame
-- Premium guild roster UI with modern visual design
----------------------------------------------------------------------
local UI = GuildOS.UI
local C = GuildOS.Colors
local L = GuildOS.L

-- An officer note from the roster's right-click menu (issue #49). data = { key, name }: the
-- key is the roster's own, the one the member sheet reads notes by.
local function SaveOfficerNote(data, text)
    text = text and strtrim(text) or ""
    if not data or text == "" or not GuildOS.OfficerNotes then return end
    if GuildOS.OfficerNotes:AddNote(data.key, text) then
        GuildOS:Print(L["Note added for "] .. data.name)
        GuildOS:RefreshRosterUI()   -- the GOS NOTE column (#178)
    end
end

GuildOS.Dialogs["GUILDOS_BULK_NOTE"] = {
    text = L["Officer note for %s members"],
    button1 = L["Save"], button2 = CANCEL,
    hasEditBox = true, maxLetters = 200,
    OnShow = function(self)
        local box = GuildOS.Compat.PopupEditBox(self)
        if box then box:SetText(""); box:SetFocus() end
    end,
    OnAccept = function(self)
        local box = GuildOS.Compat.PopupEditBox(self)
        local text = box and strtrim(box:GetText() or "") or ""
        if text == "" or not GuildOS.OfficerNotes then return end
        local n = 0
        for key in pairs(GuildOS.bulkNoteTargets or {}) do
            if GuildOS.OfficerNotes:AddNote(key, text) then n = n + 1 end
        end
        GuildOS:Print(string.format(L["Note added for %d members."], n))
        GuildOS:RefreshRosterUI()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

GuildOS.Dialogs["GUILDOS_OFFICER_NOTE"] = {
    text = L["Officer note for %s"],
    button1 = L["Save"], button2 = CANCEL,
    hasEditBox = true, maxLetters = 200,
    -- The box through Compat: WoW: Forever's popup has no `editBox`.
    OnShow = function(self)
        local box = GuildOS.Compat.PopupEditBox(self)
        if box then box:SetText(""); box:SetFocus() end
    end,
    OnAccept = function(self, data)
        local box = GuildOS.Compat.PopupEditBox(self)
        SaveOfficerNote(data, box and box:GetText())
    end,
    EditBoxOnEnterPressed = function(editBox, data)
        local dialog = editBox:GetParent()
        SaveOfficerNote(data or dialog.data, editBox:GetText())
        dialog:Hide()
    end,
    EditBoxOnEscapePressed = function(editBox) editBox:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- The public note everybody sees, from the same menu (issue #162). data = { name, realm }; the
-- module writes it, and an empty box clears it. No text at all is a box that could not be read, not
-- an empty one: the member's note stays.
local function SavePublicNote(data, text)
    if not data or text == nil or not GuildOS.NoteCommand then return end
    GuildOS.NoteCommand:Set(data.name, data.realm, strtrim(text))
end

GuildOS.Dialogs["GUILDOS_PUBLIC_NOTE"] = {
    text = L["Note for %s, which everyone in the guild sees"],
    button1 = L["Save"], button2 = CANCEL,
    -- The game's cap on a public note. Letters here; the bytes are capped when it opens, below.
    hasEditBox = true, maxLetters = 31,
    -- The box is the popup's own and other dialogs share it: the byte cap leaves with this one.
    OnHide = function(self)
        local box = GuildOS.Compat.PopupEditBox(self)
        if box then box:SetMaxBytes(0) end
    end,
    OnAccept = function(self, data)
        local box = GuildOS.Compat.PopupEditBox(self)
        SavePublicNote(data, box and box:GetText())
    end,
    EditBoxOnEnterPressed = function(editBox, data)
        local dialog = editBox:GetParent()
        SavePublicNote(data or dialog.data, editBox:GetText())
        dialog:Hide()
    end,
    EditBoxOnEscapePressed = function(editBox) editBox:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- Opens the public note's box with the note as it reads now, filled in after the popup is up: when
-- `data` reaches OnShow differs between clients, and the box should never open empty over a note.
local function ShowPublicNote(data)
    local dialog = GuildOS:ShowDialog("GUILDOS_PUBLIC_NOTE", data.name, nil, { name = data.name, realm = data.realm })
    local box = dialog and GuildOS.Compat.PopupEditBox(dialog)
    if box then
        -- The write cuts at 31 bytes; a box that takes 31 letters would let an accented or Cyrillic
        -- note be cut short without a word. +1: the cap counts the terminator.
        box:SetMaxBytes(GuildOS.NoteCommand.NOTE_MAX + 1)
        box:SetText(GuildOS.NoteCommand:Current(data.name, data.realm))
        box:SetFocus()
        box:HighlightText()
    end
end

-- Returns -1 if a < b, 0 if equal, 1 if a > b (semver major.minor.patch)
local function CompareVersions(a, b)
    local function parts(v)
        local maj, min, pat = strsplit(".", v or "0")
        return tonumber(maj) or 0, tonumber(min) or 0, tonumber(pat) or 0
    end
    local a1, a2, a3 = parts(a)
    local b1, b2, b3 = parts(b)
    if a1 ~= b1 then return a1 < b1 and -1 or 1 end
    if a2 ~= b2 then return a2 < b2 and -1 or 1 end
    if a3 ~= b3 then return a3 < b3 and -1 or 1 end
    return 0
end

-- Every column the table can draw (issue #178). Which of them show, and in what order, is each
-- account's (Modules/RosterColumns.lua); Member is always first.
--   label     the header; `name`, the line in the Columns panel
--   min       narrowest the column may be drawn
--   weight    share of any leftover width (0 = never grows past min)
--   align     of the header and the cell
--   asc       the first click sorts A to Z (otherwise highest first)
--   offered   whether this reader may show it here (nil = always)
--   value     (data, ctx) -> the sort value, filled into data.cols only for the columns shown or
--             sorted by; nil sorts last. The first eight draw themselves in UpdateRosterRow, the
--             rest through
--   text      (value, data) -> the cell's text and, optionally, its colour
--   num       the cell holds a number: IBM Plex Mono through the tableNum role (#363)
--   prepare   (ctx) once per refresh, before any value: an index where a per-row read would scan
-- Resolved per resize by UI:ResolveColumns (UI/Layout.lua): the rightmost shown column goes first
-- as the window narrows, and only Member is never dropped.
--
-- The former unlabelled 20px "status" column folded into `name`: the
-- online dot is drawn inside the name cell, so it is not something the
-- user can lose to a narrow window.
local DASH = GuildOS.Esc("666666") .. "-|r"
local function textOr(s) return (s and s ~= "") and s or nil end
local function officer() return GuildOS:IsOfficer() end
local function enabled(feature) return GuildOS:IsFeatureEnabled(feature) end
local ROLE_TINT = { TANK = C.blue, HEALER = C.green, DPS = C.red }
local ROLE_LETTER = { TANK = "T", HEALER = "H", DPS = "D" }
local ROLE_ORDER = { "TANK", "HEALER", "DPS" }
local function versionNumber(v)
    local a, b, c = strsplit(".", v or "")
    return (tonumber(a) or 0) * 1e6 + (tonumber(b) or 0) * 1e3 + (tonumber(c) or 0)
end

-- 1.51.28: the newest OutlawOS version anyone in the guild runs (set by the rail's count pass), and how far
-- behind a version is: 0 current, 1-2 a patch or two behind, 99 older than that.
local LedgerX = { newest = 0 }
local function versionsBehind(v)
    local mine = versionNumber(v)
    local top = (LedgerX.newest or 0) > 0 and LedgerX.newest or versionNumber(GuildOS.VERSION)
    if mine >= top then return 0 end
    if math.floor(mine / 1000) == math.floor(top / 1000) then return top - mine end
    return 99
end
-- Long race names lose their middle words to initials: "High Order Something" reads "H.O. Something".
local function shortRace(r)
    if type(r) ~= "string" or #r <= 12 then return r end
    local words = {}
    for w in r:gmatch("%S+") do words[#words + 1] = w end
    if #words < 2 then return r end
    local out = ""
    for i = 1, #words - 1 do out = out .. words[i]:sub(1, 1):upper() .. "." end
    return out .. " " .. words[#words]
end
local function shortName(n) return n and (n:match("^([^-]+)") or n) or n end

local COLUMNS = {
    { key = "name",        label = L["MEMBER"],      name = L["Member"],      min = 150, weight = 3, align = "LEFT", asc = true,
      hint = "After a name: the small square is their OutlawOS data (red: an older version than yours). The small icon beside it is their main spec's role from /mychar; a grey ? means none set yet. A scroll marks a founding member, the open book a Mentor, the newspaper a Gazette Press Pass. Hover a row for everything." },
    { key = "level",       label = L["LVL"],         name = L["Level"],       min = 34,  weight = 0, align = "CENTER" },
    { key = "class",       label = L["CLASS"],       name = L["Class"],       min = 74,  weight = 1, align = "LEFT" },
    { key = "avgIlvl",     label = L["iLVL"],        name = L["Item level"],  min = 46,  weight = 0, align = "CENTER",
      value = function(d) return d.avgIlvl > 0 and d.avgIlvl or nil end },
    { key = "race",        label = L["RACE"],        name = L["Race"],        min = 70,  weight = 1, align = "LEFT",
      value = function(d) return textOr(d.race) end },
    { key = "lastSeen",    label = L["LAST SEEN"],   name = L["Last seen"],   min = 78,  weight = 1, align = "RIGHT",
      value = function(d) return d.lastUpdate > 0 and d.lastUpdate or nil end },
    { key = "professions", label = L["PROFESSIONS"], name = L["Professions"], min = 160, weight = 2, align = "LEFT", asc = true,
      value = function(d)
          local names = {}
          for _, p in ipairs(d.professions or {}) do
              if p.isPrimary then names[#names + 1] = L[p.name] end
          end
          return textOr(table.concat(names, " "))
      end },
    { key = "zone",        label = L["ZONE"],        name = L["Zone"],        min = 120, weight = 2, align = "LEFT", asc = true,
      value = function(d) return d.isOnline and textOr(d.zone) or nil end },

    -- The game's own, for every member.
    { key = "note",        label = L["NOTE"],         name = L["Public note"],  min = 120, weight = 2, align = "LEFT", asc = true,
      value = function(d) return textOr(d.note) end,
      text = function(v) return v, C.silver end },
    { key = "officerNote", label = L["OFFICER NOTE"], name = L["Officer note"], min = 120, weight = 2, align = "LEFT", asc = true,
      offered = function() return GuildOS.Compat.CanViewOfficerNote() end,
      value = function(d) return textOr(d.officerNote) end,
      text = function(v) return v, C.silver end },
    { key = "rank",        label = L["RANK"],         name = L["Rank"],         min = 80,  weight = 1, align = "LEFT", asc = true,
      value = function(d) return d.rankIndex end,
      text = function(_, d) return GuildOS:ShownRank(d.name, d.rank), C.silver end },
    -- The game's last login, so it answers for members without the addon too; Last seen is the
    -- addon's last snapshot of them.
    { key = "offline",     label = L["OFFLINE"],      name = L["Offline for"],  min = 84,  weight = 0, align = "RIGHT",
      offered = function() return GuildOS.GuildManager ~= nil end,
      value = function(d)
          if d.isOnline then return 0 end
          return GuildOS.GuildManager:GetDaysOffline(d.index)
      end,
      text = function(v, d)
          -- Online already says so in the Last seen column; a dash here, not a second "Now".
          if d.isOnline then return "-", C.textSoft end
          return GuildOS:TimeAgo(time() - math.floor(v * 86400)), C.silver
      end },

    -- What Guild OS syncs: only members who run it.
    { key = "spec",        label = L["SPEC"],         name = L["Spec"],         min = 90,  weight = 1, align = "LEFT", asc = true,
      offered = function() return GuildOS.SpecChecker ~= nil end,
      -- By the tree, so a spec groups together; the points follow it, where a narrow cell cuts.
      -- The points ride on the row: a scroll redraws it without a refresh, after a sync may have
      -- taken the spec away.
      value = function(d)
          local m = GuildOS.db.members[d.key]
          local spec = m and m.spec
          d.specPoints = spec and type(spec.points) == "table" and #spec.points > 0 and table.concat(spec.points, "/") or nil
          return spec and textOr(GuildOS.SpecChecker:SpecName(spec)) or nil
      end,
      text = function(v, d)
          return d.specPoints and (v .. " " .. d.specPoints) or v, C.silver
      end },
    { key = "roles",       label = L["ROLES"],        name = L["Roles"],        min = 50,  weight = 0, align = "CENTER", asc = true,
      hint = L["T tank, H healer, D damage. Each letter takes its role's colour (blue, green, red)."],
      offered = function() return GuildOS.RaiderRoster ~= nil end,
      value = function(d)
          local roles, s = GuildOS.RaiderRoster:EffectiveRoles(d.key), ""
          for _, r in ipairs(ROLE_ORDER) do
              if roles[r] then s = s .. ROLE_LETTER[r] end
          end
          return textOr(s)
      end,
      text = function(v, d)
          if not d.isOnline then return v end   -- greyed like the rest of an offline row
          local out = ""
          for _, r in ipairs(ROLE_ORDER) do
              local t = ROLE_TINT[r]
              if v:find(ROLE_LETTER[r], 1, true) then out = out .. GuildOS:ColorText(ROLE_LETTER[r], t.r, t.g, t.b) end
          end
          return out
      end },
    { key = "main",        label = L["MAIN"],         name = L["Main or alt"],  min = 90,  weight = 1, align = "LEFT", asc = true,
      offered = function() return GuildOS.AltRoster ~= nil end,
      prepare = function(ctx)
          ctx.links = GuildOS.db.altLinks or {}
          ctx.hasAlts = {}
          for _, main in pairs(ctx.links) do ctx.hasAlts[main] = true end
      end,
      value = function(d, ctx)
          local main = ctx.links[d.key]
          if main then return main:match("^([^-]+)") or main end
          return ctx.hasAlts[d.key] and L["Main"] or nil
      end,
      text = function(v) return v, C.silver end },
    { key = "version",     label = L["VERSION"],      name = L["Addon version"], min = 56, weight = 0, align = "CENTER", num = true,
      value = function(d) return d.addonVersion and versionNumber(d.addonVersion) or nil end,
      hint = "Green: the newest anyone in the guild runs. Gold: a patch or two behind. Red: older.",
      text = function(_, d)
          local b = versionsBehind(d.addonVersion)
          return d.addonVersion, (b == 0 and C.green) or (b <= 2 and C.warn) or C.red
      end },
    { key = "enchants",    label = L["ENCHANTS"],     name = L["Missing enchants"], min = 84, weight = 0, align = "CENTER", num = true,
      offered = function() return GuildOS.GearAudit ~= nil end,
      value = function(d) return d.gear and #GuildOS.GearAudit:MissingEnchants(d.gear) or nil end,
      text = function(v) return v, v > 0 and C.red or C.green end },
    -- Retail (issue #187): the rating in the game's colour, then the keystone's level. By the rating.
    { key = "mplus",       label = L["M+"],           name = L["Mythic+ rating and keystone"], min = 70, weight = 0, align = "CENTER", num = true,
      offered = function() return GuildOS.MythicPlus ~= nil end,
      value = function(d)
          d.keyLevel = GuildOS.MythicPlus:KeyLevel(d.mplus)
          return GuildOS.MythicPlus:Rating(d.mplus)
      end,
      text = function(v, d)
          local r, g, b = GuildOS.Compat.RatingColor(v)
          local text = d.keyLevel and (v .. " |cff999999+" .. d.keyLevel .. "|r") or tostring(v)
          return text, r and { r = r, g = g, b = b } or C.text
      end },

    -- The modules'.
    { key = "attendance",  label = L["ATT."],         name = L["Attendance"],   min = 50,  weight = 0, align = "CENTER", num = true,
      offered = function() return GuildOS.RaidTracker ~= nil and enabled("raidTracker") end,
      prepare = function(ctx) ctx.totals = {} end,
      value = function(d, ctx) return GuildOS.RaidTracker:GetAttendance25ManPercent(d.key, nil, ctx.totals) end,
      text = function(v)
          if v == 0 then return DASH end
          return v .. "%", v >= 75 and C.green or (v >= 50 and C.warn or C.red)
      end },
    { key = "core",        label = L["CORE"],         name = L["Core"],         min = 90,  weight = 1, align = "LEFT", asc = true,
      offered = function() return GuildOS.CoreManager ~= nil end,
      prepare = function(ctx)
          ctx.cores = {}
          for _, coreName in ipairs(GuildOS.CoreManager:GetSortedNames()) do
              for key in pairs(GuildOS.CoreManager:GetMembers(coreName)) do
                  local list = ctx.cores[key] or {}
                  list[#list + 1] = coreName
                  ctx.cores[key] = list
              end
          end
      end,
      value = function(d, ctx) return ctx.cores[d.key] and table.concat(ctx.cores[d.key], " / ") or nil end,
      text = function(v) return v, C.text end },
    { key = "dkp",         label = L["DKP"],          name = L["DKP"],          min = 50,  weight = 0, align = "CENTER", num = true,
      offered = function() return GuildOS:LootSystemShowsDKP() end,
      value = function(d) return GuildOS.Points:Get(d.key) end,
      text = function(v) return v, C.text end },
    { key = "loot",        label = L["LOOT"],         name = L["Loot received"], min = 46, weight = 0, align = "CENTER", num = true,
      offered = function() return GuildOS.LootTracker ~= nil and enabled("lootTracker") end,
      prepare = function(ctx)
          ctx.loot = {}
          for _, e in ipairs(GuildOS.db.lootHistory or {}) do
              if e.playerKey then ctx.loot[e.playerKey] = (ctx.loot[e.playerKey] or 0) + 1 end
          end
      end,
      value = function(d, ctx) return ctx.loot[d.key] or 0 end,
      text = function(v) return v, C.silver end },

    -- Officers only.
    { key = "trial",       label = L["TRIAL"],        name = L["Trial days left"], min = 64, weight = 0, align = "CENTER", num = true,
      hint = "Green: over 14 days. Amber: 8 to 14. Orange: 4 to 7. Red with !: 3 or fewer, review now.",
      offered = function() return GuildOS.TrialTracker ~= nil and enabled("trialTracker") and officer() end,
      value = function(d) return GuildOS.TrialTracker:GetDaysRemaining(d.key) end,
      text = function(v)
          if v <= 3 then return v .. "d !", C.red end
          return v .. "d", v > 14 and C.green or (v > 7 and C.warn or { r = 1, g = 0.55, b = 0.2 })
      end },
    -- 1.51.28: four more to choose (none shown until ticked in Columns).
    { key = "joined",      label = "JOINED",          name = "Days in guild", min = 56, weight = 0, align = "CENTER", num = true,
      offered = function() return GuildOS.EKO ~= nil and GuildOS.EKO.JoinedAt ~= nil end,
      value = function(d)
          local ok, t = pcall(GuildOS.EKO.JoinedAt, GuildOS.EKO, d.name)
          if not (ok and t) then return nil end
          return math.max(0, math.floor((time() - t) / 86400))
      end,
      text = function(v) return v .. "d", C.silver end },
    { key = "lvlgain",     label = "GAINED",          name = "Levels since joining", min = 56, weight = 0, align = "CENTER", num = true,
      hint = "Levels gained since OutlawOS first saw them in the guild: what Ready for Outlaw counts.",
      offered = function() return GuildOS.EKO ~= nil and GuildOS.EKO.FirstLevel ~= nil end,
      value = function(d)
          local ok, first = pcall(GuildOS.EKO.FirstLevel, GuildOS.EKO, d.name, d.level)
          if not (ok and tonumber(first)) then return nil end
          return math.max(0, (d.level or 0) - first)
      end,
      text = function(v) return "+" .. v, v >= 10 and C.green or (v > 0 and C.text or C.silver) end },
    { key = "discord",     label = "DISCORD",         name = "Discord", min = 56, weight = 0, align = "CENTER", asc = true,
      offered = function() return GuildOS.EKO ~= nil and GuildOS.EKO.DiscordOf ~= nil end,
      value = function(d)
          local ok, on = pcall(GuildOS.EKO.DiscordOf, GuildOS.EKO, d.name)
          if ok and on == true then return "yes" elseif ok and on == false then return "no" end
          return nil
      end,
      text = function(v) if v == "yes" then return "Joined", C.green end return "No", C.red end },
    { key = "playtimes",   label = "PLAYS",           name = "Timezone and playtimes", min = 120, weight = 2, align = "LEFT", asc = true,
      offered = function() return GuildOS.EKO ~= nil and GuildOS.EKO.PlayOf ~= nil end,
      value = function(d)
          local E = GuildOS.EKO
          local ok, rec = pcall(E.PlayOf, E, d.name)
          if not (ok and rec) then return nil end
          local ok2, txt = pcall(E.PlayText, rec)
          return ok2 and type(txt) == "string" and txt ~= "" and txt or nil
      end,
      text = function(v) return v, C.silver end },
    { key = "gosNote",     label = L["GOS NOTE"],     name = L["OutlawOS officer note"], min = 140, weight = 2, align = "LEFT", asc = true,
      offered = function() return GuildOS.OfficerNotes ~= nil and enabled("officerNotes") and officer() end,
      value = function(d)
          local newest = GuildOS.OfficerNotes:GetNotes(d.key)[1]   -- AddNote inserts at the front
          return newest and textOr(newest.text) or nil
      end,
      text = function(v) return v, C.silver end },
}
local COLUMN_BY_KEY = {}
for _, c in ipairs(COLUMNS) do COLUMN_BY_KEY[c.key] = c end

-- Whether this reader may choose a column here. Member is not a choice.
local function offered(key)
    local c = COLUMN_BY_KEY[key]
    if not c or key == "name" then return false end
    return not c.offered or c.offered()
end

-- What UI:ResolveColumns lays out: Member, then the reader's columns, each worth one less than the
-- one on its left so the rightmost goes first. Also the keys in one string, to tell when it changed.
local function ChosenColumns()
    local spec = { { key = "name", min = COLUMN_BY_KEY.name.min, weight = COLUMN_BY_KEY.name.weight, priority = 100, required = true } }
    local keys = GuildOS.RosterColumns:Visible(offered)
    for i, key in ipairs(keys) do
        local c = COLUMN_BY_KEY[key]
        spec[#spec + 1] = { key = key, min = c.min, weight = c.weight, priority = 100 - i }
    end
    return spec, table.concat(keys, ",")
end

-- KPI cards resolve through the same primitive, so they disappear in a
-- deliberate order instead of running off the right edge. Listed in
-- VISUAL order (ResolveColumns lays out in spec order); `priority` alone
-- decides who goes first, so the survivors never shuffle sideways.
local KPI_SPEC = {
    { key = "members", min = 96, weight = 1, priority = 100, required = true },
    { key = "players", min = 96, weight = 1, priority = 40 },
    { key = "online",  min = 96, weight = 1, priority = 95,  required = true },
    { key = "offon",   min = 130, weight = 1, priority = 94 },   -- EKO patch: Officer+ online
    { key = "recon",   min = 150, weight = 1, priority = 93 },   -- EKO patch: Recruiters online
    { key = "activity", min = 112, weight = 1, priority = 92 },  -- EKO patch: average daily activity
    { key = "ilvl",    min = 96, weight = 1, priority = 90,  required = true },
    { key = "att",     min = 130, weight = 1, priority = 60 },
    { key = "addon",   min = 116, weight = 1, priority = 50 },
}

-- The Avg activity card is left off the roster while the guild's average is below this, so a low
-- number is not the first thing a visitor sees. It comes back by itself once the average passes it.
local ACTIVITY_SHOW_MIN = 60

-- The Avg attendance card has nothing to count until raids start, so it stays off the roster until then (Dec 9 2026).
local ATTENDANCE_SHOW_FROM = time({ year = 2026, month = 12, day = 9, hour = 0 })

local ROW_HEIGHT = 24          -- the sketch's table row (#377)
local HEADER_HEIGHT = 36
local RAIL_WIDTH = 156          -- left filter/segment rail (roster dashboard)
-- +16 over the original 66 so the "Players" card has room for its
-- "of N chars" sub-label under the usual caption; the other cards keep
-- their same anchors, just with a touch more breathing room below.
local KPI_BAND_HEIGHT = 82      -- KPI card band above the table
local COL_GAP = 10              -- space between two table columns
local ROW_INSET = 10            -- x of the first column inside a row
local SCROLL_GUTTER = 18        -- rows stop short of the scrollbar
-- Everything above the first row: KPI band, toolbar, column header, rule.
local TOOLBAR_H = 28            -- the toolbar's band; the outlaw art gives it room for its framed bar
local TABLE_RESERVED = KPI_BAND_HEIGHT + TOOLBAR_H + HEADER_HEIGHT + 1
local KPI_GAP = 10
local KPI_MIN_CARD = 140      -- a card never gets narrower than this; the band wraps to more rows instead
local KPI_MARGIN = 12
-- Global frame names must stay unique if a builder ever runs twice. The
-- first instance keeps the historical names so nothing that hardcodes them breaks.
local rosterInstances = 0
-- Every roster panel built, so a change of columns lays them all out again (#178).
local rosterPanels = {}
-- And the frame each one keeps its state on, so the member sheet closing clears every selection (#377).
local rosterHosts = {}

local function ClearSelection()
    for _, h in ipairs(rosterHosts) do
        if h.selectedKey then
            h.selectedKey = nil
            h:UpdateRows()
        end
    end
end

-- The invite field (#377): it left the window's footer for the Members bar. The host's
-- LayoutToolbar shows it to who may invite.
local function InviteField(parent)
    local holder = CreateFrame("Frame", nil, parent)
    local box = UI:CreateInput(holder, 130, 22, { max = 50, placeholder = L["Player name..."] })
    box:SetPoint("LEFT", 0, 0)
    local btn = UI:SetButtonVariant(UI:CreateButton(holder, L["Invite"], 64, 22), "primary")
    btn:SetPoint("LEFT", box, "RIGHT", 4, 0)

    local function invite()
        local target = strtrim(box:GetText() or "")
        if target == "" then
            GuildOS:Print(L["Enter a player name to invite."])
            return
        end
        if GuildOS.Compat.GuildInvite(target) then GuildOS:Print(string.format(L["Guild invite sent to %s."], target)) end
        box:SetText("")
    end
    btn:SetScript("OnClick", function() invite(); box:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) invite(); self:ClearFocus() end)

    holder:SetSize(130 + 4 + btn:GetWidth(), 22)   -- the invite label may have grown its button (issue #28)
    holder.box, holder.button = box, btn
    return holder
end
-- Same reason as rosterInstances: the recruitment builder also runs once
-- per container, and its scroll frame needs a globally unique name.
local recruitInstances = 0
-- Which of the Recruiting sub-tab's sections are open (#373): for the session only, never saved, so
-- every login starts with them shut.
local recruitingOpen = {}

----------------------------------------------------------------------
-- Re-apply loot-system-dependent visibility (the DKP and wishlist tabs)
-- without a reload. Called when the loot system changes.
----------------------------------------------------------------------
function GuildOS:UpdateLootSystemUI()
    local f = self.RosterFrame
    if f then f:UpdateTabVisibility() end
end

----------------------------------------------------------------------
----------------------------------------------------------------------
-- Raid Hub: single container with a sub-tab bar that hosts the four
-- raid-related panels (Sessions, Cores, Audit, Raid Tools).
----------------------------------------------------------------------
----------------------------------------------------------------------
-- The Raids hub, the art version (OutlawOS look): one page. The next raid, its sign-ups and whether a
-- raid is being tracked, with Raid Sign-up and Manage Cores; one table of the guild's raiders (roles,
-- item level, gear, readiness, attendance, core, sign-up); and the cores, the recent raids and a raid
-- check beside it. The full Sessions, Raiders, Cores, Applications, Audit and Raid Tools open as windows
-- over the page, built by their own panels.
----------------------------------------------------------------------
function GuildOS:CreateRaidHubArt(container, mainFrame)
    local Art = GuildOS.Art
    local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.66, 0.63, 0.57 },
        CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 }, ROW = 40 }
    local S = { filter = "all", query = "", off = 0, sortKey = nil, sortDesc = false }
    local W, H = { rows = {}, cores = {}, raids = {} }, {}
    local popups = {}
    local p = CreateFrame("Frame", nil, container); p:SetAllPoints()
    local function RS() return GuildOS.RaidSignup end
    local function leader() return GuildOS:IsOfficer() or (GuildOS.CoreManager and GuildOS.CoreManager:IsRaidLeader()) end

    function H.T(par, size, col, kind, justify)
        local fs = par:CreateFontString(nil, "OVERLAY")
        if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
        if col then fs:SetTextColor(col[1], col[2], col[3]) end
        fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
        fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
        return fs
    end
    function H.btn(par, w, h, tex, label, size)
        local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
        b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(tex)); b.face:SetAllPoints()
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10)
        hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
        b.label = H.T(b, size or 16, K.CREAM, nil, "CENTER"); b.label:SetPoint("CENTER"); b.label:SetText(label or "")
        function b:SetFace(t2) self.face:SetTexture(Art.Tex(t2)) end
        function b:Fit(minW) self:SetWidth(math.max(minW or 50, math.ceil(self.label:GetStringWidth() or 40) + 28)) end
        return b
    end
    function H.card(title)
        local c = Art.Ornate(p, 22)
        c.title = H.T(c, 21, K.HEAD, "serifBold"); c.title:SetPoint("TOPLEFT", 16, -13); c.title:SetText(title)
        c.rule = c:CreateTexture(nil, "ARTWORK"); c.rule:SetColorTexture(0.75, 0.58, 0.32, 0.4); c.rule:SetHeight(1)
        c.rule:SetPoint("TOPLEFT", 14, -44); c.rule:SetPoint("TOPRIGHT", -14, -44)
        return c
    end
    function H.tip(fr, title, body)
        fr:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(title, 1, 0.82, 0.2)
            if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        fr:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local function classHex(cls)
        local hex = cls and GuildOS.GetClassColorHex and GuildOS:GetClassColorHex(cls)
        return (type(hex) == "string" and #hex == 6) and hex or "eee6d4"
    end

    ------------------------------------------------------------------ the windows over the page
    local BUILD = {
        sessions = { L["Raid Sessions"], function(b) GuildOS:CreateRaidsPanel(b, mainFrame) end },
        raiders = { L["Raiders"], function(b) if GuildOS.CreateRaiderPanel then GuildOS:CreateRaiderPanel(b, mainFrame) end end },
        cores = { L["Cores"], function(b) GuildOS:CreateCoresPanel(b) end, officer = true },
        applications = { L["Applications"], function(b) if GuildOS.CreateRaidApplicationsPanel then GuildOS:CreateRaidApplicationsPanel(b) end end, lead = true },
        audit = { L["Audit"], function(b) GuildOS:CreateAuditPanel(b, mainFrame) end },
        raidtools = { L["Raid Tools"], function(b) GuildOS:CreateRaidToolsPanel(b, mainFrame) end, lead = true },
        spoils = { "Spoils", function(b) if GuildOS.CreateLootWindow then GuildOS:CreateLootWindow(b, mainFrame) end end },
    }
    function H.popup(key)
        local d = BUILD[key]
        if not d then return end
        if d.officer and not GuildOS:IsOfficer() then return end
        if d.lead and not leader() then return end
        local pop = popups[key]
        if not pop then
            local name = "OutlawOSRaidWindow_" .. key
            pop = CreateFrame("Frame", name, UIParent)
            pop:SetSize(1240, 760); pop:SetPoint("CENTER", 0, 20); pop:SetFrameStrata("DIALOG"); pop:SetToplevel(true)
            pop:EnableMouse(true); pop:SetMovable(true); pop:RegisterForDrag("LeftButton")
            pop:SetScript("OnDragStart", pop.StartMoving); pop:SetScript("OnDragStop", pop.StopMovingOrSizing)
            local bg = pop:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.03, 0.05, 0.09, 0.97); bg:SetPoint("TOPLEFT", 6, -6); bg:SetPoint("BOTTOMRIGHT", -6, 6)
            local fr = Art.Ornate(pop, 28); fr:SetAllPoints(); fr:SetFrameLevel(pop:GetFrameLevel())
            local t = H.T(pop, 24, K.HEAD, "serifBold"); t:SetPoint("TOPLEFT", 24, -18); t:SetText(d[1])
            local close = H.btn(pop, 34, 30, "ld_btn_dark", "\195\151", 18); close:SetPoint("TOPRIGHT", -18, -14)
            close:SetScript("OnClick", function() pop:Hide() end)
            if UISpecialFrames then table.insert(UISpecialFrames, name) end
            local body = CreateFrame("Frame", nil, pop)
            body:SetPoint("TOPLEFT", 24, -58); body:SetPoint("BOTTOMRIGHT", -24, 20)
            local ok, err = pcall(d[2], body)
            if not ok then local e = H.T(body, 15, { 1, 0.4, 0.4 }); e:SetPoint("TOPLEFT"); e:SetText(tostring(err)) end
            pop:SetScript("OnHide", function() if p:IsVisible() then H.Draw() end end)
            pop.body = body
            popups[key] = pop
        end
        pop:Show(); pop:Raise()
        -- The panel was built inside a window already shown, so its own OnShow never ran: run it now, and
        -- on every opening, so it draws what it holds today.
        local onShow = pop.body and pop.body:GetScript("OnShow")
        if onShow then pcall(onShow, pop.body) end
        for _, kid in ipairs({ pop.body:GetChildren() }) do
            local f = kid:IsShown() and kid:GetScript("OnShow")
            if f then pcall(f, kid) end
        end
        return pop
    end
    -- The member card opens a raid window from here, above every other window.
    GuildOS.OpenRaidPopup = function(key)
        local pop = H.popup(key)
        if pop then pop:SetFrameStrata("FULLSCREEN_DIALOG"); pop:SetFrameLevel(500); pop:Raise() end
        return pop
    end

    ------------------------------------------------------------------ the top bar
    W.top = Art.Ornate(p, 24); W.top:SetPoint("TOPLEFT", 12, -8); W.top:SetPoint("TOPRIGHT", -12, -8); W.top:SetHeight(84)
    local drag = W.top:CreateTexture(nil, "ARTWORK"); drag:SetTexture("Interface\\Icons\\INV_Misc_Head_Dragon_01"); drag:SetSize(52, 52)
    drag:SetPoint("LEFT", 18, 0); drag:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    W.next = H.T(W.top, 20, K.CREAM, "serifBold"); W.next:SetPoint("TOPLEFT", drag, "TOPRIGHT", 14, -4)
    W.when = H.T(W.top, 15, K.IVORY); W.when:SetPoint("TOPLEFT", W.next, "BOTTOMLEFT", 0, -6)
    W.signIc = W.top:CreateTexture(nil, "ARTWORK"); W.signIc:SetTexture("Interface\\Icons\\INV_Misc_GroupNeedMore"); W.signIc:SetSize(26, 26)
    W.signIc:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    W.signT = H.T(W.top, 19, K.CREAM); W.signT:SetPoint("LEFT", W.signIc, "RIGHT", 10, 0)
    W.trackDot = W.top:CreateTexture(nil, "ARTWORK"); W.trackDot:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"); W.trackDot:SetSize(14, 14)
    W.trackT = H.T(W.top, 19, K.CREAM); W.trackT:SetPoint("LEFT", W.trackDot, "RIGHT", 10, 0)
    W.coresB = H.btn(W.top, 160, 40, "ld_btn_dark", L["Manage Cores"], 17); W.coresB:Fit(150); W.coresB:SetPoint("RIGHT", -18, 0)
    W.coresB:SetScript("OnClick", function() H.popup("cores") end)
    W.signB = H.btn(W.top, 160, 40, "ld_btn_gold", L["Raid Sign-up"], 17); W.signB:Fit(150)
    W.signB:SetScript("OnClick", function()
        if GuildOS.ShowRaidSignupFrame then GuildOS:ShowRaidSignupFrame()
        elseif GuildOS.ShowCoreSignupFrame then GuildOS:ShowCoreSignupFrame() end
    end)
    H.tip(W.signB, L["Raid Sign-up"], L["Your role, the days and times you can make, and a note. Everyone sees the list."])

    ------------------------------------------------------------------ the raiders
    W.rc = Art.Ornate(p, 24)
    W.rcTitle = H.T(W.rc, 24, K.HEAD, "serifBold"); W.rcTitle:SetPoint("TOPLEFT", 18, -16); W.rcTitle:SetText(L["Raiders"])
    W.flt = {}
    local FLT = { { "all", L["All"] }, { "signed", L["On roster, applied"] }, { "nocore", L["Not on a core"] }, { "notready", L["Not ready"] }, { "outside", L["Applied, not on roster"] } }
    local prev
    for i, f in ipairs(FLT) do
        local b = H.btn(W.rc, 100, 32, "ld_btn_dark", f[2], 15)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("LEFT", W.rcTitle, "RIGHT", 22, -1) end
        b:SetScript("OnClick", function() S.filter = f[1]; S.off = 0; H.Draw() end)
        b.base = f[2]; W.flt[f[1]] = b; prev = b
    end
    W.sBg = CreateFrame("Frame", nil, W.rc); W.sBg:SetSize(260, 32); W.sBg:SetPoint("TOPRIGHT", -16, -14)
    local sbg = W.sBg:CreateTexture(nil, "BACKGROUND"); sbg:SetTexture(Art.Tex("tv_input")); sbg:SetAllPoints()
    W.search = CreateFrame("EditBox", nil, W.sBg); W.search:SetAllPoints(); W.search:SetAutoFocus(false); W.search:SetTextInsets(32, 8, 0, 0)
    Art.RefFont(W.search, 15); W.search:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3]); W.search:SetMaxLetters(40)
    local mag = W.sBg:CreateTexture(nil, "ARTWORK"); mag:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); mag:SetSize(16, 16); mag:SetPoint("LEFT", 10, -1)
    mag:SetVertexColor(0.98, 0.80, 0.42)
    W.sHint = H.T(W.sBg, 15, K.SOFT); W.sHint:SetPoint("LEFT", 33, 0); W.sHint:SetText(L["Search raiders..."])
    W.search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    W.search:SetScript("OnEnterPressed", W.search.ClearFocus)
    W.search:SetScript("OnTextChanged", function(self)
        local t = self:GetText() or ""; W.sHint:SetShown(t == ""); S.query = strtrim(t):lower(); S.off = 0; H.Draw()
    end)
    W.head = CreateFrame("Frame", nil, W.rc); W.head:SetPoint("TOPLEFT", 16, -58); W.head:SetPoint("TOPRIGHT", -16, -58); W.head:SetHeight(30)
    local hl = W.head:CreateTexture(nil, "ARTWORK"); hl:SetColorTexture(0.75, 0.58, 0.32, 0.45); hl:SetHeight(1); hl:SetPoint("BOTTOMLEFT"); hl:SetPoint("BOTTOMRIGHT")
    local COLS = { { "name", L["Name"], 0.00 }, { "roles", L["Roles"], 0.325 }, { "ilvl", L["iLvl"], 0.45 }, { "gear", L["Gear"], 0.51 },
        { "ready", L["Ready"], 0.60 }, { "att", L["Att%"], 0.71 }, { "core", L["Core"], 0.77 }, { "sign", L["Sign-up"], 0.88 } }
    local XCOLS = { { "level", "Lvl", 0.205 }, { "class", "Class", 0.25 } }
    W.hcols = {}
    for _, c in ipairs(COLS) do local f = H.T(W.head, 16, K.HEAD); f:SetText(c[2]); W.hcols[c[1]] = { fs = f, x = c[3], label = c[2] } end
    -- Level and Class are sort headers inside the Name column.
    W.hextra = {}
    for i, c in ipairs(XCOLS) do
        local f = H.T(W.head, 16, K.HEAD); f:SetText(c[2]); W.hextra[c[1]] = { fs = f, px = c[3], label = c[2] }
    end
    -- Click a header to sort by it; click again to reverse; right-click to go back to the usual order.
    local SORT_DESC_FIRST = { level = true, ilvl = true, att = true }
    local function sortHeader(key, fs)
        local b = CreateFrame("Button", nil, W.head)
        b:SetPoint("TOPLEFT", fs, "TOPLEFT", -4, 4); b:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT", 4, -4)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(_, btn)
            if btn == "RightButton" then S.sortKey = nil
            elseif S.sortKey == key then S.sortDesc = not S.sortDesc
            else S.sortKey = key; S.sortDesc = SORT_DESC_FIRST[key] or false end
            S.off = 0; H.Draw()
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText("Click to sort. Click again to reverse. Right-click to clear.")
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    for key, c in pairs(W.hcols) do sortHeader(key, c.fs) end
    for key, c in pairs(W.hextra) do sortHeader(key, c.fs) end
    W.area = CreateFrame("Frame", nil, W.rc); W.area:SetPoint("TOPLEFT", W.head, "BOTTOMLEFT", 0, -2); W.area:SetPoint("BOTTOMRIGHT", -16, 56)
    W.area:EnableMouseWheel(true)
    W.area:SetScript("OnMouseWheel", function(_, d) S.off = math.max(0, S.off - d * 3); H.Draw() end)
    W.empty = H.T(W.area, 16, K.SOFT, nil, "CENTER"); W.empty:SetPoint("TOP", 0, -30)
    W.total = H.T(W.rc, 17, K.CREAM); W.total:SetPoint("BOTTOMLEFT", 20, 20)
    W.appsB = H.btn(W.rc, 200, 34, "ld_btn_dark", "", 16); W.appsB:SetPoint("BOTTOMRIGHT", -18, 14)
    W.appsB:SetScript("OnClick", function() H.popup("applications") end)
    W.editB = H.btn(W.rc, 150, 34, "ld_btn_dark", L["Edit raiders"], 16); W.editB:Fit(130); W.editB:SetPoint("RIGHT", W.appsB, "LEFT", -8, 0)
    W.editB:SetScript("OnClick", function() H.popup("raiders") end)
    H.tip(W.editB, L["Edit raiders"], L["Roles, gear status and officer notes, one raider at a time."])
    W.more = H.T(W.rc, 13, K.SOFT, nil, "CENTER"); W.more:SetPoint("BOTTOM", 0, 22)

    function H.row(i)
        if W.rows[i] then return W.rows[i] end
        local r = CreateFrame("Button", nil, W.area); r:SetHeight(K.ROW - 2)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * K.ROW); r:SetPoint("RIGHT", W.area, "RIGHT", 0, 0)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        local ln = r:CreateTexture(nil, "BORDER"); ln:SetColorTexture(0.75, 0.58, 0.32, 0.15); ln:SetHeight(1); ln:SetPoint("BOTTOMLEFT", 0, -1); ln:SetPoint("BOTTOMRIGHT", 0, -1)
        local h = r:CreateTexture(nil, "HIGHLIGHT"); h:SetColorTexture(1, 0.85, 0.55, 0.07); h:SetAllPoints()
        r.ib = r:CreateTexture(nil, "ARTWORK"); r.ib:SetColorTexture(0.75, 0.58, 0.32, 0.8); r.ib:SetSize(30, 30); r.ib:SetPoint("LEFT", 2, 0)
        r.icon = r:CreateTexture(nil, "ARTWORK", nil, 2); r.icon:SetSize(28, 28); r.icon:SetPoint("CENTER", r.ib); r.icon:SetTexture("Interface\\WorldStateFrame\\Icons-Classes")
        r.f = {}
        for _, c in ipairs(COLS) do r.f[c[1]] = H.T(r, c[1] == "name" and 17 or 16, K.CREAM) end
        for _, c in ipairs(XCOLS) do r.f[c[1]] = H.T(r, 16, K.CREAM) end
        r.dot = r:CreateTexture(nil, "ARTWORK"); r.dot:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"); r.dot:SetSize(10, 10)
        r:SetScript("OnEnter", function(self)
            local m = self.m
            if not m then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(m.name, 1, 1, 1)
            if m.spec then GameTooltip:AddLine(m.spec, 0.8, 0.8, 0.8) end
            if m.note and m.note ~= "" then GameTooltip:AddLine(L["Note: "] .. m.note, 0.98, 0.86, 0.58, true) end
            if m.locks and m.locks ~= "" then GameTooltip:AddLine(L["Locked this week: "] .. m.locks, 0.7, 0.7, 0.7, true) end
            if m.reason then GameTooltip:AddLine(m.reason, 1, 0.6, 0.3, true) end
            if m.entry then GameTooltip:AddLine(L["Signed up: "] .. (RS():DaysText(m.entry.days) or ""), 0.6, 0.9, 0.6, true) end
            if leader() then GameTooltip:AddLine(L["Click to review in Applications."], 0.98, 0.80, 0.42) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self)
            if not leader() then return end
            if self.m and self.m.entry then
                GuildOS.pendingApplicant = self.m.name
                H.popup("applications")
                for _, refresh in ipairs(GuildOS.appsRefreshers or {}) do refresh() end
            else
                H.popup("raiders")
            end
        end)
        W.rows[i] = r
        return r
    end

    -- everyone at the level cap, with what each system knows about them
    function H.collect()
        local cap = GuildOS.Client.maxLevel or 60
        local RR, RT, CM = GuildOS.RaiderRoster, GuildOS.RaidTracker, GuildOS.CoreManager
        local signed = {}
        if RS() then for _, e in ipairs(RS():List()) do signed[e.name] = e end end
        local coreOf = {}
        if CM then
            for _, cname in ipairs(CM:GetSortedNames()) do
                for key in pairs(CM:GetMembers(cname)) do coreOf[key] = coreOf[key] or cname end
            end
        end
        local ready = {}
        if GuildOS.Readiness then
            local ok, rows = pcall(GuildOS.Readiness.GetReport, GuildOS.Readiness, nil)
            if ok and type(rows) == "table" then for _, r in ipairs(rows) do ready[r.key] = r end end
        end
        local locks = {}
        if RT and RT.LockoutsThisWeek then local ok, l = pcall(RT.LockoutsThisWeek, RT); if ok and type(l) == "table" then locks = l end end
        local out = {}
        for i = 1, (GetNumGuildMembers() or 0) do
            local full, _, _, level, _, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
            local short0 = full and (full:match("^([^-]+)") or full)
            if full and ((level or 0) >= cap or signed[short0]) then
                local short = short0
                local realm = full:match("-(.+)$") or GetRealmName()
                local key = GuildOS:GetPlayerKey(short, realm)
                local mem = GuildOS.db.members and GuildOS.db.members[key]
                local m = { name = short, key = key, class = classFile, online = online, mem = mem, level = level }
                m.roles = RR and RR:EffectiveRoles(key) or {}
                local rr = RR and RR:Get(key)
                m.gear = rr and rr.gear or ""
                m.note = rr and rr.note
                m.ilvl = mem and mem.avgIlvl or 0
                m.spec = mem and GuildOS.SpecChecker and GuildOS.SpecChecker:SpecName(mem.spec)
                local rd = ready[key]
                m.ready = rd and rd.status or nil
                m.reason = rd and rd.reason and (L["Readiness: "] .. tostring(rd.reason)) or nil
                m.att = (RT and RT:GetAttendance(key) and (RT:GetAttendance(key).raids or 0) > 0) and RT:GetAttendancePercent(key) or nil
                m.core = coreOf[key]
                m.entry = signed[short]
                m.review = m.entry and RS():StatusOf(short) or nil
                local l = locks[key]
                if type(l) == "table" then local t = {}; for k in pairs(l) do t[#t + 1] = tostring(k) end; m.locks = table.concat(t, ", ") end
                out[#out + 1] = m
            end
        end
        -- applicants who are not in the guild: listed after the members, as their own filter
        local inGuild = {}
        for _, m in ipairs(out) do inGuild[m.name] = true end
        if RS() then
            for _, e in ipairs(RS():List()) do
                if not inGuild[e.name] then
                    out[#out + 1] = { name = e.name, key = GuildOS:GetPlayerKey(e.name, GetRealmName()), class = e.class,
                        roles = {}, outside = true, entry = e, review = RS():StatusOf(e.name), ilvl = 0, gear = "", level = e.level }
                end
            end
        end
        table.sort(out, function(a, b)
            if (a.outside or false) ~= (b.outside or false) then return not a.outside end
            if (a.entry ~= nil) ~= (b.entry ~= nil) then return a.entry ~= nil end
            if (a.ilvl or 0) ~= (b.ilvl or 0) then return (a.ilvl or 0) > (b.ilvl or 0) end
            return a.name < b.name
        end)
        return out
    end

    function H.paintRow(r, m, idx, w)
        r.m = m
        r.bg:SetColorTexture(1, 0.95, 0.85, (idx % 2 == 0) and 0.03 or 0)
        local coords = m.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[m.class]
        if coords then r.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4]); r.icon:Show() else r.icon:Hide() end
        r.icon:SetDesaturated(not m.online)
        local function put(key, text, width)
            local fs = r.f[key]
            local hx = W.hcols[key] and W.hcols[key].x or W.hextra[key].px
            fs:ClearAllPoints(); fs:SetPoint("LEFT", (key == "name" and 40 or 0) + hx * w, 0)
            fs:SetWidth(width or 120); fs:SetText(text)
        end
        local hex = classHex(m.class)
        local cap = GuildOS.Client.maxLevel or 60
        put("name", "|cff" .. hex .. m.name .. "|r", w * 0.205 - 44)
        put("level", (m.level and m.level > 0) and ("|cffe8e0d0" .. m.level .. "|r") or "|cff6a655c\226\128\148|r", w * 0.04)
        local cls = m.class and (m.class:sub(1, 1) .. m.class:sub(2):lower()) or nil
        put("class", cls and ("|cff" .. hex .. cls .. "|r") or "|cff6a655c\226\128\148|r", w * 0.075)
        local roles = {}
        if m.roles.TANK then roles[#roles + 1] = L["Tank"] end
        if m.roles.HEALER then roles[#roles + 1] = L["Healer"] end
        if m.roles.DPS then roles[#roles + 1] = L["DPS"] end
        put("roles", #roles > 0 and table.concat(roles, ", ") or "|cff6a655c\226\128\148|r", w * 0.12 - 6)
        put("ilvl", (m.ilvl or 0) > 0 and tostring(m.ilvl) or "|cff6a655c\226\128\148|r", 60)
        local gearTxt = ({ ready = "|cff5fd35f" .. L["Ready"] .. "|r", gearing = "|cffe8c46a" .. L["Gearing"] .. "|r", missing = "|cffff6a4a" .. L["Missing"] .. "|r" })[m.gear]
        put("gear", gearTxt or "|cff6a655c\226\128\148|r", w * 0.10 - 6)
        local readyTxt = ({ ready = "|cff5fd35f\226\156\147 " .. L["Ready"] .. "|r", warn = "|cffe8c46a! " .. L["Check"] .. "|r", notready = "|cffff6a4a\195\151 " .. L["Not ready"] .. "|r" })[m.ready or ""]
        put("ready", readyTxt or "|cff6a655c\226\128\148|r", w * 0.12 - 6)
        local att = m.att
        put("att", att and ((att >= 90 and "|cff5fd35f" or (att >= 70 and "|cffe8c46a" or "|cffff6a4a")) .. att .. "%|r") or "|cff6a655c\226\128\148|r", 60)
        put("core", m.core or "|cff6a655c\226\128\148|r", w * 0.12 - 6)
        local sign
        if m.entry then
            sign = ({ accepted = "|cff5fd35f" .. L["Accepted"] .. "|r", waitlist = "|cffe8c46a" .. L["Waitlist"] .. "|r",
                declined = "|cffff6a4a" .. L["Declined"] .. "|r" })[m.review or ""] or ("|cff5fd35f" .. L["Signed up"] .. "|r")
        elseif m.core then sign = "|cff7fb2e6" .. L["On core"] .. "|r"
        else sign = "|cff6a655c\226\128\148|r" end
        put("sign", sign, w * 0.12)
    end

    ------------------------------------------------------------------ the right column
    W.cc = H.card(L["Cores"])
    W.ccNone = H.T(W.cc, 15, K.SOFT); W.ccNone:SetPoint("TOPLEFT", 18, -58); W.ccNone:SetWordWrap(true)
    W.cc:EnableMouse(true)
    W.cc:SetScript("OnMouseUp", function() if GuildOS:IsOfficer() then H.popup("cores") end end)
    local BAR = { { 0.30, 0.75, 0.30 }, { 0.25, 0.50, 0.90 }, { 0.62, 0.42, 0.88 }, { 0.92, 0.55, 0.20 }, { 0.85, 0.30, 0.30 } }
    function H.coreRow(i)
        if W.cores[i] then return W.cores[i] end
        local r = {}
        r.name = H.T(W.cc, 17, K.CREAM); r.n = H.T(W.cc, 15, K.IVORY)
        r.track = W.cc:CreateTexture(nil, "ARTWORK"); r.track:SetColorTexture(0, 0, 0, 0.6); r.track:SetHeight(8)
        r.fill = W.cc:CreateTexture(nil, "ARTWORK", nil, 2); r.fill:SetHeight(8); r.fill:SetPoint("LEFT", r.track, "LEFT")
        r.roles = H.T(W.cc, 15, K.IVORY, nil, "RIGHT")
        W.cores[i] = r
        return r
    end
    W.rr = H.card(L["Recent Raids"])
    W.rrAll = H.btn(W.rr, 110, 28, "ld_btn_dark", L["View all"], 14); W.rrAll:Fit(96); W.rrAll:SetPoint("TOPRIGHT", -14, -10)
    W.rrAll:SetScript("OnClick", function() H.popup("sessions") end)
    W.rrNone = H.T(W.rr, 15, K.SOFT); W.rrNone:SetPoint("TOPLEFT", 18, -58); W.rrNone:SetWordWrap(true)
    function H.raidRow(i)
        if W.raids[i] then return W.raids[i] end
        local r = { name = H.T(W.rr, 16, K.CREAM), meta = H.T(W.rr, 15, K.IVORY), b = H.T(W.rr, 15, K.CREAM, nil, "RIGHT") }
        W.raids[i] = r
        return r
    end
    W.ck = H.card(L["Raid Check"])
    W.ckBuff = H.T(W.ck, 16, K.CREAM); W.ckBuff:SetPoint("TOPLEFT", 18, -58)
    W.ckEnch = H.T(W.ck, 16, K.CREAM); W.ckEnch:SetPoint("TOPLEFT", 18, -86)
    W.ckSrc = H.T(W.ck, 13, K.SOFT); W.ckSrc:SetPoint("TOPLEFT", 18, -114)
    W.consB = H.btn(W.ck, 170, 32, "ld_btn_dark", L["Check Consumables"], 15); W.consB:Fit(160)
    W.consB:SetScript("OnClick", function() if GuildOS.ShowConsumablePopup then GuildOS:ShowConsumablePopup() end end)
    W.auditB = H.btn(W.ck, 90, 32, "ld_btn_dark", L["Audit"], 15); W.auditB:Fit(80)
    W.auditB:SetScript("OnClick", function() H.popup("audit") end)
    W.toolsB = H.btn(W.ck, 120, 32, "ld_btn_dark", L["Raid Tools"], 15); W.toolsB:Fit(100)
    W.toolsB:SetScript("OnClick", function() H.popup("raidtools") end)
    W.spoilsB = H.btn(W.ck, 110, 32, "ld_btn_dark", "Spoils", 15); W.spoilsB:Fit(90)
    W.spoilsB:SetScript("OnClick", function() H.popup("spoils") end)
    H.tip(W.spoilsB, "Spoils", "The loot rule, point accounts, wishlists and the history of who got what.")
    H.tip(W.ckBuff, L["Buff Coverage"], L["Raid buffs the group (or the guild online, when you are not grouped) can bring."])

    ------------------------------------------------------------------ the draw
    function H.paintTop()
        local CAL = GuildOS.Calendar
        local nextRaid
        if CAL and CAL.GetUpcoming then
            for _, e in ipairs(CAL:GetUpcoming(false)) do if (e.kind or "RAID") == "RAID" then nextRaid = e; break end end
        end
        local RT = GuildOS.RaidTracker
        if nextRaid then
            W.next:SetText(L["Next Raid:"] .. " " .. (nextRaid.title or "?"))
            local t = date("*t", nextRaid.when)
            local h = t.hour % 12; if h == 0 then h = 12 end
            local clock = (GetCVar and GetCVar("timeMgrUseMilitaryTime") == "1") and string.format("%02d:%02d", t.hour, t.min)
                or string.format("%d:%02d %s", h, t.min, t.hour >= 12 and "PM" or "AM")
            W.when:SetText(GuildOS:LocalDate("%a, %b ", nextRaid.when) .. t.day .. "  \194\183  " .. clock)
        else
            W.next:SetText(L["Next Raid:"] .. " |cff9a9a9a" .. L["none planned"] .. "|r")
            W.when:SetText(L["Raids go on the Calendar."])
        end
        local n = RS() and #RS():List() or 0
        local size = (nextRaid and tonumber(nextRaid.size)) or 40
        W.signT:SetText(string.format(L["%d signed up"], n) .. "  |cffb9ab8e" .. string.format(L["(raid of %d)"], size) .. "|r")
        local x = math.max(W.next:GetStringWidth() or 200, W.when:GetStringWidth() or 200) + 14 + 52 + 18 + 50
        W.signIc:ClearAllPoints(); W.signIc:SetPoint("LEFT", W.top, "LEFT", math.max(420, x), 0)
        W.trackDot:ClearAllPoints(); W.trackDot:SetPoint("LEFT", W.signT, "RIGHT", 50, 0)
        if RT and RT.trackingActive and RT.currentRaid then
            W.trackDot:SetVertexColor(0.30, 0.85, 0.30)
            W.trackT:SetText(L["Tracking:"] .. " " .. (RT.currentRaid.name or "?"))
        else
            W.trackDot:SetVertexColor(0.45, 0.45, 0.45)
            W.trackT:SetText("|cff9a9a9a" .. L["Not tracking a raid"] .. "|r")
        end
        W.coresB:SetShown(GuildOS:IsOfficer())
        W.signB:ClearAllPoints()
        if GuildOS:IsOfficer() then W.signB:SetPoint("RIGHT", W.coresB, "LEFT", -10, 0) else W.signB:SetPoint("RIGHT", -18, 0) end
    end

    function H.paintRaiders()
        local all = H.collect()
        S.raiderKeys = {}
        for _, m in ipairs(all) do S.raiderKeys[m.key] = true end
        local counts = { all = 0, signed = 0, nocore = 0, notready = 0, outside = 0 }
        for _, m in ipairs(all) do
            if m.outside then counts.outside = counts.outside + 1
            else
                counts.all = counts.all + 1
                if m.entry then counts.signed = counts.signed + 1 end
                if not m.core then counts.nocore = counts.nocore + 1 end
                if m.ready == "notready" or m.ready == "warn" then counts.notready = counts.notready + 1 end
            end
        end
        for key, b in pairs(W.flt) do
            b.label:SetText(b.base .. " (" .. (counts[key] or 0) .. ")"); b:Fit(80)
            b:SetFace(S.filter == key and "ld_btn_gold" or "ld_btn_dark")
        end
        local list = {}
        for _, m in ipairs(all) do
            local pass
            if S.filter == "outside" then pass = m.outside and true or false
            else
                pass = not m.outside and (S.filter == "all" or (S.filter == "signed" and m.entry) or (S.filter == "nocore" and not m.core)
                    or (S.filter == "notready" and (m.ready == "notready" or m.ready == "warn"))) and true or false
            end
            if pass and S.query ~= "" then pass = m.name:lower():find(S.query, 1, true) ~= nil end
            if pass then list[#list + 1] = m end
        end
        local w = W.area:GetWidth() or 900
        for key, c in pairs(W.hcols) do c.fs:ClearAllPoints(); c.fs:SetPoint("LEFT", (key == "name" and 40 or 0) + c.x * w, 0) end
        for key, c in pairs(W.hextra) do c.fs:ClearAllPoints(); c.fs:SetPoint("LEFT", c.px * w, 0) end
        -- header marks: the sorted one in gold with ^ (up) or v (down)
        for key, c in pairs(W.hcols) do
            c.fs:SetText(S.sortKey == key and ("|cffffd100" .. c.label .. (S.sortDesc and " v" or " ^") .. "|r") or c.label)
        end
        for key, c in pairs(W.hextra) do
            c.fs:SetText(S.sortKey == key and ("|cffffd100" .. c.label .. (S.sortDesc and " v" or " ^") .. "|r") or c.label)
        end
        if S.sortKey then
            local RANKROLE = function(m) return m.roles and (m.roles.TANK and 1 or m.roles.HEALER and 2 or m.roles.DPS and 3) or 9 end
            local READY = { ready = 1, warn = 2, notready = 3 }
            local val = {
                name = function(m) return m.name:lower() end,
                level = function(m) return m.level or 0 end,
                class = function(m) return m.class or "~" end,
                roles = function(m) return RANKROLE(m) or 9 end,
                ilvl = function(m) return m.ilvl or 0 end,
                gear = function(m) return ({ ready = 1, gearing = 2, missing = 3 })[m.gear] or 4 end,
                ready = function(m) return READY[m.ready or ""] or 4 end,
                att = function(m) return m.att or -1 end,
                core = function(m) return m.core or "~" end,
                sign = function(m) return m.entry and 1 or (m.core and 2 or 3) end,
            }
            local f = val[S.sortKey]
            if f then
                local desc = S.sortDesc
                table.sort(list, function(a, b)
                    if (a.outside or false) ~= (b.outside or false) then return not a.outside end
                    local x, y = f(a), f(b)
                    if x ~= y then if desc then return x > y end return x < y end
                    -- ties: class sorts highest level first, the rest by item level then name
                    if S.sortKey == "class" and (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
                    if (a.ilvl or 0) ~= (b.ilvl or 0) then return (a.ilvl or 0) > (b.ilvl or 0) end
                    return a.name < b.name
                end)
            end
        end
        local per = math.max(1, math.floor((W.area:GetHeight() or 400) / K.ROW))
        S.off = math.max(0, math.min(S.off, #list - per))
        for i = 1, per do
            local m = list[S.off + i]
            if m then
                local r = H.row(i)
                local ok, err = pcall(H.paintRow, r, m, S.off + i, w)
                if not ok then r.f.name:SetText("|cffff5555" .. tostring(err) .. "|r") end
                r:Show()
            elseif W.rows[i] then W.rows[i]:Hide(); W.rows[i].m = nil end
        end
        for i = per + 1, #W.rows do W.rows[i]:Hide(); W.rows[i].m = nil end
        W.empty:SetShown(#list == 0)
        W.empty:SetText(#all == 0 and string.format(L["No level-%d members found."], GuildOS.Client.maxLevel or 60) or L["No raiders match."])
        W.total:SetText(string.format(L["%d raiders"], counts.all) .. "  \194\183  " .. string.format(L["%d signed up"], counts.signed)
            .. "  \194\183  " .. string.format(L["%d applied from outside"], counts.outside))
        W.more:SetText(#list > per and string.format(L["%d-%d of %d (scroll)"], S.off + 1, math.min(#list, S.off + per), #list) or "")
        local lead = leader()
        local apps, people, seenPeople = 0, 0, {}
        if RS() then for _, e in ipairs(RS():List()) do
            if RS():StatusOf(e.name) == "new" then
                apps = apps + 1
                local k = (e.class or "?") .. "|" .. (e.name:match("^(%S+)") or e.name):lower()
                if not seenPeople[k] then seenPeople[k] = true; people = people + 1 end
            end
        end end
        W.appsB:SetShown(lead); W.appsB.label:SetText(string.format(L["View Applications (%d characters, %d people)"], apps, people)); W.appsB:Fit(280)
        W.editB:ClearAllPoints()
        if lead then W.editB:SetPoint("RIGHT", W.appsB, "LEFT", -8, 0) else W.editB:SetPoint("BOTTOMRIGHT", -18, 14) end
        W.editB:SetShown(GuildOS:IsOfficer())
    end

    function H.paintCores()
        local CM = GuildOS.CoreManager
        local names = CM and CM:GetSortedNames() or {}
        W.ccNone:SetShown(#names == 0)
        W.ccNone:SetText(GuildOS:IsOfficer() and L["No cores yet. Manage Cores makes one."] or L["No cores yet."])
        W.ccNone:SetWidth(W.cc:GetWidth() - 36)
        local cw = W.cc:GetWidth()
        local y = 56
        for i, name in ipairs(names) do
            if i > 8 then break end
            local r = H.coreRow(i)
            local comp = CM:GetComposition(name) or {}
            local rc = comp.roleCounts or { tank = 0, healer = 0, mdps = 0, rdps = 0 }
            local total = 0
            for _, m in pairs(CM:GetMembers(name)) do if type(m) ~= "table" or m.status ~= "bench" then total = total + 1 end end
            local size = CM:GetRaidSize(name) or 40
            r.name:ClearAllPoints(); r.name:SetPoint("TOPLEFT", 18, -y); r.name:SetText(name)
            r.n:ClearAllPoints(); r.n:SetPoint("LEFT", r.name, "RIGHT", 10, 0); r.n:SetText(total .. " / " .. size)
            r.roles:ClearAllPoints(); r.roles:SetPoint("TOPRIGHT", W.cc, "TOPRIGHT", -18, -y)
            r.roles:SetText(string.format("|cff7fb2e6T|r %d   |cff5fd35fH|r %d   |cffff8a5cD|r %d", rc.tank or 0, rc.healer or 0, (rc.mdps or 0) + (rc.rdps or 0)))
            r.track:ClearAllPoints(); r.track:SetPoint("TOPLEFT", 18, -(y + 24)); r.track:SetWidth(cw - 36)
            local col = BAR[(i - 1) % #BAR + 1]
            r.fill:SetColorTexture(col[1], col[2], col[3], 1)
            r.fill:SetWidth(math.max(1, (cw - 36) * math.min(1, total / math.max(1, size))))
            for _, x in ipairs({ r.name, r.n, r.track, r.fill, r.roles }) do x:Show() end
            y = y + 44
        end
        for i = math.min(#names, 8) + 1, #W.cores do local r = W.cores[i]; for _, x in ipairs({ r.name, r.n, r.track, r.fill, r.roles }) do x:Hide() end end
        return math.max(y + 8, 110)
    end

    function H.paintRaids()
        local RT = GuildOS.RaidTracker
        local list = {}
        if RT and GuildOS.db.raidTracker then local ok, l = pcall(RT.GetRecentSessions, RT, 3, false, true); if ok then list = l end end
        W.rrNone:SetShown(#list == 0); W.rrNone:SetWidth(W.rr:GetWidth() - 36)
        W.rrNone:SetText(L["No raids tracked yet. A raid is logged when your group enters one."])
        for i = 1, 3 do
            local r = H.raidRow(i)
            local s = list[i] and list[i].data
            if s then
                local y = 56 + (i - 1) * 32
                local players, kills, tries = 0, 0, 0
                for _ in pairs(s.players or {}) do players = players + 1 end
                local seen = {}
                for _, e in ipairs(s.encounters or {}) do
                    if not seen[e.id or e.name] then seen[e.id or e.name] = true; tries = tries + 1 end
                    if e.success then kills = kills + 1 end
                end
                r.name:ClearAllPoints(); r.name:SetPoint("TOPLEFT", 18, -y); r.name:SetText(s.name or "?")
                r.meta:ClearAllPoints(); r.meta:SetPoint("TOPLEFT", W.rr, "TOPLEFT", math.floor(W.rr:GetWidth() * 0.45), -y)
                r.meta:SetText(GuildOS:LocalDate("%b ", s.startTime or 0) .. date("*t", s.startTime or 0).day .. "  \194\183  " .. players .. " / " .. (s.size or 40))
                r.b:ClearAllPoints(); r.b:SetPoint("TOPRIGHT", W.rr, "TOPRIGHT", -18, -y)
                r.b:SetText(tries > 0 and (kills .. " " .. L["kills"]) or "")
                r.name:Show(); r.meta:Show(); r.b:Show()
            else r.name:Hide(); r.meta:Hide(); r.b:Hide() end
        end
        return 56 + 3 * 32 + 6
    end

    function H.paintCheck()
        local RTools = GuildOS.RaidTools
        if RTools then
            local src, label = RTools:GetSource()
            local cov = RTools:ResolveCoverage(RTools.BUFFS or {}, RTools:GetClassCounts(src))
            local have = 0
            for _, c in ipairs(cov) do if c.covered then have = have + 1 end end
            local pct = #cov > 0 and math.floor(have / #cov * 100 + 0.5) or 0
            W.ckBuff:SetText((pct >= 100 and "|cff5fd35f\226\156\147|r " or "|cffe8c46a!|r ") .. string.format(L["Buff Coverage: %d%%"], pct))
            W.ckSrc:SetText(string.format(L["From: %s"], label or ""))
        else W.ckBuff:SetText(""); W.ckSrc:SetText("") end
        local GA = GuildOS.GearAudit
        if GA then
            local n = 0
            local ok, rows = pcall(GA.GetGuildEnchantAudit, GA)
            local raiders = S.raiderKeys or {}
            if ok then for _, r in ipairs(rows) do if (r.missingCount or 0) > 0 and raiders[r.key] then n = n + 1 end end end
            W.ckEnch:SetText((n == 0 and "|cff5fd35f\226\156\147|r " or "|cffe8c46a!|r ") .. string.format(L["Missing Enchants: %d raiders"], n))
        end
        local lead = leader()
        W.toolsB:SetShown(lead)
        W.consB:ClearAllPoints(); W.consB:SetPoint("BOTTOMRIGHT", W.ck, "BOTTOMRIGHT", -16, 14)
        W.auditB:ClearAllPoints(); W.auditB:SetPoint("BOTTOMLEFT", W.ck, "BOTTOMLEFT", 16, 14)
        W.toolsB:ClearAllPoints(); W.toolsB:SetPoint("LEFT", W.auditB, "RIGHT", 6, 0)
        W.spoilsB:ClearAllPoints(); W.spoilsB:SetPoint("LEFT", lead and W.toolsB or W.auditB, "RIGHT", 6, 0)
        W.consB:SetShown(GuildOS.ShowConsumablePopup ~= nil)
    end

    function H.layout()
        local total = (p:GetWidth() or 1800) - 24
        local rightW = math.floor(total * 0.36)
        local leftW = total - rightW - 12
        local top = 8 + 84 + 10
        W.rc:ClearAllPoints(); W.rc:SetPoint("TOPLEFT", 12, -top); W.rc:SetPoint("BOTTOMLEFT", 12, 10); W.rc:SetWidth(leftW)
        local x = 12 + leftW + 12
        local ch = H.paintCores()
        W.cc:ClearAllPoints(); W.cc:SetPoint("TOPLEFT", x, -top); W.cc:SetSize(rightW, ch)
        local rh = H.paintRaids()
        W.rr:ClearAllPoints(); W.rr:SetPoint("TOPLEFT", W.cc, "BOTTOMLEFT", 0, -10); W.rr:SetSize(rightW, rh)
        W.ck:ClearAllPoints(); W.ck:SetPoint("TOPLEFT", W.rr, "BOTTOMLEFT", 0, -10); W.ck:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 10)
    end

    function H.Draw()
        if not p:IsVisible() then return end
        for _, f in ipairs({ H.paintTop, H.layout, H.paintRaiders, H.paintCheck }) do
            local ok, err = pcall(f)
            if not ok then W.total:SetText("|cffff5555" .. tostring(err) .. "|r") end
        end
    end

    p:SetScript("OnShow", function() H.Draw(); C_Timer.After(0.05, H.Draw) end)
    p:SetScript("OnSizeChanged", function() H.Draw() end)
    if Art.OnFontsRedrawn then Art.OnFontsRedrawn(p, function() H.Draw() end) end
    local since = 0
    p:SetScript("OnUpdate", function(_, el)
        since = since + el
        if since < 5 then return end
        since = 0
        H.Draw()
    end)
    local LOOT_SUBS = { rule = true, accounts = true, lists = true, history = true }
    container.SelectSub = function(key, filter)
        if key and LOOT_SUBS[key] then
            -- Spoils moved under Raids: its own sub-tabs (/outlawos open loot rule, DKP, wishlist) open inside it.
            local pop = H.popup("spoils")
            local body = pop and pop.body
            if body and body.SelectSub then pcall(body.SelectSub, key, filter) end
        elseif key and key ~= "sessions" and BUILD[key] then
            local pop = H.popup(key)
            if key == "spoils" and filter ~= nil and pop and pop.body and pop.body.SelectSub then pcall(pop.body.SelectSub, "rule", filter) end
        end
    end
    container.signupButton = W.signB
    C_Timer.After(0.05, H.Draw)
end

function GuildOS:CreateRaidHubPanel(container, mainFrame)
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif and GuildOS.CreateRaidHubArt then
        return GuildOS:CreateRaidHubArt(container, mainFrame)
    end
    local SUB_H = 28  -- sub-tab bar height

    ----------------------------------------------------------------
    -- Sub-tab bar
    ----------------------------------------------------------------
    local subBar = CreateFrame("Frame", nil, container)
    subBar:SetPoint("TOPLEFT", 0, 0)
    subBar:SetPoint("TOPRIGHT", 0, 0)
    subBar:SetHeight(SUB_H)

    UI:StyleSubTabBar(subBar)

    ----------------------------------------------------------------
    -- Sub-panels (all fill the area below the sub-tab bar)
    ----------------------------------------------------------------
    local function MakeSubPanel()
        local p = CreateFrame("Frame", nil, container)
        p:SetPoint("TOPLEFT", 0, -SUB_H)
        p:SetPoint("BOTTOMRIGHT", 0, 0)
        p:Hide()
        return p
    end

    local sessPanel    = MakeSubPanel()
    local raidersPanel = MakeSubPanel()
    local coresPanel   = MakeSubPanel()
    local auditPanel   = MakeSubPanel()
    local rtPanel      = MakeSubPanel()
    local appsPanel    = MakeSubPanel()
    local spoilsPanel  = MakeSubPanel()

    -- Populate each sub-panel using the existing builders
    GuildOS:CreateRaidsPanel(sessPanel, mainFrame)
    if GuildOS.CreateRaiderPanel then GuildOS:CreateRaiderPanel(raidersPanel, mainFrame) end
    GuildOS:CreateCoresPanel(coresPanel)           -- new signature (no contentTop)
    GuildOS:CreateAuditPanel(auditPanel, mainFrame)
    GuildOS:CreateRaidToolsPanel(rtPanel, mainFrame)
    if GuildOS.CreateRaidApplicationsPanel then GuildOS:CreateRaidApplicationsPanel(appsPanel) end
    if GuildOS.CreateLootWindow then GuildOS:CreateLootWindow(spoilsPanel, mainFrame) end

    ----------------------------------------------------------------
    -- Sub-tab definitions (Cores is officer-only)
    ----------------------------------------------------------------
    local SUBTABS = {
        { key = "sessions",  label = L["Sessions"],   panel = sessPanel,    officerOnly = false },
        { key = "raiders",   label = L["Raiders"],    panel = raidersPanel, officerOnly = false },
        { key = "cores",     label = L["Cores"],      panel = coresPanel,   officerOnly = true  },
        { key = "applications", label = "Applications", panel = appsPanel, officerOnly = false, raidOnly = true },
        { key = "audit",     label = L["Audit"],      panel = auditPanel,   officerOnly = false },
        { key = "raidtools", label = L["Raid Tools"], panel = rtPanel,      officerOnly = false, raidOnly = true },
        { key = "spoils",    label = "Spoils",        panel = spoilsPanel,  officerOnly = false },
    }

    -- Officers, and the raid leader ranks set in Core settings, see the sub-tabs marked raidOnly;
    -- everyone else does not (1.37.12).
    local function canSee(st)
        if st.officerOnly and not GuildOS:IsOfficer() then return false end
        if st.raidOnly and not (GuildOS.CoreManager and GuildOS.CoreManager:IsRaidLeader()) then return false end
        return true
    end

    local activeSubTab = nil
    local subTabBtns   = {}

    local function SetSubTab(key)
        -- Defence at the selection point: the button for an officer-only
        -- sub-tab is simply never drawn for non-officers, but SelectSub is
        -- also reachable directly (deep link from /outlawos open raids <sub>),
        -- so a non-officer key must be refused here too.
        for _, st in ipairs(SUBTABS) do
            if st.key == key and not canSee(st) then return end
        end
        activeSubTab = key
        for _, t in ipairs(subTabBtns) do t:SetActive(t.key == key) end
        for _, st in ipairs(SUBTABS) do
            if st.key == key then st.panel:Show() else st.panel:Hide() end
        end
    end

    local prevBtn = nil
    for _, st in ipairs(SUBTABS) do
        -- Skip officer-only and raid-only sub-tabs for players who may not see them
        local visible = canSee(st)
        if visible then
            local btn = UI:CreateTab(subBar, st.label, 110, true)
            if prevBtn then
                btn:SetPoint("LEFT", prevBtn, "RIGHT", 2, 0)
            else
                btn:SetPoint("LEFT", 4, 0)
            end
            btn.key = st.key
            btn:SetScript("OnClick", function() SetSubTab(st.key) end)

            subTabBtns[#subTabBtns + 1] = btn
            prevBtn = btn
        end
    end

    -- Core Sign-up (#377): it left the window's footer for the screen it belongs to, at the right of
    -- the sub-tab bar so every Raids sub-tab has it. Any member signs up, so no rank gate. Where the
    -- window is too narrow for it beside the tabs it stands down; /outlawos signup still opens it.
    -- EKO patch: for now this opens the one guild-wide raid sign-up screen (Modules/RaidSignup.lua), not Core
    -- Sign-ups, so members are not shown two sign-ups. /outlawos signup still opens the cores window.
    local signup = UI:CreateButton(subBar, "Raid Sign-up", 110, 22)
    signup:SetPoint("RIGHT", subBar, "RIGHT", -UI.GAP, 0)
    signup:SetScript("OnClick", function()
        if GuildOS.ShowRaidSignupFrame then GuildOS:ShowRaidSignupFrame()
        elseif GuildOS.ShowCoreSignupFrame then GuildOS:ShowCoreSignupFrame() end
    end)
    container.signupButton = signup
    UI:MakeResponsive(subBar, function(_, w)
        local used = 4
        for _, t in ipairs(subTabBtns) do used = used + t:GetWidth() + 2 end
        signup:SetShown(used + UI.GAP + signup:GetWidth() + UI.GAP <= w)
    end)

    -- Default to Sessions sub-tab
    container:SetScript("OnShow", function()
        if not activeSubTab then
            SetSubTab("sessions")
        end
    end)

    SetSubTab("sessions")

    -- Exposed so the hub and /outlawos can deep-link a sub-tab (same contract as
    -- CommunityPanel / AlliancePanel). Spoils' own sub-tabs (rule, accounts, lists, history) open inside it.
    local LOOT_SUBS = { rule = true, accounts = true, lists = true, history = true }
    container.SelectSub = function(key, filter)
        if key and LOOT_SUBS[key] then
            SetSubTab("spoils")
            if spoilsPanel.SelectSub then pcall(spoilsPanel.SelectSub, key, filter) end
        else
            SetSubTab(key)
            if key == "spoils" and filter ~= nil and spoilsPanel.SelectSub then pcall(spoilsPanel.SelectSub, "rule", filter) end
        end
    end
end

----------------------------------------------------------------------
-- Roster panel: KPI band + left rail + member table.
-- `parent` is the container to fill; `host` is the frame that owns the
-- roster's state and methods (the main window in expanded mode, the
-- floating window otherwise). Both containers expose the same
-- navigation interface, so nothing in here needs to know which it got.
----------------------------------------------------------------------
----------------------------------------------------------------------
-- 1.51.28: the Ledger's extras. Quick filters past the first three, clickable KPI tiles, saved views,
-- remembered filters, more bulk actions and shift-click ranges. On the host, so the builder keeps its locals.
----------------------------------------------------------------------
LedgerX.quick = { ready = true, ending = true, outdated = true, nodiscord = true, mains = true, offon = true, hasaddon = true }
local LEADER_RANKS = { ["guild master"] = true, ["gm alt"] = true, ["co-guild master"] = true, ["officer"] = true,
    ["recruiter"] = true, ["herald"] = true, ["raid marshal"] = true }

local function installLedgerExtras(host)
    local E = function() return GuildOS.EKO end

    -- Which members pass a quick filter.
    function host:QuickPass(seg, name, key, isOnline, rankName, rankIndex)
        local eko = E()
        if seg == "ready" then
            if not self.readySet then pcall(self.UpdateQuickCounts, self) end
            return self.readySet and self.readySet[name] or false
        end
        if seg == "ending" then
            local d = GuildOS.TrialTracker and GuildOS.TrialTracker:GetDaysRemaining(key)
            return d ~= nil and d >= 0 and d <= 3
        end
        if seg == "outdated" then
            local v = (eko and eko:OutlawVersionFor(name)) or (GuildOS.Mesh and GuildOS.Mesh:GetPeerVersion(name))
            return v ~= nil and versionsBehind(v) > 0
        end
        if seg == "nodiscord" then
            local ok, on = pcall(eko.DiscordOf, eko, name)
            return not (ok and on == true)
        end
        if seg == "mains" then
            local alts = GuildOS.db.altLinks or {}
            return not alts[key] and tostring(rankName or ""):lower() ~= "alter ego"
        end
        if seg == "offon" then return isOnline and LEADER_RANKS[tostring(rankName or ""):lower()] or false end
        if seg == "hasaddon" then return eko and eko:OutlawVersionFor(name) ~= nil or false end
        return true
    end

    -- Their counts, and the newest version anyone runs (the Version column's green).
    function host:UpdateQuickCounts()
        local eko = E()
        local ready, ending, outdated, nodisc, mains = 0, 0, 0, 0, 0
        self.readySet = {}
        if eko and eko.Candidates then
            local ok, list = pcall(eko.Candidates, eko)
            for _, c in ipairs(ok and list or {}) do if c.m and c.m.name then self.readySet[c.m.name] = true; ready = ready + 1 end end
        end
        -- "Current" is the newest version at least three members run: one officer's test build
        -- does not turn everyone else red.
        local byVer = {}
        local n = GetNumGuildMembers() or 0
        for i = 1, n do
            local full = GetGuildRosterInfo(i)
            local v = full and eko and eko:OutlawVersionFor(shortName(full))
            if v then local num = versionNumber(v); byVer[num] = (byVer[num] or 0) + 1 end
        end
        local newest = 0
        for num, c in pairs(byVer) do if c >= 3 and num > newest then newest = num end end
        LedgerX.newest = newest
        local alts = GuildOS.db.altLinks or {}
        for i = 1, n do
            local full, rName, rIdx, _, _, _, _, _, isOnline = GetGuildRosterInfo(i)
            if full then
                local nm = shortName(full)
                local key = GuildOS:GetPlayerKey(nm, full:match("-(.+)$") or GetRealmName())
                if self:QuickPass("ending", nm, key) then ending = ending + 1 end
                if self:QuickPass("outdated", nm, key) then outdated = outdated + 1 end
                if eko and self:QuickPass("nodiscord", nm, key) then nodisc = nodisc + 1 end
                if not alts[key] and tostring(rName or ""):lower() ~= "alter ego" then mains = mains + 1 end
            end
        end
        local off = GuildOS:IsOfficer()
        local b = self.segBtns
        if b.ready then b.ready.count:SetText(ready); b.ready:SetShown(off and eko ~= nil) end
        if b.ending then b.ending.count:SetText(ending); b.ending:SetShown(off and GuildOS.TrialTracker ~= nil) end
        if b.outdated then b.outdated.count:SetText(outdated) end
        if b.nodiscord then b.nodiscord.count:SetText(nodisc); b.nodiscord:SetShown(eko ~= nil) end
        if b.mains then b.mains.count:SetText(mains) end
        for _, id in ipairs({ "ready", "ending" }) do
            if self.segment == id and b[id] and not b[id]:IsShown() then self.segment = "all" end
        end
    end

    -- Remembered between sessions: the rail's filter, the class and the search.
    local st = GuildOS.db.settings
    local last = type(st.ledgerLast) == "table" and st.ledgerLast or nil
    local function remember()
        st.ledgerLast = { segment = host.segment, classFilter = host.classFilter, search = host.searchFilter or "" }
    end
    host.RememberLedger = remember
    local setSeg, setClass = host.SetSegment, host.SetClassFilter
    function host:SetSegment(id) setSeg(self, id); remember() end
    function host:SetClassFilter(cf) setClass(self, cf); remember() end
    if host.searchBox then host.searchBox:HookScript("OnTextChanged", function() remember() end) end
    if last then
        host.segment = last.segment or "all"
        host.classFilter = last.classFilter
        if last.search and last.search ~= "" then
            host.searchFilter = last.search
            C_Timer.After(0.2, function() pcall(function() if host.searchBox then host.searchBox:SetText(last.search) end end) end)
        end
    end

    -- Saved views: the filter, class, search and sort under a name.
    function host:ApplyView(v)
        self.segment, self.classFilter = v.segment or "all", v.classFilter
        if v.sortBy then st.sortBy, st.sortAsc = v.sortBy, v.sortAsc and true or false end
        if self.searchBox then self.searchBox:SetText(v.search or "") end
        self.searchFilter = v.search or ""
        remember()
        if self.UpdateRailActive then self:UpdateRailActive() end
        self:RefreshRoster()
    end
    function host:SaveView(name)
        name = strtrim(name or "")
        if name == "" then return end
        st.ledgerViews = type(st.ledgerViews) == "table" and st.ledgerViews or {}
        for i = #st.ledgerViews, 1, -1 do if st.ledgerViews[i].name == name then table.remove(st.ledgerViews, i) end end
        table.insert(st.ledgerViews, 1, { name = name, segment = self.segment, classFilter = self.classFilter,
            search = self.searchFilter or "", sortBy = st.sortBy, sortAsc = st.sortAsc })
        while #st.ledgerViews > 12 do table.remove(st.ledgerViews) end
        GuildOS:Print("Saved view: " .. name)
    end
    StaticPopupDialogs["OUTLAWOS_SAVE_LEDGER_VIEW"] = StaticPopupDialogs["OUTLAWOS_SAVE_LEDGER_VIEW"] or {
        text = "Name this view (filter, class, search and sort):", button1 = ACCEPT or "Save", button2 = CANCEL or "Cancel",
        hasEditBox = true, maxLetters = 32, timeout = 0, whileDead = true, hideOnEscape = true,
        OnAccept = function(self, data) local eb = self.editBox or self.EditBox; if data and eb then data:SaveView(eb:GetText()) end end,
        EditBoxOnEnterPressed = function(self, data) local p = self:GetParent(); if data then data:SaveView(self:GetText()) end p:Hide() end,
    }
    function host:ShowViewsMenu(anchor)
        local f = self.viewsMenu
        if not f then
            f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
            f:SetFrameStrata("DIALOG"); f:SetClampedToScreen(true); f:EnableMouse(true)
            f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            f:SetBackdropColor(0.06, 0.08, 0.13, 0.97); f:SetBackdropBorderColor(0.83, 0.64, 0.30, 0.9)
            f.btns = {}
            f:SetScript("OnHide", function() end)
            self.viewsMenu = f
        end
        local items = {}
        for _, v in ipairs(type(st.ledgerViews) == "table" and st.ledgerViews or {}) do
            items[#items + 1] = { text = v.name, fn = function() self:ApplyView(v) end, del = v }
        end
        items[#items + 1] = { text = "|cffffd100+ Save current view...|r", fn = function() StaticPopup_Show("OUTLAWOS_SAVE_LEDGER_VIEW", nil, nil, self) end }
        items[#items + 1] = { text = "|cff999999Close|r", fn = function() end }
        for i, it in ipairs(items) do
            local b = f.btns[i]
            if not b then
                b = CreateFrame("Button", nil, f); b:SetSize(200, 20); b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.t:SetPoint("LEFT", 8, 0); b.t:SetJustifyH("LEFT")
                local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.85, 0.4, 0.12)
                f.btns[i] = b
            end
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 20)
            b.t:SetText(it.text)
            b:SetScript("OnClick", function(_, btn)
                f:Hide()
                if btn == "RightButton" and it.del then
                    for k = #st.ledgerViews, 1, -1 do if st.ledgerViews[k] == it.del then table.remove(st.ledgerViews, k) end end
                    GuildOS:Print("Removed view: " .. it.text)
                else it.fn() end
            end)
            b:Show()
        end
        for i = #items + 1, #f.btns do f.btns[i]:Hide() end
        f:SetSize(208, #items * 20 + 8)
        f:ClearAllPoints(); f:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 4)
        f:Show()
    end

    -- The KPI tiles filter the table.
    local KPI_SEG = { members = "all", players = "mains", online = "online", offon = "offon", addon = "hasaddon" }
    for key, card in pairs(host.kpiCards or {}) do
        local seg = KPI_SEG[key]
        if seg or key == "ilvl" or key == "recon" then
            card:EnableMouse(true)
            card:SetScript("OnMouseUp", function()
                if key == "ilvl" then
                    st.sortBy, st.sortAsc = "avgIlvl", false
                    host:RefreshRoster()
                elseif key == "recon" then
                    host:SetSegment("role:Recruiter")
                else
                    host:SetSegment(seg)
                end
            end)
            card:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                GameTooltip:AddLine(({ members = "Members", players = "Players", online = "Online", offon = "Officer+ Online", recon = "Recruiters Online", ilvl = "Avg iLvl at 60", addon = "With OutlawOS" })[key] or key, 1, 0.82, 0.2)
                GameTooltip:AddLine(key == "ilvl" and "Click to sort the table by item level." or "Click to show these members.", 1, 1, 1, true)
                if key == "ilvl" then GameTooltip:AddLine("Counted at level 60 only.", 0.7, 0.7, 0.7, true) end
                GameTooltip:Show()
            end)
            card:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
    end

    -- Bulk: invite to a group, add to the promotion wave; shift-click selects a run of rows.
    if host.bulkBar and host.bulkLeft then
        local function names()
            local out = {}
            for _, nm in pairs(host.bulk) do out[#out + 1] = nm end
            table.sort(out)
            return out
        end
        local inv = UI:CreateButton(host.bulkBar, "Invite to group", 104, 22)
        inv:SetPoint("RIGHT", host.bulkLeft, "LEFT", -4, 0)
        inv:SetScript("OnClick", function()
            local list = names()
            local raid = IsInRaid and IsInRaid()
            local cap = raid and 39 or 4
            local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
            for i = 1, math.min(#list, cap) do pcall(invite, list[i]) end
            if #list > cap then GuildOS:Print(string.format("Invited %d. Convert to a raid, then click again for the other %d.", cap, #list - cap)) end
        end)
        local wave = UI:CreateButton(host.bulkBar, "Add to wave", 92, 22)
        wave:SetPoint("RIGHT", inv, "LEFT", -4, 0)
        wave:SetScript("OnClick", function()
            local eko = E()
            local db = eko and eko.DB and eko:DB()
            if not (db and db.ready and db.ready.wave) then return end
            local have, added = {}, 0
            for _, nm in ipairs(db.ready.wave) do have[nm] = true end
            for _, nm in ipairs(names()) do if not have[nm] then table.insert(db.ready.wave, nm); added = added + 1 end end
            GuildOS:Print(string.format("Added %d to the promotion wave (%d in it). Copy the announcement on Ready for Review.", added, #db.ready.wave))
        end)
    end
    function host:BulkRange(data)
        local list = self.sortedMembers or {}
        local from, to
        for i, m in ipairs(list) do
            if m.key == self.lastBulkKey then from = i end
            if m.key == data.key then to = i end
        end
        if not (from and to) then self:ToggleBulk(data); self.lastBulkKey = data.key; return end
        if from > to then from, to = to, from end
        for i = from, to do
            local m = list[i]
            if not self.bulk[m.key] then self.bulk[m.key] = m.name; self.bulkCount = self.bulkCount + 1 end
        end
        self.lastBulkKey = data.key
        self:RefreshBulkBar()
    end
end

function GuildOS:CreateRosterPanel(parent, host)
    host = host or parent
    -- The outlaw art (the Ledger reference): framed KPI cards, a framed filter rail with rank groups that
    -- open, a framed toolbar and table. Sizes grow to the reference's; everything else is shared.
    local ART = (GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif) and true or false
    host.artLedger = ART
    if ART then
        KPI_BAND_HEIGHT, RAIL_WIDTH, TOOLBAR_H, HEADER_HEIGHT = 94, 226, 50, 38
        TABLE_RESERVED = KPI_BAND_HEIGHT + TOOLBAR_H + HEADER_HEIGHT + 1
    end
    rosterInstances = rosterInstances + 1
    local uid = rosterInstances > 1 and tostring(rosterInstances) or ""
    rosterPanels[#rosterPanels + 1] = parent
    rosterHosts[#rosterHosts + 1] = host
    parent:HookScript("OnHide", function() GuildOS:HideColumnsPanel() end)

    ----------------------------------------------------------------
    -- KPI band (summary cards across the top)
    ----------------------------------------------------------------
    local kpiBand = CreateFrame("Frame", nil, parent)
    kpiBand:SetPoint("TOPLEFT", 0, 0)
    kpiBand:SetPoint("TOPRIGHT", 0, 0)
    kpiBand:SetHeight(KPI_BAND_HEIGHT)

    host.kpiCards = {}

    -- subLabelText: optional; when given, the card gets a second, smaller
    -- caption line below the main label (e.g. "of 62 chars" under "Players").
    -- Returns the value FontString, and the sub-label FontString if requested.
    -- The card frame itself is filed under `key` so the layout pass can
    -- move and hide it; position and width come from ResolveColumns, not
    -- from here.
    local function MakeKpiCard(key, labelText, valueColor, subLabelText)
        local card = UI:CreatePanel(kpiBand)
        -- CreatePanel pins level to 1; raise it above the main window's
        -- backdrop (level ~10) so the card and its text are actually visible.
        card:SetFrameLevel((kpiBand:GetFrameLevel() or 1) + 1)
        card:SetHeight(KPI_BAND_HEIGHT - 16)
        card:SetBackdropColor(C.bg2.r, C.bg2.g, C.bg2.b, 0.95)
        host.kpiCards[key] = card

        local value = UI:CreateText(card, "—", 20, valueColor.r, valueColor.g, valueColor.b)
        -- The game's font sits higher in its box: on Forever the number touched the card's top
        -- edge at 7 (#148). The guildos look keeps its 7.
        value:SetPoint("TOPLEFT", 12, GuildOS.Style.current == "forever" and -10 or -7)

        local lbl = UI:CreateText(card, labelText, 9, C.textDim.r, C.textDim.g, C.textDim.b)
        lbl:SetWordWrap(false)
        lbl:SetJustifyH("LEFT")
        value:SetWordWrap(false)
        value:SetJustifyH("LEFT")
        card.kpiTexts = { lbl, value }

        local sub
        if subLabelText ~= nil then
            -- Two-line caption: main label pushed up, sub-label takes the
            -- usual bottom-padding slot the single-line siblings use.
            lbl:SetPoint("BOTTOMLEFT", 12, 22)
            sub = UI:CreateText(card, subLabelText, 8, C.textDim.r, C.textDim.g, C.textDim.b)
            sub:SetPoint("BOTTOMLEFT", 12, 8)
            sub:SetWordWrap(false)
            sub:SetJustifyH("LEFT")
            card.kpiTexts[#card.kpiTexts + 1] = sub
        else
            lbl:SetPoint("BOTTOMLEFT", 12, 8)
        end

        return value, sub
    end

    host.kpiMembers = MakeKpiCard("members", L["MEMBERS"],        C.text)
    host.kpiPlayers, host.kpiPlayersSub =
                      MakeKpiCard("players", L["Players"],        C.text, "—")
    host.kpiOnline  = MakeKpiCard("online",  L["ONLINE"],         C.online)
    host.kpiOffOn   = MakeKpiCard("offon",   "OFFICER+ ONLINE",   C.online)   -- EKO patch
    host.kpiRecOn   = MakeKpiCard("recon",   "RECRUITERS ONLINE", C.online)   -- EKO patch
    host.kpiActivity, host.kpiActivitySub =
                      MakeKpiCard("activity", "AVG ACTIVITY", C.online, "last 7 days")   -- EKO patch
    host.kpiIlvl    = MakeKpiCard("ilvl",    L["AVG iLVL"],       C.text)
    host.kpiAtt     = MakeKpiCard("att",     L["AVG ATTENDANCE"], C.text)
    host.kpiAddon   = MakeKpiCard("addon",   L["WITH OutlawOS"],  C.text)

    -- KPI band bottom separator
    local bandLine = UI:CreateSeparator(parent)
    bandLine:SetPoint("TOPLEFT", 0, -KPI_BAND_HEIGHT)
    bandLine:SetPoint("TOPRIGHT", 0, -KPI_BAND_HEIGHT)

    ----------------------------------------------------------------
    -- Left filter / segment rail
    ----------------------------------------------------------------
    local rail = CreateFrame("Frame", nil, parent)
    rail:SetPoint("TOPLEFT", 0, -KPI_BAND_HEIGHT)
    rail:SetPoint("BOTTOMLEFT", 0, 0)
    rail:SetWidth(RAIL_WIDTH)
    local railBg = rail:CreateTexture(nil, "BACKGROUND")
    railBg:SetAllPoints()
    railBg:SetTexture("Interface\\Buttons\\WHITE8x8")
    railBg:SetVertexColor(C.bg0.r, C.bg0.g, C.bg0.b, 0.55)
    local railDiv = rail:CreateTexture(nil, "ARTWORK")
    railDiv:SetTexture("Interface\\Buttons\\WHITE8x8")
    GuildOS.UI:Hairline(railDiv, "Width")
    railDiv:SetPoint("TOPRIGHT", 0, 0)
    railDiv:SetPoint("BOTTOMRIGHT", 0, 0)
    railDiv:SetVertexColor(C.separator.r, C.separator.g, C.separator.b, C.separator.a)
    host.rail = rail

    ----------------------------------------------------------------
    -- Table area (toolbar + headers + rows) to the right of the rail
    ----------------------------------------------------------------
    local tableArea = CreateFrame("Frame", nil, parent)
    tableArea:SetPoint("TOPLEFT", RAIL_WIDTH, -KPI_BAND_HEIGHT)
    tableArea:SetPoint("BOTTOMRIGHT", 0, 0)

    -- Toolbar (search + filters) — the former stats bar, scoped to the table
    local statsBar = CreateFrame("Frame", nil, tableArea)
    statsBar:SetPoint("TOPLEFT", 0, 0)
    statsBar:SetPoint("TOPRIGHT", 0, 0)
    statsBar:SetHeight(TOOLBAR_H)

    local statsBg = statsBar:CreateTexture(nil, "BACKGROUND")
    statsBg:SetTexture("Interface\\Buttons\\WHITE8x8")
    statsBg:SetAllPoints()
    statsBg:SetVertexColor(C.headerBg.r, C.headerBg.g, C.headerBg.b, 1.0)

    -- Active-filter / result summary on the left of the toolbar
    local resultText = UI:CreateText(statsBar, "", 11, C.silver.r, C.silver.g, C.silver.b)
    resultText:SetJustifyH("LEFT")
    resultText:SetWordWrap(false)
    host.resultText = resultText

    -- Filter: Show offline toggle
    local offlineBtn = UI:CreateButton(statsBar, L["Show Offline"], 100, 22)
    offlineBtn.isToggled = true
    local function paintOffline(on)
        offlineBtn.isToggled = on
        if on then
            offlineBtn.label:SetText(L["Show Offline"])
            offlineBtn:SetBaseColor(C.bg2.r, C.bg2.g, C.bg2.b, 0.92)
        else
            offlineBtn.label:SetText(L["Online Only"])
            offlineBtn:SetBaseColor(C.online.r * 0.32, C.online.g * 0.32, C.online.b * 0.32, 0.85)
        end
    end
    offlineBtn:SetScript("OnClick", function(self)
        paintOffline(not self.isToggled)
        GuildOS.db.settings.showOffline = self.isToggled
        host:RefreshRoster()
    end)
    if not GuildOS.db.settings.showOffline then paintOffline(false) end   -- saved from the last session
    host.offlineBtn = offlineBtn

    -- Which columns, in what order (#178). A right click on the header opens the same panel.
    local columnsBtn = UI:CreateButton(statsBar, L["Columns"], 80, 22)
    columnsBtn:SetScript("OnClick", function(self) GuildOS:ToggleColumnsPanel(self) end)

    -- Search box: the shared field (#371). Its placeholder, its gold border while typing and its
    -- Escape are the component's; the filter hooks the text.
    local searchBox = UI:CreateInput(statsBar, 160, 22, { max = 30, placeholder = L["Search / 60-70 / >=60"] })
    searchBox:HookScript("OnTextChanged", function(self)
        host.searchFilter = self:GetText()
        host:RefreshRoster()
    end)
    searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    host.searchBox = searchBox
    UI:AddTooltip(searchBox, L["Search the roster"], {
        L["A name, class, zone or rank."],
        L["Levels: 60-70 for a range, >=60 or <=10 for a limit, 19, 60, 68 for a list."],
        L["Type leave to list the members who asked for time away."],
    })

    -- The guild's make-up by class, level, rank and zone (`/outlawos analytics`): every command has a
    -- way in here too (#137).
    local analyticsBtn = UI:CreateButton(statsBar, L["Analytics"], 90, 22)
    analyticsBtn:SetScript("OnClick", function()
        if GuildOS.GuildAnalytics then GuildOS.GuildAnalytics:Show() end
    end)

    -- Row density: 24px rows, or 20px with Compact rows on (kept in GuildOS.db.settings).
    local compactBtn = UI:CreateButton(statsBar, L["Compact rows"], 96, 22)
    compactBtn:SetScript("OnClick", function()
        GuildOS.db.settings.compactRows = not GuildOS.db.settings.compactRows
        host:ApplyRowDensity()
    end)
    host.compactBtn = compactBtn
    function host:ApplyRowDensity()
        local compact = GuildOS.db.settings.compactRows and true or false
        if self.artLedger then ROW_HEIGHT = compact and 24 or 28 else ROW_HEIGHT = compact and 20 or 24 end
        self.compactBtn.label:SetText(compact and L["Roomy rows"] or L["Compact rows"])
        if self.relayoutRoster then self.relayoutRoster(nil, parent:GetWidth(), parent:GetHeight()) end
    end
    host:ApplyRowDensity()

    -- Copies every row the table shows now (filters and sort applied), not just the selected ones.
    local copyVisBtn = UI:CreateButton(statsBar, L["Copy visible"], 100, 22)
    copyVisBtn:SetScript("OnClick", function()
        local names = {}
        for _, m in ipairs(host.sortedMembers or {}) do names[#names + 1] = m.name end
        GuildOS:ShowExportPopup(L["Visible members"], table.concat(names, ", "), 160)
    end)

    local invite = InviteField(statsBar)
    host.inviteField = invite

    -- The toolbar left to right, placed by width as the table's columns are (#377): the summary
    -- takes what is left over, and a narrow bar drops the summary first, then Columns (a right click
    -- on the header opens it too), Analytics, the invite field and the search box. Show Offline always
    -- stays. The invite field is only for who may invite: Anniversary only (#256), at a rank that
    -- invites; read again on every refresh.
    local TOOLBAR_PAD, TOOLBAR_GAP = 12, 10
    local TOOLBAR = {
        { key = "result",    frame = resultText,   priority = 20, weight = 1, min = 60 },
        { key = "analytics", frame = analyticsBtn, priority = 50 },
        { key = "compact",   frame = compactBtn,   priority = 35 },
        { key = "copyvis",   frame = copyVisBtn,   priority = 45 },
        { key = "search",    frame = searchBox,    priority = 90 },
        { key = "columns",   frame = columnsBtn,   priority = 30 },
        { key = "offline",   frame = offlineBtn,   priority = 100, required = true },
        { key = "invite",    frame = invite,       priority = 70, invite = true },
    }
    function host:LayoutToolbar(w)
        w = w or self.toolbarW
        if not w then return end   -- laid out on the first resize pass
        self.toolbarW = w
        local spec, items = {}, {}
        for _, item in ipairs(TOOLBAR) do
            if not item.invite or GuildOS.Compat.AddonMayInvite() then
                items[#items + 1] = item
                spec[#spec + 1] = { key = item.key, min = item.min or item.frame:GetWidth(), weight = item.weight or 0,
                                    priority = item.priority, required = item.required }
            else
                item.frame:Hide()
            end
        end
        -- Each field shown or not, never hidden and shown again: this runs on every keystroke in the
        -- search and every roster update, and a hidden EditBox loses the keyboard (#377).
        for i, col in ipairs(UI:ResolveColumns(spec, w - 2 * TOOLBAR_PAD, TOOLBAR_GAP)) do
            local item = items[i]
            item.frame:SetShown(col.shown)
            if col.shown then
                item.frame:ClearAllPoints()
                item.frame:SetPoint("LEFT", statsBar, "LEFT", TOOLBAR_PAD + col.x, 0)
                if item.weight then item.frame:SetWidth(col.w) end
            end
        end
    end

    -- Column Headers
    local headerFrame = CreateFrame("Frame", nil, tableArea)
    headerFrame:SetPoint("TOPLEFT", 0, -TOOLBAR_H)
    headerFrame:SetPoint("TOPRIGHT", 0, -TOOLBAR_H)
    headerFrame:SetHeight(HEADER_HEIGHT)

    local headerBg = headerFrame:CreateTexture(nil, "BACKGROUND")
    headerBg:SetTexture("Interface\\Buttons\\WHITE8x8")
    headerBg:SetAllPoints()
    headerBg:SetVertexColor(C.headerBg.r, C.headerBg.g, C.headerBg.b, 1.0)

    -- A right click anywhere on the header opens the Columns panel, between the labels too.
    headerFrame:EnableMouse(true)
    headerFrame:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then GuildOS:ToggleColumnsPanel(self) end
    end)

    -- Header buttons are built once, one per column there is, and placed or hidden by the layout
    -- pass; x and width come from ResolveColumns, never from a constant.
    host.headerButtons = {}
    for _, col in ipairs(COLUMNS) do
        do
            local btn = CreateFrame("Button", nil, headerFrame)
            btn:SetHeight(HEADER_HEIGHT)
            btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")

            local text = UI:CreateHeaderText(btn, col.label, 10)
            if col.align == "CENTER" then
                text:SetPoint("CENTER")
            elseif col.align == "RIGHT" then
                text:SetPoint("RIGHT")
            else
                text:SetPoint("LEFT")
            end
            btn.text = text

            -- Sort indicator
            local sortArrow = btn:CreateFontString(nil, "OVERLAY")
            GuildOS:ApplyFont(sortArrow, 10)
            sortArrow:SetPoint("LEFT", text, "RIGHT", 3, 0)
            sortArrow:SetTextColor(C.text.r, C.text.g, C.text.b)
            sortArrow:Hide()
            btn.sortArrow = sortArrow

            btn:SetScript("OnClick", function(self, button)
                if button == "RightButton" then
                    GuildOS:ToggleColumnsPanel(self)
                    return
                end
                local db = GuildOS.db.settings
                if db.sortBy == col.key then
                    db.sortAsc = not db.sortAsc
                else
                    db.sortBy = col.key
                    db.sortAsc = col.asc or false
                end
                host:RefreshRoster()
            end)

            -- What the column is and what a click does (#49).
            btn:SetScript("OnEnter", function(self)
                self.text:SetTextColor(C.white.r, C.white.g, C.white.b)
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                GameTooltip:AddLine(col.name or col.label or "", C.gold.r, C.gold.g, C.gold.b)
                GameTooltip:AddLine(L["Click to sort by this column; click again to flip the order."], 1, 1, 1, true)
                GameTooltip:AddLine(L["Right-click to choose which columns show."], C.textSoft.r, C.textSoft.g, C.textSoft.b, true)
                if col.hint then GameTooltip:AddLine(col.hint, C.textSoft.r, C.textSoft.g, C.textSoft.b, true) end
                GameTooltip:Show()
            end)
            btn:SetScript("OnLeave", function(self)
                self.text:SetTextColor(C.label.r, C.label.g, C.label.b)
                GameTooltip:Hide()
            end)

            host.headerButtons[col.key] = btn
        end
    end

    -- Header bottom line
    local headerLine = UI:CreateSeparator(tableArea)
    headerLine:SetPoint("TOPLEFT", 0, -(TOOLBAR_H + HEADER_HEIGHT))
    headerLine:SetPoint("TOPRIGHT", 0, -(TOOLBAR_H + HEADER_HEIGHT))

    -- Scroll Frame for roster rows
    local rosterContainer = CreateFrame("Frame", "GuildOSRosterContainer" .. uid, tableArea)
    rosterContainer:SetPoint("TOPLEFT", 1, -(TOOLBAR_H + HEADER_HEIGHT + 1))
    rosterContainer:SetPoint("BOTTOMRIGHT", -1, 0)

    local scrollFrame = CreateFrame("ScrollFrame", "GuildOSRosterScroll" .. uid, rosterContainer, "FauxScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", 0, 0)
    UI:SkinScrollBar(scrollFrame, "GuildOSRosterScroll" .. uid)

    host.scrollFrame = scrollFrame
    host.rows = {}
    host.visibleRows = 0

    -- Bulk actions (#14): Ctrl-click rows to pick several members, then act on them together.
    host.bulk, host.bulkCount = {}, 0
    local bulkBar = CreateFrame("Frame", nil, rosterContainer, "BackdropTemplate")
    bulkBar:SetHeight(30)
    bulkBar:SetPoint("BOTTOMLEFT", 6, 6)
    bulkBar:SetPoint("BOTTOMRIGHT", -24, 6)
    bulkBar:SetFrameLevel(rosterContainer:GetFrameLevel() + 20)
    bulkBar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    bulkBar:SetBackdropColor(C.popup.r, C.popup.g, C.popup.b, 0.97)
    bulkBar:SetBackdropBorderColor(C.gold.r, C.gold.g, C.gold.b, 0.9)
    bulkBar:Hide()
    local bulkText = UI:CreateText(bulkBar, "", 11, C.text.r, C.text.g, C.text.b)
    bulkText:SetPoint("LEFT", 10, 0)
    bulkText:SetWidth(170); bulkText:SetWordWrap(false); bulkText:SetJustifyH("LEFT")
    local function bulkNames()
        local names = {}
        for _, name in pairs(host.bulk) do names[#names + 1] = name end
        table.sort(names)
        return names
    end
    local function bulkBtn(label, w, fn)
        local b = UI:CreateButton(bulkBar, label, w, 22)
        b:SetScript("OnClick", fn)
        return b
    end
    local bClear = bulkBtn(L["Clear"], 56, function() host:ClearBulk() end)
    bClear:SetPoint("RIGHT", -6, 0)
    local bNote = bulkBtn(L["Add a note to all"], 120, function()
        GuildOS.bulkNoteTargets = {}
        for key, name in pairs(host.bulk) do GuildOS.bulkNoteTargets[key] = name end
        GuildOS:ShowDialog("GUILDOS_BULK_NOTE", host.bulkCount)
    end)
    bNote:SetPoint("RIGHT", bClear, "LEFT", -4, 0)
    local bWhisper = bulkBtn(L["Whisper first"], 96, function()
        local names = bulkNames()
        if names[1] then ChatFrame_OpenChat("/w " .. GuildOS:WhisperTarget(names[1]) .. " ") end
    end)
    bWhisper:SetPoint("RIGHT", bNote, "LEFT", -4, 0)
    local bCopy = bulkBtn(L["Copy names"], 90, function()
        GuildOS:ShowExportPopup(L["Selected members"], table.concat(bulkNames(), ", "), 160)
    end)
    bCopy:SetPoint("RIGHT", bWhisper, "LEFT", -4, 0)
    host.bulkBar, host.bulkLeft = bulkBar, bCopy
    function host:RefreshBulkBar()
        bulkText:SetText(string.format(L["%d selected (Ctrl-click rows to add or remove)"], self.bulkCount))
        bulkBar:SetShown(self.bulkCount > 0)
        if self.UpdateRows then self:UpdateRows() end
    end
    function host:ToggleBulk(data)
        self.lastBulkKey = data.key
        if self.bulk[data.key] then
            self.bulk[data.key] = nil
            self.bulkCount = self.bulkCount - 1
        else
            self.bulk[data.key] = data.name
            self.bulkCount = self.bulkCount + 1
        end
        self:RefreshBulkBar()
    end
    function host:ClearBulk()
        self.bulk, self.bulkCount = {}, 0
        self:RefreshBulkBar()
    end

    -- Rows are pooled and grown on demand: how many exist depends on how
    -- tall the window is right now, which changes while the grip is dragged.
    -- A row is created once and reused for the rest of the session.
    host.AcquireRows = function(n)
        for i = #host.rows + 1, n do
            local row = CreateRosterRow(rosterContainer, i, uid, host)
            if host.colLayout then row:ApplyColumns(host.colLayout) end
            host.rows[i] = row
        end
        for i = 1, #host.rows do
            host.rows[i]:SetShown(i <= n)
        end
        host.visibleRows = n
    end

    scrollFrame:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, ROW_HEIGHT, function()
            host:UpdateRows()
        end)
    end)

    ----------------------------------------------------------------
    -- RAIL CONTENT: segments + dynamic guild ranks + class chips
    ----------------------------------------------------------------
    local WHITE = "Interface\\Buttons\\WHITE8x8"
    local RAIL_PAD = 8
    local RAIL_BTN_W = RAIL_WIDTH - RAIL_PAD * 2 - 2

    host.segment = "all"     -- "all" | "online" | "rank:<index>"
    host.classFilter = nil   -- classFile or nil
    host.segBtns = {}
    host.rankBtns = {}       -- pooled, laid out in UpdateRail
    host.rankHeaders = {}    -- pooled group labels (Leadership / Members)
    -- RANKS groups: each in-game rank name (lowercased) maps to one group; unmatched ranks go to OTHER
    local RANK_GROUPS = {
        { title = "Leadership", ranks = { ["guild master"] = true, ["gm alt"] = true, ["co-guild master"] = true, ["officer"] = true, ["recruiter"] = true, ["herald"] = true, ["raid marshal"] = true } },
        { title = "Oathsworn",  ranks = { ["veteran outlaw"] = true, ["outlaw"] = true } },
        { title = "Prospects",  ranks = { ["recruit"] = true } },
        { title = "Alts",       ranks = { ["alter ego"] = true } },
    }
    local GROUP_H = 21      -- header line height (EKO patch: fits the 12pt group titles)
    local GROUP_GAP = 8     -- space above every group after the first
    host.classChips = {}

    local function RailSectionHeader(text, yOff)
        local fs = UI:CreateHeaderText(rail, text)
        fs:SetPoint("TOPLEFT", RAIL_PAD + 2, yOff)
        host.railHeaders = host.railHeaders or {}
        host.railHeaders[#host.railHeaders + 1] = fs
        return fs
    end

    -- Full-width rail button with a label and a right-aligned count
    local function CreateRailButton(parent)
        local b = CreateFrame("Button", nil, parent or rail, "BackdropTemplate")
        b:SetSize(RAIL_BTN_W, 24)
        b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = GuildOS.UI:Edge(b) })
        b:SetBackdropColor(C.bg1.r, C.bg1.g, C.bg1.b, 0.0)
        b:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.0)

        local lbl = UI:CreateText(b, "", 11, C.silver.r, C.silver.g, C.silver.b)
        lbl:SetPoint("LEFT", 9, 0)
        lbl:SetWidth(RAIL_BTN_W - 44)
        lbl:SetJustifyH("LEFT")
        lbl:SetWordWrap(false)
        b.label = lbl

        local cnt = UI:CreateText(b, "", 10, C.textDim.r, C.textDim.g, C.textDim.b)
        cnt:SetPoint("RIGHT", -9, 0)
        b.count = cnt

        function b:SetActive(active)
            self.active = active
            if active then
                self:SetBackdropColor(C.accent.r * 0.30, C.accent.g * 0.30, C.accent.b * 0.30, 0.95)
                self:SetBackdropBorderColor(C.accent.r, C.accent.g, C.accent.b, 0.7)
                self.label:SetTextColor(C.gold.r, C.gold.g, C.gold.b)
            else
                self:SetBackdropColor(C.bg1.r, C.bg1.g, C.bg1.b, 0.0)
                self:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.0)
                self.label:SetTextColor(C.silver.r, C.silver.g, C.silver.b)
            end
        end
        b:SetScript("OnEnter", function(self)
            if not self.active then self:SetBackdropColor(C.bg2.r, C.bg2.g, C.bg2.b, 0.9) end
        end)
        b:SetScript("OnLeave", function(self)
            if not self.active then self:SetBackdropColor(C.bg1.r, C.bg1.g, C.bg1.b, 0.0) end
        end)
        return b
    end

    -- VISÃO
    RailSectionHeader(L["VIEW"], -10)
    local segAll = CreateRailButton()
    segAll:SetPoint("TOPLEFT", RAIL_PAD, -26)
    segAll.label:SetText(L["All"])
    segAll:SetScript("OnClick", function() host:SetSegment("all") end)
    host.segBtns.all = segAll

    local segOnline = CreateRailButton()
    segOnline:SetPoint("TOPLEFT", RAIL_PAD, -52)
    segOnline.label:SetText(L["Online"])
    segOnline:SetScript("OnClick", function() host:SetSegment("online") end)
    host.segBtns.online = segOnline

    -- QUICK: the cuts officers reach for most; each count is set in UpdateRail
    RailSectionHeader(L["QUICK"], -78)
    local QUICK = {
        { id = "trial",   label = L["On trial"] },
        { id = "noaddon", label = L["No OutlawOS"] },
        { id = "stale",   label = L["Offline 30+ days"] },
        -- 1.51.28
        { id = "ready",     label = "Ready for Outlaw" },
        { id = "ending",    label = "Trials ending" },
        { id = "outdated",  label = "Old OutlawOS" },
        { id = "nodiscord", label = "No Discord" },
        { id = "mains",     label = "Mains only" },
    }
    host.QUICK_IDS = {}
    for _, q in ipairs(QUICK) do host.QUICK_IDS[#host.QUICK_IDS + 1] = q.id end
    for i, q in ipairs(QUICK) do
        local b = CreateRailButton()
        b:SetPoint("TOPLEFT", RAIL_PAD, -96 - (i - 1) * 26)
        b.label:SetText(q.label)
        b.segId = q.id
        b:SetScript("OnClick", function() host:SetSegment(q.id) end)
        host.segBtns[q.id] = b
    end

    -- RANKS (dynamic — populated from the guild's actual ranks in UpdateRail)
    RailSectionHeader(L["RANKS"], -180 - 5 * 26)
    local RANK_TOP, RANK_H = -200 - 5 * 26, 26

    -- CLASSES (fixed chips, anchored to the bottom of the rail, growing upward)
    local CLASS_ORDER = GuildOS.Client.classes   -- thirteen on retail
    local CHIP_GAP = 6
    local CHIP_H = 22
    -- Five rows under the rank list: two chips to a row, three for retail's thirteen classes.
    local GRID = UI:ChipGrid(#CLASS_ORDER, RAIL_BTN_W, CHIP_GAP, 5)
    local CHIP_W = GRID.w

    local function CreateClassChip(classFile)
        local chip = CreateFrame("Button", nil, rail, "BackdropTemplate")
        chip:SetSize(CHIP_W, CHIP_H)
        chip:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = GuildOS.UI:Edge(chip) })
        chip:SetBackdropColor(C.bg1.r, C.bg1.g, C.bg1.b, 0.5)
        chip:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.0)

        local icon = chip:CreateTexture(nil, "ARTWORK")
        icon:SetSize(15, 15)
        icon:SetPoint("LEFT", 5, 0)
        icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CharacterCreate-Classes")
        if CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classFile] then
            icon:SetTexCoord(unpack(CLASS_ICON_TCOORDS[classFile]))
        end
        chip.icon = icon

        local cnt = UI:CreateText(chip, "0", 10, C.textDim.r, C.textDim.g, C.textDim.b)
        cnt:SetPoint("RIGHT", -6, 0)
        chip.count = cnt

        local cc = GuildOS.ClassColors[classFile] or C.silver
        function chip:SetActive(active)
            self.active = active
            if active then
                self:SetBackdropColor(cc.r * 0.30, cc.g * 0.30, cc.b * 0.30, 0.95)
                self:SetBackdropBorderColor(cc.r, cc.g, cc.b, 0.85)
                self.count:SetTextColor(C.white.r, C.white.g, C.white.b)
            else
                self:SetBackdropColor(C.bg1.r, C.bg1.g, C.bg1.b, 0.5)
                self:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.0)
                self.count:SetTextColor(C.textDim.r, C.textDim.g, C.textDim.b)
            end
        end
        chip:SetScript("OnEnter", function(self)
            if not self.active then self:SetBackdropBorderColor(cc.r, cc.g, cc.b, 0.5) end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFile]) or classFile, cc.r, cc.g, cc.b)
            GameTooltip:AddLine((self.count:GetText() or "0") .. " " .. L["in the guild"], 1, 1, 1)
            GameTooltip:AddLine(L["Click to show only this class."], C.textSoft.r, C.textSoft.g, C.textSoft.b, true)
            GameTooltip:Show()
        end)
        chip:SetScript("OnLeave", function(self)
            if not self.active then self:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, 0.0) end
            GameTooltip:Hide()
        end)
        chip:SetScript("OnClick", function() host:SetClassFilter(classFile) end)
        return chip
    end

    local CHIP_ROW_H = CHIP_H + 4
    for idx, classFile in ipairs(CLASS_ORDER) do
        local chip = CreateClassChip(classFile)
        local col, rowI = GRID:Cell(idx)
        local x = RAIL_PAD + col * (CHIP_W + CHIP_GAP)
        local y = 10 + (GRID.rows - 1 - rowI) * CHIP_ROW_H   -- bottom-up; row 0 highest
        chip:SetPoint("BOTTOMLEFT", rail, "BOTTOMLEFT", x, y)
        chip.gridCol, chip.gridRow = col, GRID.rows - 1 - rowI
        host.classChips[classFile] = chip
    end
    local classHeader = UI:CreateHeaderText(rail, L["CLASSES"])
    host.classHeader, host.classGridRows = classHeader, GRID.rows
    classHeader:SetPoint("BOTTOMLEFT", rail, "BOTTOMLEFT", RAIL_PAD + 2, 10 + GRID.rows * CHIP_ROW_H + 2)

    -- The rank list lives in a box clipped between the RANKS header and the CLASSES title. A short
    -- window scrolls the list (mouse wheel over it) instead of drawing ranks over the class chips.
    local CLASS_TOP = 10 + GRID.rows * CHIP_ROW_H + 22
    local rankBox = CreateFrame("Frame", nil, rail)
    rankBox:SetPoint("TOPLEFT", rail, "TOPLEFT", 0, RANK_TOP)
    rankBox:SetPoint("BOTTOMRIGHT", rail, "BOTTOMRIGHT", 0, CLASS_TOP)
    rankBox:SetClipsChildren(true)
    rankBox:EnableMouseWheel(true)
    local rankList = CreateFrame("Frame", nil, rankBox)
    rankList:SetPoint("TOPLEFT", rankBox, "TOPLEFT", 0, 0)
    rankList:SetPoint("TOPRIGHT", rankBox, "TOPRIGHT", 0, 0)
    rankList:SetHeight(1)
    host.rankBox, host.rankList, host.rankListH, host.rankScroll = rankBox, rankList, 0, 0
    rankBox:SetScript("OnMouseWheel", function(_, delta) host:ScrollRanks(-delta) end)

    -- Move the rank list so `to` (or `steps` rows from where it is) shows, kept inside its height.
    function host:ScrollRanks(steps, to)
        local over = math.max(0, (self.rankListH or 0) - self.rankBox:GetHeight())
        local off = to or ((self.rankScroll or 0) + (steps or 0) * RANK_H)
        off = math.max(0, math.min(off, over))
        self.rankScroll = off
        self.rankList:ClearAllPoints()
        self.rankList:SetPoint("TOPLEFT", self.rankBox, "TOPLEFT", 0, off)
        self.rankList:SetPoint("TOPRIGHT", self.rankBox, "TOPRIGHT", 0, off)
    end

    -- A Herald is a Recruiter or an Event Organizer: the officer's mark first, then the leaders list.
    local function heraldRole(fullName)
        local short = (fullName and fullName:match("^([^-]+)")) or fullName or ""
        -- every Herald is a Mentor (that mark wins), a Recruiter or an Event Organizer; no mark: Event Organizer
        return GuildOS:ShownRank(short, "Herald")
    end

    function host:UpdateRailActive()
        self.segBtns.all:SetActive(self.segment == "all")
        self.segBtns.online:SetActive(self.segment == "online")
        for _, id in ipairs(self.QUICK_IDS or { "trial", "noaddon", "stale" }) do
            if self.segBtns[id] then self.segBtns[id]:SetActive(self.segment == id) end
        end
        for _, b in ipairs(self.rankBtns) do
            b:SetActive(self.segment == (b.segId or ("rank:" .. tostring(b.rankIndex))))
        end
        for _, b in ipairs(self.groupBtns or {}) do
            if b.segId then b:SetActive(self.segment == b.segId) end
        end
        for classFile, chip in pairs(self.classChips) do
            chip:SetActive(self.classFilter == classFile)
        end
    end

    function host:UpdateRail()
        local total, online = 0, 0
        local rankCount, rankName = {}, {}
        local classCount = {}
        local heraldIdx, roleCount = nil, {}
        local noAddon, stale, onTrial = 0, 0, 0
        local heraldName = GuildOS.EKO and GuildOS.EKO.ROLE_RANK and GuildOS.EKO.ROLE_RANK["Recruiter"]
        local n = GetNumGuildMembers()
        for i = 1, n do
            local name, rName, rIdx, _, _, _, _, _, isOnline, _, classFile = GetGuildRosterInfo(i)
            if name then
                total = total + 1
                if isOnline then online = online + 1 end
                if rIdx then
                    rankCount[rIdx] = (rankCount[rIdx] or 0) + 1
                    rankName[rIdx] = rName
                    if heraldName and rName == heraldName then
                        heraldIdx = rIdx
                        local role = heraldRole(name)
                        roleCount[role] = (roleCount[role] or 0) + 1
                    end
                end
                if classFile and classFile ~= "" then
                    classCount[classFile] = (classCount[classFile] or 0) + 1
                end
                -- QUICK counts: the same tests BuildMemberList applies to the rows
                -- "With OutlawOS" is the Install check's rule (EKO:OutlawVersionFor), as on the card above.
                local short = name:match("^([^-]+)") or name
                local qKey = GuildOS:GetPlayerKey(short, name:match("-(.+)$") or GetRealmName())
                if not (GuildOS.EKO and GuildOS.EKO:OutlawVersionFor(short)) then noAddon = noAddon + 1 end
                if not isOnline and ((GuildOS.GuildManager and GuildOS.GuildManager:GetDaysOffline(i)) or 0) >= 30 then
                    stale = stale + 1
                end
                if GuildOS.TrialTracker and GuildOS.TrialTracker:GetDaysRemaining(qKey) ~= nil then onTrial = onTrial + 1 end
            end
        end

        self.segBtns.all.count:SetText(total)
        self.segBtns.online.count:SetText(online)
        self.segBtns.noaddon.count:SetText(noAddon)
        self.segBtns.stale.count:SetText(GetGuildRosterLastOnline and stale or "?")
        self.segBtns.trial.count:SetText(onTrial)
        if self.UpdateQuickCounts then pcall(self.UpdateQuickCounts, self) end
        -- The trial cut is officer-only, like the Trial column it reads from.
        local trialOK = GuildOS.TrialTracker ~= nil and enabled("trialTracker") and officer()
        self.segBtns.trial:SetShown(trialOK and true or false)
        if not trialOK and self.segment == "trial" then self.segment = "all" end

        -- Bucket populated ranks into the RANK_GROUPS above, each bucket sorted by rank index
        local buckets, other = {}, {}
        for gi = 1, #RANK_GROUPS do buckets[gi] = {} end
        for idx in pairs(rankCount) do
            local nm = rankName[idx] and rankName[idx]:lower() or ""
            local placed = false
            for gi, g in ipairs(RANK_GROUPS) do
                if g.ranks[nm] then buckets[gi][#buckets[gi] + 1] = idx; placed = true; break end
            end
            if not placed then other[#other + 1] = idx end
        end
        -- The Herald rank is split by role: Recruiter, Event Organizer, and any Herald with neither mark.
        local function expand(list)
            local out = {}
            for _, idx in ipairs(list) do
                if idx == heraldIdx then
                    for _, role in ipairs({ "Recruiter", "Event Organizer", "Mentor" }) do
                        if (roleCount[role] or 0) > 0 then
                            out[#out + 1] = { seg = "role:" .. role, idx = idx, sub = (role == "Recruiter") and 1 or (role == "Event Organizer") and 2 or 3, label = role, count = roleCount[role] }
                        end
                    end
                else
                    out[#out + 1] = { seg = "rank:" .. idx, idx = idx, label = rankName[idx] or string.format(L["Rank %d"], idx), count = rankCount[idx] or 0 }
                end
            end
            return out
        end
        for gi = 1, #RANK_GROUPS do buckets[gi] = expand(buckets[gi]) end
        other = expand(other)
        local groups = {}
        for gi, g in ipairs(RANK_GROUPS) do
            table.sort(buckets[gi], function(a, b)
                if a.idx ~= b.idx then return a.idx < b.idx end
                return (a.sub or 0) < (b.sub or 0)
            end)
            if #buckets[gi] > 0 then groups[#groups + 1] = { title = L[g.title] or g.title, items = buckets[gi] } end
        end
        if #other > 0 then
            groups[#groups + 1] = { title = L["Other"] or "Other", items = other }
        end

        local y, slot, hdr = 0, 0, 0
        -- The outlaw art: each group is a button of its own (its count is the group's) that shows only
        -- that group's ranks; its arrow opens the ranks under it. Which groups are open is for the session.
        self.groupRanks = {}
        for _, g in ipairs(groups) do
            local set = {}
            for _, it in ipairs(g.items) do set[it.idx] = true end
            self.groupRanks[g.title] = set
        end
        if self.artLedger and self.ArtRankGroups then
            for h = 1, #self.rankHeaders do self.rankHeaders[h]:Hide() end
            groups = {}
        end
        if self.artLedger and self.ArtRankGroups then
            local gsAll = {}
            for gi, g in ipairs(RANK_GROUPS) do
                if #buckets[gi] > 0 then gsAll[#gsAll + 1] = { title = L[g.title] or g.title, items = buckets[gi] } end
            end
            if #other > 0 then gsAll[#gsAll + 1] = { title = L["Other"] or "Other", items = other } end
            slot = self:ArtRankGroups(gsAll, CreateRailButton, RANK_H)
            y = -(self.rankListH or 0)
        end
        for gi, g in ipairs(groups) do
            if gi > 1 then y = y - GROUP_GAP end
            hdr = hdr + 1
            local fs = self.rankHeaders[hdr]
            if not fs then
                fs = UI:CreateHeaderText(self.rankList, "", 12)   -- EKO patch: group titles a size up from 10
                self.rankHeaders[hdr] = fs
            end
            fs:SetText(g.title)
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", RAIL_PAD + 2, y)
            fs:Show()
            y = y - GROUP_H
            for _, it in ipairs(g.items) do
                slot = slot + 1
                local b = self.rankBtns[slot]
                if not b then
                    b = CreateRailButton(self.rankList)
                    self.rankBtns[slot] = b
                end
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", RAIL_PAD, y)
                b.rankIndex = it.idx
                b.segId = it.seg
                b.label:SetText(it.label)
                b.count:SetText(it.count)
                b:SetScript("OnClick", function() host:SetSegment(it.seg) end)
                b:Show()
                y = y - RANK_H
            end
        end
        if not self.artLedger then self.rankListH = math.max(0, -y) end
        self.rankList:SetHeight(math.max(1, self.rankListH))
        self:ScrollRanks(0)
        for h = hdr + 1, #self.rankHeaders do
            self.rankHeaders[h]:Hide()
        end
        for sl = slot + 1, #self.rankBtns do
            self.rankBtns[sl]:Hide()
        end

        for classFile, chip in pairs(self.classChips) do
            local c = classCount[classFile] or 0
            -- 1.51.28: the class's name beside its count, so the glyphs need no guessing.
            local cname = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFile]) or classFile:sub(1, 1) .. classFile:sub(2):lower()
            if chip.nameText then chip.nameText:SetText(cname) end
            chip.count:SetText(c)
            chip:SetAlpha(c == 0 and 0.35 or 1)
        end

        self:UpdateRailActive()
    end

    function host:GetSegmentLabel()
        if self.segment == "trial" then return L["On trial"] end
        if self.segment == "noaddon" then return L["No OutlawOS"] end
        if self.segment == "stale" then return L["Offline 30+ days"] end
        if self.segment and LedgerX.quick[self.segment] and self.segBtns[self.segment] then return self.segBtns[self.segment].label:GetText() end
        if self.segment == "offon" then return "Officer+ online" end
        if self.segment == "hasaddon" then return "With OutlawOS" end
        if self.segment == "online" then
            return L["Online"]
        elseif type(self.segment) == "string" and self.segment:find("^group:") then
            return self.segment:sub(7)
        elseif type(self.segment) == "string" and self.segment:find("^role:") then
            return self.segment:match("^role:(.+)")
        elseif type(self.segment) == "string" and self.segment:find("^rank:") then
            local ri = tonumber(self.segment:match("^rank:(%d+)"))
            for _, b in ipairs(self.rankBtns) do
                if b.rankIndex == ri then return b.label:GetText() or L["Rank"] end
            end
            return L["Rank"]
        end
        return L["All"]
    end

    function host:SetSegment(id)
        self.segment = id
        self:UpdateRailActive()
        self:RefreshRoster()
    end

    function host:SetClassFilter(classFile)
        -- Toggle: clicking the active class clears it. NOTE: do not use the
        -- "cond and nil or x" idiom here — `and nil` short-circuits so it can
        -- never return nil, which made the filter impossible to clear.
        if self.classFilter == classFile then
            self.classFilter = nil
        else
            self.classFilter = classFile
        end
        self:UpdateRailActive()
        self:RefreshRoster()
    end

    ----------------------------------------------------------------
    -- Data & Methods
    ----------------------------------------------------------------
    host.sortedMembers = {}
    host.searchFilter = ""
    GuildOS:SafeCall(installLedgerExtras, host)

    function host:RefreshRoster()
        -- What this reader may see changes under an open window (the loot system, a feature, the
        -- officer rank): the table is laid out again when it would choose other columns now (#178).
        if self.colSig and select(2, ChosenColumns()) ~= self.colSig then
            UI:Relayout(parent)
            GuildOS:RefreshColumnsPanel()
        end
        self:LayoutToolbar()   -- who may invite can change under an open window (#377)
        self:BuildMemberList()
        self:UpdateSortIndicators()
        self:UpdateRows()
        self:UpdateStats()
    end

    -- The selected row is the member whose sheet a click opened (#377), and the mark goes when the
    -- sheet closes. Hooked once, on the sheet UI/MemberDetail.lua builds on its first show.
    function host:SelectMember(key)
        self.selectedKey = key
        local sheet = GuildOS.DetailFrame
        if sheet and not sheet.__rosterSelection then
            sheet.__rosterSelection = true
            sheet:HookScript("OnHide", ClearSelection)
        end
        self:UpdateRows()
    end

    function host:BuildMemberList()
        -- Reuse the existing table to avoid allocating a new one on every refresh.
        wipe(self.sortedMembers)
        local members = self.sortedMembers
        local showOffline = GuildOS.db.settings.showOffline
        local filter = self.searchFilter and strlower(strtrim(self.searchFilter)) or ""
        local levelMatch = (filter ~= "" and GuildOS.LevelQuery) and GuildOS.LevelQuery:Parse(filter) or nil

        -- Only the values a cell draws, and the one sorted by, are worth reading (#178).
        local sortBy = GuildOS.db.settings.sortBy or "level"
        local wanted, ctx, sortCol = {}, {}, nil
        for _, col in ipairs(COLUMNS) do
            if col.value and ((col.text and self.colKeys and self.colKeys[col.key]) or (col.key == sortBy and offered(col.key))) then
                wanted[#wanted + 1] = col
                if col.prepare then col.prepare(ctx) end
                if col.key == sortBy then sortCol = col end
            end
        end

        -- Get guild roster info
        local numMembers = GetNumGuildMembers()
        for i = 1, numMembers do
            local name, rankName, rankIndex, level, classLoc, zone, note,
                  officerNote, isOnline, status, classFile = GetGuildRosterInfo(i)

            if name then
                -- Strip realm from name for display
                local displayName = name:match("^([^-]+)") or name
                local realm = name:match("-(.+)$") or GetRealmName()
                local key = GuildOS:GetPlayerKey(displayName, realm)

                -- Apply filters
                local passFilter = true
                if not showOffline and not isOnline then
                    passFilter = false
                end
                if filter ~= "" then
                    if levelMatch then
                        if not levelMatch(level or 0) then passFilter = false end
                    else
                        local searchTarget = strlower(displayName .. " " .. (classLoc or "") .. " " .. (zone or "") .. " " .. (rankName or ""))
                        -- "leave" lists the members who asked for time away (Modules/Leave.lua)
                        if filter:find("leave", 1, true) and GuildOS.Leave and GuildOS.Leave.Of(displayName) then
                            searchTarget = searchTarget .. " on leave"
                        end
                        if not searchTarget:find(filter, 1, true) then
                            -- 1.51.28: a profession's name finds everyone with it.
                            local md = GuildOS.db.members[key]
                            local profs = (md and md.professions) or (GuildOS.Professions and GuildOS.Professions.LegacyList and GuildOS.Professions:LegacyList(key)) or {}
                            local pt = ""
                            for _, pr in ipairs(profs) do pt = pt .. " " .. tostring(L[pr.name] or pr.name or "") end
                            if not pt:lower():find(filter, 1, true) then passFilter = false end
                        end
                    end
                end

                -- Rail segment filter (Todos / Online / by rank)
                local seg = self.segment
                if seg == "online" then
                    if not isOnline then passFilter = false end
                elseif type(seg) == "string" and seg:find("^role:") then
                    local want = seg:match("^role:(.+)")
                    local heraldName = GuildOS.EKO and GuildOS.EKO.ROLE_RANK and GuildOS.EKO.ROLE_RANK["Recruiter"]
                    if not (heraldName and rankName == heraldName and heraldRole(name) == want) then passFilter = false end
                elseif type(seg) == "string" and seg:find("^rank:") then
                    local ri = tonumber(seg:match("^rank:(%d+)"))
                    if ri and rankIndex ~= ri then passFilter = false end
                elseif type(seg) == "string" and seg:find("^group:") then
                    local set = self.groupRanks and self.groupRanks[seg:sub(7)]
                    if not (set and set[rankIndex]) then passFilter = false end
                elseif seg == "trial" then
                    if not (GuildOS.TrialTracker and GuildOS.TrialTracker:GetDaysRemaining(key) ~= nil) then passFilter = false end
                elseif seg == "noaddon" then
                    if GuildOS.EKO and GuildOS.EKO:OutlawVersionFor(displayName) then passFilter = false end
                elseif seg == "stale" then
                    if isOnline or ((GuildOS.GuildManager and GuildOS.GuildManager:GetDaysOffline(i)) or 0) < 30 then passFilter = false end
                elseif seg and self.QuickPass and LedgerX.quick[seg] then
                    if not self:QuickPass(seg, displayName, key, isOnline, rankName, rankIndex) then passFilter = false end
                end

                -- Rail class filter
                if self.classFilter and classFile ~= self.classFilter then
                    passFilter = false
                end

                if passFilter then
                    -- Merge with stored addon data
                    local addonData = GuildOS.db.members[key] or {}

                    local entry = {
                        index = i,
                        key = key,
                        name = displayName,
                        fullName = name,
                        realm = realm,
                        rank = rankName,
                        rankIndex = rankIndex,
                        level = level or 0,
                        class = classFile or "",
                        classDisplay = classLoc or "",
                        zone = zone or "",
                        note = note or "",
                        officerNote = officerNote or "",
                        isOnline = isOnline,
                        status = status or "",
                        -- Addon data
                        avgIlvl = addonData.avgIlvl or 0,
                        gear = addonData.gear,
                        -- On WoW: Forever a member without the addon (or on a version that sends none)
                        -- still has the professions the guild roster names (issue #31).
                        professions = addonData.professions
                            or (GuildOS.Professions and GuildOS.Professions:LegacyList(key)),
                        attunements = addonData.attunements,
                        stats = addonData.stats,
                        mplus = addonData.mplus,   -- retail (issue #187)
                        vault = addonData.vault,
                        race = addonData.race or "",
                        lastUpdate = addonData.lastUpdate or 0,
                        lastSync = addonData.lastSync or 0,
                        -- Prefer the live version a member is broadcasting on the mesh
                        -- (realm-wide, fresher than the last guild sync) over the stored
                        -- one, so an update shows up before CommSystem re-syncs.
                        addonVersion = (GuildOS.Mesh and GuildOS.Mesh:GetPeerVersion(displayName)) or addonData.addonVersion,
                        hasAddonData = (addonData.lastUpdate ~= nil and addonData.lastUpdate ~= 0),
                        cols = {},
                    }
                    for _, col in ipairs(wanted) do entry.cols[col.key] = col.value(entry, ctx) end
                    members[#members + 1] = entry
                end
            end
        end

        -- Sort
        local sortAsc = GuildOS.db.settings.sortAsc

        -- A column's sort keys, once: lower-cased text, and all of it text when synced data mixed
        -- numbers in, since comparing a number with a string raises.
        if sortCol then
            local anyText = false
            for _, m in ipairs(members) do
                if type(m.cols[sortBy]) == "string" then anyText = true break end
            end
            for _, m in ipairs(members) do
                local v = m.cols[sortBy]
                m.sortKey = (anyText and v ~= nil) and tostring(v):lower() or v
            end
        end

        table.sort(members, function(a, b)
            -- Online always first
            if a.isOnline ~= b.isOnline then
                return a.isOnline
            end

            local va, vb
            if sortCol then
                va, vb = a.sortKey, b.sortKey
                -- An empty cell goes last, whichever way the column is sorted.
                if va == nil or vb == nil then
                    if va == vb then return a.name:lower() < b.name:lower() end
                    return va ~= nil
                end
            elseif sortBy == "name" then
                va, vb = a.name:lower(), b.name:lower()
            elseif sortBy == "level" then
                va, vb = a.level, b.level
            elseif sortBy == "class" then
                va, vb = a.classDisplay:lower(), b.classDisplay:lower()
            else
                va, vb = a.level, b.level
            end

            if va == vb then
                -- 1.51.28: ties go by rank (highest first), then by name.
                if (a.rankIndex or 99) ~= (b.rankIndex or 99) then return (a.rankIndex or 99) < (b.rankIndex or 99) end
                return a.name:lower() < b.name:lower()
            end

            if sortAsc then
                return va < vb
            else
                return va > vb
            end
        end)
    end

    function host:UpdateSortIndicators()
        local sortBy = GuildOS.db.settings.sortBy
        local sortAsc = GuildOS.db.settings.sortAsc

        for key, btn in pairs(self.headerButtons) do
            if key == sortBy then
                btn.sortArrow:SetText(sortAsc and "|TInterface\\BUTTONS\\Arrow-Up-Up:12:12|t" or "|TInterface\\BUTTONS\\Arrow-Down-Up:12:12|t")
                btn.sortArrow:Show()
            else
                btn.sortArrow:Hide()
            end
        end
    end

    function host:UpdateRows()
        local members = self.sortedMembers
        local numMembers = #members
        local offset = FauxScrollFrame_GetOffset(self.scrollFrame)
        -- How many rows exist is decided by the layout pass, not a
        -- constant: a window dragged short has fewer, and one dragged
        -- tall has more.
        local visible = self.visibleRows or 0
        if visible < 1 then return end

        FauxScrollFrame_Update(self.scrollFrame, numMembers, visible, ROW_HEIGHT)
        -- a small secret: all the way down a long roster
        if GuildOS.Aux and numMembers > visible + 8 and offset > 0 and offset + visible >= numMembers then
            pcall(GuildOS.Aux.Rx, GuildOS.Aux)
        end

        for i = 1, visible do
            local row = self.rows[i]
            local dataIndex = offset + i

            if dataIndex <= numMembers then
                local data = members[dataIndex]
                UpdateRosterRow(row, data)
                local prev = dataIndex > 1 and members[dataIndex - 1] or nil
                row.bandTop:SetShown(GuildOS.db.settings.sortBy == "rank" and prev ~= nil
                    and prev.rankIndex ~= data.rankIndex)
                row:Show()
            else
                row:Hide()
            end
        end
    end

    function host:UpdateStats()
        local numTotal = GetNumGuildMembers()
        local numOnline = 0
        -- EKO patch: Officer+ (Guild Master, Co-Guild Master, Officer, Raid Marshal) and Recruiters online
        local ekoOfficerRanks = { ["Guild Master"] = true, ["Co-Guild Master"] = true, ["Officer"] = true, ["Raid Marshal"] = true }
        local ekoRecruiters = {}
        for _, l in ipairs((GuildOS.EKO and GuildOS.EKO.LEADERS) or {}) do
            if l.role == "Recruiter" then ekoRecruiters[l.name] = true end
        end
        local numOffOn, numRecOn = 0, 0
        -- A recruiter counts once, on whichever of their characters is online: a character marked Recruiter (the
        -- leaders list, or an officer's mark), or any alt linked to one. The Herald rank alone does not count: it
        -- is also the Event Organizer's rank.
        local function isRecruiterName(s)
            if not s then return false end
            if ekoRecruiters[s] then return true end
            return GuildOS.AssignedRole ~= nil and GuildOS:AssignedRole(s) == "Recruiter"
        end
        local recruiterPlayers = {}

        for i = 1, numTotal do
            local ekoName, ekoRank, _, _, _, _, _, _, isOnline = GetGuildRosterInfo(i)
            if isOnline then
                numOnline = numOnline + 1
                if ekoRank and ekoOfficerRanks[ekoRank] then numOffOn = numOffOn + 1 end
                local s = ekoName and (ekoName:match("^([^-]+)") or ekoName)
                local isRec = isRecruiterName(s)
                local who = ekoName
                local ok, group = pcall(function()
                    return GuildOS:GetLinkedChars(GuildOS:KeyOfRosterName(ekoName))
                end)
                if ok and type(group) == "table" and #group > 0 then
                    who = group[1]    -- the player, by their main
                    if not isRec then
                        for _, k in ipairs(group) do
                            if isRecruiterName(k:match("^([^-]+)") or k) then isRec = true; break end
                        end
                    end
                end
                if isRec and who and not recruiterPlayers[who] then
                    recruiterPlayers[who] = true
                    numRecOn = numRecOn + 1
                end
            end
        end
        if self.kpiOffOn then self.kpiOffOn:SetText(numOffOn) end
        if self.kpiRecOn then self.kpiRecOn:SetText(numRecOn) end

        -- With OutlawOS: members who checked in with OutlawOS recently (the Install check's count). The
        -- stored addon data also covers GuildOS members, so it does not count here. Average item level
        -- still uses the stored data (members with some).
        local numWithAddon, ilvlSum, ilvlCount = 0, 0, 0
        if GuildOS.EKO and GuildOS.EKO.OnOutlawCount then
            local ok, n = pcall(GuildOS.EKO.OnOutlawCount, GuildOS.EKO)
            if ok and n then numWithAddon = n end
        end
        -- 1.51.28: at the level cap only (a level 12's item level says nothing about the guild's gear).
        local capL = GuildOS.Client and GuildOS.Client.maxLevel or 60
        for _, data in pairs(GuildOS.db.members) do
            if data.lastUpdate and data.lastUpdate > 0 and (tonumber(data.level) or 0) >= capL then
                if data.avgIlvl and data.avgIlvl > 0 then
                    ilvlSum = ilvlSum + data.avgIlvl
                    ilvlCount = ilvlCount + 1
                end
            end
        end
        local avgIlvl = ilvlCount > 0 and math.floor(ilvlSum / ilvlCount + 0.5) or 0

        -- Average 25-man raid attendance across known members
        local attSum, attCount = 0, 0
        if GuildOS.RaidTracker and GuildOS.RaidTracker.GetAttendance25ManPercent then
            local totals = {}   -- each core's count once, not once per member
            for key in pairs(GuildOS.db.members) do
                local p = GuildOS.RaidTracker:GetAttendance25ManPercent(key, nil, totals)
                if p and p > 0 then
                    attSum = attSum + p
                    attCount = attCount + 1
                end
            end
        end
        local avgAtt = attCount > 0 and math.floor(attSum / attCount + 0.5) or 0

        -- True Roster: unique players behind the guild's alt/main links.
        if self.kpiPlayers and GuildOS.GetTrueRoster then
            local tr = GuildOS:GetTrueRoster()
            self.kpiPlayers:SetText(tr.uniqueCount)
            if self.kpiPlayersSub then
                self.kpiPlayersSub:SetText(string.format(self.artLedger and "(of %d chars)" or L["of %d chars"], tr.totalChars))
            end
        end

        -- KPI cards
        if self.kpiMembers then self.kpiMembers:SetText(numTotal) end
        if self.kpiOnline then self.kpiOnline:SetText(numOnline) end
        if self.kpiIlvl then self.kpiIlvl:SetText(avgIlvl > 0 and avgIlvl or "—") end
        if self.kpiAtt then self.kpiAtt:SetText(avgAtt > 0 and (avgAtt .. "%") or "—") end
        if self.kpiAddon then self.kpiAddon:SetText(numWithAddon) end
        if self.kpiActivity and GuildOS.EKOActivityAverage then
            local pct, n = GuildOS:EKOActivityAverage(7)   -- EKO patch: everyone, logins per day
            local hide = not (pct and pct >= ACTIVITY_SHOW_MIN)
            if hide ~= self.hideActivity then
                self.hideActivity = hide
                UI:Relayout(parent)
            end
            self.kpiActivity:SetText(pct and (math.floor(pct + 0.5) .. "%") or "—")
            if self.kpiActivitySub then
                self.kpiActivitySub:SetText(n > 0 and ("over " .. n .. " day" .. (n == 1 and "" or "s")) or "no data yet")
            end
        end

        -- Toolbar result summary (reflects the active filters)
        if self.resultText then
            local shown = self.sortedMembers and #self.sortedMembers or 0
            local segLabel = self.GetSegmentLabel and self:GetSegmentLabel() or L["All"]
            if self.artLedger then
                self.resultText:SetText(string.format("Summary: %s |cffe8c178\226\128\162|r %d of %d", segLabel, shown, numTotal))
            else
                self.resultText:SetText(string.format(
                    L["%s  |cff6a6a76·|r  |cffffffff%d|r of %d"], segLabel, shown, numTotal))
            end
        end

        -- Rail counts + active highlight
        if self.UpdateRail then self:UpdateRail() end
    end

    ----------------------------------------------------------------
    -- Layout: everything that depends on how big the container is right
    -- now. Runs once on first show and once per frame while the grip is
    -- dragged (UI:MakeResponsive coalesces the burst).
    ----------------------------------------------------------------
    local function relayoutRoster(_, w, h)
        -- KPI band. Same drop-by-priority rule as the table, so the cards
        -- vanish in a chosen order instead of sliding off the edge.
        -- The cards wrap onto more rows as the window narrows, so each keeps room for its text; the band
        -- grows with them and everything under it moves down.
        local availW = math.max(1, w - KPI_MARGIN * 2)
        local specs = {}
        for _, entry in ipairs(KPI_SPEC) do
            local off = (entry.key == "activity" and host.hideActivity)
                or (entry.key == "att" and time() < ATTENDANCE_SHOW_FROM)
            if not off then specs[#specs + 1] = entry end
        end
        if host.hideActivity and host.kpiCards.activity then host.kpiCards.activity:Hide() end
        if time() < ATTENDANCE_SHOW_FROM and host.kpiCards.att then host.kpiCards.att:Hide() end
        local perRow = math.max(1, math.min(#specs, math.floor((availW + KPI_GAP) / (KPI_MIN_CARD + KPI_GAP))))
        local rows = math.ceil(#specs / perRow)
        -- Spread the cards evenly over the rows (9 cards in 2 rows is 5 + 4, not 8 + 1).
        perRow = math.ceil(#specs / rows)
        local cardW = math.floor((availW - KPI_GAP * (perRow - 1)) / perRow)
        local cardH = KPI_BAND_HEIGHT - 16
        for i, entry in ipairs(specs) do
            local card = host.kpiCards[entry.key]
            if card then
                local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
                card:Show()
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", KPI_MARGIN + col * (cardW + KPI_GAP), -(8 + row * (cardH + 8)))
                card:SetWidth(cardW)
                -- Text stays inside the card at any width: it is cut at the edge, never drawn over the next card.
                for _, fs in ipairs(card.kpiTexts or {}) do fs:SetWidth(math.max(10, cardW - (host.artLedger and 78 or 20))) end
            end
        end
        local bandH = 8 + rows * (cardH + 8)
        kpiBand:SetHeight(bandH)
        bandLine:ClearAllPoints()
        bandLine:SetPoint("TOPLEFT", 0, -bandH)
        bandLine:SetPoint("TOPRIGHT", 0, -bandH)
        rail:ClearAllPoints()
        rail:SetPoint("TOPLEFT", 0, -bandH)
        rail:SetPoint("BOTTOMLEFT", 0, 0)
        tableArea:ClearAllPoints()
        tableArea:SetPoint("TOPLEFT", RAIL_WIDTH, -bandH)
        tableArea:SetPoint("BOTTOMRIGHT", 0, 0)
        host.tableReserved = bandH + TOOLBAR_H + HEADER_HEIGHT + 1 + (host.artLedger and 12 or 0)

        host:LayoutToolbar(w - RAIL_WIDTH)
        host:ScrollRanks(0)   -- a taller window may leave the rank list room to spare: clamp its scroll

        -- Table columns.
        local tableW = w - RAIL_WIDTH - ROW_INSET - SCROLL_GUTTER - (host.artLedger and 40 or 0)
        local spec
        spec, host.colSig = ChosenColumns()
        local layout = UI:ResolveColumns(spec, tableW, COL_GAP)
        host.colLayout = layout
        host.colKeys = {}
        for _, btn in pairs(host.headerButtons) do btn:Hide() end
        for _, col in ipairs(layout) do
            local btn = host.headerButtons[col.key]
            if btn and col.shown then
                host.colKeys[col.key] = true
                btn:Show()
                btn:ClearAllPoints()
                btn:SetPoint("LEFT", ROW_INSET + col.x, 0)
                btn:SetWidth(col.w)
            end
        end

        -- Rows: how many fit, and where their cells sit.
        host.AcquireRows(UI:ResolveRows(h - (host.tableReserved or TABLE_RESERVED), ROW_HEIGHT, 0))
        for i = 1, host.visibleRows do
            host.rows[i]:ApplyColumns(layout)
        end

        GuildOS:RefreshRosterUI()
    end
    host.relayoutRoster = relayoutRoster
    if ART and GuildOS._ArtLedger then
        local ok, err = pcall(GuildOS._ArtLedger, GuildOS, parent, host, {
            kpiBand = kpiBand, bandLine = bandLine, rail = rail, railBg = railBg, railDiv = railDiv,
            tableArea = tableArea, statsBar = statsBar, statsBg = statsBg, resultText = resultText,
            offlineBtn = offlineBtn, columnsBtn = columnsBtn, searchBox = searchBox, analyticsBtn = analyticsBtn,
            compactBtn = compactBtn, copyVisBtn = copyVisBtn, headerFrame = headerFrame, headerBg = headerBg,
            headerLine = headerLine, rosterContainer = rosterContainer, scrollFrame = scrollFrame,
            rankBox = rankBox, paintOffline = paintOffline, invite = invite,
        })
        if not ok and GuildOS.Debug then GuildOS:Debug("Ledger art: " .. tostring(err)) end
    end
    UI:MakeResponsive(parent, relayoutRoster)

    return parent
end

----------------------------------------------------------------------
-- Create a single roster row
----------------------------------------------------------------------

-- One fill per state, the sketch's (#377): the table's well, panel under the cursor, popup for the
-- selected member, who also gets the gold edge. A selected row stays popup under the cursor.
local function PaintRow(row)
    if row.artSel then
        -- The outlaw art: rows lie on the framed table's navy; the chosen one gets the gold bar.
        row:SetBackdropColor(1, 0.92, 0.75, (row.hovered and 0.05) or 0)
        row.artSel:SetShown(row.selected == true or row.bulked == true)
        row.selMark:Hide()
        return
    end
    local c = (row.selected and C.popup) or (row.bulked and C.popup) or (row.hovered and C.panel) or C.well
    row:SetBackdropColor(c.r, c.g, c.b, 1)
    row.selMark:SetShown(row.selected == true)
end

function CreateRosterRow(parent, rowIndex, uid, host)
    local row = CreateFrame("Button", "GuildOSRow" .. (uid or "") .. rowIndex, parent, "BackdropTemplate")
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -((rowIndex - 1) * ROW_HEIGHT))
    row:SetPoint("RIGHT", parent, "RIGHT", -18, 0)
    row:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
    })
    row.host = host

    -- No zebra (#377): a 1px line parts the rows. The selected one has a 2px gold edge on its
    -- left, through UI:Px so a scaled-down interface does not round it away.
    local rule = UI:CreateSeparator(row)
    rule:SetPoint("BOTTOMLEFT", 0, 0)
    rule:SetPoint("BOTTOMRIGHT", 0, 0)
    row.rule = rule
    local mark = row:CreateTexture(nil, "OVERLAY")
    mark:SetTexture("Interface\\Buttons\\WHITE8x8")
    mark:SetVertexColor(C.gold.r, C.gold.g, C.gold.b, 1)
    mark:SetPoint("TOPLEFT", 0, 0)
    mark:SetPoint("BOTTOMLEFT", 0, 0)
    mark:SetWidth(UI:Px(mark, 2))
    row.selMark = mark
    -- Sorted by rank: a gold line where the rank changes (see UpdateRows).
    local band = row:CreateTexture(nil, "OVERLAY")
    band:SetTexture("Interface\\Buttons\\WHITE8x8")
    band:SetVertexColor(C.gold.r, C.gold.g, C.gold.b, 0.55)
    band:SetPoint("TOPLEFT", 0, 0)
    band:SetPoint("TOPRIGHT", 0, 0)
    band:SetHeight(UI:Px(band, 2))
    band:Hide()
    row.bandTop = band
    PaintRow(row)

    -- Row elements. None of them is positioned here: ApplyColumns below
    -- places every cell from a resolved layout, so the same row works at
    -- any window width.

    -- Status indicator (online dot) — rides inside the name cell
    local statusDot = row:CreateTexture(nil, "OVERLAY")
    statusDot:SetSize(8, 8)
    statusDot:SetTexture("Interface\\COMMON\\Indicator-Green")
    row.statusDot = statusDot

    -- Class icon + Name. 16px: the 24px row leaves a 20px icon no room (#377).
    local classIcon = row:CreateTexture(nil, "OVERLAY")
    classIcon:SetSize(16, 16)
    classIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.classIcon = classIcon

    local nameText = row:CreateFontString(nil, "OVERLAY")
    GuildOS:ApplyFont(nameText, nil, "memberName")   -- Plex Sans Medium 12, as the sketch's names
    nameText:SetPoint("LEFT", classIcon, "RIGHT", 5, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    row.nameText = nameText

    -- Addon indicator (tiny dot)
    local addonDot = row:CreateTexture(nil, "OVERLAY")
    addonDot:SetSize(6, 6)
    addonDot:SetPoint("LEFT", nameText, "RIGHT", 2, 0)
    addonDot:SetTexture("Interface\\Buttons\\WHITE8x8")
    addonDot:SetVertexColor(C.accent.r, C.accent.g, C.accent.b, 0.8)
    addonDot:Hide()
    row.addonDot = addonDot

    local function cell(size, justify, colour, role)
        local fs = row:CreateFontString(nil, "OVERLAY")
        GuildOS:ApplyFont(fs, size, role)
        fs:SetJustifyH(justify)
        fs:SetWordWrap(false)
        if colour then fs:SetTextColor(colour.r, colour.g, colour.b) end
        return fs
    end

    row.levelText    = cell(nil, "CENTER", nil, "tableNum")
    row.classText    = cell(11, "LEFT")
    row.raceText     = cell(11, "LEFT", C.silver)
    row.ilvlText     = cell(nil, "CENTER", nil, "tableNum")
    row.profText     = cell(10, "LEFT")
    row.zoneText     = cell(10, "LEFT")
    row.lastSeenText = cell(10, "RIGHT", C.silver)

    -- Which elements belong to which column, so a dropped column takes
    -- everything it owns with it.
    row.cells = {
        name        = { nameText, classIcon, statusDot, addonDot },
        level       = { row.levelText },
        class       = { row.classText },
        avgIlvl     = { row.ilvlText },
        race        = { row.raceText },
        lastSeen    = { row.lastSeenText },
        professions = { row.profText },
        zone        = { row.zoneText },
    }
    -- One plain cell per column that draws through its `text` (#178); a `num` column draws in IBM Plex Mono.
    row.textCells = {}
    for _, col in ipairs(COLUMNS) do
        if col.text then
            local fs = cell(11, col.align, nil, col.num and "tableNum" or nil)
            row.textCells[col.key] = fs
            row.cells[col.key] = { fs }
        end
    end

    -- Reposition every cell from a resolved layout. Runs once per row per
    -- resize, never per data update. A column the layout does not name is
    -- one the reader has not chosen, so everything starts hidden.
    function row:ApplyColumns(layout)
        for _, group in pairs(self.cells) do
            for _, el in ipairs(group) do el:Hide() end
        end
        for _, col in ipairs(layout) do
            local group = self.cells[col.key]
            if group and col.shown then
                for _, el in ipairs(group) do el:Show() end
            end
        end
        -- addonDot has its own visibility rule (set per member in
        -- UpdateRosterRow); the layout must not force it back on.
        if not self.__hasAddon then self.addonDot:Hide() end

        local byKey = layout.byKey
        local nameCol = byKey.name
        if nameCol and nameCol.shown then
            self.statusDot:ClearAllPoints()
            self.statusDot:SetPoint("LEFT", ROW_INSET + nameCol.x + 6, 0)
            self.classIcon:ClearAllPoints()
            self.classIcon:SetPoint("LEFT", ROW_INSET + nameCol.x + 20, 0)
            self.nameText:SetWidth(math.max(20, nameCol.w - 48))
        end

        local function place(key, fs)
            local col = byKey[key]
            if not col or not col.shown then return end
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", ROW_INSET + col.x, 0)
            fs:SetWidth(col.w)
        end
        place("level",       self.levelText)
        place("class",       self.classText)
        place("avgIlvl",     self.ilvlText)
        place("race",        self.raceText)
        place("lastSeen",    self.lastSeenText)
        place("professions", self.profText)
        place("zone",        self.zoneText)
        for key, fs in pairs(self.textCells) do place(key, fs) end
    end

    if host and host.artLedger and GuildOS._ArtLedgerRow then pcall(GuildOS._ArtLedgerRow, GuildOS, row) end

    -- Hover effects
    row:SetScript("OnEnter", function(self)
        self.hovered = true
        PaintRow(self)
        if self.memberData then
            ShowRowTooltip(self)
        end
    end)
    row:SetScript("OnLeave", function(self)
        self.hovered = nil
        PaintRow(self)
        GameTooltip:Hide()
    end)

    -- Click: left = detail, right = context menu
    row:SetScript("OnClick", function(self, button)
        if not self.memberData then return end
        if button == "RightButton" then
            GuildOS:ShowMemberContextMenu(self, self.memberData)
        elseif IsShiftKeyDown and IsShiftKeyDown() and self.host and self.host.BulkRange and GuildOS:IsOfficer() then
            self.host:BulkRange(self.memberData)
        elseif IsControlKeyDown and IsControlKeyDown() and self.host and self.host.ToggleBulk and GuildOS:IsOfficer() then
            self.host:ToggleBulk(self.memberData)
        else
            GuildOS:ShowMemberDetail(self.memberData)
            if self.host and self.host.SelectMember then self.host:SelectMember(self.memberData.key) end
        end
    end)

    return row
end

----------------------------------------------------------------------
-- Update a roster row with member data
----------------------------------------------------------------------
local ShowProfIcons
-- The Professions column as icons (Settings > Interface > Profession icons). Each profession gets a fixed
-- cell, the icon then its skill number right-aligned, so the numbers and the second icon line up on every row
-- whatever the digits are (one string drifted: "33" is narrower than "300"). Falls back to the letters when a
-- profession has no icon. Returns true when it drew the icons.
local PROF_SLOT_NUM_W = { art = 34, plain = 28 }
local function profIconCells(row)
    local box = row.profBox
    if box then return box end
    local Art = GuildOS.Art
    local art = row.artSel ~= nil
    box = CreateFrame("Frame", nil, row)
    box:SetPoint("TOPLEFT", row.profText, "TOPLEFT")
    box:SetPoint("BOTTOMRIGHT", row.profText, "BOTTOMRIGHT")
    local isz = art and 16 or 13
    local numW = art and PROF_SLOT_NUM_W.art or PROF_SLOT_NUM_W.plain
    local slotW = isz + 3 + numW
    box.slots = {}
    local function numFont(fs)
        if art and Art and Art.RefFont then Art.RefFont(fs, 14) else GuildOS:ApplyFont(fs, 10, "tableNum") end
    end
    for i = 1, 2 do
        local x0 = (i - 1) * (slotW + 14)
        local icon = box:CreateTexture(nil, "ARTWORK")
        icon:SetSize(isz, isz); icon:SetPoint("LEFT", box, "LEFT", x0, 0)
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        local num = box:CreateFontString(nil, "OVERLAY")
        numFont(num); num:SetJustifyH("RIGHT"); num:SetWordWrap(false)
        num:SetWidth(numW); num:SetPoint("LEFT", box, "LEFT", x0 + isz + 3, 0)
        box.slots[i] = { icon = icon, num = num }
    end
    local sep = box:CreateFontString(nil, "OVERLAY")
    numFont(sep); sep:SetText("/"); sep:SetTextColor(0.45, 0.45, 0.45)
    sep:SetPoint("LEFT", box, "LEFT", slotW + 3, 0)
    box.sep = sep
    row.profBox = box
    if row.cells and row.cells.professions then table.insert(row.cells.professions, box) end
    return box
end

ShowProfIcons = function(row, primaries, r, g, b)
    local on = GuildOS:GetSetting("profIcons") == true and GuildOS.ProfIcons and primaries and #primaries > 0 and #primaries <= 2
    if on then
        for _, prof in ipairs(primaries) do
            if not GuildOS.ProfIcons[prof.name] then on = false break end
        end
    end
    local box = row.profBox
    if not on then
        if box then
            for _, sl in ipairs(box.slots) do sl.icon:Hide(); sl.num:Hide() end
            box.sep:Hide()
            for _, h in ipairs(box.hits or {}) do h:Hide() end
        end
        return false
    end
    box = profIconCells(row)
    for i, sl in ipairs(box.slots) do
        local prof = primaries[i]
        if prof then
            sl.icon:SetTexture(GuildOS.ProfIcons[prof.name]); sl.icon:Show()
            sl.num:SetText(prof.rank and tostring(prof.rank) or "")
            sl.num:SetTextColor(r, g, b); sl.num:Show()
        else
            sl.icon:Hide(); sl.num:Hide()
        end
    end
    box.sep:SetShown(#primaries == 2 and (primaries[1].rank or primaries[2].rank) and true or false)
    -- 1.51.28: click a profession's icon for everyone who has it.
    box.hits = box.hits or {}
    for i, sl in ipairs(box.slots) do
        local h = box.hits[i]
        if not h then
            h = CreateFrame("Button", nil, box); h:SetAllPoints(sl.icon); box.hits[i] = h
            h:SetScript("OnClick", function(self)
                local host = row.host
                if self.prof and host and host.searchBox then host.searchBox:SetText(self.prof) end
            end)
            h:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(self.prof or "", 1, 0.82, 0.2)
                GameTooltip:AddLine("Click: everyone with " .. (self.prof or "it") .. ".", 1, 1, 1, true); GameTooltip:Show()
            end)
            h:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        local prof = primaries[i]
        h.prof = prof and L[prof.name] or nil
        h:SetShown(prof ~= nil)
    end
    return true
end

function UpdateRosterRow(row, data)
    row.memberData = data

    -- The list is virtual (#377): a row shows another member on every scroll, so whether it is the
    -- selected one is read from the member each time, never left on the row.
    local host = row.host
    row.selected = host ~= nil and host.selectedKey ~= nil and host.selectedKey == data.key
    row.bulked = host ~= nil and host.bulk ~= nil and host.bulk[data.key] ~= nil
    PaintRow(row)

    -- Grayscale helper for offline members
    local function textColor(r, g, b)
        if data.isOnline then
            return r, g, b
        else
            local gray = r * 0.299 + g * 0.587 + b * 0.114
            return gray, gray, gray
        end
    end

    -- Online status
    if data.isOnline then
        row.statusDot:SetTexture("Interface\\COMMON\\Indicator-Green")
        row.statusDot:SetVertexColor(C.online.r, C.online.g, C.online.b)
    else
        row.statusDot:SetTexture("Interface\\COMMON\\Indicator-Gray")
        row.statusDot:SetVertexColor(C.offline.r, C.offline.g, C.offline.b)
    end

    -- Class icon
    local classCoords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[data.class]
    if classCoords then
        row.classIcon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CharacterCreate-Classes")
        row.classIcon:SetTexCoord(unpack(classCoords))
        row.classIcon:SetDesaturated(not data.isOnline)
    else
        row.classIcon:SetTexture("")
    end

    -- Name (class-colored, grayscale if offline)
    local cr, cg, cb = GuildOS:GetClassColor(data.class)
    local nr, ng, nb = textColor(cr, cg, cb)
    -- A founding member's scroll (WoW: Forever, issue #209).
    local founder = GuildOS.Founding and data.key and GuildOS.Founding:IsFounder(data.key)
    local onLeave = GuildOS.Leave and GuildOS.Leave.Of(data.name)
    -- 1.51.28: a Mentor's mark after the name.
    local isMentor = GuildOS.Mentorship and GuildOS.Mentorship:IsMentor(data.name)
    row.nameText:SetText((founder and (data.name .. " " .. GuildOS.Founding.BADGE) or data.name)
        .. (isMentor and " |TInterface\\AddOns\\OutlawOS\\Media\\rank_mentor:14:14|t" or "")
        .. ((GuildOS.Newsroom and GuildOS.Newsroom:RoleOf(data.name)) and " |TInterface\\AddOns\\OutlawOS\\Media\\navicon_news:14:14|t" or "")
        -- Lunar New Year: a gold coin for every red envelope sender once the Lucky Coin pot passed its first tier
        .. ((GuildOS.LunarNewYear and GuildOS.LunarNewYear.HasFlair and GuildOS.LunarNewYear:HasFlair(data.name)) and " |TInterface\\AddOns\\OutlawOS\\Media\\Lunar\\coin_small:13:13|t" or "")
        .. (onLeave and (" |cff66dd66[" .. string.format(GuildOS.L["leave %s"], date("%m/%d", onLeave.u)) .. "]|r") or ""))
    row.nameText:SetTextColor(nr, ng, nb)

    -- Addon data indicator. __hasAddon is remembered so a later layout
    -- pass (which shows every element the name column owns) does not
    -- resurrect the dot on a member who has no addon data.
    row.__hasAddon = data.hasAddonData and true or false
    if data.hasAddonData then
        row.addonDot:Show()
        if data.addonVersion and CompareVersions(data.addonVersion, GuildOS.VERSION) < 0 then
            row.addonDot:SetVertexColor(C.red.r, C.red.g, C.red.b, 0.9)
        else
            row.addonDot:SetVertexColor(C.accent.r, C.accent.g, C.accent.b, 0.8)
        end
    else
        row.addonDot:Hide()
    end

    -- Level with color coding: paper at the cap, green within ten of it
    local level = data.level
    local lr, lg, lb
    if level >= GuildOS.Client.maxLevel then
        lr, lg, lb = C.text.r, C.text.g, C.text.b
    elseif level >= GuildOS.Client.maxLevel - 10 then
        lr, lg, lb = C.green.r, C.green.g, C.green.b
    else
        lr, lg, lb = C.textSoft.r, C.textSoft.g, C.textSoft.b
    end
    row.levelText:SetTextColor(textColor(lr, lg, lb))
    row.levelText:SetText(level)

    -- Class display
    row.classText:SetText(data.classDisplay)
    row.classText:SetTextColor(textColor(cr, cg, cb))

    -- Race
    row.raceText:SetText(data.race ~= "" and shortRace(data.race) or "-")
    row.raceText:SetTextColor(textColor(C.silver.r, C.silver.g, C.silver.b))

    -- Average iLvl
    if data.avgIlvl and data.avgIlvl > 0 then
        row.ilvlText:SetText(GuildOS:FormatItemLevel(data.avgIlvl))
    else
        row.ilvlText:SetText(GuildOS.Esc("666666") .. "-|r")
    end

    -- Professions
    if data.professions and #data.professions > 0 then
        local pr, pg, pb = textColor(C.text.r, C.text.g, C.text.b)
        local primaries = {}
        for _, prof in ipairs(data.professions) do
            if prof.isPrimary then primaries[#primaries + 1] = prof end
        end
        if ShowProfIcons(row, primaries, pr, pg, pb) then
            row.profText:SetText("")
        else
            local parts = {}
            for _, prof in ipairs(primaries) do
                -- A profession known from the guild roster only has no rank (issue #31).
                local label = GuildOS:Utf8Head(L[prof.name], 5) .. (prof.rank and (" " .. prof.rank) or "")
                table.insert(parts, GuildOS:ColorText(label, pr, pg, pb))
            end
            row.profText:SetText(table.concat(parts, " / "))
        end
    else
        ShowProfIcons(row, nil)
        row.profText:SetText(L["|cff666666No data|r"])
    end

    -- Zone (only shown for online members)
    if data.isOnline and data.zone and data.zone ~= "" then
        row.zoneText:SetTextColor(textColor(C.silver.r, C.silver.g, C.silver.b))
        row.zoneText:SetText(data.zone)
    else
        row.zoneText:SetText(GuildOS.Esc("666666") .. "-|r")
    end

    -- Last seen
    if data.isOnline then
        row.lastSeenText:SetText(GuildOS:ColorText(L["Now"], C.ok.r, C.ok.g, C.ok.b))
    elseif data.lastUpdate > 0 then
        row.lastSeenText:SetText(GuildOS:TimeAgo(data.lastUpdate))
    else
        -- No OutlawOS snapshot: the game's own last login, so the column answers for everyone.
        local off = GuildOS.GuildManager and data.index and GuildOS.GuildManager:GetDaysOffline(data.index)
        row.lastSeenText:SetText(off and GuildOS:TimeAgo(time() - math.floor(off * 86400)) or "-")
    end

    -- The columns that draw through `text` (#178); a cell the reader has not chosen has no value.
    for key, fs in pairs(row.textCells) do
        if fs:IsShown() then
            local v = data.cols[key]
            if v == nil then
                fs:SetText(DASH)
            else
                local s, colour = COLUMN_BY_KEY[key].text(v, data)
                colour = colour or C.white
                fs:SetText(s)
                fs:SetTextColor(textColor(colour.r, colour.g, colour.b))
            end
        end
    end
end

----------------------------------------------------------------------
-- Columns panel (#178): a box per column this reader may show, the shown ones first and in their
-- order with ▲▼, then the rest. Opened from the toolbar's Columns button and by a right click on
-- the header. The choice is the account's (Modules/RosterColumns.lua).
----------------------------------------------------------------------
local columnsPanel
local PANEL_TOP, PANEL_ROW, PANEL_BOTTOM = 58, 22, 46

local function RelayoutRosters()
    for _, p in ipairs(rosterPanels) do UI:Relayout(p) end
end

local function BuildColumnsPanel()
    local f = CreateFrame("Frame", "GuildOSColumnsPanel", UIParent, "BackdropTemplate")
    f:SetWidth(280)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = GuildOS.UI:Edge(f) })
    f:SetBackdropColor(GuildOS.Colors.bg.r, GuildOS.Colors.bg.g, GuildOS.Colors.bg.b, 0.98)
    f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
    UI:StylePopup(f)
    tinsert(UISpecialFrames, "GuildOSColumnsPanel")

    UI:CreateTitle(f, L["Columns"], 14):SetPoint("TOPLEFT", 14, -12)
    local close = UI:CreateCloseButton(f)
    close:SetPoint("TOPRIGHT", -6, -6)
    close:SetScript("OnClick", function() f:Hide() end)
    local hint = UI:CreateText(f, L["Saved for every character on this account."], 9, C.textDim.r, C.textDim.g, C.textDim.b)
    hint:SetPoint("TOPLEFT", 14, -34)

    local rows = {}
    local function arrow(row, texture, x, delta)
        local b = CreateFrame("Button", nil, row)
        b:SetSize(18, 18)
        b:SetPoint("RIGHT", x, 0)
        b:SetNormalTexture(texture)
        b:SetHighlightTexture(texture)
        b:SetScript("OnClick", function()
            GuildOS.RosterColumns:Move(row.key, delta, offered)
            f:Refresh()
            RelayoutRosters()
        end)
        return b
    end
    local function rowAt(i)
        if rows[i] then return rows[i] end
        local row = CreateFrame("Frame", nil, f)
        row:SetSize(252, PANEL_ROW)
        row:SetPoint("TOPLEFT", 14, -(PANEL_TOP + (i - 1) * PANEL_ROW))
        row.box = UI:CreateCheckbox(row, "", 18)
        row.box:SetPoint("LEFT", 0, 0)
        row.box.checkbox.onChanged = function(_, checked)
            GuildOS.RosterColumns:SetShown(row.key, checked and true or false)
            f:Refresh()
            RelayoutRosters()
        end
        row.up = arrow(row, "Interface\\BUTTONS\\Arrow-Up-Up", -20, -1)
        row.down = arrow(row, "Interface\\BUTTONS\\Arrow-Down-Up", 0, 1)
        rows[i] = row
        return row
    end

    local reset = UI:CreateButton(f, L["Restore defaults"], 140, 22)
    reset:SetPoint("BOTTOMLEFT", 14, 12)
    reset:SetScript("OnClick", function()
        GuildOS.RosterColumns:Reset()
        f:Refresh()
        RelayoutRosters()
    end)

    -- Member first and fixed, then the shown columns in order, then everything else on offer.
    function f:Refresh()
        local shown = GuildOS.RosterColumns:Visible(offered)
        local list, isShown = { "name" }, { name = true }
        for _, k in ipairs(shown) do list[#list + 1] = k; isShown[k] = true end
        for _, c in ipairs(COLUMNS) do
            if not isShown[c.key] and offered(c.key) then list[#list + 1] = c.key end
        end
        for i, key in ipairs(list) do
            local row = rowAt(i)
            row.key = key
            row.box.label:SetText(COLUMN_BY_KEY[key].name)
            row.box.checkbox:SetChecked(isShown[key])
            row.box.checkbox:SetEnabled(key ~= "name")
            -- Member is the first place, so the first column after it has nowhere up to go.
            row.up:SetShown(isShown[key] and i > 2)
            row.down:SetShown(isShown[key] and key ~= "name" and i <= #shown)
            row:Show()
        end
        for i = #list + 1, #rows do rows[i]:Hide() end
        self:SetHeight(PANEL_TOP + #list * PANEL_ROW + PANEL_BOTTOM)
    end

    f:Hide()
    return f
end

function GuildOS:ToggleColumnsPanel(anchor)
    columnsPanel = columnsPanel or BuildColumnsPanel()
    if columnsPanel:IsShown() and columnsPanel.anchor == anchor then
        columnsPanel:Hide()
        return
    end
    columnsPanel.anchor = anchor
    columnsPanel:ClearAllPoints()
    columnsPanel:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
    columnsPanel:Refresh()
    columnsPanel:Show()
end

function GuildOS:HideColumnsPanel()
    if columnsPanel then columnsPanel:Hide() end
end

-- An open panel follows what the reader may see, as the table does.
function GuildOS:RefreshColumnsPanel()
    if columnsPanel and columnsPanel:IsShown() then columnsPanel:Refresh() end
end

----------------------------------------------------------------------
-- Right-click context menu (mimics default guild roster menu)
----------------------------------------------------------------------
local memberDropdown = CreateFrame("Frame", "GuildOSMemberDropdown", UIParent, "UIDropDownMenuTemplate")

local function MemberDropdown_Initialize(self, level, menuList)
    local data = self.memberData
    if not data then return end

    -- Submenu: "Definir Rank" rank picker (level 2)
    if level == 2 and menuList == "SETRANK" then
        local GM = GuildOS.GuildManager
        if not GM then return end
        local currentRank = GM:GetRankIndex(data.fullName or data.name)   -- the realm tells namesakes apart (#184)
        for _, rank in ipairs(GM:GetRanks()) do
            -- Skip Guild Master (rank 0): GuildPromote cannot grant GM rank.
            if rank.index > 0 then
                local rinfo = UIDropDownMenu_CreateInfo()
                rinfo.text = rank.name
                rinfo.checked = (rank.index == currentRank)
                rinfo.disabled = (rank.index == currentRank)
                local targetRank = rank.index
                rinfo.func = function()
                    GuildOS.GuildManager:ConfirmSetRank(data.name, targetRank)
                    if CloseDropDownMenus then CloseDropDownMenus() end
                end
                UIDropDownMenu_AddButton(rinfo, level)
            end
        end
        return
    end

    local info = UIDropDownMenu_CreateInfo()
    local myName = GuildOS.Compat.PlayerName()
    local isMe = (data.name == myName)

    -- Header: player name
    info.text = data.name
    info.isTitle = true
    info.notCheckable = true
    UIDropDownMenu_AddButton(info, level)

    info = UIDropDownMenu_CreateInfo()
    info.notCheckable = true

    -- Whisper
    if not isMe and data.isOnline then
        info.text = WHISPER_MESSAGE or L["Whisper"]
        info.func = function()
            ChatFrame_SendTell(data.name)
        end
        UIDropDownMenu_AddButton(info, level)
    end

    -- Invite to group
    if not isMe and data.isOnline then
        info = UIDropDownMenu_CreateInfo()
        info.notCheckable = true
        info.text = PARTY_INVITE or L["Invite"]
        info.func = function() GuildOS.Compat.InviteUnit(data.name) end
        UIDropDownMenu_AddButton(info, level)
    end

    -- Inspect (target must be nearby)
    if not isMe and data.isOnline then
        info = UIDropDownMenu_CreateInfo()
        info.notCheckable = true
        info.text = INSPECT or L["Inspect"]
        info.func = function()
            InspectUnit(data.name)
        end
        UIDropDownMenu_AddButton(info, level)
    end

    -- Rank management (gated on actual guild permission, not just GM)
    if not isMe and GuildOS.GuildManager then
        local GM = GuildOS.GuildManager
        local canPromote, canDemote = GM:CanPromote(), GM:CanDemote()

        if canPromote then
            info = UIDropDownMenu_CreateInfo()
            info.notCheckable = true
            info.text = "|cff66FF66" .. (GUILD_PROMOTE or L["Promote"]) .. "|r"
            info.func = function()
                GuildOS.GuildManager:Promote(data.name)
                GuildOS.GuildManager:RefreshUI()
            end
            UIDropDownMenu_AddButton(info, level)
        end

        if canDemote then
            info = UIDropDownMenu_CreateInfo()
            info.notCheckable = true
            info.text = "|cffFFCC66" .. (GUILD_DEMOTE or L["Demote"]) .. "|r"
            info.func = function()
                GuildOS.GuildManager:Demote(data.name)
                GuildOS.GuildManager:RefreshUI()
            end
            UIDropDownMenu_AddButton(info, level)
        end

        if canPromote or canDemote then
            info = UIDropDownMenu_CreateInfo()
            info.notCheckable = true
            info.hasArrow = true
            info.text = L["Set Rank"]
            info.menuList = "SETRANK"
            UIDropDownMenu_AddButton(info, level)
        end
    end

    -- Guild remove (with confirmation + action logging)
    if not isMe and GuildOS.GuildManager and GuildOS.GuildManager:CanKick() then
        info = UIDropDownMenu_CreateInfo()
        info.notCheckable = true
        info.text = "|cffFF6666" .. (GUILD_UNINVITE or L["Remove from guild"]) .. "|r"
        info.func = function()
            GuildOS.GuildManager:ConfirmKick(data.name)
        end
        UIDropDownMenu_AddButton(info, level)
    end

    -- Who
    info = UIDropDownMenu_CreateInfo()
    info.notCheckable = true
    info.text = WHO or L["Who"]
    info.func = function()
        GuildOS.Compat.SendWho(GuildOS.Compat.WhoExact(data.name))
    end
    UIDropDownMenu_AddButton(info, level)

    -- View detail
    info = UIDropDownMenu_CreateInfo()
    info.notCheckable = true
    info.text = L["OutlawOS Detail"]
    info.func = function()
        GuildOS:ShowMemberDetail(data)
    end
    UIDropDownMenu_AddButton(info, level)

    -- The public note everybody sees (issue #162): for whoever the rank lets edit it, officer or
    -- not, their own included.
    if GuildOS.NoteCommand and GuildOS.Compat.CanEditPublicNote() then
        info = UIDropDownMenu_CreateInfo()
        info.notCheckable = true
        info.text = L["Add note"]
        info.func = function() ShowPublicNote(data) end
        UIDropDownMenu_AddButton(info, level)
    end

    -- Officer actions
    if not isMe and GuildOS:IsOfficer() then
        -- Mark as trial
        if GuildOS.TrialTracker then
            local key = data.key or GuildOS:GetPlayerKey(data.name, data.realm or GetRealmName())
            if not GuildOS.TrialTracker:IsTrial(key) then
                info = UIDropDownMenu_CreateInfo()
                info.notCheckable = true
                info.text = L["|cffFFAA00Mark as Trial|r"]
                info.func = function()
                    GuildOS.TrialTracker:AddTrial(key)
                end
                UIDropDownMenu_AddButton(info, level)
            end
        end

        -- Assign a role to this member. The mark is shared between officers (kind "roles"): Recruiter gives the
        -- member the whole recruiting section whatever their rank; Event Organizer is a label.
        if GuildOS.EKO and GuildOS.EKO.SetShared then
            local nameKey = (data.name or ""):match("^([^%-]+)") or data.name
            nameKey = nameKey and nameKey:lower()
            local function roles()
                local db = GuildOS.EKO:DB()
                local rec = db and db.shared and db.shared.roles
                return (rec and type(rec.data) == "table") and rec.data or {}
            end
            local current = nameKey and roles()[nameKey]
            for _, role in ipairs({ "Recruiter", "Event Organizer", "Mentor" }) do
                info = UIDropDownMenu_CreateInfo()
                info.text = "Assign " .. role
                info.checked = (current == role)
                info.func = function()
                    if not nameKey then return end
                    local map = {}
                    for k, v in pairs(roles()) do map[k] = v end
                    if map[nameKey] == role then
                        map[nameKey] = nil
                        GuildOS:Print(data.name .. ": " .. role .. " cleared.")
                    else
                        map[nameKey] = role
                        GuildOS:Print(data.name .. ": marked " .. role .. (role == "Recruiter"
                            and ". They get the whole Recruiting section, whatever their rank." or "."))
                    end
                    GuildOS.EKO:SetShared("roles", map)
                end
                UIDropDownMenu_AddButton(info, level)
            end
        end

        -- Add officer note: Guild OS's own, private to officers — said in its name, beside the public one.
        if GuildOS.OfficerNotes then
            info = UIDropDownMenu_CreateInfo()
            info.notCheckable = true
            info.text = L["|cff8888FFAdd officer note|r"]
            info.func = function()
                -- A box to type it in (issue #49): only printing the slash command left a Forever
                -- officer with a command that read "Lethaniel" for "Lethaniel Blightwood".
                GuildOS:ShowDialog("GUILDOS_OFFICER_NOTE", data.name, nil, { key = data.key, name = data.name })
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end

    -- 1.51.28: copy the name, the Discord mark and the promotion wave.
    info = UIDropDownMenu_CreateInfo()
    info.notCheckable = true
    info.text = "Copy name"
    info.func = function() GuildOS:ShowExportPopup("Name", data.name, 60) end
    UIDropDownMenu_AddButton(info, level)
    -- 1.51.32: a Newsroom tip about them.
    if GuildOS.Newsroom and GuildOS.Newsroom.TipAbout then
        info = UIDropDownMenu_CreateInfo()
        info.notCheckable = true
        info.text = "Send a Gazette tip about them"
        info.func = function() GuildOS.Newsroom:TipAbout(data.name) end
        UIDropDownMenu_AddButton(info, level)
    end
    local EK = GuildOS.EKO
    if EK and EK.SetDiscordMark and GuildOS:IsOfficer() then
        local okD, onD = pcall(EK.DiscordOf, EK, data.name)
        local isOn = okD and onD == true
        info = UIDropDownMenu_CreateInfo()
        info.notCheckable = true
        info.text = isOn and "Discord: mark as not joined" or "|cff7289daDiscord: mark as joined|r"
        info.func = function() pcall(EK.SetDiscordMark, EK, data.name, not isOn) end
        UIDropDownMenu_AddButton(info, level)
        if tostring(data.rank or ""):lower() == "recruit" then
            info = UIDropDownMenu_CreateInfo()
            info.notCheckable = true
            info.text = "|cff66FF66Add to promotion wave|r"
            info.func = function()
                local db = EK:DB()
                if db and db.ready and db.ready.wave then
                    for _, n in ipairs(db.ready.wave) do if n == data.name then return end end
                    table.insert(db.ready.wave, data.name)
                    GuildOS:Print(data.name .. " added to the promotion wave (" .. #db.ready.wave .. ").")
                end
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end

    local KS = GuildOS.Keepsakes
    if KS and KS.OpenAward and KS.MayAward and KS:MayAward() then
        info = UIDropDownMenu_CreateInfo()
        info.notCheckable = true
        info.text = "|cffffd36aGive keepsake...|r"
        info.func = function() pcall(KS.OpenAward, KS, data.name) end
        UIDropDownMenu_AddButton(info, level)
    end

    -- Cancel
    info = UIDropDownMenu_CreateInfo()
    info.notCheckable = true
    info.text = CANCEL or L["Cancel"]
    UIDropDownMenu_AddButton(info, level)
end

function GuildOS:ShowMemberContextMenu(_anchor, memberData)
    memberDropdown.memberData = memberData
    UIDropDownMenu_Initialize(memberDropdown, MemberDropdown_Initialize, "MENU")
    ToggleDropDownMenu(1, nil, memberDropdown, "cursor", 3, -3)
end

----------------------------------------------------------------------
-- Row tooltip (rich info on hover)
----------------------------------------------------------------------
-- "0/1/16  (Shadow)" reads as "Shadow 0/1/16"; a retail spec name, with no points to show, passes through.
local function specTitle(label)
    local dist, tree = tostring(label):match("^([%d/]+)%s+%((.-)%)$")
    if dist and tree and tree ~= "?" then return tree .. " " .. dist end
    return label
end

function ShowRowTooltip(row)
    local data = row.memberData
    if not data then return end

    GameTooltip:SetOwner(row, "ANCHOR_BOTTOM", 0, -5)

    -- Header: Name colored by class
    local cr, cg, cb = GuildOS:GetClassColor(data.class)
    GameTooltip:AddLine(data.name, cr, cg, cb)
    GameTooltip:AddLine(string.format(L["Level %d %s %s"], data.level, data.race, data.classDisplay), 0.8, 0.8, 0.8)
    GameTooltip:AddLine(GuildOS:ShownRank(data.name, data.rank), GuildOS.Tip.text.r, GuildOS.Tip.text.g, GuildOS.Tip.text.b)

    -- Officers: the trial's state first, the thing they came to the card for.
    if GuildOS:IsOfficer() and GuildOS.TrialTracker then
        local tkey = GuildOS:GetPlayerKey(data.name, data.realm or GetRealmName())
        local trial = GuildOS.TrialTracker:GetTrial(tkey)
        if trial then
            local state = GuildOS.TrialTracker:GetState(tkey)
            local daysRem = GuildOS.TrialTracker:GetDaysRemaining(tkey)
            local stateText = (state == "trial" and daysRem) and string.format(L["%d days left"], daysRem) or tostring(state or "?")
            GameTooltip:AddLine(string.format(L["Trial: %s"], stateText), GuildOS.Tip.gold.r, GuildOS.Tip.gold.g, GuildOS.Tip.gold.b)
        end
    end

    -- EKO patch: their alts (or, on an alt, whose alt it is and the main's other alts)
    do
        local links = GuildOS.db and GuildOS.db.altLinks
        local me = data.name and (data.name:match("^([^-]+)") or data.name)
        if links and me then
            local main = links[me] or me
            local alts = {}
            for alt, m in pairs(links) do
                if m == main and alt ~= me then alts[#alts + 1] = alt end
            end
            table.sort(alts)
            if links[me] then
                GameTooltip:AddLine("Alt of " .. main, GuildOS.Tip.gold.r, GuildOS.Tip.gold.g, GuildOS.Tip.gold.b)
                if #alts > 0 then GameTooltip:AddLine("Other alts: " .. table.concat(alts, ", "), GuildOS.Tip.silver.r, GuildOS.Tip.silver.g, GuildOS.Tip.silver.b, true) end
            elseif #alts > 0 then
                GameTooltip:AddLine("Alts: " .. table.concat(alts, ", "), GuildOS.Tip.gold.r, GuildOS.Tip.gold.g, GuildOS.Tip.gold.b, true)
            end
        end
    end
    do   -- keepsakes: how many, and what they pinned
        local KS = GuildOS.Keepsakes
        if KS and KS.TipLine and data.name then
            local okK, line = pcall(KS.TipLine, KS, data.name)
            if okK and line then GameTooltip:AddLine(line, GuildOS.Tip.gold.r, GuildOS.Tip.gold.g, GuildOS.Tip.gold.b, true) end
        end
    end
    do   -- Marks flair: a bought tag and line under the name
        local MK = GuildOS.Marks
        if MK and MK.FlairOf and data.name then
            local okF, fx = pcall(MK.FlairOf, MK, data.name)
            if okF and type(fx) == "table" and (fx.tag or fx.line) then
                local fr = fx.frame and MK.FRAME_BY and MK.FRAME_BY[fx.frame]
                local c = fr and fr[3] or { GuildOS.Tip.gold.r, GuildOS.Tip.gold.g, GuildOS.Tip.gold.b }
                GameTooltip:AddLine((fx.tag and ("[" .. fx.tag .. "] ") or "") .. (fx.line or ""), c[1], c[2], c[3], true)
            end
        end
    end
    -- EKO patch: rank lore, Bounty Hunter of the Month, Notoriety, Ledger date and seals (UI/EKO.lua)
    if GuildOS.EKO and GuildOS.EKO.TooltipLines then
        local ok, lines = pcall(GuildOS.EKO.TooltipLines, GuildOS.EKO, data)
        if ok then
            for _, l in ipairs(lines) do GameTooltip:AddLine(l[1], GuildOS.Tip.text.r, GuildOS.Tip.text.g, GuildOS.Tip.text.b, l.wrap and true or false) end
        end
    end

    -- What this member earned for the guild (issue #216).
    for _, title in ipairs(GuildOS.Achievements and GuildOS.Achievements:Of(data.key) or {}) do
        GameTooltip:AddLine(title, GuildOS.Tip.text.r, GuildOS.Tip.text.g, GuildOS.Tip.text.b)
    end

    -- First seen by Guild OS (approximate "member since")
    local firstSeen = GuildOS.GetFirstSeen and GuildOS:GetFirstSeen(data.key)
    if firstSeen then
        GameTooltip:AddLine(string.format(L["Tracked since %s"], date("%b %d", firstSeen)), GuildOS.Tip.silver.r, GuildOS.Tip.silver.g, GuildOS.Tip.silver.b)
    end

    -- Talent spec
    if GuildOS.SpecChecker then
        local memberKey = GuildOS:GetPlayerKey(data.name, data.realm or GetRealmName())
        local specLabel = GuildOS.SpecChecker:GetSpecLabel(memberKey)
        if specLabel then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(specTitle(specLabel), cr, cg, cb)
        end
    end

    if data.zone and data.zone ~= "" then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format(L["Zone: %s"], data.zone), GuildOS.Tip.silver.r, GuildOS.Tip.silver.g, GuildOS.Tip.silver.b)
    end

    if not data.isOnline and GuildOS.db and GuildOS.db.ekoLastOnline then
        local lo = GuildOS.db.ekoLastOnline[(data.name or ""):match("^([^-]+)") or ""]
        if lo and lo.zone and lo.zone ~= "" and not (data.zone and data.zone ~= "") then
            GameTooltip:AddLine(" ")
            local Tk = GuildOS.Toolkit
            GameTooltip:AddLine(string.format(L["Last seen in %s (%s)"], lo.zone, Tk and Tk.Ago and Tk.Ago(lo.zoneAt) or ""), GuildOS.Tip.silver.r, GuildOS.Tip.silver.g, GuildOS.Tip.silver.b)
        end
    end

    if data.note and data.note ~= "" then
        GameTooltip:AddLine(string.format(L["Note: %s"], data.note), 0.6, 0.6, 0.6, true)
    end

    -- Gear summary
    if data.avgIlvl and data.avgIlvl > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format(L["Average Item Level: %s"], data.avgIlvl), GuildOS.Tip.text.r, GuildOS.Tip.text.g, GuildOS.Tip.text.b)
    end

    -- Professions detail
    if data.professions and #data.professions > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Professions:"], GuildOS.Tip.text.r, GuildOS.Tip.text.g, GuildOS.Tip.text.b)
        for _, prof in ipairs(data.professions) do
            local profColor = prof.isPrimary and C.text or C.silver
            local line = prof.rank and string.format("  %s %d/%d", L[prof.name], prof.rank, prof.maxRank or 0)
                or ("  " .. L[prof.name])   -- known from the guild roster only: no rank (issue #31)
            GameTooltip:AddLine(line, profColor.r, profColor.g, profColor.b)
        end
    end

    -- Attunement detail
    -- Uses GetEffectiveAttunements so only game-API-verified data is shown
    -- (no alt-propagation that could produce false "Done" for cross-account alts).
    local effAtts = GuildOS.AttunementTracker and GuildOS.AttunementTracker:GetEffectiveAttunements(data.key)
    if effAtts and #effAtts > 0 then
        local done, inProg, pending = {}, {}, {}
        for _, att in ipairs(effAtts) do
            if att.complete then
                tinsert(done, att)
            elseif att.progress and att.progress > 0 then
                tinsert(inProg, att)
            else
                tinsert(pending, att)
            end
        end

        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(
            string.format(L["Attunements: (%d/%d)"], #done, #effAtts),
            C.text.r, C.text.g, C.text.b)

        for _, att in ipairs(done) do
            GameTooltip:AddLine(
                string.format("  [%s] %s", att.tier, att.name) .. "  " .. L["Done"],
                C.green.r, C.green.g, C.green.b)
        end
        for _, att in ipairs(inProg) do
            GameTooltip:AddLine(
                string.format("  [%s] %s  %d%%", att.tier, att.name,
                    math.floor((att.progress or 0) * 100)),
                C.textSoft.r, C.textSoft.g, C.textSoft.b)
        end
        for _, att in ipairs(pending) do
            GameTooltip:AddLine(
                string.format(L["  [%s] %s  Not started"], att.tier, att.name),
                C.red.r, C.red.g, C.red.b)
        end
    end

    -- The version the member last checked in with (OutlawOS's own check-in). When it is known it is the one
    -- version line; the older sources (the stored addon data) only speak when it is not.
    local ekoVer
    if GuildOS.EKO and GuildOS.EKO.OutlawVersionFor and data.name then
        local okV, v = pcall(GuildOS.EKO.OutlawVersionFor, GuildOS.EKO, data.name)
        if okV then ekoVer = v end
    end
    if not data.hasAddonData then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Player does not have OutlawOS installed"], GuildOS.Tip.red.r, GuildOS.Tip.red.g, GuildOS.Tip.red.b)
    elseif not ekoVer and data.addonVersion and data.addonVersion ~= GuildOS.VERSION and CompareVersions(data.addonVersion, GuildOS.VERSION) < 0 then
        -- An older client is worth a line for everyone; a newer or equal one goes in the footer, for officers.
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format(L["OutlawOS v%s (outdated)"], data.addonVersion), GuildOS.Tip.red.r, GuildOS.Tip.red.g, GuildOS.Tip.red.b)
    end

    -- Wishlist info (native)
    if GuildOS.db.guildWishlists and GuildOS.Wishlist then
        local wData = GuildOS.Wishlist:ListFor(data.key, data.name)   -- by the whole key on retail (#185)
        if wData and wData.wishlist and #wData.wishlist > 0 then
            local wColor = GuildOS.Wishlist and GuildOS.Wishlist.TypeColors.wishlist or { r=0.3, g=0.7, b=1.0 }
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L["Wishlist:"], GuildOS.Tip.text.r, GuildOS.Tip.text.g, GuildOS.Tip.text.b)
            local shown = math.min(#wData.wishlist, 5)
            for j = 1, shown do
                local item = wData.wishlist[j]
                local iName = GuildOS.Wishlist and GuildOS.Wishlist:GetItemName(item.itemId) or string.format(L["Item #%s"], item.itemId or "?")
                local os = item.isOffspec and (" (" .. L["OS"] .. ")") or ""
                GameTooltip:AddLine("  #" .. (item.order or j) .. ": " .. iName .. os,
                    wColor.r, wColor.g, wColor.b)
            end
            if #wData.wishlist > 5 then
                GameTooltip:AddLine(string.format(L["  +%d more..."], #wData.wishlist - 5), 0.5, 0.5, 0.5)
            end
        end
    end

    GameTooltip:AddLine(" ")
    -- Officers see the client version here, grey; a newer one says so.
    if not ekoVer and GuildOS:IsOfficer() and data.hasAddonData and data.addonVersion then
        if data.addonVersion ~= GuildOS.VERSION and CompareVersions(data.addonVersion, GuildOS.VERSION) > 0 then
            GameTooltip:AddLine(string.format(L["OutlawOS v%s (newer than yours)"], data.addonVersion), 0.5, 0.5, 0.5)
        else
            GameTooltip:AddLine(string.format("OutlawOS v%s", data.addonVersion), 0.5, 0.5, 0.5)
        end
    end
    -- OutlawOS: the version this member last checked in with. "Not installed" is said once: the line above
    -- already says it when the stored data has no addon at all.
    if GuildOS.EKO and GuildOS.EKO.OutlawVersionFor and data.name then
        local ov = ekoVer
        if not ov then
            if data.hasAddonData then
                GameTooltip:AddLine("OutlawOS: no recent check-in", GuildOS.Tip.red.r, GuildOS.Tip.red.g, GuildOS.Tip.red.b)
            end
        elseif ov == GuildOS.EKO.PATCH_VERSION then
            GameTooltip:AddLine("OutlawOS v" .. ov, GuildOS.Tip.green.r, GuildOS.Tip.green.g, GuildOS.Tip.green.b)
        elseif CompareVersions(ov, GuildOS.EKO.PATCH_VERSION) < 0 then
            GameTooltip:AddLine("OutlawOS v" .. ov .. " (outdated)", GuildOS.Tip.warn.r, GuildOS.Tip.warn.g, GuildOS.Tip.warn.b)
        else
            GameTooltip:AddLine("OutlawOS v" .. ov .. " (newer than yours)", 0.5, 0.5, 0.5)
        end
    end
    GameTooltip:AddLine(L["Left-click: details, right-click: actions"], 0.5, 0.5, 0.5)

    GameTooltip:Show()
end

----------------------------------------------------------------------
-- Lista de Desejos (Wishlist) Guild Panel UI
----------------------------------------------------------------------
function GuildOS:CreateWishlistGuildPanel(parent, _mainFrame)
    local expandedChar = nil  -- key of currently expanded character
    local GAP = UI.GAP

    ----------------------------------------------------------------
    -- Top bar: status text. Flush with the Lists view's buttons above it, at x = 0 (#371): the
    -- whole panel sat 15px in.
    ----------------------------------------------------------------
    local topBar = CreateFrame("Frame", nil, parent)
    topBar:SetPoint("TOPLEFT", 0, 0)
    topBar:SetPoint("TOPRIGHT", 0, 0)
    topBar:SetHeight(26)

    local statusText = UI:CreateText(topBar, "", 11, C.text.r, C.text.g, C.text.b)
    statusText:SetPoint("LEFT", 0, 0)
    statusText:SetWidth(280)
    statusText:SetJustifyH("LEFT")

    -- "Minha Wishlist" button: open personal wishlist manager
    local myWishBtn = UI:CreateButton(topBar, L["My Wishlist"], 120, 24)
    myWishBtn:SetPoint("RIGHT", -134, 0)
    myWishBtn:SetScript("OnClick", function() GuildOS:ShowWishlistFrame() end)

    -- "Gerenciar Prios" button: officer only, opens prio modal
    local managePrioBtn = UI:CreateButton(topBar, L["Manage Prios"], 120, 24)
    managePrioBtn:SetPoint("RIGHT", 0, 0)
    managePrioBtn:SetScript("OnClick", function() GuildOS:ShowPrioModal() end)

    -- Hide officer button for non-officers; refresh on show
    parent:HookScript("OnShow", function()
        if GuildOS:IsOfficer() then
            managePrioBtn:Show()
        else
            managePrioBtn:Hide()
        end
    end)

    ----------------------------------------------------------------
    -- Search bar: a form label in the text colour and the shared field (#371), the count it
    -- filters right after it instead of floating at the far right.
    ----------------------------------------------------------------
    local SEARCH_Y = -26 - GAP
    local searchBar = CreateFrame("Frame", nil, parent)
    searchBar:SetPoint("TOPLEFT", 0, SEARCH_Y)
    searchBar:SetPoint("TOPRIGHT", 0, SEARCH_Y)
    searchBar:SetHeight(22)

    local searchIcon = UI:CreateText(searchBar, L["Search:"], 11, C.text.r, C.text.g, C.text.b)
    searchIcon:SetPoint("LEFT", 0, 0)

    local wishSearch = UI:CreateInput(searchBar, 200, 22, { max = 30, placeholder = L["Player name..."] })
    wishSearch:SetPoint("LEFT", searchIcon, "RIGHT", 8, 0)

    local charCountText = UI:CreateText(searchBar, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    charCountText:SetPoint("LEFT", wishSearch, "RIGHT", 12, 0)

    ----------------------------------------------------------------
    -- Column header: the shared header, no band, a 1px rule under it (#371)
    ----------------------------------------------------------------
    local HEADER_Y = SEARCH_Y - 22 - GAP
    local colHeader = UI:CreateTableHeader(parent)
    colHeader:SetPoint("TOPLEFT", 0, HEADER_Y)
    colHeader:SetPoint("TOPRIGHT", 0, HEADER_Y)

    local hName = UI:CreateHeaderText(colHeader, L["Character"], 10)
    hName:SetPoint("LEFT", 28, 0)
    local hClass = UI:CreateHeaderText(colHeader, L["Class"], 10)
    hClass:SetPoint("LEFT", 180, 0)
    local hWish = UI:CreateHeaderText(colHeader, L["Wishlist"], 10)
    hWish:SetPoint("LEFT", 310, 0)
    local hAtt = UI:CreateHeaderText(colHeader, L["Att%"], 10)
    hAtt:SetPoint("LEFT", 400, 0)

    ----------------------------------------------------------------
    -- Scrollable character list. The child keeps the scroll frame's width less the bar's gutter, and
    -- every row hangs from its two top corners (#371): the width was read once, as 720 while the tab
    -- was hidden, and the rows ran under the bar.
    ----------------------------------------------------------------
    local listScroll = CreateFrame("ScrollFrame", "GuildOSWishlistGuildScroll", parent, "UIPanelScrollFrameTemplate")
    listScroll:SetPoint("TOPLEFT", colHeader, "BOTTOMLEFT", 0, -2)
    listScroll:SetPoint("BOTTOMRIGHT", 0, 0)
    UI:SkinScrollBar(listScroll, "GuildOSWishlistGuildScroll")

    local listChild = CreateFrame("Frame", "GuildOSWishlistGuildChild", listScroll)
    listChild:SetSize(1, 1)
    listScroll:SetScrollChild(listChild)
    UI:BindScrollChildWidth(listScroll, listChild)

    -- A row of the list, hung by both top corners from `left` in.
    local function hang(frame, left, y, h)
        frame:SetPoint("TOPLEFT", left, y)
        frame:SetPoint("TOPRIGHT", 0, y)
        frame:SetHeight(h)
        frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        frame:Show()
    end

    ----------------------------------------------------------------
    -- Populate character list
    ----------------------------------------------------------------
    local function PopulateWishlistPanel(filter)
        -- Clear previous
        local children = { listChild:GetChildren() }
        for _, ch in ipairs(children) do ch:Hide() end
        local regions = { listChild:GetRegions() }
        for _, rg in ipairs(regions) do rg:Hide() end

        local guildWl = GuildOS.Wishlist and GuildOS.Wishlist:AllLists() or GuildOS.db.guildWishlists
        -- Once per refresh. Retail has no LootMaster (personal loot, ADR-0026): the game's own table, as before.
        local allPrios, prioFromSite = GuildOS.db.lootPrios or {}, false
        if GuildOS.LootMaster then allPrios, prioFromSite = GuildOS.LootMaster:AllPrios() end
        local ly = -2
        local count = 0
        local totalCount = 0

        local sorted = {}
        if guildWl then
            for key, charData in pairs(guildWl) do
                totalCount = totalCount + 1
                if not filter or filter == "" or strlower(charData.name or key):find(strlower(filter), 1, true) then
                    table.insert(sorted, { key = key, data = charData })
                end
            end
        end
        table.sort(sorted, function(a, b)
            return (a.data.name or a.key) < (b.data.name or b.key)
        end)

        for _, entry in ipairs(sorted) do
            local charData = entry.data
            local charKey = entry.key
            local isExpanded = expandedChar == charKey
            count = count + 1

            local rowBg = (count % 2 == 0) and C.row2 or C.row1

            -- Character row (clickable)
            local charRow = CreateFrame("Button", nil, listChild, "BackdropTemplate")
            hang(charRow, 0, ly, 24)
            charRow:SetBackdropColor(rowBg.r, rowBg.g, rowBg.b, rowBg.a)

            -- Expand indicator
            local arrow = charRow:CreateFontString(nil, "OVERLAY")
            GuildOS:ApplyFont(arrow, 10)
            arrow:SetPoint("LEFT", 8, 0)
            arrow:SetTextColor(C.label.r, C.label.g, C.label.b)
            arrow:SetText(isExpanded and "v" or ">")

            -- Character name
            local cc = GuildOS.ClassColors and GuildOS.ClassColors[(charData.class or ""):upper()] or C.text
            local nameStr = charRow:CreateFontString(nil, "OVERLAY")
            GuildOS:ApplyFont(nameStr, 11)
            nameStr:SetPoint("LEFT", 24, 0)
            nameStr:SetTextColor(cc.r, cc.g, cc.b)
            nameStr:SetText(charData.name or charKey)

            -- Class
            local classStr = charRow:CreateFontString(nil, "OVERLAY")
            GuildOS:ApplyFont(classStr, 10)
            classStr:SetPoint("LEFT", 180, 0)
            classStr:SetTextColor(cc.r, cc.g, cc.b, 0.7)
            classStr:SetText(charData.class or "")

            -- Wishlist count, in the text colours: no blue of its own (#371)
            local wishItems = charData.wishlist or {}
            local wishCount = charRow:CreateFontString(nil, "OVERLAY")
            GuildOS:ApplyFont(wishCount, 10)
            wishCount:SetPoint("LEFT", 310, 0)
            wishCount:SetWidth(60)
            if #wishItems > 0 then
                wishCount:SetTextColor(C.text.r, C.text.g, C.text.b)
                wishCount:SetText(string.format(L["%d items"], #wishItems))
            else
                wishCount:SetTextColor(C.labelDim.r, C.labelDim.g, C.labelDim.b)
                wishCount:SetText("-")
            end

            -- ATT%, in the status colours (#371: they were hand-mixed greens and reds)
            local attStr = "-"
            local attInk = C.labelDim
            if GuildOS.RaidTracker then
                -- On retail a list's name is its owner's whole key already (issue #185).
                local pKey = GuildOS.Client.isRetail and charData.name
                    or GuildOS:GetPlayerKey(charData.name or charKey, GetRealmName())
                local attVal = GuildOS.RaidTracker:GetAttendance25ManPercent(pKey) or 0
                if attVal > 0 then
                    attStr = attVal .. "%"
                    attInk = (attVal >= 60 and C.ok) or (attVal >= 40 and C.warn) or C.danger
                end
            end
            local attPct = charRow:CreateFontString(nil, "OVERLAY")
            GuildOS:ApplyFont(attPct, nil, "tableNum")
            attPct:SetPoint("LEFT", 400, 0)
            attPct:SetWidth(50)
            attPct:SetTextColor(attInk.r, attInk.g, attInk.b)
            attPct:SetText(attStr)

            -- Officer prio indicator: a star if this character has any prios
            local hasPrio = false
            for _, prioList in pairs(allPrios) do
                for _, prioEntry in ipairs(prioList) do
                    if strlower(prioEntry.name or "") == charKey then
                        hasPrio = true
                        break
                    end
                end
                if hasPrio then break end
            end
            if hasPrio then
                local prioStar = charRow:CreateFontString(nil, "OVERLAY")
                GuildOS:ApplyFont(prioStar, 12)
                prioStar:SetPoint("LEFT", 460, 0)
                prioStar:SetTextColor(C.text.r, C.text.g, C.text.b)
                prioStar:SetText("*")
            end

            -- Hover
            charRow:SetScript("OnEnter", function(self)
                self:SetBackdropColor(C.rowHover.r, C.rowHover.g, C.rowHover.b, C.rowHover.a)
            end)
            charRow:SetScript("OnLeave", function(self)
                self:SetBackdropColor(rowBg.r, rowBg.g, rowBg.b, rowBg.a)
            end)

            -- Click to expand/collapse
            charRow:SetScript("OnClick", function()
                if expandedChar == charKey then
                    expandedChar = nil
                else
                    expandedChar = charKey
                end
                PopulateWishlistPanel(wishSearch:GetText())
            end)

            ly = ly - 26

            ----------------------------------------------------
            -- Expanded: wishlist items, on the table's own surfaces: no blue or gold bars, no gold
            -- wash, its captions the column headers' (#371)
            ----------------------------------------------------
            if isExpanded and (#wishItems > 0 or hasPrio) then
                local detailBg = CreateFrame("Frame", nil, listChild, "BackdropTemplate")
                hang(detailBg, 0, ly, 1)
                detailBg:SetBackdropColor(C.well.r, C.well.g, C.well.b, 1)

                local detailLy = -4

                -- Section label
                local secLabel = listChild:CreateFontString(nil, "OVERLAY")
                GuildOS:ApplyFont(secLabel, nil, "colHeader")
                secLabel:SetPoint("TOPLEFT", 10, ly + detailLy)
                secLabel:SetTextColor(C.label.r, C.label.g, C.label.b)
                secLabel:SetText(string.format(L["WISHLIST  (%d)"], #wishItems))
                secLabel:Show()
                detailLy = detailLy - 16

                for _, item in ipairs(wishItems) do
                    local iRow = CreateFrame("Frame", nil, listChild, "BackdropTemplate")
                    hang(iRow, 20, ly + detailLy, 18)
                    iRow:SetBackdropColor(C.row1.r, C.row1.g, C.row1.b, C.row1.a)

                    -- Order
                    local orderStr = iRow:CreateFontString(nil, "OVERLAY")
                    GuildOS:ApplyFont(orderStr, nil, "tableNum")
                    orderStr:SetPoint("LEFT", 8, 0)
                    orderStr:SetWidth(22)
                    orderStr:SetJustifyH("RIGHT")
                    orderStr:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
                    orderStr:SetText("#" .. (item.order or "?"))

                    -- Item name, up to the badges on the right
                    local qColor = C.text
                    if GuildOS.Wishlist and GuildOS.QualityColors then
                        local q = GuildOS.Wishlist:GetItemQuality(item.itemId)
                        qColor = GuildOS.QualityColors[q] or C.text
                    end
                    local itemName = GuildOS.Wishlist and GuildOS.Wishlist:GetItemName(item.itemId) or string.format(L["Item #%s"], item.itemId or "?")
                    local itemStr = iRow:CreateFontString(nil, "OVERLAY")
                    GuildOS:ApplyFont(itemStr, 10)
                    itemStr:SetPoint("LEFT", 34, 0)
                    itemStr:SetPoint("RIGHT", -76, 0)
                    itemStr:SetJustifyH("LEFT")
                    itemStr:SetWordWrap(false)
                    itemStr:SetTextColor(qColor.r, qColor.g, qColor.b)
                    itemStr:SetText(itemName)

                    -- OS badge
                    if item.isOffspec then
                        local osBadge = iRow:CreateFontString(nil, "OVERLAY")
                        GuildOS:ApplyFont(osBadge, 8)
                        osBadge:SetPoint("RIGHT", -8, 0)
                        osBadge:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
                        osBadge:SetText(L["OS"])
                    end

                    -- Officer prio badge for this item + this character
                    local itemPrios = allPrios[item.itemId]
                    if itemPrios then
                        for prioIdx, prioEntry in ipairs(itemPrios) do
                            if strlower(prioEntry.name or "") == charKey then
                                local prioBadge = iRow:CreateFontString(nil, "OVERLAY")
                                GuildOS:ApplyFont(prioBadge, nil, "tableNum")
                                local rightOff = item.isOffspec and -28 or -8
                                prioBadge:SetPoint("RIGHT", rightOff, 0)
                                prioBadge:SetTextColor(C.text.r, C.text.g, C.text.b)
                                prioBadge:SetText("* #" .. (prioFromSite and prioEntry.order or prioIdx))
                                break
                            end
                        end
                    end

                    -- Tooltip
                    iRow:EnableMouse(true)
                    iRow:SetScript("OnEnter", function(self)
                        self:SetBackdropColor(C.rowHover.r, C.rowHover.g, C.rowHover.b, C.rowHover.a)
                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                        GameTooltip:SetHyperlink("item:" .. (item.itemId or 0))
                        GameTooltip:Show()
                    end)
                    iRow:SetScript("OnLeave", function(self)
                        self:SetBackdropColor(C.row1.r, C.row1.g, C.row1.b, C.row1.a)
                        GameTooltip:Hide()
                    end)

                    detailLy = detailLy - 20
                end

                -- Officer prio section: items where this character has prio but may not be on wishlist
                local prioBadges = {}
                for itemId, prioList in pairs(allPrios) do
                    for prioIdx, prioEntry in ipairs(prioList) do
                        if strlower(prioEntry.name or "") == charKey then
                            table.insert(prioBadges, { itemId = itemId, order = prioFromSite and prioEntry.order or prioIdx })
                            break
                        end
                    end
                end
                if #prioBadges > 0 then
                    table.sort(prioBadges, function(a, b) return a.order < b.order end)

                    -- Section separator: a 1px line, not gold (#371)
                    detailLy = detailLy - 4
                    local prioSep = UI:CreateSeparator(listChild)
                    prioSep:SetPoint("TOPLEFT", 20, ly + detailLy)
                    prioSep:SetPoint("TOPRIGHT", -20, ly + detailLy)
                    prioSep:Show()
                    detailLy = detailLy - 5

                    local prioLabel = listChild:CreateFontString(nil, "OVERLAY")
                    GuildOS:ApplyFont(prioLabel, nil, "colHeader")
                    prioLabel:SetPoint("TOPLEFT", 10, ly + detailLy)
                    prioLabel:SetTextColor(C.label.r, C.label.g, C.label.b)
                    prioLabel:SetText(string.format(L["OFFICIAL PRIORITY  (%d)"], #prioBadges))
                    prioLabel:Show()
                    detailLy = detailLy - 16

                    for _, badge in ipairs(prioBadges) do
                        local pRow = CreateFrame("Frame", nil, listChild, "BackdropTemplate")
                        hang(pRow, 20, ly + detailLy, 18)
                        pRow:SetBackdropColor(C.row1.r, C.row1.g, C.row1.b, C.row1.a)

                        local starStr = pRow:CreateFontString(nil, "OVERLAY")
                        GuildOS:ApplyFont(starStr, 10, "tableNum")
                        starStr:SetPoint("LEFT", 8, 0)
                        starStr:SetWidth(32)  -- "* #12" at 10px mono needs 30px
                        starStr:SetJustifyH("RIGHT")
                        starStr:SetTextColor(C.text.r, C.text.g, C.text.b)
                        starStr:SetText("* #" .. badge.order)

                        local pName = GuildOS.Wishlist and GuildOS.Wishlist:GetItemName(badge.itemId) or string.format(L["Item #%s"], badge.itemId)
                        local pqColor = C.text
                        if GuildOS.QualityColors and GuildOS.Wishlist then
                            local q = GuildOS.Wishlist:GetItemQuality(badge.itemId)
                            pqColor = GuildOS.QualityColors[q] or C.text
                        end
                        local pItemStr = pRow:CreateFontString(nil, "OVERLAY")
                        GuildOS:ApplyFont(pItemStr, 10)
                        pItemStr:SetPoint("LEFT", 40, 0)
                        pItemStr:SetPoint("RIGHT", -80, 0)
                        pItemStr:SetJustifyH("LEFT")
                        pItemStr:SetWordWrap(false)
                        pItemStr:SetTextColor(pqColor.r, pqColor.g, pqColor.b)
                        pItemStr:SetText(pName)

                        pRow:EnableMouse(true)
                        pRow:SetScript("OnEnter", function(self)
                            self:SetBackdropColor(C.rowHover.r, C.rowHover.g, C.rowHover.b, C.rowHover.a)
                            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                            GameTooltip:SetHyperlink("item:" .. (badge.itemId or 0))
                            GameTooltip:Show()
                        end)
                        pRow:SetScript("OnLeave", function(self)
                            self:SetBackdropColor(C.row1.r, C.row1.g, C.row1.b, C.row1.a)
                            GameTooltip:Hide()
                        end)

                        detailLy = detailLy - 20
                    end
                end

                local detailHeight = math.abs(detailLy) + 4
                detailBg:SetHeight(detailHeight)
                ly = ly - detailHeight - 2
            end
        end

        -- An empty list says so, left-aligned under the header (#371): it was centred.
        if count == 0 and totalCount == 0 then
            local noData = listChild:CreateFontString(nil, "OVERLAY")
            GuildOS:ApplyFont(noData, 11)
            noData:SetPoint("TOPLEFT", listChild, "TOPLEFT", 6, ly - 6)
            noData:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
            noData:SetText(L["No member has synced their wishlist yet.\nUse the Sync button in the My Wishlist window to send your data."])
            noData:SetJustifyH("LEFT")
            noData:Show()
            ly = ly - 40
        elseif count == 0 then
            local noMatch = listChild:CreateFontString(nil, "OVERLAY")
            GuildOS:ApplyFont(noMatch, 11)
            noMatch:SetPoint("TOPLEFT", listChild, "TOPLEFT", 6, ly - 6)
            noMatch:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
            noMatch:SetText(L["No character found."])
            noMatch:SetJustifyH("LEFT")
            noMatch:Show()
            ly = ly - 26
        end

        local total = 0
        for _ in pairs(guildWl or {}) do total = total + 1 end
        charCountText:SetText(string.format(L["%d / %d members"], count, total))
        listChild:SetHeight(math.abs(ly) + 20)

        -- Update status text
        if total > 0 then
            statusText:SetText(string.format(L["|cff4CFF4C%d|r members synced their wishlist"], total))
        else
            statusText:SetText(L["|cffAAAAAANo wishlist data received|r"])
        end
    end

    -- Hooked: the field shows and hides its own placeholder (#371).
    wishSearch:HookScript("OnTextChanged", function(self)
        PopulateWishlistPanel(self:GetText())
    end)

    -- Re-render when the client finishes loading a queued item (async cache population).
    -- Debounce: batch rapid arrivals into a single repopulate 0.3 s later.
    GuildOS.Compat.RegisterEvent(parent, "GET_ITEM_INFO_RECEIVED")
    parent:SetScript("OnEvent", function(self, event)
        if event == "GET_ITEM_INFO_RECEIVED" and self:IsVisible() then
            if not self._itemInfoTimer then
                self._itemInfoTimer = true
                C_Timer.After(0.3, function()
                    self._itemInfoTimer = nil
                    if parent:IsVisible() then
                        PopulateWishlistPanel(wishSearch:GetText())
                    end
                end)
            end
        end
    end)

    parent:SetScript("OnShow", function()
        PopulateWishlistPanel(wishSearch:GetText())
    end)
end

----------------------------------------------------------------------
-- Recruitment Panel UI
----------------------------------------------------------------------
function GuildOS:CreateRecruitmentPanel(parent, _mainFrame)
    recruitInstances = recruitInstances + 1
    local uid = recruitInstances > 1 and tostring(recruitInstances) or ""

    ----------------------------------------------------------------
    -- Member view (non-officer): read-only recruitment status. Also an officer whose recruitment
    -- never started: the db and the officer modules are settled at login, so somebody who joined,
    -- founded or was promoted after it has no db.recruitment until a /reload (#255).
    ----------------------------------------------------------------
    -- EKO patch: Recruiters (Herald) edit recruiting too, so the gate is CanRecruit, not IsOfficer.
    local lateOfficer = GuildOS:CanRecruit() and not GuildOS.db.recruitment
    if lateOfficer or not GuildOS:CanRecruit() then
        -- Trials lives in the officers' view (issue #367): a deep link to it here says what to do.
        if lateOfficer then
            parent.SelectSub = function(key)
                if key == "trials" then
                    GuildOS:Print(L["You became an officer after logging in. Type /reload to manage recruiting."])
                end
            end
        end
        -- At the officers' sub-tab bar's inset, 10px in, and as high as it starts (#371): it sat at 20.
        local INSET = 10

        -- Status badge
        local statusLabel = UI:CreateTitle(parent, "", 15)
        statusLabel:SetPoint("TOPLEFT", INSET, -8)

        local updatedLabel = UI:CreateText(parent, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        updatedLabel:SetPoint("TOPLEFT", INSET, -29)

        -- Discord: a form label in the text colour (#371)
        local discordHeader = UI:CreateText(parent, L["Discord:"], 11, C.text.r, C.text.g, C.text.b)
        discordHeader:SetPoint("TOPLEFT", INSET, -53)
        local discordText = UI:CreateText(parent, "—", 11, C.text.r, C.text.g, C.text.b)
        discordText:SetPoint("LEFT", discordHeader, "RIGHT", 8, 0)

        -- Recruitment message preview
        local msgText = UI:CreateText(parent, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        msgText:SetPoint("TOPLEFT", INSET, -77)

        -- Both were fixed at 400/700, which is wider than the window this
        -- panel now opens in.
        UI:MakeResponsive(parent, function(_, w)
            discordText:SetWidth(math.max(120, w - 200))
            msgText:SetWidth(math.max(160, w - 2 * INSET))
        end)

        -- Action row separator
        local actionSep = UI:CreateSeparator(parent)
        actionSep:SetPoint("TOPLEFT", INSET, -105)
        actionSep:SetPoint("TOPRIGHT", -INSET, -105)

        -- Send Now button (one-shot manual send)
        local sendNowBtn = UI:CreateButton(parent, L["Send Now"], 130, 28)
        sendNowBtn:SetPoint("TOPLEFT", INSET, -113)
        sendNowBtn:SetScript("OnClick", function()
            if GuildOS.Recruitment then GuildOS.Recruitment:ShowSendPopup() end
        end)

        -- Auto-Send toggle
        local autoBtn = UI:CreateButton(parent, L["Auto-Send: OFF"], 140, 28)
        autoBtn:SetPoint("LEFT", sendNowBtn, "RIGHT", 8, 0)

        local autoStatusText = UI:CreateText(parent, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        autoStatusText:SetPoint("LEFT", autoBtn, "RIGHT", 10, 0)

        -- The label says ON or OFF; no red or green fill of its own (#371).
        local function updateAutoBtn()
            -- Opt-in (#150): only an explicit choice helps.
            local participating = GuildOS.db.recruitParticipate == true
            if participating then
                autoBtn.label:SetText(L["Auto-Send: ON"])
                local interval = GuildOS.db.guildRecruitment and GuildOS.db.guildRecruitment.interval or 120
                local R = GuildOS.Recruitment
                local blocked = R and GuildOS:IsOnGuildDB() and not R:MemberMayPost()
                autoStatusText:SetText(blocked and L["Your rank does not post the guild's message."]
                    or string.format(L["(popup every %ds)"], interval))
            else
                autoBtn.label:SetText(L["Auto-Send: OFF"])
                autoStatusText:SetText("")
            end
        end

        autoBtn:SetScript("OnClick", function()
            if not GuildOS.Recruitment then return end
            local participating = GuildOS.db.recruitParticipate == true
            GuildOS.Recruitment:SetParticipation(not participating)
            updateAutoBtn()
        end)

        -- Refresh function — reads from guildRecruitment (synced) or officer's own DB
        local function refresh()
            local info = GuildOS.db.guildRecruitment
            -- Officers can also see their own configured data before any broadcast
            if not info and GuildOS:CanRecruit() then
                info = GuildOS.db.recruitment
            end

            if not info or info.enabled == nil then
                statusLabel:SetText("|cff888888" .. (lateOfficer and L["You became an officer after logging in. Type /reload to manage recruiting."]
                    or L["No recruitment data received yet."]) .. "|r")
                updatedLabel:SetText("")
                discordText:SetText("—")
                msgText:SetText("")
                return
            end

            if info.enabled then
                statusLabel:SetText("|TInterface\\COMMON\\Indicator-Green:14|t " .. GuildOS.Esc("4CFF4C") .. L["Guild is actively recruiting!"] .. "|r")
            else
                statusLabel:SetText("|TInterface\\COMMON\\Indicator-Red:14|t |cffFF6644" .. L["Not currently recruiting"] .. "|r")
            end

            if info.updatedBy then
                updatedLabel:SetText(string.format(L["Last updated by %s"], info.updatedBy))
            else
                updatedLabel:SetText("")
            end

            discordText:SetText(info.discord ~= "" and info.discord or "—")
            msgText:SetText(info.message or "")
            updateAutoBtn()
        end

        GuildOS.recruitmentPanelRefresh = refresh
        parent:SetScript("OnShow", refresh)
        return
    end

    ----------------------------------------------------------------
    -- Officer view: sub-tabs. "Recruiting" (config, unchanged below),
    -- "Scanner" (the Recruit Scanner, embedded inline) and "Trials" (the
    -- trial tracker, the Trials tab until issue #367). Mirrors the
    -- sub-tab idiom in UI/ManagementPanel.lua:CreateManagementPanel.
    ----------------------------------------------------------------
    local root = parent

    -- Left-anchored: UI:FlowBar reads GetWidth, and a frame pinned on both
    -- sides reports a stale width in the frame its container was resized.
    local BAR_INSET = 10   -- the bar's left inset, and the room it leaves on the right
    local bar = CreateFrame("Frame", nil, root)
    bar:SetPoint("TOPLEFT", BAR_INSET, -8)
    bar:SetSize(300, 28)
    UI:StyleSubTabBar(bar)

    -- A sub-panel starts flush with the bar's left edge, right under it, and ends where the bar does:
    -- it sat 2px in and 8px down, and its content 17px further in than the tabs (#371). Each screen
    -- puts its first line UI.GAP below the panel's top.
    local function makeSubPanel()
        local p = CreateFrame("Frame", nil, root)
        p:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 0)
        p:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -BAR_INSET, 0)
        p:Hide()
        return p
    end

    local recruitingSub = makeSubPanel()
    local scannerSub = makeSubPanel()
    local trialsSub = makeSubPanel()
    local requestsSub = makeSubPanel()   -- EKO patch: Join requests, moved out of Recruiting
    local claimSub = makeSubPanel()      -- a recruiter's Claim list; officers use the Trials panel

    -- root.subPanels[key] = { panel, refresh } — same shape as
    -- UI/ManagementPanel.lua. selectSub() below both flips visibility AND
    -- runs the active sub's refresh, so fields are always repopulated
    -- fresh, not left over from whatever they last held.
    root.subPanels = {}
    root.activeSub = "recruiting"

    local scannerRefresh
    if GuildOS.RecruitScanner then scannerRefresh = GuildOS.RecruitScanner:BuildInto(scannerSub) end
    root.subPanels.scanner = { panel = scannerSub, refresh = scannerRefresh }
    -- Built the first time it opens. CreateTrialsPanel redraws it on its own OnShow, so no refresh here.
    root.subPanels.trials = { panel = trialsSub, build = function(p) GuildOS:CreateTrialsPanel(p) end }
    root.subPanels.claim = { panel = claimSub, build = function(p)
        root.subPanels.claim.refresh = GuildOS:CreateClaimPanel(p)
    end }
    root.subPanels.requests = { panel = requestsSub, build = function(p)
        root.subPanels.requests.refresh = GuildOS:CreateJoinRequestsPanel(p)
    end }

    -- `feature`: offered only while that feature may open (UI:IsFeatureAllowed: switched on,
    -- started, and Trials is officerOnly), as the registry's own entry says (issue #367).
    local RECRUIT_SUBTABS = {
        { key = "recruiting", label = L["Recruiting"] },
        { key = "scanner",    label = L["Scanner"] },
        { key = "trials",     label = L["Trials"], feature = "trials" },
        { key = "requests",   label = L["Join requests"] },   -- EKO patch
        { key = "claim",      label = "Unclaimed recruits" }, -- officers and recruiters
    }
    local function subOffered(key)
        if root.subPanels[key] and root.subPanels[key].failed then return false end
        if key == "requests" then return GuildOS.JoinRequests ~= nil and not GuildOS.Client.isAnniversary end
        if key == "claim" then return GuildOS.TrialClaims ~= nil and (GuildOS:CanRecruit() or GuildOS:IsOfficer()) end
        for _, t in ipairs(RECRUIT_SUBTABS) do
            if t.key == key then return not t.feature or UI:IsFeatureAllowed(UI:GetFeature(t.feature)) end
        end
        return false
    end

    local subTabBtns = {}

    -- A sub-tab not offered (Trials switched off, or a rank that lost the officers' view) falls
    -- back to Recruiting, deep links included.
    local function selectSub(key)
        if not subOffered(key) then key = "recruiting" end
        local info = root.subPanels[key]
        if info and info.build then
            local build = info.build
            info.build = nil
            -- A builder that errors is recorded and refused, not left half built (issue #367).
            local ok, err = pcall(build, info.panel)
            if not ok then
                info.failed = true
                GuildOS:RecordError("Recruitment " .. key .. ": " .. tostring(err))
                GuildOS:Print(string.format(L["%s could not start on this client. Type /outlawos errors for details."], L["Trials"]))
                key = "recruiting"
                info = root.subPanels[key]
            end
        end
        root.activeSub = key
        for k, i in pairs(root.subPanels) do
            i.panel:SetShown(k == key)
        end
        for k, btn in pairs(subTabBtns) do
            btn:SetActive(k == key)
        end
        if info and info.refresh then GuildOS:SafeCall(info.refresh) end
    end
    root.SelectSub = selectSub   -- deep links: the Now tab, /outlawos open recruitment <sub>, /outlawos open trials

    for _, t in ipairs(RECRUIT_SUBTABS) do
        local btn = UI:CreateTab(bar, t.label, 90, true)
        btn:SetWidth(math.max(90, math.ceil(btn.label:GetStringWidth()) + 20))
        btn:SetScript("OnClick", function() selectSub(t.key) end)
        subTabBtns[t.key] = btn
    end

    -- EKO patch: the Join requests tab says how many are open, "Join requests (3)", and follows each change.
    local function paintRequestsTab()
        local btn = subTabBtns.requests
        if not (btn and btn.label and GuildOS.JoinRequests) then return end
        local ok, n = pcall(GuildOS.JoinRequests.OpenCount, GuildOS.JoinRequests)
        n = ok and n or 0
        btn.label:SetText(n > 0 and (L["Join requests"] .. " (" .. n .. ")") or L["Join requests"])
    end
    if GuildOS.JoinRequests and GuildOS.JoinRequests.Listen then GuildOS.JoinRequests:Listen(paintRequestsTab) end
    paintRequestsTab()

    -- The Unclaimed recruits tab says how many wait: "Unclaimed recruits (7)".
    local function paintClaimTab()
        local btn = subTabBtns.claim
        if not (btn and btn.label and GuildOS.TrialClaims) then return end
        local n = GuildOS.TrialClaims:Count()
        btn.label:SetText(n > 0 and ("Unclaimed recruits (" .. n .. ")") or "Unclaimed recruits")
        btn:SetWidth(math.max(90, math.ceil(btn.label:GetStringWidth()) + 20))
    end
    GuildOS.RosterFrameClaimTab = paintClaimTab

    -- Flow the offered tabs only, so a sub-tab switched off leaves no gap in the bar.
    local function layoutTabs()
        paintClaimTab()
        local shown = {}
        for _, t in ipairs(RECRUIT_SUBTABS) do
            local btn = subTabBtns[t.key]
            local show = subOffered(t.key)
            btn:SetShown(show)
            if show then shown[#shown + 1] = btn end
        end
        UI:FlowBar(bar, shown, { gap = 4, rowGap = 4, rowH = 28 })
    end

    -- The Recruiting sub-tab (#373, "panel with preview"): a status strip, the ad beside the chat line it
    -- makes, the channels under both, then Welcome, Beacon and, where its module runs, Join
    -- requests, each a section that opens in place. Opened, it is taller than the window, so it builds
    -- into a scroll frame.
    --
    -- CreateScrollFrame does NOT anchor the frame it returns: without these points the content clips to
    -- 0x0 and the whole panel renders blank, with no Lua error to explain it. Its first line sits UI.GAP
    -- under the bar and its right edge is the bar's: the scroll bar sits there, and the child stops
    -- UI.SCROLL_GUTTER short of it (#371).
    local GAP = UI.GAP
    local WHITE = "Interface\\Buttons\\WHITE8x8"
    local recruitScroll, recruitContent =
        UI:CreateScrollFrame(recruitingSub, "GuildOSRecruitScroll" .. uid)
    recruitScroll:SetPoint("TOPLEFT", 0, -GAP)
    recruitScroll:SetPoint("BOTTOMRIGHT", 0, 0)
    recruitContent:SetSize(1, 1)
    local R = GuildOS.Recruitment

    -- The tab is laid out by relayout() at the width the last layout had (nil until the first one): a
    -- width read while the tab is hidden is 0 (#371). Forward, as the controls built below call them.
    local layoutW
    local relayout, resetCursors

    -- Widgets whose width has to follow the panel instead of a constant. `left` is the widget's x
    -- inset, `reserve` the room to leave on the right (an attached Save button, say).
    local flex = {}
    local function flexWidth(widget, left, reserve)
        local entry = { widget = widget, left = left, reserve = reserve or 0 }
        flex[#flex + 1] = entry
        return entry
    end

    -- One label column for the whole form (#371): every row label at x = 0, flush with the bar, and
    -- every control where the widest label in this client's language ends, never before x = 110, the
    -- column the form always had (#265: a fixed column put "Membres qui aident :" over its own button).
    -- The interval's label sits in the strip and the message's over its field now (#373).
    local measure = UI:CreateText(recruitContent, "", 11, 1, 1, 1)
    local function textWidth(text)
        measure:SetText(text)
        return measure:GetStringWidth() or 0
    end
    local labelWidths = {}
    for _, text in ipairs({ L["Status:"], L["Who posts the ad:"], L["Channels:"], L["Other channel:"],
        L["Keyword:"], L["Min level:"], L["Classes:"], L["Not confirmed:"], L["Auto-Welcome:"], L["Discord:"],
        L["Welcome Msg:"] }) do
        labelWidths[#labelWidths + 1] = textWidth(text)
    end
    local COL = UI.LabelColumn(labelWidths, 0, 12, 110)
    local SIDE = COL + 160               -- a button beside a status line
    local ROW_H = 22                     -- every control of the form
    local ROW = ROW_H + 6                -- from one row to the next
    local CHIP_W, CHIP_STEP, CHIP_ROW = 130, 136, 26  -- a chip, from it to the next one along, and to the next row
    local NOTE_H = 16                    -- a note's line under the control it explains
    -- #373: the strip's inner margin; the ad's field, three lines of Sans 12; the width under which the
    -- preview goes below the ad; the gap between the two columns; a section's header row; and how near
    -- the game's 255 bytes the count turns warn.
    -- AREA_H: five lines, so a full 255-byte ad fits the field (it clips, it does not scroll).
    local STRIP_PAD, AREA_H, TWO_COLS_MIN, AD_GAP, HEAD_H, COUNT_WARN = GAP, 72, 520, 16, 28, 230

    -- The words the tab always showed, in the identity's ok and danger rather than the colour codes
    -- their keys carry (#373), so no string is added.
    local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local ON, OFF = plain(L["|cff4CFF4CON|r"]), plain(L["|cffFF4444OFF|r"])
    local function paint(fs, text, col)
        fs:SetText(text)
        fs:SetTextColor(col.r, col.g, col.b)
    end
    local function paintOnOff(fs, on) paint(fs, on and ON or OFF, on and C.ok or C.danger) end
    local function hex(c)
        return string.format("%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5),
            math.floor(c.b * 255 + 0.5))
    end
    -- The strip's status: its dot, 6px, and the wider of the two words, so ON and OFF never move it.
    local stateW = 8 + 6 + math.ceil(math.max(textWidth(ON), textWidth(OFF)))
    measure:Hide()

    -- Placing: by the top-left corner, and a row label level with its row's control.
    local function at(region, host, x, y)
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", host, "TOPLEFT", x, y)
    end
    local function labelAt(label, host, y)
        label:ClearAllPoints()
        label:SetPoint("LEFT", host, "TOPLEFT", 0, y - ROW_H / 2)
    end

    -- A row label: the form's one column, in the text colour, level with its row's control (#371).
    local function RowLabel(host, text, y)
        local label = UI:CreateText(host, text, 11, C.text.r, C.text.g, C.text.b)
        labelAt(label, host, y)
        return label
    end

    -- A note under the thing it explains, left-aligned with it (#371). It wraps at the width it follows,
    -- and what comes under it moves down with it (#373).
    local function Note(host, text, x, y)
        local note = UI:CreateText(host, text, 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        note:SetPoint("TOPLEFT", x, y)
        note:SetJustifyH("LEFT")
        flexWidth(note, x)
        return note
    end
    local function noteH(note) return math.max(NOTE_H, math.ceil(note:GetStringHeight() or 0) + 4) end

    -- A status word beside its row label, level with the row.
    local function StatusText(host, y)
        local fs = UI:CreateText(host, "", 11, C.text.r, C.text.g, C.text.b)
        fs:SetPoint("LEFT", host, "TOPLEFT", COL, y - ROW_H / 2)
        return fs
    end

    -- A run of chips from the label column, as many to a row as the width takes (at most `most`), so a
    -- narrow tab never runs them under the scroll bar (#373). Returns the height the run takes.
    local function chipsPerRow(w, most)
        return math.max(1, math.min(most, math.floor((w - COL + CHIP_STEP - CHIP_W) / CHIP_STEP)))
    end
    local function placeChips(btns, count, host, y, perRow)
        for i = 1, count do
            at(btns[i], host, COL + ((i - 1) % perRow) * CHIP_STEP, y - math.floor((i - 1) / perRow) * CHIP_ROW)
        end
        local rows = math.ceil(count / perRow)
        return rows > 0 and ((rows - 1) * CHIP_ROW + ROW_H) or 0
    end

    ----------------------------------------------------------------
    -- Status strip (#373): ON or OFF and its switch, the interval and Send now, on one panel. There is no
    -- "next post in": the module's ticker (C_Timer.NewTicker) keeps no time of its next popup, and the
    -- tab keeps no clock of its own.
    ----------------------------------------------------------------
    local strip = UI:CreatePanel(recruitContent, nil, recruitContent:GetFrameLevel() + 1)
    local stripState = CreateFrame("Frame", nil, strip)
    stripState:SetSize(stateW, ROW_H)
    local dot = stripState:CreateTexture(nil, "ARTWORK")
    dot:SetTexture(WHITE)
    dot:SetSize(8, 8)
    dot:SetPoint("LEFT", 0, 0)
    local statusText = UI:CreateText(stripState, "", 11, C.text.r, C.text.g, C.text.b)
    statusText:SetPoint("LEFT", dot, "RIGHT", 6, 0)

    local toggleBtn = UI:CreateButton(strip, L["Enable"], 80, ROW_H)

    -- Interval: the shared field (#371), with its label beside it in the strip.
    local stripInterval = CreateFrame("Frame", nil, strip)
    stripInterval:SetHeight(ROW_H)
    local intervalLabel = UI:CreateText(stripInterval, L["Post every (sec):"], 11, C.text.r, C.text.g, C.text.b)
    intervalLabel:SetPoint("LEFT", 0, 0)
    local intervalBox = UI:CreateInput(stripInterval, 60, ROW_H, { numeric = true, max = 5 })
    intervalBox:SetPoint("LEFT", intervalLabel, "RIGHT", 6, 0)
    local function commitInterval(box)
        local val = tonumber(box:GetText())
        if val and val >= 60 then
            GuildOS.db.recruitment.interval = val
            if GuildOS.Recruitment then GuildOS.Recruitment:MarkEdited() end
            GuildOS:Print(string.format(L["Interval set to %ds."], val))
        else
            box:SetText(tostring(GuildOS.db.recruitment.interval))
        end
    end
    UI:AttachSaveButton(intervalBox, commitInterval)

    -- Manual send button
    local sendNowBtn = UI:CreateButton(strip, L["Send Now"], 100, ROW_H)
    sendNowBtn:SetScript("OnClick", function()
        if GuildOS.Recruitment then
            GuildOS.Recruitment:DoSendRecruitmentMessage()
        end
    end)

    -- ON or OFF, the words the Welcome row and /outlawos recruit status use (#371), and the dot in the same
    -- colour (#373). The toggle says what a click does, with no red or green fill of its own.
    local function UpdateRecruitStatus()
        local on = GuildOS.db.recruitment.enabled and true or false
        paintOnOff(statusText, on)
        local c = on and C.ok or C.danger
        dot:SetVertexColor(c.r, c.g, c.b, 1)
        toggleBtn.label:SetText(on and L["Disable"] or L["Enable"])
    end

    toggleBtn:SetScript("OnClick", function()
        if GuildOS.Recruitment then
            GuildOS.Recruitment:Toggle()
            UpdateRecruitStatus()
            relayout()   -- "Désactiver" is wider than "Activer": the strip flows again
        end
    end)

    -- The strip's four groups along it, wrapping under one another when the tab is narrow.
    local function layoutStrip(w)
        stripInterval:SetWidth(math.ceil(intervalLabel:GetStringWidth() or 0) + 6 + intervalBox:GetWidth() + 6
            + intervalBox.saveButton:GetWidth())
        local items = { stripState, toggleBtn, stripInterval, sendNowBtn }
        local widths = {}
        for i, f in ipairs(items) do widths[i] = f:GetWidth() end
        local rows = UI:FlowRows(widths, w - 2 * STRIP_PAD, 12)
        for r, row in ipairs(rows) do
            local x = STRIP_PAD
            for _, i in ipairs(row) do
                at(items[i], strip, x, -STRIP_PAD - (r - 1) * ROW)
                x = x + widths[i] + 12
            end
        end
        return 2 * STRIP_PAD + #rows * ROW - (ROW - ROW_H)
    end

    -- What the interval does, under the strip: the click Blizzard requires is the popup it opens.
    local intervalNote = Note(recruitContent,
        L["Blizzard needs a click to post to channels, so a popup appears each interval."], 0, 0)

    -- When the ad last went out, under the note (EKO patch). Set on open and on each refresh.
    local function paintLastPosted()
        local last = GuildOS.db and GuildOS.db.recruitLastPosted
        local base = L["Blizzard needs a click to post to channels, so a popup appears each interval."]
        if last then
            intervalNote:SetText(base .. "\n" .. string.format(L["Last posted: %s"], date("%a %H:%M", last)))
        else
            intervalNote:SetText(base .. "\n" .. L["Last posted: none yet"])
        end
    end
    paintLastPosted()

    ----------------------------------------------------------------
    -- The ad and how it appears (#373): the message on the left, three lines tall, and on the right the
    -- line it makes in the first channel it goes to, cleaned as DoSendRecruitmentMessage cleans it, under
    -- this character's name, with its length against the game's 255.
    ----------------------------------------------------------------
    local adBlock = CreateFrame("Frame", nil, recruitContent)
    local adCap = UI:CreateHeaderText(adBlock, L["Message:"])
    local msgArea = UI:CreateTextArea(adBlock, 200, AREA_H, { max = 255 })
    local msgBox = msgArea.edit
    local function commitMsg(box)
        local txt = box:GetText()
        if txt and txt ~= "" then
            -- Same as the welcome's (#270): the game refuses the text, the ad never goes out.
            local problem = GuildOS.Recruitment.ChatTextProblem(txt)
            if problem then return GuildOS:Print(problem) end
            GuildOS.db.recruitment.message = txt
            if GuildOS.Recruitment then GuildOS.Recruitment:MarkEdited() end
            GuildOS:Print(L["Recruitment message updated."])
        end
    end
    -- Its Save under the field's right edge: the field is as wide as its column.
    UI:AttachSaveButton(msgBox, commitMsg, { parent = adBlock, point = { "TOPRIGHT", msgArea, "BOTTOMRIGHT", 0, -6 } })
    -- A chat message has one line (ChatTextProblem): Enter saves the ad, and a line break pasted into
    -- the field becomes a space, as the send's SanitizeUserText does, not glued words. Enter typed is
    -- one line break right before the cursor: it simply goes, so a word it lands in is not split (#373).
    msgBox:HookScript("OnTextChanged", function(self, typed)
        local t = self:GetText() or ""
        if not (typed and t:find("[\r\n]")) then return end
        local cur = self.GetCursorPosition and self:GetCursorPosition() or 0
        local _, breaks = t:gsub("[\r\n]", "")
        if breaks == 1 and cur > 0 and t:sub(cur, cur):find("[\r\n]") then
            self:SetText(t:sub(1, cur - 1) .. t:sub(cur + 1))
            self:SetCursorPosition(cur - 1)
        else
            self:SetText((t:gsub("[\r\n]+", " ")))
        end
    end)

    -- The ad checklist under the ad, and the week's numbers under the channels (#ops). Each is a note:
    -- its text is painted here, and the tab is laid out again when its height changes.
    local checkNote = Note(recruitContent, "", 0, 0)
    local lastCheckH = 0
    local function paintChecklist()
        local text = msgBox:GetText() or ""
        local lines = {}
        if text == "" then
            lines[1] = L["Ad check: write the ad to see the checklist."]
        else
            lines[1] = L["Ad check:"]
            for _, item in ipairs(GuildOS.Recruitment:AdChecklist(text)) do
                local col = item.ok and hex(C.ok) or hex(C.warn)
                lines[#lines + 1] = "|cff" .. col .. (item.ok and "+ " or "- ") .. item.label .. "|r"
            end
        end
        lines[#lines + 1] = L["Fill-ins, filled in when the ad goes out: {guild} {members} {online} {discord}"]
        checkNote:SetText(table.concat(lines, "\n"))
        local h = noteH(checkNote)
        if h ~= lastCheckH then lastCheckH = h; if relayout then relayout() end end
    end

    local statsNote = Note(recruitContent, "", 0, 0)
    local function paintStats()
        local s = GuildOS.Recruitment:Summary()
        local lines = { string.format(L["This week: %d posts, %d join requests, %d invited."], s.posts, s.requests, s.invited) }
        local chans = {}
        for ch, n in pairs(s.perChannel) do chans[#chans + 1] = string.format("%s %d", ch, n) end
        table.sort(chans)
        lines[#lines + 1] = L["Posts by channel this week:"] .. " " .. (#chans > 0 and table.concat(chans, ", ") or L["none"])
        if s.last then
            lines[#lines + 1] = string.format(L["Last post: %s, by %s"], date("%a %H:%M", s.last.at), s.last.by or "")
        else
            lines[#lines + 1] = L["No posts logged yet."]
        end
        lines[#lines + 1] = L["Joins are not counted by channel: WoW does not say which channel a player read the ad in."]
        statsNote:SetText(table.concat(lines, "\n"))
        if relayout then relayout() end   -- not yet declared on the first build
    end
    paintStats()

    local previewCap = UI:CreateHeaderText(adBlock, L["Preview"])
    local previewBox = UI:CreateDarkPanel(adBlock, nil, adBlock:GetFrameLevel() + 1)
    local previewText = UI:CreateText(previewBox, "", 12, C.text.r, C.text.g, C.text.b)
    previewText:SetPoint("TOPLEFT", 6, -6)
    previewText:SetJustifyH("LEFT")
    previewText:SetJustifyV("TOP")
    previewText:SetWordWrap(true)
    local countText = UI:CreateText(adBlock, "", 11, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    GuildOS:ApplyFont(countText, 11, "tableNum")
    countText:SetPoint("TOPRIGHT", previewBox, "BOTTOMRIGHT", 0, -4)

    -- The line as it goes out: the first saved channel this character is in (the send skips the others),
    -- labelled as chat labels it ("2. Trade - City"), this character's name as chat writes it
    -- (Compat.PlayerName: WoW: Forever's has the surname), and the text cleaned and cut as the send
    -- does, raid icons dropped where the channel hides them. Nil where the ad would go nowhere.
    local function previewLine(text)
        local name, num, label
        for _, ch in ipairs(GuildOS.db.recruitment.channels or {}) do
            local n = R:ChannelName(ch)
            local id, full = GetChannelName(n)
            if (tonumber(id) or 0) > 0 then name, num, label = n, tonumber(id), full; break end
        end
        if not name then return nil end
        local msg = GuildOS:SanitizeUserText(R:ExpandFields(text), R.MSG_MAX)
        if GuildOS.Compat.ChannelHidesRaidIcons(name, num) then msg = R:_StripRaidIcons(msg) end
        local where = string.format("[%d. %s]", num, type(label) == "string" and label ~= "" and label or name)
        return where .. " " .. (GuildOS.Compat.PlayerName() or "") .. ":", msg
    end
    local function previewHeight()
        return math.max(AREA_H, math.ceil(previewText:GetStringHeight() or 0) + 12)
    end
    local previewH = AREA_H
    local function updatePreview()
        local text = msgBox:GetText() or ""
        local head, msg = previewLine(text)
        local soft = "|cff" .. hex(C.textSoft)
        if head then
            previewText:SetText(soft .. head .. "|r " .. msg)
        else
            previewText:SetText(soft .. L["Join a channel to post the recruitment message."] .. "|r")
        end
        local n = #R:ExpandFields(text)
        countText:SetText(string.format("%d/%d", n, R.MSG_MAX))
        local col = (n > R.MSG_MAX and C.danger) or (n >= COUNT_WARN and C.warn) or C.textSoft
        countText:SetTextColor(col.r, col.g, col.b)
        -- A longer line wraps onto more lines: the preview grows, and everything under it moves.
        if previewHeight() ~= previewH then relayout() end
        paintChecklist()
    end
    msgBox:HookScript("OnTextChanged", function() updatePreview() end)

    local function layoutAd(w)
        local two = w >= TWO_COLS_MIN
        local colW = two and math.floor((w - AD_GAP) / 2) or w
        at(adCap, adBlock, 0, 0)
        at(msgArea, adBlock, 0, -18)
        msgArea:SetWidth(colW)
        local leftH = 18 + AREA_H + 6 + ROW_H
        local x, top = two and (colW + AD_GAP) or 0, two and 0 or -(leftH + GAP)
        at(previewCap, adBlock, x, top)
        previewText:SetWidth(colW - 12)
        previewH = previewHeight()
        at(previewBox, adBlock, x, top - 18)
        previewBox:SetSize(colW, previewH)
        local rightH = 18 + previewH + 4 + 14
        return two and math.max(leftH, rightH) or (leftH + GAP + rightH)
    end

    ----------------------------------------------------------------
    -- Under both: the channels, the channel of one's own, who helps, and the broadcast (#373).
    ----------------------------------------------------------------
    local chanBlock = CreateFrame("Frame", nil, recruitContent)
    local chanLabel = RowLabel(chanBlock, L["Channels:"], 0)
    -- As this client names them (issue #112): an English name is no channel on a French client.
    local CHAN_LIST = GuildOS.Recruitment:PresetChannels()
    local chanBtns = {}
    -- A channel it posts to is the selected chip (UI:SetSelected, #371), not a green fill.
    local function refreshChanBtns()
        local chs = GuildOS.db.recruitment.channels
        for _, b in ipairs(chanBtns) do
            UI:SetSelected(b, GuildOS.Recruitment:HasChannel(chs, b._ch))
        end
    end
    for i, ch in ipairs(CHAN_LIST) do
        local btn = UI:CreateButton(chanBlock, ch, CHIP_W, ROW_H)
        btn._ch = ch
        btn:SetScript("OnClick", function()
            local chs = GuildOS.db.recruitment.channels
            if not GuildOS.Recruitment:RemoveChannel(chs, ch) then GuildOS.Recruitment:AddChannel(chs, ch) end
            refreshChanBtns()
            updatePreview()   -- the first channel may be another now
        end)
        chanBtns[i] = btn
    end

    -- Channels beyond the three presets (issue #59): one box adds, a chip per channel removes.
    local otherLabel = RowLabel(chanBlock, L["Other channel:"], 0)
    local chanBox = UI:CreateInput(chanBlock, 130, ROW_H, { max = 31 })
    local CUSTOM_MAX, CUSTOM_PER_ROW = 6, 3
    local customBtns = {}
    local customMore = UI:CreateText(chanBlock, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    local customShown, customOver = 0, false
    local chanHint
    local function isPreset(name)
        return GuildOS.Recruitment:HasChannel(CHAN_LIST, name)
    end
    local function refreshCustomChans()
        local shown = 0
        for _, ch in ipairs(GuildOS.db.recruitment.channels) do
            if not isPreset(ch) and shown < CUSTOM_MAX then
                shown = shown + 1
                local b = customBtns[shown]
                b._ch = ch
                UI:SetChipText(b, ch, CHIP_W)
                b:Show()
            end
        end
        for i = shown + 1, CUSTOM_MAX do customBtns[i]:Hide() end
        local custom = 0
        for _, ch in ipairs(GuildOS.db.recruitment.channels) do
            if not isPreset(ch) then custom = custom + 1 end
        end
        customMore:SetText(custom > CUSTOM_MAX and string.format(L["+%d more (/outlawos recruit channel list)"], custom - CUSTOM_MAX) or "")
        -- "Click a channel below" only with a channel below (#265).
        if chanHint then chanHint:SetShown(shown > 0) end
        -- The rows under the chips sit under the ones shown (#265), laid out again (#373).
        customShown, customOver = shown, custom > CUSTOM_MAX
        relayout()
    end
    UI:AttachSaveButton(chanBox, function(box)
        if GuildOS.Recruitment:AddChannel(GuildOS.db.recruitment.channels, box:GetText()) then
            box:SetText("")
            refreshCustomChans()
            refreshChanBtns()
            updatePreview()
        elseif strtrim(box:GetText()) ~= "" then
            GuildOS:Print(L["Already posting to: |cffFFFFFF"] .. strtrim(box:GetText()) .. "|r")
        end
    end, { text = L["Add"] })
    -- Under the box, over the chips it explains, left-aligned with them (#371).
    chanHint = UI:CreateText(chanBlock, L["Click a channel below to stop posting to it."], 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
    chanHint:Hide()
    -- A channel of one's own is on, so its chip is selected like an on preset's, and keeps its x:
    -- a click takes it off the list (#371).
    for i = 1, CUSTOM_MAX do
        local b = UI:CreateButton(chanBlock, "", CHIP_W, ROW_H)
        UI:SetSelected(b, true)
        b:SetScript("OnClick", function(self)
            GuildOS.Recruitment:RemoveChannel(GuildOS.db.recruitment.channels, self._ch)
            refreshCustomChans()
            refreshChanBtns()
            updatePreview()
        end)
        b:Hide()
        customBtns[i] = b
    end

    -- Who posts the guild's message: fixed in the addon (Recruitment.POST_RANKS), so it is text, not a
    -- button anyone can click.
    local rankLabel = RowLabel(chanBlock, L["Who posts the ad:"], 0)
    local rankBtn = UI:CreateText(chanBlock, "", 11, C.text.r, C.text.g, C.text.b)
    rankBtn:SetText(table.concat((GuildOS.Recruitment and GuildOS.Recruitment.POST_RANKS) or {}, ", "))

    -- Broadcast button, under the settings it sends
    local broadcastBtn = UI:CreateButton(chanBlock, L["Broadcast to Members"], 180, 24)
    broadcastBtn:SetScript("OnClick", function()
        if GuildOS.Recruitment then GuildOS.Recruitment:BroadcastStatus() end
    end)

    local function layoutChan(w)
        local y = 0
        labelAt(chanLabel, chanBlock, y)
        y = y - placeChips(chanBtns, #chanBtns, chanBlock, y, chipsPerRow(w, 4)) - 6
        labelAt(otherLabel, chanBlock, y)
        at(chanBox, chanBlock, COL, y)
        y = y - ROW_H
        at(chanHint, chanBlock, COL, y - 4)
        if customShown > 0 then
            y = y - 4 - NOTE_H
            y = y - placeChips(customBtns, customShown, chanBlock, y, chipsPerRow(w, CUSTOM_PER_ROW))
        end
        at(customMore, chanBlock, COL, y - 4)
        if customOver then y = y - 4 - NOTE_H end
        y = y - 6
        labelAt(rankLabel, chanBlock, y)
        at(rankBtn, chanBlock, COL, y)
        y = y - ROW
        at(broadcastBtn, chanBlock, COL, y)
        return -(y - 24)
    end

    ----------------------------------------------------------------
    -- Sections that open and close in place (#373), shut until opened and only for the session
    -- (recruitingOpen): a header row with a caret and the title on the left and the section's status on
    -- the right, over a 1px rule. Opening one lays the tab out again below it.
    ----------------------------------------------------------------
    local sections = {}
    local function Section(key, title)
        local head = CreateFrame("Button", nil, recruitContent)
        head:SetHeight(HEAD_H)
        local rule = UI:CreateSeparator(head)
        rule:SetPoint("TOPLEFT", 0, 0)
        rule:SetPoint("TOPRIGHT", 0, 0)
        -- The caret in solid pixels, pointing right shut and down open, as the dropdown draws its arrow:
        -- no glyph a font may lack (IBM Plex Mono has no triangles, and the Forever style takes the game's font).
        local shut, open = {}, {}
        for i, len in ipairs({ 7, 5, 3, 1 }) do
            local t = head:CreateTexture(nil, "OVERLAY")
            t:SetTexture(WHITE)
            t:SetHeight(len)
            UI:Hairline(t, "Width")
            t:SetPoint("LEFT", head, "LEFT", i + 1, 0)
            shut[i] = t
            local d = head:CreateTexture(nil, "OVERLAY")
            d:SetTexture(WHITE)
            d:SetWidth(len)
            UI:Hairline(d)
            d:SetPoint("LEFT", head, "LEFT", (7 - len) / 2, 2 - i)
            open[i] = d
        end
        local status = UI:CreateText(head, "", 11, C.text.r, C.text.g, C.text.b)
        status:SetPoint("RIGHT", head, "RIGHT", 0, 0)
        local titleText = UI:CreateSectionTitle(head, title, true)
        titleText:SetPoint("LEFT", head, "LEFT", 16, 0)
        titleText:SetPoint("RIGHT", status, "LEFT", -GAP, 0)
        titleText:SetWordWrap(false)
        local sec = { key = key, head = head, body = CreateFrame("Frame", nil, recruitContent), status = status,
                      title = titleText }
        -- In `col`, or the colour it had: hovered, it stays lit through the layout its click starts.
        function sec.paintCaret(col)
            col = col or sec.caretCol or C.label
            sec.caretCol = col
            local isOpen = recruitingOpen[key] and true or false
            for i = 1, #shut do
                shut[i]:SetShown(not isOpen)
                open[i]:SetShown(isOpen)
                shut[i]:SetVertexColor(col.r, col.g, col.b, 1)
                open[i]:SetVertexColor(col.r, col.g, col.b, 1)
            end
        end
        head:SetScript("OnEnter", function() sec.paintCaret(C.text) end)
        head:SetScript("OnLeave", function() sec.paintCaret(C.label) end)
        head:SetScript("OnClick", function()
            recruitingOpen[key] = not recruitingOpen[key] or nil
            sec.paintCaret(C.text)
            relayout()
            resetCursors()   -- its boxes were filled while it was shut (#158)
        end)
        sec.paintCaret(C.label)
        sections[#sections + 1] = sec
        return sec
    end

    ----------------------------------------------------------------
    -- Welcome Message Section
    ----------------------------------------------------------------
    local welcomeSec = Section("welcome", L["Welcome Message (New Members)"])
    local wb = welcomeSec.body

    -- Welcome status + toggle
    RowLabel(wb, L["Auto-Welcome:"], 0)
    local welcomeStatusText = StatusText(wb, 0)
    local welcomeToggle = UI:CreateButton(wb, L["Enable"], 80, ROW_H)
    welcomeToggle:SetPoint("TOPLEFT", SIDE, 0)

    -- ON or OFF, here and on the section's header; the toggle says what a click does, with no red or
    -- green fill of its own (#371).
    local function UpdateWelcomeStatus()
        local on = GuildOS.db.recruitment.welcomeEnabled and true or false
        paintOnOff(welcomeStatusText, on)
        paintOnOff(welcomeSec.status, on)
        welcomeToggle.label:SetText(on and L["Disable"] or L["Enable"])
    end

    welcomeToggle:SetScript("OnClick", function()
        GuildOS.db.recruitment.welcomeEnabled = not GuildOS.db.recruitment.welcomeEnabled
        UpdateWelcomeStatus()
        local state = GuildOS.db.recruitment.welcomeEnabled and L["enabled"] or L["disabled"]
        GuildOS:Print(string.format(L["Welcome message %s."], state))
    end)

    -- Discord link
    RowLabel(wb, L["Discord:"], -ROW)
    local discordBox = UI:CreateInput(wb, 200, ROW_H, { max = 100 })
    local discordFlex = flexWidth(discordBox, COL, 66)
    discordBox:SetPoint("TOPLEFT", COL, -ROW)
    local function commitDiscord(box)
        local txt = box:GetText()
        if txt and txt ~= "" then
            GuildOS.db.recruitment.discord = txt
            if GuildOS.Recruitment then GuildOS.Recruitment:MarkEdited() end
            GuildOS:Print(L["Discord link updated."])
        end
    end
    UI:AttachSaveButton(discordBox, commitDiscord)
    discordFlex.reserve = UI.ReserveFor(discordBox.saveButton, 6)

    -- Welcome message: in the label column, on one line, as the game sends it (#371).
    RowLabel(wb, L["Welcome Msg:"], -2 * ROW)
    local welcomeBox = UI:CreateInput(wb, 200, ROW_H, { max = 255 })
    local welcomeFlex = flexWidth(welcomeBox, COL, 66)
    welcomeBox:SetPoint("TOPLEFT", COL, -2 * ROW)
    local function commitWelcome(box)
        local txt = box:GetText()
        if txt and txt ~= "" then
            -- A text the game would refuse is not kept: the welcome would just never come (#270).
            local problem = GuildOS.Recruitment.ChatTextProblem(txt)
            if problem then return GuildOS:Print(problem) end
            GuildOS.db.recruitment.welcomeMessage = txt
            GuildOS:Print(L["Welcome message updated."])
        end
    end
    UI:AttachSaveButton(welcomeBox, commitWelcome)
    welcomeFlex.reserve = UI.ReserveFor(welcomeBox.saveButton, 6)
    -- The Discord and OutlawOS info message: one in-game line (255 or less) to paste or whisper to a recruit.
    RowLabel(wb, L["Info Msg:"], -3 * ROW)
    local infoBtn = UI:CreateButton(wb, L["Copy Discord + OutlawOS message"], 240, ROW_H)
    infoBtn:SetPoint("TOPLEFT", COL, -3 * ROW)
    infoBtn:SetScript("OnClick", function()
        local msg = GuildOS.Recruitment and GuildOS.Recruitment:InfoMessage()
        if not msg then return GuildOS:Print(L["Set the Discord link first."]) end
        GuildOS:ShowExportPopup(L["Discord and OutlawOS info"], msg, 120)
    end)
    welcomeSec.layout = function() return 3 * ROW + ROW_H end

    ----------------------------------------------------------------
    -- Recruitment Beacon (Chehul mesh): realm/city-wide ad, officer-only
    ----------------------------------------------------------------
    local beaconSec = Section("beacon", L["Recruitment Beacon (mesh)"])
    local bb = beaconSec.body
    RowLabel(bb, L["Status:"], 0)
    local beaconStatus = StatusText(bb, 0)
    local editBeaconBtn = UI:CreateButton(bb, L["Edit Beacon"], 130, ROW_H)
    editBeaconBtn:SetPoint("TOPLEFT", SIDE, 0)
    editBeaconBtn:SetScript("OnClick", function()
        if GuildOS.ShowRecruitBeacon then GuildOS:ShowRecruitBeacon() end
    end)
    local BROADCASTING, BEACON_OFF = plain(L["|cff4CFF4CBroadcasting|r"]), plain(L["|cff888888Off|r"])
    local function UpdateBeaconStatus()
        local ad = GuildOS.RecruitBeacon and GuildOS.RecruitBeacon:GetAd()
        local on = ad and ad.enabled
        for _, fs in ipairs({ beaconStatus, beaconSec.status }) do
            paint(fs, on and BROADCASTING or BEACON_OFF, on and C.ok or C.textSoft)
        end
    end
    UpdateBeaconStatus()
    local beaconNote = Note(bb, L["Lives in the mesh and keeps circulating even when you're offline."], COL, -(ROW_H + 4))
    beaconSec.layout = function() return ROW_H + 4 + noteH(beaconNote) end

    ----------------------------------------------------------------
    -- Commonly asked questions: the answers recruits ask for most, each in a box to select and copy from.
    -- A box takes a click (or its Select button) and highlights its whole answer, ready for Ctrl+C.
    -- Shut until opened, like the other sections.
    ----------------------------------------------------------------
    local FAQ = {
        { q = "What is OutlawOS?",
          a = "OutlawOS is a free addon from CurseForge that our guild uses for events, raids, recruiting & our own group finder. Add the OutlawOS Unbroken plugin for the guild Marketplace & crafting orders. Optional, but it keeps you in the loop." },
        { q = "Is OutlawOS required?",
          a = "Not required at all! You can join and play without it. It just makes it easier to sign up for events and stay connected. Grab it whenever you're ready." },
        { q = "I'm casual, is that okay?",
          a = "Totally cool! We're a casual guild at heart. No rush, play at your own pace. We just ask that you're 21+ and friendly." },
        { q = "Do you raid or do BGs?",
          a = "Yes! Raids open Dec 9 and we pick Raid Leaders Dec 1. BGs are welcome too, and our Event Organizers may run PvP nights. We're casual at heart, so no pressure." },
        { q = "I'm already in a guild, how do I leave?",
          a = "Easy! Just type /gquit in chat and it'll remove you from your current guild. Let me know once you're out and I'll send the invite right away!" },
        { q = "I'll be away for a while",
          a = "Thanks for the heads up! You're all set. FYI, starting Jan 1st we'll remove members inactive 30+ days without notice, so letting us know like you did keeps your spot safe!" },
        { q = "What is Renown?",
          a = "It's our guild's level in OutlawOS! Dungeon firsts, level 60s, crafting milestones & raid kills earn guild achievements that raise it. Every 5 levels we unlock a new insignia & title. Press J in OutlawOS or check guildos.me to see them all!" },
        { q = "What time zone is the guild?",
          a = "Fair heads up, it's way past our peak hours (about 1-11 PM EST) so you've caught our graveyard shift and chat's quieter right now. Don't let that scare you off though, we've got night owls too! Want an invite?" },
        { q = "Do you have raid times?",
          a = "Not yet! Raids open Dec 9, and we pick Raid Leaders Dec 1, then set raid nights with a poll. Tanks & healers especially welcome, there's a spot for you! Want an invite?" },
    }
    local faqSec = Section("faq", L["Commonly Asked Questions"])
    local fb = faqSec.body
    local faqNote = Note(fb, L["Ready-made answers for recruits. Select one, then press Ctrl+C to copy it."], 0, 0)
    local faqItems, faqBoxes = {}, {}
    for i, item in ipairs(FAQ) do
        local qFS = UI:CreateText(fb, item.q, 11, C.text.r, C.text.g, C.text.b)
        local selBtn = UI:CreateButton(fb, L["Select"], 80, 18)
        local area = UI:CreateTextArea(fb, 200, 40, { max = 1000 })
        local edit = area.edit
        edit:SetText(item.a)
        -- Read-only in effect: a key that would change the answer puts it back, selected.
        edit:HookScript("OnTextChanged", function(self, userInput)
            if userInput then self:SetText(item.a); self:HighlightText() end
        end)
        edit:HookScript("OnEditFocusGained", function(self) self:HighlightText() end)
        local function selectAnswer()
            edit:SetFocus()
            edit:HighlightText()
            GuildOS:Print(L["Answer selected: press Ctrl+C to copy"])
        end
        selBtn:SetScript("OnClick", selectAnswer)
        faqBoxes[#faqBoxes + 1] = edit
        faqItems[i] = { q = qFS, btn = selBtn, area = area, text = item.a }
    end
    faqSec.layout = function(w)
        local y = -(noteH(faqNote) + 8)
        -- About how many characters a line of the box holds at this width (Sans 12, inset 6px a side).
        local perLine = math.max(30, math.floor((w - 24) / 6.4))
        for _, it in ipairs(faqItems) do
            it.q:ClearAllPoints()
            it.q:SetPoint("TOPLEFT", fb, "TOPLEFT", 0, y)
            it.btn:ClearAllPoints()
            it.btn:SetPoint("TOPRIGHT", fb, "TOPRIGHT", 0, y + 2)
            local lines = math.max(1, math.ceil(#it.text / perLine))
            local h = 10 + lines * 15
            it.area:ClearAllPoints()
            it.area:SetPoint("TOPLEFT", fb, "TOPLEFT", 0, y - 22)
            it.area:SetPoint("TOPRIGHT", fb, "TOPRIGHT", 0, y - 22)
            it.area:SetHeight(h)
            y = y - 22 - h - 12
        end
        return -y
    end

    ----------------------------------------------------------------
    -- Recruit info: the guild's own words for recruits, below the questions. An officer of the right rank
    -- edits a block live and every OutlawOS user gets the edit (Modules/RecruitInfo.lua has the rules).
    -- The roles, the events and the links come from the addon's own data.
    ----------------------------------------------------------------
    local RI = GuildOS.RecruitInfo
    local infoSec = Section("info", L["Recruit info"])
    local ib = infoSec.body
    local infoNote = Note(ib, L["The guild's own words for recruits. Blocks you may edit have an Edit button; everyone sees the same text."], 0, 0)
    local infoBlocks = {}

    -- The popup that edits one block: its text in a box, saved to every OutlawOS user through RI:Save.
    local editFrame, editTitle, editArea, editBlock
    local function buildInfoEdit()
        local f = CreateFrame("Frame", "GuildOSRecruitInfoEdit", UIParent, "BackdropTemplate")
        f:SetSize(420, 250)
        f:SetPoint("CENTER")
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = UI:Edge(f) })
        f:SetBackdropColor(GuildOS.Colors.bg.r, GuildOS.Colors.bg.g, GuildOS.Colors.bg.b, 0.98)
        f:SetBackdropBorderColor(C.border.r, C.border.g, C.border.b, C.border.a)
        UI:StylePopup(f)
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        table.insert(UISpecialFrames, "GuildOSRecruitInfoEdit")

        editTitle = UI:CreateTitle(f, "", 14)
        editTitle:SetPoint("TOPLEFT", 14, -12)
        local close = UI:CreateCloseButton(f)
        close:SetPoint("TOPRIGHT", -6, -6)
        close:SetScript("OnClick", function() f:Hide() end)

        editArea = UI:CreateTextArea(f, 392, 150, { max = 1000 })
        editArea:SetPoint("TOPLEFT", 14, -40)
        local save = UI:CreateButton(f, L["Save"], 90, 24)
        save:SetPoint("BOTTOMRIGHT", -14, 14)
        save:SetScript("OnClick", function()
            if not editBlock then return end
            if RI:Save(editBlock.key, editArea.edit:GetText()) then
                f:Hide()
            else
                GuildOS:Print(L["You may not edit this block."])
            end
        end)
        local cancel = UI:CreateButton(f, L["Cancel"], 90, 24)
        cancel:SetPoint("RIGHT", save, "LEFT", -8, 0)
        cancel:SetScript("OnClick", function() f:Hide() end)
        f:Hide()
        return f
    end
    local function openInfoEdit(b)
        if not editFrame then editFrame = buildInfoEdit() end
        editBlock = b
        editTitle:SetText(b.title:GetText() or "")
        editArea.edit:SetText(RI:Text(b.key))
        editFrame:Show()
        editFrame:Raise()
    end

    -- A block's text as it is now: the editable ones from what the officers wrote, the others from the addon.
    local function paintInfoBlock(b)
        local text, empty = "", nil
        if b.editable then
            text, empty = RI:Text(b.key), L["Nothing written yet."]
        elseif b.key == "roles" then
            text, empty = RI:NeedsText() or "", L["No roles listed in the ad right now."]
        elseif b.key == "events" then
            text, empty = table.concat(RI:EventsText(5), "\n"), L["No events on the calendar."]
        elseif b.key == "links" then
            local discord, site = RI:Links()
            text = (discord ~= "" and (L["Discord:"] .. " " .. discord .. "\n") or "") .. site
        end
        if text == "" and empty then
            b.body:SetText(empty)
            b.body:SetTextColor(C.textSoft.r, C.textSoft.g, C.textSoft.b)
        else
            b.body:SetText(text)
            b.body:SetTextColor(C.text.r, C.text.g, C.text.b)
        end
        if b.edit then b.edit:SetShown(RI:CanEdit(b.key)) end
        local by, at = nil, nil
        if b.editable then by, at = RI:Edited(b.key) end
        b.by:SetShown(by ~= nil)
        if by then
            b.by:SetText(string.format(L["Last edited by %s, %s"], by, GuildOS:LocalDate("%a %d %b %H:%M", at or 0)))
        end
    end

    local function infoBlock(key, title, editable)
        local b = { key = key, editable = editable and true or false }
        b.title = UI:CreateText(ib, title, 11, C.label.r, C.label.g, C.label.b)
        b.body = UI:CreateText(ib, "", 11, C.text.r, C.text.g, C.text.b)
        b.body:SetWordWrap(true)
        b.body:SetJustifyH("LEFT")
        b.by = UI:CreateText(ib, "", 10, C.textSoft.r, C.textSoft.g, C.textSoft.b)
        b.by:SetWordWrap(true)
        b.by:SetJustifyH("LEFT")
        if b.editable then
            b.edit = UI:CreateButton(ib, L["Edit"], 70, 18)
            b.edit:SetScript("OnClick", function() openInfoEdit(b) end)
        end
        infoBlocks[#infoBlocks + 1] = b
    end
    infoBlock("schedule",     L["Raid schedule"], true)
    infoBlock("expectations", L["What we expect"], true)
    infoBlock("ranks",        L["Ranks"], true)
    infoBlock("progress",     L["Content progress"], true)
    infoBlock("roles",        L["Roles we need"], false)
    infoBlock("events",       L["Upcoming events"], false)
    infoBlock("links",        L["Links"], false)

    infoSec.layout = function(w)
        local y = -(noteH(infoNote) + 8)
        for _, b in ipairs(infoBlocks) do
            paintInfoBlock(b)
            b.title:ClearAllPoints()
            b.title:SetPoint("TOPLEFT", ib, "TOPLEFT", 0, y)
            if b.edit then
                b.edit:ClearAllPoints()
                b.edit:SetPoint("TOPRIGHT", ib, "TOPRIGHT", 0, y + 2)
            end
            b.body:ClearAllPoints()
            b.body:SetPoint("TOPLEFT", ib, "TOPLEFT", 0, y - 18)
            b.body:SetWidth(w)
            local h = math.max(14, math.ceil(b.body:GetStringHeight() or 0))
            y = y - 18 - h - 4
            b.by:ClearAllPoints()
            b.by:SetPoint("TOPLEFT", ib, "TOPLEFT", 0, y)
            b.by:SetWidth(w)
            if b.by:IsShown() then y = y - math.max(14, math.ceil(b.by:GetStringHeight() or 0)) - 2 end
            y = y - 14
        end
        return -y
    end

    -- An edit from another officer, or this one's own save, repaints the tab.
    RI:Listen(function() if relayout then relayout() end end)

    ----------------------------------------------------------------
    -- Join requests: people with no guild who asked this one to take them
    ----------------------------------------------------------------
    -- Not where the module never starts (Anniversary): a section with nothing behind it.
    local UpdateRequestsStatus = function() end
    -- EKO patch: Join requests has its own sub-tab now, so no section here.
    if false then
        local reqSec = Section("requests", L["Join requests"])
        local qb = reqSec.body
        RowLabel(qb, L["Status:"], 0)
        local requestsStatus = StatusText(qb, 0)
        local requestsBtn = UI:CreateButton(qb, L["Open the list"], 130, ROW_H)
        requestsBtn:SetPoint("TOPLEFT", SIDE, 0)
        requestsBtn:SetScript("OnClick", function()
            if GuildOS.ShowJoinRequests then GuildOS:ShowJoinRequests() end
        end)
        local NONE = plain(L["|cff888888None|r"])
        UpdateRequestsStatus = function()
            -- A damaged row must not take the whole tab down with it.
            local ok, n = pcall(GuildOS.JoinRequests.OpenCount, GuildOS.JoinRequests)
            n = ok and n or 0
            for _, fs in ipairs({ requestsStatus, reqSec.status }) do
                if n > 0 then paint(fs, GuildOS:JoinRequestsOpenText(n), C.text) else paint(fs, NONE, C.textSoft) end
            end
        end
        UpdateRequestsStatus()
        local reqNote = Note(qb, L["Players who asked your guild to take them, from the game or from guildos.me."], COL, -(ROW_H + 4))
        reqSec.layout = function() return ROW_H + 4 + noteH(reqNote) end
    end

    ----------------------------------------------------------------
    -- The tab, top to bottom (#373), at the width the last layout had. The scroll child's height is set
    -- after every pass: it is what gives the scroll frame its range.
    ----------------------------------------------------------------
    relayout = function()
        local w = layoutW
        if not w then return end
        local y = 0
        local function place(f, h)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", recruitContent, "TOPLEFT", 0, y)
            f:SetPoint("TOPRIGHT", recruitContent, "TOPRIGHT", 0, y)
            f:SetHeight(h)
            y = y - h
        end
        place(strip, layoutStrip(w))
        y = y - 4
        at(intervalNote, recruitContent, 0, y)
        y = y - noteH(intervalNote) - GAP
        place(adBlock, layoutAd(w))
        y = y - GAP
        at(checkNote, recruitContent, 0, y)
        y = y - noteH(checkNote) - GAP
        place(chanBlock, layoutChan(w))
        y = y - GAP
        at(statsNote, recruitContent, 0, y)
        y = y - noteH(statsNote) - 2 * GAP
        for _, sec in ipairs(sections) do
            place(sec.head, HEAD_H)
            local isOpen = recruitingOpen[sec.key] and true or false
            sec.paintCaret()
            sec.body:SetShown(isOpen)
            if isOpen then
                y = y - 4
                place(sec.body, sec.layout(w))
                y = y - GAP
            end
        end
        recruitContent:SetHeight(math.max(1, -y + GAP))
    end

    -- The tab's OnShow fills every box before the tab is laid out, and an edit box filled before it is
    -- laid out shows nothing until its cursor moves (#158); a shut section's too, until it opens.
    local editBoxes = { intervalBox, msgBox, chanBox, discordBox, welcomeBox }
    for _, box in ipairs(faqBoxes) do editBoxes[#editBoxes + 1] = box end
    resetCursors = function()
        for _, box in ipairs(editBoxes) do
            if not box:HasFocus() then box:SetCursorPosition(0) end
        end
    end

    ----------------------------------------------------------------
    -- Refresh function for the "Recruiting" sub-tab. Registered into
    -- root.subPanels so selectSub() runs it whenever this sub-tab becomes
    -- active (and root's OnShow below re-runs it every time the officer
    -- opens the Recruitment tab), NOT wired to recruitingSub's own
    -- OnShow, which (being a child frame already left "shown") would
    -- never see a real hidden->shown transition on its own.
    ----------------------------------------------------------------
    local function recruitingRefresh()
        local s = GuildOS.db.recruitment
        intervalBox:SetText(tostring(s.interval or 120))
        refreshChanBtns()
        msgBox:SetText(s.message or "")
        discordBox:SetText(s.discord or "")
        welcomeBox:SetText(s.welcomeMessage or "")
        UpdateRecruitStatus()
        paintLastPosted()
        paintStats()
        paintChecklist()
        UpdateWelcomeStatus()
        UpdateInviteStatus()
        UpdateBeaconStatus()
        UpdateRequestsStatus()
        updatePreview()
        refreshCustomChans()   -- last: it lays the tab out again
    end
    root.subPanels.recruiting = { panel = recruitingSub, refresh = recruitingRefresh }

    root:SetScript("OnShow", function()
        layoutTabs()
        selectSub(root.activeSub or "recruiting")
    end)

    ----------------------------------------------------------------
    -- Layout: the sub-tab bar wraps, and the Recruiting tab follows the
    -- scroll content's width.
    ----------------------------------------------------------------
    UI:MakeResponsive(root, function(_, w, _)
        bar:SetWidth(math.max(180, w - 2 * BAR_INSET))
        layoutTabs()

        -- The scroll child is the sub-panel, as wide as the bar, less the scroll bar's gutter (#371): it
        -- was 10px wider than its scroll frame, so the Save buttons ran under the bar.
        local contentW = math.max(200, w - 2 * BAR_INSET - UI.SCROLL_GUTTER)
        layoutW = contentW
        recruitContent:SetWidth(contentW)
        for _, f in ipairs(flex) do
            f.widget:SetWidth(math.max(80, contentW - f.left - f.reserve))
        end
        relayout()
        resetCursors()
    end)
    ----------------------------------------------------------------
    -- The art version (OutlawOS look): a rail of three views (Recruit, People, Scanner). Recruit is
    -- one page of cards built here; People shows the Join requests, Trials and Unclaimed lists, each
    -- by its own builder; Scanner is the scanner as it is. The full Recruiting page above opens as a
    -- window for the parts the cards only point to (welcome text, questions, recruit info).
    ----------------------------------------------------------------
    if GuildOS.Art and GuildOS.Art.Active() and GuildOS.Art.SetSerif then
        local okArt, errArt = pcall(function()
        local Art = GuildOS.Art
        local K = { IVORY = { 0.93, 0.90, 0.83 }, GOLD = { 0.98, 0.80, 0.42 }, SOFT = { 0.66, 0.63, 0.57 },
            CREAM = { 0.98, 0.94, 0.85 }, HEAD = { 0.98, 0.86, 0.58 }, GREEN = { 0.37, 0.83, 0.37 }, RED = { 1, 0.42, 0.29 } }
        local A, H = {}, {}
        bar:Hide()
        local function T(par, size, col, kind, justify)
            local fs = par:CreateFontString(nil, "OVERLAY")
            if kind then Art.SetSerif(fs, size, "", kind) else Art.RefFont(fs, size) end
            if col then fs:SetTextColor(col[1], col[2], col[3]) end
            fs:SetJustifyH(justify or "LEFT"); fs:SetWordWrap(false)
            fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.9)
            return fs
        end
        local function tip(f, text)
            f:HookScript("OnEnter", function(self)
                local t = type(text) == "function" and text() or text
                if not t or t == "" then return end
                GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:ClearLines(); GameTooltip:AddLine(t, 1, 1, 1, true); GameTooltip:Show()
            end)
            f:HookScript("OnLeave", function() GameTooltip:Hide() end)
        end
        local function btn(par, w, h, face, label, size, icon)
            local b = CreateFrame("Button", nil, par); b:SetSize(w, h)
            b.face = b:CreateTexture(nil, "BACKGROUND"); b.face:SetTexture(Art.Tex(face)); b.face:SetAllPoints()
            local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 0.95, 0.8, 0.10); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
            b.label = T(b, size or 16, K.CREAM, nil, "CENTER")
            if icon then
                b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetTexture(icon); b.icon:SetSize(h - 16, h - 16); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                b.icon:SetPoint("LEFT", 14, 0); b.label:SetPoint("LEFT", b.icon, "RIGHT", 12, 0); b.label:SetJustifyH("LEFT")
            else b.label:SetPoint("CENTER") end
            b.label:SetText(label or "")
            function b:SetFace(t2) self.face:SetTexture(Art.Tex(t2)) end
            function b:Fit(minW) self:SetWidth(math.max(minW or 50, math.ceil(self.label:GetStringWidth() or 40) + 30 + (self.icon and (h - 2) or 0))) end
            return b
        end
        local function card(par, title)
            local c = Art.Ornate(par, 22)
            c.title = T(c, 26, K.HEAD, "serifBold"); c.title:SetPoint("TOPLEFT", 20, -16); c.title:SetText(title)
            return c
        end
        local function pill(par, onClick)
            local p = CreateFrame("Button", nil, par); p:SetSize(96, 32)
            p.bg = p:CreateTexture(nil, "BACKGROUND"); p.bg:SetAllPoints(); p.bg:SetTexture(Art.Tex("ld_btn_dark"))
            p.tint = p:CreateTexture(nil, "BORDER"); p.tint:SetPoint("TOPLEFT", 4, -4); p.tint:SetPoint("BOTTOMRIGHT", -4, 4)
            p.knob = p:CreateTexture(nil, "ARTWORK"); p.knob:SetSize(20, 20)
            p.knob:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask"); p.knob:SetVertexColor(0.95, 0.93, 0.86)
            p.t = T(p, 16, K.CREAM)
            function p:Paint(on)
                self.knob:ClearAllPoints(); self.t:ClearAllPoints()
                if on then
                    self.tint:SetColorTexture(0.18, 0.55, 0.20, 0.85)
                    self.knob:SetPoint("RIGHT", -10, 0); self.t:SetPoint("LEFT", 14, 0); self.t:SetText(L["ON"])
                else
                    self.tint:SetColorTexture(0.25, 0.25, 0.28, 0.85)
                    self.knob:SetPoint("LEFT", 10, 0); self.t:SetPoint("RIGHT", -14, 0); self.t:SetText(L["OFF"])
                end
            end
            p:SetScript("OnClick", onClick)
            return p
        end
        local function input(par, w, h, numeric, maxL)
            local f = CreateFrame("Frame", nil, par); f:SetSize(w, h)
            local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(Art.Tex("tv_input")); bg:SetAllPoints()
            local e = CreateFrame("EditBox", nil, f); e:SetAllPoints(); e:SetAutoFocus(false); e:SetTextInsets(10, 8, 0, 0)
            Art.RefFont(e, 16); e:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
            if numeric then e:SetNumeric(true) end
            e:SetMaxLetters(maxL or 60)
            e:SetScript("OnEscapePressed", e.ClearFocus)
            f.edit = e
            return f
        end
        local function hexOf(c) return string.format("%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end

        ------------------------------------------------------------ the rail and the views
        A.rail = Art.Ornate(root, 24)
        A.rail:SetPoint("TOPLEFT", 10, -8); A.rail:SetPoint("BOTTOMLEFT", 10, 10); A.rail:SetWidth(240)
        A.area = CreateFrame("Frame", nil, root)
        A.area:SetPoint("TOPLEFT", A.rail, "TOPRIGHT", 14, 0); A.area:SetPoint("BOTTOMRIGHT", -12, 10)
        A.rec = CreateFrame("Frame", nil, A.area); A.rec:SetAllPoints()
        A.ppl = CreateFrame("Frame", nil, A.area); A.ppl:SetAllPoints()
        A.views = { recruit = A.rec, people = A.ppl, scanner = scannerSub }
        local PLUS_KEYS = { "pipeline", "activity", "analytics", "templates", "alumni" }
        local PLUS_SET = {}
        for _, k in ipairs(PLUS_KEYS) do
            PLUS_SET[k] = true
            local fr = CreateFrame("Frame", nil, A.area); fr:SetAllPoints(); fr:Hide()
            A.views[k] = fr
        end
        A.viewBtns = {}
        A.view = "recruit"
        local VIEWS = { { "recruit", L["Recruit"], "Interface\\Icons\\INV_Misc_GroupNeedMore" },
            { "people", L["People"], "Interface\\Icons\\INV_Misc_GroupLooking" },
            { "scanner", L["Scanner"], "Interface\\Icons\\INV_Misc_Spyglass_03" },
            { "pipeline", "Pipeline", "Interface\\Icons\\INV_Misc_Map_01" },
            { "activity", "Activity", "Interface\\Icons\\INV_Scroll_02" },
            { "analytics", "Analytics", "Interface\\Icons\\INV_Misc_Book_09" },
            { "templates", "Templates", "Interface\\Icons\\INV_Letter_15" },
            { "alumni", "Alumni", "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01" } }
        for _, sp in ipairs({ scannerSub, requestsSub, trialsSub, claimSub }) do sp:ClearAllPoints() end
        scannerSub:SetParent(A.area); scannerSub:SetPoint("TOPLEFT", A.area, "TOPLEFT", 10, -10); scannerSub:SetPoint("BOTTOMRIGHT", A.area, "BOTTOMRIGHT", -10, 10)
        A.pplHost = CreateFrame("Frame", nil, A.ppl)
        A.pplHost:SetPoint("TOPLEFT", A.ppl, "TOPLEFT", 0, -58); A.pplHost:SetPoint("BOTTOMRIGHT", A.ppl, "BOTTOMRIGHT", 0, 0)
        for _, sp in ipairs({ requestsSub, trialsSub, claimSub }) do
            sp:SetParent(A.pplHost); sp:SetPoint("TOPLEFT", A.pplHost, "TOPLEFT", 0, 0); sp:SetPoint("BOTTOMRIGHT", A.pplHost, "BOTTOMRIGHT", 0, 0)
        end

        local function openSub(key)   -- build on first use, show it alone among the People lists, refresh it
            local info = root.subPanels[key]
            if not info then return end
            if info.build then
                local build = info.build; info.build = nil
                local ok, err = pcall(build, info.panel)
                if not ok then info.failed = true; GuildOS:RecordError("Recruitment " .. key .. ": " .. tostring(err)) end
            end
            for _, k in ipairs({ "requests", "trials", "claim" }) do
                local i2 = root.subPanels[k]
                if i2 and i2.panel then i2.panel:SetShown(k == key and not (info.failed)) end
            end
            if info.refresh then GuildOS:SafeCall(info.refresh) end
        end

        function H.setView(key)
            if key == "people" and not (subOffered("requests") or subOffered("trials") or subOffered("claim")) then key = "recruit" end
            if key == "scanner" and not root.subPanels.scanner.refresh and not GuildOS.RecruitScanner then key = "recruit" end
            A.view = key
            for k, f in pairs(A.views) do f:SetShown(k == key) end
            for k, b in pairs(A.viewBtns) do b:SetFace(k == key and "ld_btn_gold" or "ld_btn_dark") end
            if key == "scanner" and root.subPanels.scanner.refresh then GuildOS:SafeCall(root.subPanels.scanner.refresh) end
            if key == "people" then H.showPeople() end
            if key == "recruit" then H.Draw() end
        end
        for i, v in ipairs(VIEWS) do
            local b = btn(A.rail, 216, 54, "ld_btn_dark", v[2], 22, v[3])
            b:SetPoint("TOPLEFT", 12, -14 - (i - 1) * 62)
            b:SetScript("OnClick", function() if v[1] == "people" then A.pplKey = nil end; H.setView(v[1]) end)
            A.viewBtns[v[1]] = b
        end

        ------------------------------------------------------------ People: one dashboard (EKO)
        -- The three lists on one page: the newest Join Request as a card, the Trials, the Unclaimed
        -- Recruits and the Recruitment Rules. "View All" opens the full list the old tab showed, with a
        -- Back button. The lists themselves (requests, trials, claim) are the same builders as before.
        K.INK = { 0.22, 0.13, 0.06 }; K.INKSOFT = { 0.36, 0.25, 0.14 }
        local PEOPLE_KEYS = { "requests", "trials", "claim" }
        local RULES_DEFAULT = "Be active in game and in our Discord, install OutlawOS, and meet our values.\nQuestions? Contact an Officer."
        A.dash = CreateFrame("Frame", nil, A.ppl)
        A.dash:SetPoint("TOPLEFT", A.ppl, "TOPLEFT", 0, -46); A.dash:SetPoint("BOTTOMRIGHT", A.ppl, "BOTTOMRIGHT", 0, 0)
        A.chips = CreateFrame("Frame", nil, A.ppl)
        A.chips:SetPoint("TOPLEFT", A.ppl, "TOPLEFT", 0, -2); A.chips:SetPoint("TOPRIGHT", A.ppl, "TOPRIGHT", 0, -2); A.chips:SetHeight(38)
        local D = { jrIdx = 1 }
        -- What waits, in one strip: each count is a way into it (21).
        D.chips = {}
        local CHIP_DEFS = {
            { "requests", "Requests", function() A.pplKey = "requests"; H.setView("people") end, "Join requests waiting for an answer" },
            { "ready", "Ready to decide", function() D.SetTrialFilter("ready") end, "Trials whose time is up" },
            { "ending", "Ending soon", function() D.SetTrialFilter("ending") end, "Trials ending within two days" },
            { "unclaimed", "Unclaimed", function() A.pplKey = "claim"; H.setView("people") end, "Recruits nobody has claimed" },
            { "prospects", "Prospects", function() H.setView("pipeline") end, "People you are tracking in the Pipeline" },
        }
        for _, def in ipairs(CHIP_DEFS) do
            local b = btn(A.chips, 140, 32, "ld_btn_dark", def[2], 15)
            b:SetScript("OnClick", def[3]); tip(b, def[4])
            D.chips[def[1]] = b
        end
        function D.PaintChips()
            local rpm = GuildOS.RecruitPlus
            if not rpm then A.chips:Hide(); return end
            local c = rpm:Counts()
            local prev
            for _, def in ipairs(CHIP_DEFS) do
                local k = def[1]
                local b = D.chips[k]
                local show = (k == "requests" and subOffered("requests")) or ((k == "ready" or k == "ending") and subOffered("trials"))
                    or (k == "unclaimed" and subOffered("claim")) or k == "prospects"
                b:SetShown(show)
                if show then
                    local n = c[k] or 0
                    b.label:SetText(def[2] .. "  " .. n); b:Fit(110)
                    if n > 0 and k ~= "prospects" then b.face:SetVertexColor(1, 0.92, 0.62) else b.face:SetVertexColor(0.75, 0.75, 0.75) end
                    b:ClearAllPoints()
                    if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0) else b:SetPoint("LEFT", A.chips, "LEFT", 0, 0) end
                    prev = b
                end
            end
        end
        local function fmtDate(ts) return ts and ts > 0 and date("%b %d", ts) or "-" end
        local function classIcon(par, size)
            local t = par:CreateTexture(nil, "ARTWORK"); t:SetSize(size, size)
            function t:Set(class)
                local co = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
                if co then
                    self:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
                    self:SetTexCoord(co[1], co[2], co[3], co[4])
                else
                    self:SetTexture(Art.Tex("icon_members")); self:SetTexCoord(0, 1, 0, 1)
                end
            end
            return t
        end
        local function lastText(m)
            if not m then return "-", K.SOFT end
            if m.online then return "online", K.GREEN end
            local h = m.hoursOff or 0
            if h < 1 then return "<1h", K.SOFT end
            if h < 48 then return math.floor(h) .. "h", K.SOFT end
            return math.floor(h / 24) .. "d", h >= 72 and K.RED or K.SOFT
        end
        local function headerBtn(par, text, onClick)
            local b = CreateFrame("Button", nil, par)
            b.t = T(b, 17, K.CREAM, nil, "RIGHT"); b.t:SetPoint("RIGHT", -2, 0); b.t:SetText(text .. "  >")
            b:SetSize(math.ceil(b.t:GetStringWidth() or 80) + 14, 26)
            b:SetScript("OnEnter", function() b.t:SetTextColor(K.GOLD[1], K.GOLD[2], K.GOLD[3]) end)
            b:SetScript("OnLeave", function() b.t:SetTextColor(K.CREAM[1], K.CREAM[2], K.CREAM[3]) end)
            b:SetScript("OnClick", onClick)
            return b
        end
        -- A card: the ornate frame, an icon, the title and a View All on the right.
        local function dcard(par, key, title, iconName)
            local c = Art.Ornate(par, 22)
            c.ico = c:CreateTexture(nil, "OVERLAY"); c.ico:SetTexture(Art.Tex(iconName)); c.ico:SetSize(34, 34); c.ico:SetPoint("TOPLEFT", 16, -12)
            c.title = T(c, 26, K.HEAD, "serifBold"); c.title:SetPoint("LEFT", c.ico, "RIGHT", 10, 0); c.title:SetText(title)
            if key then
                c.viewAll = headerBtn(c, L["View All"], function() A.pplKey = key; H.setView("people") end)
                c.viewAll:SetPoint("TOPRIGHT", -14, -16)
            end
            return c
        end
        local function parchment(par)
            local f = CreateFrame("Frame", nil, par)
            local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(Art.Tex("parchment_aged")); bg:SetAllPoints()
            local edge = f:CreateTexture(nil, "BORDER"); edge:SetColorTexture(0.45, 0.30, 0.12, 0.85)
            edge:SetPoint("TOPLEFT", -1, 1); edge:SetPoint("BOTTOMRIGHT", 1, -1)
            edge:SetDrawLayer("BACKGROUND", -1)
            return f
        end
        -- A list with its column heads and pooled rows. cols = { {name, x, width, justify}... }
        local function dlist(par, name, cols, rowH)
            local L2 = { rows = {}, rowH = rowH, cols = cols }
            L2.head = CreateFrame("Frame", nil, par)
            local hbg = L2.head:CreateTexture(nil, "BACKGROUND"); hbg:SetColorTexture(0.02, 0.05, 0.09, 0.9); hbg:SetAllPoints()
            L2.heads = {}
            for i, c in ipairs(cols) do
                local fs = T(L2.head, 15, K.IVORY, nil, c[4]); fs:SetText(c[1])
                fs:SetPoint("LEFT", c[2], 0); fs:SetWidth(c[3])
                L2.heads[i] = fs
                if c[5] then
                    local hb = CreateFrame("Button", nil, L2.head); hb:SetPoint("LEFT", c[2], 0); hb:SetSize(c[3], 26)
                    hb:SetScript("OnClick", function() if L2.onSort then L2.onSort(c[5]) end end)
                    hb:SetScript("OnEnter", function() fs:SetTextColor(K.GOLD[1], K.GOLD[2], K.GOLD[3]) end)
                    hb:SetScript("OnLeave", function() fs:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3]) end)
                end
            end
            function L2:PaintSort(key, dir)
                for i, c in ipairs(self.cols) do
                    self.heads[i]:SetText(c[1] .. ((c[5] and key and c[5] == key) and ((dir or 1) > 0 and "  ^" or "  v") or ""))
                end
            end
            L2.scroll, L2.content = UI:CreateScrollFrame(par, name)
            UI:BindScrollChildWidth(L2.scroll, L2.content)
            L2.scroll:SetPoint("TOPLEFT", L2.head, "BOTTOMLEFT", 0, -2)
            function L2:Row(i, onClick)
                local r = self.rows[i]
                if r then return r end
                r = CreateFrame("Button", nil, self.content)
                r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                r:SetHeight(self.rowH)
                r:SetPoint("TOPLEFT", 0, -(i - 1) * self.rowH); r:SetPoint("TOPRIGHT", 0, -(i - 1) * self.rowH)
                r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0)
                r.sel = r:CreateTexture(nil, "BORDER"); r.sel:SetAllPoints(); r.sel:SetColorTexture(0.98, 0.80, 0.42, 0.20); r.sel:Hide()
                local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.07)
                r.icon = classIcon(r, self.rowH - 8); r.icon:SetPoint("LEFT", 6, 0)
                r.f = {}
                for ci, c in ipairs(self.cols) do
                    if ci == 1 then
                        r.f[ci] = T(r, 17, K.IVORY, nil, "LEFT"); r.f[ci]:SetPoint("LEFT", r.icon, "RIGHT", 8, 0); r.f[ci]:SetWidth(c[3] - self.rowH - 6)
                    else
                        r.f[ci] = T(r, 16, K.IVORY, nil, c[4]); r.f[ci]:SetPoint("LEFT", c[2], 0); r.f[ci]:SetWidth(c[3])
                    end
                end
                self.rows[i] = r
                return r
            end
            function L2:Finish(n)
                for i = n + 1, #self.rows do self.rows[i]:Hide() end
                self.content:SetHeight(math.max(1, n * self.rowH))
            end
            return L2
        end

        ---------------- Join Requests card
        local XH = { Art = Art, K = K, T = T, btn = btn, tip = tip, input = input, classIcon = classIcon, fmtDate = fmtDate, parchment = parchment }
        D.XH = XH
        D.jr = dcard(A.dash, "requests", L["Join Requests"], "icon_recruit")
        D.jrPage = parchment(D.jr)
        D.jrPage:SetPoint("TOPLEFT", 18, -88); D.jrPage:SetPoint("BOTTOMRIGHT", -18, 112)
        D.jrIcon = classIcon(D.jrPage, 68); D.jrIcon:SetPoint("LEFT", 18, 6)
        do
            local ring = CreateFrame("Frame", nil, D.jrPage)
            ring:SetPoint("TOPLEFT", D.jrIcon, -3, 3); ring:SetPoint("BOTTOMRIGHT", D.jrIcon, 3, -3)
            for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2 }, { "TOPLEFT", "BOTTOMLEFT", 2, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 2, nil } }) do
                local t = ring:CreateTexture(nil, "OVERLAY"); t:SetColorTexture(0.80, 0.60, 0.25, 1)
                t:SetPoint(e[1]); t:SetPoint(e[2]); if e[3] then t:SetWidth(e[3]) end; if e[4] then t:SetHeight(e[4]) end
            end
        end
        D.jrName = T(D.jrPage, 26, K.INK, "serifBold"); D.jrName:SetPoint("TOPLEFT", D.jrIcon, "TOPRIGHT", 16, -2); D.jrName:SetWidth(300)
        D.jrDetail = T(D.jrPage, 17, K.INKSOFT); D.jrDetail:SetPoint("TOPLEFT", D.jrName, "BOTTOMLEFT", 0, -4); D.jrDetail:SetWidth(320)
        D.jrNote = T(D.jrPage, 18, K.INK); D.jrNote:SetPoint("TOPLEFT", D.jrDetail, "BOTTOMLEFT", 0, -8)
        D.jrNote:SetPoint("RIGHT", D.jrPage, "RIGHT", -16, 0); D.jrNote:SetWordWrap(true); D.jrNote:SetMaxLines(2)
        -- Where they would fit, and what we already know of them (11, 12).
        D.jrFit = T(D.jrPage, 16, K.INK); D.jrFit:SetPoint("BOTTOMLEFT", 18, 34); D.jrFit:SetPoint("RIGHT", D.jrPage, "RIGHT", -16, 0)
        D.jrHist = T(D.jrPage, 15, K.INKSOFT); D.jrHist:SetPoint("BOTTOMLEFT", 18, 12); D.jrHist:SetPoint("RIGHT", D.jrPage, "RIGHT", -16, 0)
        D.jrWhen = T(D.jrPage, 16, K.INKSOFT, nil, "RIGHT"); D.jrWhen:SetPoint("TOPRIGHT", -34, -12); D.jrWhen:SetWidth(180)
        D.jrDot = D.jrPage:CreateTexture(nil, "OVERLAY"); D.jrDot:SetSize(12, 12); D.jrDot:SetTexture("Interface\\COMMON\\Indicator-Green")
        D.jrDot:SetPoint("LEFT", D.jrWhen, "RIGHT", 6, 0)
        D.jrOnline = T(D.jrPage, 16, K.INKSOFT, nil, "RIGHT"); D.jrOnline:SetPoint("TOPRIGHT", D.jrWhen, "BOTTOMRIGHT", 0, -6); D.jrOnline:SetWidth(220)
        -- Right-click the name for the menu every list shares (23).
        D.jrNameBtn = CreateFrame("Button", nil, D.jrPage)
        D.jrNameBtn:SetPoint("TOPLEFT", D.jrName, "TOPLEFT", 0, 2); D.jrNameBtn:SetSize(300, 32)
        D.jrNameBtn:RegisterForClicks("RightButtonUp")
        D.jrNameBtn:SetScript("OnClick", function(self)
            local X, r = GuildOS.RecruitPlusUI, D.jrCur
            if X and r then X.NameMenu(self, r.character, { class = r.class }) end
        end)
        D.jrEmpty = T(D.jr, 20, K.SOFT, nil, "CENTER"); D.jrEmpty:SetPoint("CENTER", D.jrPage, "CENTER"); D.jrEmpty:SetText(L["Nobody has asked to join yet."])
        D.jrApprove = btn(D.jr, 200, 50, "ld_btn_dark", L["Approve / Invite"], 18)
        D.jrApprove.face:SetVertexColor(0.45, 0.95, 0.5)
        D.jrDecline = btn(D.jr, 160, 50, "ld_btn_dark", L["Decline"], 18)
        D.jrDecline.face:SetVertexColor(1, 0.5, 0.45)
        D.jrWhisper = btn(D.jr, 96, 32, "ld_btn_dark", L["Whisper"], 15)
        D.jrReply = btn(D.jr, 96, 32, "ld_btn_dark", "Reply", 15)
        D.jrNotes = btn(D.jr, 96, 32, "ld_btn_dark", L["Notes"], 15)
        D.jrRemove = btn(D.jr, 96, 32, "ld_btn_dark", L["Remove"], 15)
        D.jrPrev = btn(D.jr, 40, 32, "ld_btn_dark", "<", 18)
        D.jrNext = btn(D.jr, 40, 32, "ld_btn_dark", ">", 18)
        D.jrPos = T(D.jr, 15, K.SOFT, nil, "CENTER"); D.jrPos:SetWidth(90)
        D.jrApprove:SetPoint("BOTTOMRIGHT", D.jr, "BOTTOM", -6, 50); D.jrDecline:SetPoint("BOTTOMLEFT", D.jr, "BOTTOM", 6, 50)
        D.jrWhisper:SetPoint("BOTTOMLEFT", 18, 12); D.jrReply:SetPoint("LEFT", D.jrWhisper, "RIGHT", 6, 0)
        D.jrNotes:SetPoint("LEFT", D.jrReply, "RIGHT", 6, 0); D.jrRemove:SetPoint("LEFT", D.jrNotes, "RIGHT", 6, 0)
        D.jrNext:SetPoint("BOTTOMRIGHT", -18, 12); D.jrPos:SetPoint("RIGHT", D.jrNext, "LEFT", -4, 0); D.jrPrev:SetPoint("RIGHT", D.jrPos, "LEFT", -4, 0)
        tip(D.jrWhisper, L["Open a whisper to them"]); tip(D.jrNotes, L["Officer notes on this request"])
        tip(D.jrReply, "Send one of your saved messages (Templates)")
        tip(D.jrRemove, L["Take it off every officer's list without telling them"])
        tip(D.jrPrev, L["Previous request"]); tip(D.jrNext, L["Next request"])
        D.jrReply:SetScript("OnClick", function(self)
            local X, rp, r = GuildOS.RecruitPlusUI, GuildOS.RecruitPlus, D.jrCur
            if not (X and rp and r) then return end
            local items = {}
            for _, t in ipairs(rp:Templates()) do
                items[#items + 1] = { text = t.name, func = function() rp:Whisper(r.character, t.text, r.class) end }
            end
            X.ShowMenu(self, items)
        end)
        -- The queue as chips: who else waits, one click to jump to them (14).
        D.jrPills = {}
        for i = 1, 6 do
            local p = CreateFrame("Button", nil, D.jr); p:SetSize(94, 24)
            p:SetPoint("TOPLEFT", 18 + (i - 1) * 98, -56)
            p.bg = p:CreateTexture(nil, "BACKGROUND"); p.bg:SetAllPoints(); p.bg:SetColorTexture(0.02, 0.05, 0.09, 0.7)
            p.hl = p:CreateTexture(nil, "HIGHLIGHT"); p.hl:SetAllPoints(); p.hl:SetColorTexture(1, 1, 1, 0.08)
            p.edge = p:CreateTexture(nil, "BORDER"); p.edge:SetPoint("BOTTOMLEFT"); p.edge:SetPoint("BOTTOMRIGHT"); p.edge:SetHeight(2)
            p.t = T(p, 13, K.IVORY, nil, "CENTER"); p.t:SetPoint("LEFT", 4, 0); p.t:SetPoint("RIGHT", -4, 0)
            p:Hide()
            D.jrPills[i] = p
        end
        local function openRequests()
            local out = {}
            local JR = GuildOS.JoinRequests
            if not JR then return out end
            for _, r in ipairs(JR:List()) do if r.status == "open" then out[#out + 1] = r end end
            return out
        end
        function D.PaintJR()
            local JR = GuildOS.JoinRequests
            local list = openRequests()
            if D.jrIdx > #list then D.jrIdx = #list end
            if D.jrIdx < 1 then D.jrIdx = 1 end
            local r = list[D.jrIdx]
            D.jrCur = r
            D.jr.title:SetText(L["Join Requests"] .. (#list > 0 and (" (" .. #list .. ")") or ""))
            D.jrEmpty:SetShown(r == nil); D.jrPage:SetShown(r ~= nil)
            for _, b in ipairs({ D.jrApprove, D.jrDecline, D.jrWhisper, D.jrReply, D.jrNotes, D.jrRemove, D.jrPrev, D.jrNext }) do b:SetShown(r ~= nil) end
            D.jrPos:SetShown(r ~= nil)
            for i, p in ipairs(D.jrPills) do
                local q = (#list > 1) and list[i] or nil
                p:SetShown(q ~= nil)
                if q then
                    local nm = q.character or "?"
                    p.t:SetText(#nm > 11 and (nm:sub(1, 10) .. "..") or nm)
                    local cr, cg, cb = GuildOS:GetClassColor(q.class)
                    p.t:SetTextColor(cr, cg, cb)
                    local cur = (i == D.jrIdx)
                    p.edge:SetColorTexture(0.98, 0.80, 0.42, cur and 1 or 0)
                    p:SetScript("OnClick", function() D.jrIdx = i; D.PaintJR() end)
                    p:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(nm, 1, 1, 1); GameTooltip:Show() end)
                    p:SetScript("OnLeave", function() GameTooltip:Hide() end)
                end
            end
            if not r then return end
            local V = GuildOS.JRView
            local rp = GuildOS.RecruitPlus
            D.jrIcon:Set(r.class)
            D.jrName:SetText(r.character)
            local detail = V and V.Detail(r) or ""
            D.jrDetail:SetText((detail:gsub("\194\183", "\226\128\162")))
            D.jrNote:SetText(r.note and ("\226\128\156" .. r.note .. "\226\128\157") or "")
            D.jrWhen:SetText(V and V.Waited(r) or "")
            local online = r.source == "site" or (GetServerTime() - (r.seen or 0) < JR.ONLINE_SECONDS)
            D.jrDot:SetShown(online); D.jrOnline:SetText(online and (r.source == "site" and L["From the site"] or L["Online"]) or L["Offline"])
            D.jrPos:SetText(D.jrIdx .. " / " .. #list)
            local okFit, fit = pcall(function() return rp and r.kind ~= "alliance" and rp:FitFor(r.class, r.role) or nil end)
            fit = okFit and fit or nil
            if fit then D.jrFit:SetText("|cff1f6b2eFills an open " .. fit.label .. " slot in " .. fit.core .. "|r")
            elseif rp and r.class and r.kind ~= "alliance" then D.jrFit:SetText("|cff7a4a14No open slot for their role right now|r")
            else D.jrFit:SetText("") end
            local okH, hist = pcall(function() return rp and rp:HistoryOf(r.character) or {} end)
            hist = okH and hist or {}
            D.jrHist:SetText(#hist > 0 and ("|cff8a2a14History: " .. table.concat(hist, " - ") .. "|r") or "")
            local officer = JR:CanDecideRow(r)
            D.jrApprove:SetShown(officer); D.jrDecline:SetShown(officer); D.jrRemove:SetShown(officer)
            D.jrNotes:SetShown(GuildOS.RecruitTracker and GuildOS.RecruitTracker:CanEdit() or false)
            D.jrPrev:SetShown(#list > 1); D.jrNext:SetShown(#list > 1); D.jrPos:SetShown(#list > 1)
            D.jrApprove:SetScript("OnClick", function() JR:Approve(r.id) end)
            -- Where only the game may invite, the click goes to the secure invite button laid over this one on hover.
            D.jrApprove.secureName = r.kind ~= "alliance" and r.status == "open" and officer and not GuildOS.Compat.AddonMayInvite()
                and JR:InviteName(r.id) or nil
            D.jrApprove.secureId = r.id
            if not D.jrApprove.secureHooked then
                D.jrApprove.secureHooked = true
                D.jrApprove:HookScript("OnEnter", function(self_) if GuildOS.SecureInviteOver then GuildOS.SecureInviteOver(self_) end end)
            end
            D.jrDecline:SetScript("OnClick", function(self) if V then V.DeclineMenu(self, r) end end)
            D.jrWhisper:SetScript("OnClick", function() ChatFrame_OpenChat("/w " .. GuildOS:WhisperTarget(r.character) .. " ") end)
            D.jrNotes:SetScript("OnClick", function() if V then V.OpenNotes(r.id) end end)
            D.jrRemove:SetScript("OnClick", function() JR:Remove(r.id) end)
        end
        D.jrPrev:SetScript("OnClick", function() D.jrIdx = D.jrIdx - 1; local n = #openRequests(); if D.jrIdx < 1 then D.jrIdx = n end; D.PaintJR() end)
        D.jrNext:SetScript("OnClick", function() D.jrIdx = D.jrIdx + 1; if D.jrIdx > #openRequests() then D.jrIdx = 1 end; D.PaintJR() end)

        ---------------- Trials card
        local TCOLS = { { L["Member"], 6, 230, "LEFT", "name" }, { L["Lvl"], 240, 50, "LEFT", "level" }, { L["Last Online"], 292, 110, "LEFT", "last" },
            { L["Joined"], 404, 90, "LEFT", "joined" }, { L["Sponsor"], 496, 150, "LEFT", "sponsor" }, { "Days left", 648, 90, "LEFT", "ends" }, { L["Status"], 740, 150, "LEFT", "status" } }
        D.tr = dcard(A.dash, "trials", L["Trials"], "icon_members")
        D.trList = dlist(D.tr, "OutlawOSPeopleTrialsScroll", TCOLS, 34)
        D.trList.head:SetHeight(28)
        D.trList.head:SetPoint("TOPLEFT", 18, -86); D.trList.head:SetPoint("TOPRIGHT", -18, -86)
        D.trList.scroll:SetPoint("BOTTOMRIGHT", D.tr, "BOTTOMRIGHT", -34, 104)
        D.trEmpty = T(D.tr, 20, K.SOFT, nil, "CENTER"); D.trEmpty:SetPoint("CENTER", 0, 10); D.trEmpty:SetText(L["No trials running."])
        D.trFilter, D.trSort, D.trSelSet, D.trChips = "all", { key = nil, dir = 1 }, {}, {}
        -- Filter chips: the triage view of a long list (1, 3, 5).
        local TFILTERS = { { "all", "All" }, { "ready", "Ready" }, { "ending", "Ending soon" }, { "stale", "Inactive 14d+" }, { "nosponsor", "No sponsor" }, { "mine", "Mine" } }
        do
            local prev
            for _, f in ipairs(TFILTERS) do
                local b = btn(D.tr, 80, 26, "ld_btn_dark", f[2], 13); b:Fit(54)
                if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", D.tr, "TOPLEFT", 18, -54) end
                b:SetScript("OnClick", function() D.SetTrialFilter(f[1]) end)
                D.trChips[f[1]] = b
                prev = b
            end
            tip(D.trChips.ending, "Trials that end within 3 days")
            tip(D.trChips.stale, "Online 14 days ago or more")
            tip(D.trChips.nosponsor, "Nobody has claimed them")
        end
        D.trApprove = btn(D.tr, 110, 38, "ld_btn_dark", L["Approve"], 16)
        D.trExtend = btn(D.tr, 110, 38, "ld_btn_dark", L["Extend"], 16)
        D.trDecline = btn(D.tr, 110, 38, "ld_btn_dark", L["Decline"], 16)
        D.trClaim = btn(D.tr, 110, 38, "ld_btn_dark", L["Claim"], 16)
        D.trUndo = btn(D.tr, 110, 38, "ld_btn_dark", L["Undo"], 16)
        D.trDetails = btn(D.tr, 110, 38, "ld_btn_dark", "Details", 16)
        D.trAll = btn(D.tr, 130, 38, "ld_btn_dark", "Select shown", 15)
        D.trNone = btn(D.tr, 90, 38, "ld_btn_dark", "Clear", 15)
        D.trStale = btn(D.tr, 170, 38, "ld_btn_dark", "Decline inactive", 15)
        do
            local prev
            for _, b in ipairs({ D.trApprove, D.trExtend, D.trDecline, D.trClaim, D.trUndo }) do
                if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0) else b:SetPoint("BOTTOMLEFT", D.tr, "BOTTOMLEFT", 26, 56) end
                prev = b
            end
            prev = nil
            for _, b in ipairs({ D.trDetails, D.trAll, D.trNone, D.trStale }) do
                if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0) else b:SetPoint("BOTTOMLEFT", D.tr, "BOTTOMLEFT", 26, 12) end
                prev = b
            end
        end
        tip(D.trApprove, L["Approve the selected trial. Then promote them in the guild panel."])
        tip(D.trExtend, L["Give the selected trial 7 more days"]); tip(D.trDecline, L["Decline the selected trial"])
        tip(D.trClaim, L["Make yourself the sponsor of the selected recruit"]); tip(D.trUndo, L["Take back the last trial change"])
        tip(D.trDetails, "Everything about the selected trial in one window. Double-click a row does the same.")
        tip(D.trAll, "Select every trial the filter shows")
        tip(D.trStale, "Select everyone away for 14 days or more and decline them in one go. Undo brings them back.")
        local function TT() return GuildOS.TrialTracker end
        local function meName() return (GuildOS.Compat.PlayerName() or ""):match("^([^-]+)") or "" end
        local function trialPasses(e, mode)
            if mode == "ready" then return e.state == "review" end
            if mode == "ending" then return e.state == "trial" and (e.dueIn or 99) <= 3 end
            if mode == "stale" then
                return (not e.online) and e.hoursOff ~= nil and e.hoursOff >= 14 * 24
                    and not (GuildOS.EKO and GuildOS.EKO.HeldFromCleanup and GuildOS.EKO:HeldFromCleanup(e.short, e.full))
            end
            local sp = e.data and e.data.sponsor
            if mode == "nosponsor" then return TT().IsAutoSponsor(sp) end
            if mode == "mine" then return sp ~= nil and sp:lower() == meName():lower() end
            return true
        end
        local function trialSorter(key, dir)
            return function(a, b)
                local x, y
                if key == "name" then x, y = a.short:lower(), b.short:lower()
                elseif key == "level" then x, y = a.level or 0, b.level or 0
                elseif key == "last" then x, y = a.hoursOff or 1e9, b.hoursOff or 1e9
                elseif key == "joined" then x, y = a.start or 0, b.start or 0
                elseif key == "sponsor" then x, y = ((a.data and a.data.sponsor) or ""):lower(), ((b.data and b.data.sponsor) or ""):lower()
                elseif key == "ends" then x, y = a.dueIn or 0, b.dueIn or 0
                else x, y = a.state or "", b.state or "" end
                if x ~= y then if dir > 0 then return x < y else return x > y end end
                return a.short < b.short
            end
        end
        function D.SetTrialFilter(mode)
            D.trFilter = mode or "all"
            if A.pplKey then A.pplKey = nil; H.setView("people") end
            D.PaintTR()
        end
        D.trList.onSort = function(key)
            if D.trSort.key == key then D.trSort.dir = -D.trSort.dir else D.trSort.key, D.trSort.dir = key, 1 end
            D.PaintTR()
        end
        local function selectedTrials()
            local out = {}
            for _, e in ipairs(D.trialsAll or {}) do if D.trSelSet[e.key] then out[#out + 1] = e end end
            if #out == 0 then GuildOS:Print(L["Click a trial in the list first."]) end
            return out
        end
        function D.PaintTR()
            local tt, V = TT(), GuildOS.TrialsView
            if not (tt and V and subOffered("trials")) then return end
            local ok, all = pcall(V.gather, tt:GetAllTrials())
            local list = {}
            if ok and type(all) == "table" then
                for _, e in ipairs(all) do if e.state == "review" or e.state == "trial" then list[#list + 1] = e end end
            end
            D.trialsAll = list
            local shown = {}
            for _, e in ipairs(list) do if trialPasses(e, D.trFilter) then shown[#shown + 1] = e end end
            if D.trSort.key then table.sort(shown, trialSorter(D.trSort.key, D.trSort.dir)) end
            D.trials = shown
            D.tr.title:SetText(L["Trials"] .. " (" .. ((#shown == #list) and #list or (#shown .. " of " .. #list)) .. ")")
            D.trEmpty:SetShown(#shown == 0)
            D.trEmpty:SetText(#list == 0 and L["No trials running."] or "Nothing matches this filter.")
            for k, b in pairs(D.trChips) do b:SetFace(k == D.trFilter and "ld_btn_gold" or "ld_btn_dark") end
            D.trList:PaintSort(D.trSort.key, D.trSort.dir)
            local byKey = {}
            for _, e in ipairs(list) do byKey[e.key] = true end
            for k in pairs(D.trSelSet) do if not byKey[k] then D.trSelSet[k] = nil end end
            local nSel = 0
            local days = tt:GetDays()
            for i, e in ipairs(shown) do
                local r = D.trList:Row(i)
                r:Show()
                r.icon:Set(e.class)
                r.f[1]:SetText(e.short)
                local cr, cg, cb = GuildOS:GetClassColor(e.class)
                r.f[1]:SetTextColor(cr, cg, cb)
                r.f[2]:SetText(e.level and tostring(e.level) or "-")
                local lt, lc = V.lastOnlineText(e)
                r.f[3]:SetText(lt); r.f[3]:SetTextColor(lc.r, lc.g, lc.b)
                local okJ, jt = pcall(GuildOS.EKO.JoinedAt, GuildOS.EKO, e.short)
                r.f[4]:SetText(fmtDate((okJ and tonumber(jt)) or e.start))
                local sp = e.data and e.data.sponsor
                r.f[5]:SetText((sp and not tt.IsAutoSponsor(sp)) and sp or "-")
                local dt, dc = V.dueText(e)
                r.f[6]:SetText(dt); r.f[6]:SetTextColor(dc.r, dc.g, dc.b)
                -- the trial's progress as a thin bar under the days left (15)
                if not r.pb then
                    r.pbBg = r:CreateTexture(nil, "ARTWORK"); r.pbBg:SetColorTexture(1, 1, 1, 0.10); r.pbBg:SetSize(80, 3); r.pbBg:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 650, 3)
                    r.pb = r:CreateTexture(nil, "OVERLAY"); r.pb:SetHeight(3); r.pb:SetPoint("BOTTOMLEFT", r.pbBg, "BOTTOMLEFT", 0, 0)
                    r.pips = {}
                    for p = 1, 4 do
                        local t = r:CreateTexture(nil, "OVERLAY"); t:SetSize(8, 8); t:SetPoint("LEFT", r, "LEFT", 846 + (p - 1) * 11, 0)
                        r.pips[p] = t
                    end
                end
                local total = math.max(1, days + (tonumber(e.data and e.data.extraDays) or 0))
                local frac = math.max(0, math.min(1, 1 - (e.dueIn or 0) / total))
                r.pb:SetWidth(math.max(1, 80 * frac))
                if e.state == "review" then r.pb:SetColorTexture(1, 0.42, 0.29, 1) else r.pb:SetColorTexture(0.37, 0.83, 0.37, 1) end
                local info = V.STATE_LABEL[e.state] or { "?", "silver" }
                r.f[7]:SetText(info[1])
                local sc = GuildOS.Colors[info[2]] or GuildOS.Colors.silver
                r.f[7]:SetTextColor(sc.r, sc.g, sc.b)
                local checks = { e.gos, e.discord, e.levelsOk, e.active }
                for p = 1, 4 do
                    if checks[p] then r.pips[p]:SetColorTexture(0.37, 0.83, 0.37, 1) else r.pips[p]:SetColorTexture(0.35, 0.35, 0.35, 1) end
                end
                local sel = D.trSelSet[e.key] and true or false
                if sel then nSel = nSel + 1 end
                r.sel:SetShown(sel)
                r:SetScript("OnClick", function(self, btn2)
                    if btn2 == "RightButton" then
                        local X = GuildOS.RecruitPlusUI
                        if X then X.NameMenu(self, e.short, { class = e.class, trialKey = e.key, onChange = D.PaintTR }) end
                        return
                    end
                    if IsShiftKeyDown() and D.trLast then
                        local a, b2
                        for idx, se in ipairs(D.trials or {}) do
                            if se.key == D.trLast then a = idx end
                            if se.key == e.key then b2 = idx end
                        end
                        if a and b2 then
                            for idx = math.min(a, b2), math.max(a, b2) do D.trSelSet[D.trials[idx].key] = true end
                        end
                    else
                        D.trSelSet[e.key] = (not D.trSelSet[e.key]) or nil
                    end
                    D.trLast = e.key
                    D.PaintTR()
                end)
                r:SetScript("OnDoubleClick", function() D.OpenDecision(e) end)
                r:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(e.short, 1, 1, 1)
                    GameTooltip:AddLine(string.format("OutlawOS %s   Discord %s   Levels %s   Online %s", e.gos and "yes" or "no", e.discord and "yes" or "no", e.levelsOk and "yes" or "no", e.active and "yes" or "no"), 0.8, 0.8, 0.8)
                    GameTooltip:AddLine("Click selects, Shift-click selects a range, right-click for more, double-click for details.", 0.6, 0.8, 0.6, true)
                    GameTooltip:Show()
                end)
                r:SetScript("OnLeave", function() GameTooltip:Hide() end)
            end
            D.trList:Finish(#shown)
            local suffix = nSel > 1 and (" " .. nSel) or ""
            D.trApprove.label:SetText(L["Approve"] .. suffix); D.trExtend.label:SetText(L["Extend"] .. suffix)
            D.trDecline.label:SetText(L["Decline"] .. suffix); D.trClaim.label:SetText(L["Claim"] .. suffix)
            local undo = tt:LastAction()
            D.trUndo:SetAlpha(undo and 1 or 0.45)
        end
        D.trApprove:SetScript("OnClick", function()
            local sel = selectedTrials(); if #sel == 0 then return end
            local keys = {}
            for _, e in ipairs(sel) do keys[#keys + 1] = e.key end
            if #sel == 1 then
                local e = sel[1]
                if TT():UpdateStatus(e.key, TT().STATUS.APPROVED, "approved") then
                    GuildOS:Print(string.format("Approved %s. Rank changes are Blizzard-protected: promote them in the guild panel.", e.short))
                    if GuildOS.GuildManager and GuildOS.GuildManager.OpenNativeGuild then GuildOS.GuildManager:OpenNativeGuild(e.short) end
                end
            else
                local n = TT():UpdateMany(keys, TT().STATUS.APPROVED, "approved")
                GuildOS:Print(string.format("Approved %d trials. Rank changes are Blizzard-protected: promote them in the guild panel. Undo brings them back.", n))
            end
            D.trSelSet = {}
            D.PaintTR()
        end)
        D.trExtend:SetScript("OnClick", function()
            local sel = selectedTrials(); if #sel == 0 then return end
            if #sel == 1 then
                GuildOS:ShowDialog("OUTLAWOS_TRIAL_EXTEND", sel[1].short, nil, { key = sel[1].key, label = sel[1].short })
                return
            end
            local n = 0
            for _, e in ipairs(sel) do if TT():Extend(e.key, 7, "bulk extend") then n = n + 1 end end
            GuildOS:Print(string.format("%d trials have 7 more days.", n))
            D.trSelSet = {}
            D.PaintTR()
        end)
        D.trDecline:SetScript("OnClick", function()
            local sel = selectedTrials(); if #sel == 0 then return end
            local keys = {}
            for _, e in ipairs(sel) do keys[#keys + 1] = e.key end
            GuildOS:ShowDialog("OUTLAWOS_TRIAL_DECLINE", #sel == 1 and sel[1].short or (#sel .. " trials"), nil, { keys = keys, clear = function() D.trSelSet = {} end })
        end)
        D.trClaim:SetScript("OnClick", function()
            local sel = selectedTrials(); if #sel == 0 then return end
            local me = meName()
            local n = 0
            for _, e in ipairs(sel) do
                local ok, credited = TT():SetSponsor(e.key, me)
                if ok then n = n + 1
                elseif credited then GuildOS:Print(e.short .. " is already credited to " .. credited .. ", so nothing changed.") end
            end
            if n == 1 then GuildOS:Print("You are the sponsor of " .. sel[1].short .. ", and the recruit is credited to you.")
            elseif n > 1 then GuildOS:Print("You are now the sponsor of " .. n .. " recruits, credited to you.") end
            D.trSelSet = {}
            D.PaintTR()
        end)
        D.trUndo:SetScript("OnClick", function()
            local act = TT():Undo()
            if act then GuildOS:Print(string.format("Undid %s (%d trial(s)).", tostring(act.kind), #(act.items or {})))
            else GuildOS:Print(L["Nothing to undo."]) end
            D.PaintTR()
        end)
        D.trAll:SetScript("OnClick", function()
            for _, e in ipairs(D.trials or {}) do D.trSelSet[e.key] = true end
            D.PaintTR()
        end)
        D.trNone:SetScript("OnClick", function() D.trSelSet = {}; D.PaintTR() end)
        D.trStale:SetScript("OnClick", function()
            local keys = {}
            for _, e in ipairs(D.trialsAll or {}) do if trialPasses(e, "stale") then keys[#keys + 1] = e.key end end
            if #keys == 0 then GuildOS:Print("Nobody has been away for 14 days or more."); return end
            D.trSelSet = {}
            for _, k in ipairs(keys) do D.trSelSet[k] = true end
            GuildOS:ShowDialog("OUTLAWOS_TRIAL_DECLINE", #keys .. " inactive trials", nil, { keys = keys, clear = function() D.trSelSet = {} end })
            D.PaintTR()
        end)
        -- Everything about one trial in one window (17).
        function D.OpenDecision(e)
            local X = GuildOS.RecruitPlusUI
            if not (X and e) then return end
            local function only(fn) return function(en) D.trSelSet = { [en.key] = true }; fn() end end
            X.Decision(XH, e, {
                approve = only(function() D.trApprove:GetScript("OnClick")() end),
                extend = only(function() D.trExtend:GetScript("OnClick")() end),
                decline = only(function() D.trDecline:GetScript("OnClick")() end),
                changed = D.PaintTR,
            })
        end
        D.trDetails:SetScript("OnClick", function()
            local sel = {}
            for _, e in ipairs(D.trialsAll or {}) do if D.trSelSet[e.key] then sel[#sel + 1] = e end end
            if #sel == 0 then GuildOS:Print(L["Click a trial in the list first."]); return end
            D.OpenDecision(sel[1])
        end)

        ---------------- Unclaimed Recruits card
        local UCOLS = { { L["Member"], 6, 260, "LEFT", "name" }, { L["Lvl"], 270, 50, "LEFT", "level" }, { L["Last Online"], 322, 110, "LEFT", "last" },
            { L["Joined"], 434, 90, "LEFT", "joined" }, { L["Note"], 526, 300, "LEFT" } }
        D.cl = dcard(A.dash, "claim", L["Unclaimed Recruits"], "icon_circle")
        D.clList = dlist(D.cl, "OutlawOSPeopleClaimScroll", UCOLS, 34)
        D.clList.head:SetHeight(28)
        D.clList.head:SetPoint("TOPLEFT", 18, -60); D.clList.head:SetPoint("TOPRIGHT", -18, -60)
        D.clList.scroll:SetPoint("BOTTOMRIGHT", D.cl, "BOTTOMRIGHT", -34, 16)
        D.clEmpty = T(D.cl, 20, K.SOFT, nil, "CENTER"); D.clEmpty:SetPoint("CENTER", 0, -10); D.clEmpty:SetText(L["Nothing to claim right now."])
        D.clSort = { key = nil, dir = 1 }   -- nil: the priority order, online and highest level first (19)
        D.clList.onSort = function(key)
            if D.clSort.key == key then D.clSort.dir = -D.clSort.dir else D.clSort.key, D.clSort.dir = key, 1 end
            D.PaintCL()
        end
        -- Who should take the next one (20).
        D.clSuggest = CreateFrame("Button", nil, D.cl)
        D.clSuggest:SetSize(320, 26)
        D.clSuggest:SetPoint("RIGHT", D.cl.viewAll, "LEFT", -12, 0)
        D.clSuggest.t = T(D.clSuggest, 15, K.GOLD, nil, "RIGHT"); D.clSuggest.t:SetAllPoints()
        D.clSuggest:SetScript("OnEnter", function(self)
            local rp = GuildOS.RecruitPlus
            if not rp then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText("Recruits per sponsor", 1, 1, 1)
            GameTooltip:AddLine("Fewest open trials first, online first. Right-click a recruit to assign.", 0.7, 0.7, 0.7, true)
            for i, s in ipairs(rp:SponsorLoads()) do
                if i > 8 then break end
                GameTooltip:AddLine(string.format("%s%s: %d open, %d overall", s.name, s.online and " (online)" or "", s.open, s.total), 0.9, 0.9, 0.9)
            end
            GameTooltip:Show()
        end)
        D.clSuggest:SetScript("OnLeave", function() GameTooltip:Hide() end)
        local function trialOfName(name)
            local trials = GuildOS.db and GuildOS.db.trials
            if type(trials) ~= "table" then return nil end
            local want = name:lower()
            for key, t in pairs(trials) do
                if type(t) == "table" and (key:match("^([^-]+)") or key):lower() == want then return key, t end
            end
        end
        local function latestNote(t)
            local n = t and type(t.notes) == "table" and t.notes[#t.notes]
            return n and n.text or nil
        end
        function D.PaintCL()
            local Cl = GuildOS.TrialClaims
            if not (Cl and subOffered("claim")) then return end
            local list = Cl:Listed()
            local E = GuildOS.EKO
            local okR, roster = pcall(E.Roster, E)
            roster = okR and roster or {}
            local rows = {}
            for _, name in ipairs(list) do
                local key, t = trialOfName(name)
                local okJ, j = pcall(E.JoinedAt, E, name)
                local joined = okJ and tonumber(j) or nil
                if not joined then joined = t and tonumber(t.startDate) or nil end
                rows[#rows + 1] = { name = name, m = roster[name], key = key, joined = joined, note = latestNote(t) }
            end
            local sk, sd = D.clSort.key, D.clSort.dir
            table.sort(rows, function(a, b)
                if sk then
                    local x, y
                    if sk == "name" then x, y = a.name:lower(), b.name:lower()
                    elseif sk == "level" then x, y = (a.m and a.m.level) or 0, (b.m and b.m.level) or 0
                    elseif sk == "last" then x, y = (a.m and (a.m.online and 0 or a.m.hoursOff)) or 1e9, (b.m and (b.m.online and 0 or b.m.hoursOff)) or 1e9
                    else x, y = a.joined or 0, b.joined or 0 end
                    if x ~= y then if sd > 0 then return x < y else return x > y end end
                    return a.name < b.name
                end
                local ao, bo = (a.m and a.m.online) and 1 or 0, (b.m and b.m.online) and 1 or 0
                if ao ~= bo then return ao > bo end
                local al, bl = (a.m and a.m.level) or 0, (b.m and b.m.level) or 0
                if al ~= bl then return al > bl end
                if (a.joined or 0) ~= (b.joined or 0) then return (a.joined or 0) > (b.joined or 0) end
                return a.name < b.name
            end)
            D.cl.title:SetText(L["Unclaimed Recruits"] .. " (" .. #rows .. ")")
            D.clEmpty:SetShown(#rows == 0)
            D.clList:PaintSort(sk, sd)
            local officer = GuildOS:IsOfficer()
            local rpm = GuildOS.RecruitPlus
            local sug = rpm and officer and rpm:SuggestSponsor() or nil
            D.clSuggest.t:SetText(sug and ("Suggested sponsor: " .. sug.name .. " (" .. sug.open .. " open)") or "")
            D.clSuggest:SetShown(sug ~= nil)
            for i, e in ipairs(rows) do
                local r = D.clList:Row(i)
                r:Show()
                r.icon:Set(e.m and e.m.class)
                r.f[1]:SetText(e.name)
                local cr, cg, cb = GuildOS:GetClassColor(e.m and e.m.class)
                r.f[1]:SetTextColor(cr, cg, cb)
                r.f[2]:SetText(e.m and e.m.level and e.m.level > 0 and tostring(e.m.level) or "-")
                local lt, lc = lastText(e.m)
                r.f[3]:SetText(lt); r.f[3]:SetTextColor(lc[1], lc[2], lc[3])
                r.f[4]:SetText(fmtDate(e.joined))
                r.f[5]:SetText(e.note or (officer and "|cff8a8272" .. L["Click to add a note"] .. "|r" or ""))
                if not r.claim then
                    r.claim = btn(r, 70, 26, "ld_btn_dark", L["Claim"], 14)
                    r.claim:SetPoint("RIGHT", -6, 0)
                    tip(r.claim, "Claim with a note. Shift-click claims straight away.")
                end
                r.f[5]:SetWidth(240)
                local function afterClaim() C_Timer.After(0.2, D.PaintCL) end
                r.claim:SetScript("OnClick", function()
                    local function go(text)
                        Cl:Send(e.name)
                        if text and text ~= "" and officer and e.key and GuildOS.TrialTracker then GuildOS.TrialTracker:AddTrialNote(e.key, text) end
                        afterClaim()
                    end
                    local X = GuildOS.RecruitPlusUI
                    if IsShiftKeyDown() or not X then go(nil); return end
                    X.Prompt("Claim " .. e.name, officer and "A note for the officers (optional). OK claims them." or "OK claims them.", "", go, 120)
                end)
                r:SetScript("OnClick", function(self, btn2)
                    local X = GuildOS.RecruitPlusUI
                    if btn2 == "RightButton" then
                        if not X then return end
                        local extra = {}
                        if officer and e.key and rpm then
                            local sub = {}
                            for si, s in ipairs(rpm:SponsorLoads()) do
                                if si > 8 then break end
                                sub[#sub + 1] = { text = string.format("%s (%d open)%s", s.name, s.open, (sug and sug.name == s.name) and " - suggested" or ""), func = function()
                                    local ok, credited = GuildOS.TrialTracker:SetSponsor(e.key, s.name)
                                    if ok then GuildOS:Print(e.name .. " is now sponsored by " .. s.name .. ".")
                                    elseif credited then GuildOS:Print(e.name .. " is already credited to " .. credited .. ".") end
                                    afterClaim()
                                end }
                            end
                            if #sub > 0 then extra[#extra + 1] = { text = "Assign to", menu = sub } end
                        end
                        X.NameMenu(self, e.name, { class = e.m and e.m.class, trialKey = e.key, onChange = D.PaintCL, extra = extra })
                        return
                    end
                    if not (officer and e.key) then return end
                    local Plus = GuildOS.MarketPlus
                    if Plus and Plus.Prompt then
                        Plus.Prompt(L["Recruit note"], string.format(L["A note on %s. Officers only."], e.name), "", function(text)
                            if text and text ~= "" and GuildOS.TrialTracker then GuildOS.TrialTracker:AddTrialNote(e.key, text) end
                            D.PaintCL()
                        end, 120)
                    end
                end)
            end
            D.clList:Finish(#rows)
        end

        ---------------- Recruitment Rules card
        D.ru = Art.Ornate(A.dash, 22)
        D.ruPage = parchment(D.ru)
        D.ruPage:SetPoint("TOPLEFT", 16, -16); D.ruPage:SetPoint("BOTTOMRIGHT", -16, 16)
        D.ruStar = D.ruPage:CreateTexture(nil, "OVERLAY"); D.ruStar:SetTexture(Art.Tex("icon_feather")); D.ruStar:SetSize(30, 30); D.ruStar:SetPoint("TOPLEFT", 16, -14)
        D.ruTitle = T(D.ruPage, 26, K.INK, "serifBold"); D.ruTitle:SetPoint("LEFT", D.ruStar, "RIGHT", 10, 0); D.ruTitle:SetText(L["Recruitment Rules"])
        D.ruText = T(D.ruPage, 18, K.INK); D.ruText:SetPoint("TOPLEFT", D.ruStar, "BOTTOMLEFT", 0, -14); D.ruText:SetPoint("RIGHT", D.ruPage, "RIGHT", -18, 0)
        D.ruText:SetWordWrap(true); D.ruText:SetJustifyV("TOP"); D.ruText:SetShadowOffset(0, 0)
        D.ruEdit = btn(D.ruPage, 90, 30, "ld_btn_dark", L["Edit"], 15); D.ruEdit:SetPoint("BOTTOMRIGHT", -12, 10)
        function D.PaintRU()
            local E = GuildOS.EKO
            local rec = E and E.GetShared and E:GetShared("recruitrules")
            local text = type(rec) == "table" and type(rec.text) == "string" and rec.text ~= "" and rec.text or RULES_DEFAULT
            D.ruText:SetText(text)
            D.ruEdit:SetShown(GuildOS:IsOfficer())
        end
        D.ruEdit:SetScript("OnClick", function()
            local f = A.ruleEdit
            if not f then
                f = CreateFrame("Frame", "OutlawOSRecruitRulesEdit", UIParent); f:SetSize(620, 340); f:SetPoint("CENTER", 0, 40)
                f:SetFrameStrata("FULLSCREEN_DIALOG"); f:EnableMouse(true); f:SetToplevel(true)
                local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.03, 0.05, 0.09, 0.98); bg:SetPoint("TOPLEFT", 6, -6); bg:SetPoint("BOTTOMRIGHT", -6, 6)
                local fr = Art.Ornate(f, 24); fr:SetAllPoints(); fr:SetFrameLevel(f:GetFrameLevel())
                f.t = T(f, 22, K.HEAD, "serifBold"); f.t:SetPoint("TOPLEFT", 22, -18); f.t:SetText(L["Recruitment Rules"])
                f:SetSize(980, 400)
                f.box = CreateFrame("Frame", nil, f); f.box:SetPoint("TOPLEFT", 22, -60); f.box:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -10, 66)
                -- What applicants will read, as you type.
                f.pvLbl = T(f, 15, K.SOFT); f.pvLbl:SetPoint("BOTTOMLEFT", f, "TOP", 10, -58); f.pvLbl:SetText("What everyone sees")
                f.pv = parchment(f); f.pv:SetPoint("TOPLEFT", f, "TOP", 10, -60); f.pv:SetPoint("BOTTOMRIGHT", -22, 66)
                f.pvStar = f.pv:CreateTexture(nil, "OVERLAY"); f.pvStar:SetTexture(Art.Tex("icon_feather")); f.pvStar:SetSize(26, 26); f.pvStar:SetPoint("TOPLEFT", 14, -12)
                f.pvTitle = T(f.pv, 22, K.INK, "serifBold"); f.pvTitle:SetPoint("LEFT", f.pvStar, "RIGHT", 8, 0); f.pvTitle:SetText(L["Recruitment Rules"])
                f.pvText = T(f.pv, 17, K.INK); f.pvText:SetPoint("TOPLEFT", f.pvStar, "BOTTOMLEFT", 0, -12); f.pvText:SetPoint("RIGHT", f.pv, "RIGHT", -14, 0)
                f.pvText:SetWordWrap(true); f.pvText:SetJustifyV("TOP"); f.pvText:SetShadowOffset(0, 0)
                f.reset = btn(f, 150, 36, "ld_btn_dark", "Reset to default", 15); f.reset:SetPoint("BOTTOMLEFT", 22, 18)
                f.reset:SetScript("OnClick", function() if f.e then f.e:SetText(RULES_DEFAULT) end end)
                f.shareNote = T(f, 14, K.SOFT); f.shareNote:SetPoint("LEFT", f.reset, "RIGHT", 14, 0); f.shareNote:SetText("Saving shares this with every officer and recruiter.")
                local b2 = f.box:CreateTexture(nil, "BACKGROUND"); b2:SetColorTexture(0.01, 0.03, 0.06, 0.9); b2:SetAllPoints()
                f.e = CreateFrame("EditBox", nil, f.box); f.e:SetMultiLine(true); f.e:SetAutoFocus(false); f.e:SetMaxLetters(400)
                f.e:SetPoint("TOPLEFT", 10, -8); f.e:SetPoint("BOTTOMRIGHT", -10, 8); Art.RefFont(f.e, 16); f.e:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
                f.e:SetScript("OnEscapePressed", f.e.ClearFocus)
                f.box:EnableMouse(true); f.box:SetScript("OnMouseDown", function() f.e:SetFocus() end)
                f.save = btn(f, 100, 36, "ld_btn_gold", L["Save"], 16); f.save:SetPoint("BOTTOMRIGHT", -22, 18)
                f.cancel = btn(f, 100, 36, "ld_btn_dark", L["Cancel"], 16); f.cancel:SetPoint("RIGHT", f.save, "LEFT", -10, 0)
                f.cancel:SetScript("OnClick", function() f:Hide() end)
                f.save:SetScript("OnClick", function()
                    local E = GuildOS.EKO
                    if E and E:SetShared("recruitrules", { text = f.e:GetText() or "" }, "NORMAL") then f:Hide(); D.PaintRU() end
                end)
                if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSRecruitRulesEdit") end
                A.ruleEdit = f
            end
            local rec = GuildOS.EKO and GuildOS.EKO:GetShared("recruitrules")
            f.e:SetText(type(rec) == "table" and rec.text or RULES_DEFAULT)
            f.e:SetScript("OnTextChanged", function(self) if f.pvText then f.pvText:SetText(self:GetText() or "") end end)
            if f.pvText then f.pvText:SetText(f.e:GetText() or "") end
            f:Show(); f:Raise(); f.e:SetFocus()
        end)

        ---------------- layout: what is offered decides the shape
        function D.Layout()
            local W, Hh = A.dash:GetWidth(), A.dash:GetHeight()
            if not W or W < 50 or not Hh or Hh < 50 then return end
            local gap = 14
            local topCards = {}
            if subOffered("requests") then topCards[#topCards + 1] = D.jr end
            if subOffered("trials") then topCards[#topCards + 1] = D.tr end
            local botCards = {}
            if subOffered("claim") then botCards[#botCards + 1] = D.cl end
            botCards[#botCards + 1] = D.ru
            for _, c in ipairs({ D.jr, D.tr, D.cl, D.ru }) do c:Hide(); c:ClearAllPoints() end
            local topH = #topCards > 0 and math.floor((Hh - gap) * 0.50) or 0
            local botH = Hh - topH - (topH > 0 and gap or 0)
            if #topCards == 2 then
                local jrW = math.floor((W - gap) * 0.42)
                D.jr:SetPoint("TOPLEFT", 0, 0); D.jr:SetSize(jrW, topH); D.jr:Show()
                D.tr:SetPoint("TOPLEFT", jrW + gap, 0); D.tr:SetSize(W - jrW - gap, topH); D.tr:Show()
            elseif #topCards == 1 then
                topCards[1]:SetPoint("TOPLEFT", 0, 0); topCards[1]:SetSize(W, topH); topCards[1]:Show()
            end
            local by = topH > 0 and -(topH + gap) or 0
            if #botCards == 2 then
                local ruW = math.max(300, math.floor(W * 0.24))
                D.cl:SetPoint("TOPLEFT", 0, by); D.cl:SetSize(W - ruW - gap, botH); D.cl:Show()
                D.ru:SetPoint("TOPLEFT", W - ruW, by); D.ru:SetSize(ruW, botH); D.ru:Show()
            else
                D.ru:SetPoint("TOPLEFT", 0, by); D.ru:SetSize(W, botH); D.ru:Show()
            end
        end
        function D.Paint()
            D.Layout()
            D.PaintJR(); D.PaintTR(); D.PaintCL(); D.PaintRU()
            D.PaintChips()
            if GuildOS.RecruitPlus then GuildOS.RecruitPlus:PaintBadge() end
        end
        A.dash:SetScript("OnSizeChanged", function() D.Layout() end)
        A.dash:SetScript("OnShow", function() D.Paint() end)
        GuildOS.PeopleDashRefresh = function() if A.dash:IsVisible() then D.Paint() end end

        -- Pipeline, Activity, Analytics, Templates and Alumni (UI/RecruitPlusPanel.lua).
        do
            local X = GuildOS.RecruitPlusUI
            if X and X.BUILDERS then
                for _, key in ipairs(PLUS_KEYS) do
                    local okB, errB = pcall(X.BUILDERS[key], D.XH, A.views[key])
                    if not okB then GuildOS:RecordError("Recruitment " .. key .. ": " .. tostring(errB)) end
                end
            end
        end

        -- Back from a full list to the dashboard.
        A.back = btn(A.ppl, 190, 42, "ld_btn_dark", "<  " .. L["Back to People"], 17)
        A.back:SetPoint("TOPLEFT", A.ppl, "TOPLEFT", 0, -4)
        A.back:SetScript("OnClick", function() A.pplKey = nil; H.setView("people") end)
        function H.showPeople()
            local full = A.pplKey and subOffered(A.pplKey)
            A.dash:SetShown(not full); A.chips:SetShown(not full); A.pplHost:SetShown(full and true or false); A.back:SetShown(full and true or false)
            if full then openSub(A.pplKey) else D.Paint() end
        end
        function H.paintChips() if A.ppl:IsVisible() then if A.pplKey then return end; D.Paint() end end
        function H.firstPeople() return "requests" end


        ------------------------------------------------------------ the full Recruiting page, as a window
        A.pop = CreateFrame("Frame", "OutlawOSRecruitDetails", UIParent)
        A.pop:SetSize(1180, 780); A.pop:SetPoint("CENTER", 0, 10); A.pop:SetFrameStrata("DIALOG"); A.pop:SetToplevel(true)
        A.pop:EnableMouse(true); A.pop:SetMovable(true); A.pop:RegisterForDrag("LeftButton")
        A.pop:SetScript("OnDragStart", A.pop.StartMoving); A.pop:SetScript("OnDragStop", A.pop.StopMovingOrSizing)
        do
            local bg = A.pop:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.03, 0.05, 0.09, 0.97); bg:SetPoint("TOPLEFT", 6, -6); bg:SetPoint("BOTTOMRIGHT", -6, 6)
            local fr = Art.Ornate(A.pop, 28); fr:SetAllPoints(); fr:SetFrameLevel(A.pop:GetFrameLevel())
            A.popT = T(A.pop, 24, K.HEAD, "serifBold"); A.popT:SetPoint("TOPLEFT", 24, -18)
            local close = btn(A.pop, 34, 30, "ld_btn_dark", "\195\151", 18); close:SetPoint("TOPRIGHT", -18, -14)
            close:SetScript("OnClick", function() A.pop:Hide() end)
            if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSRecruitDetails") end
        end
        A.pop:Hide()
        A.pop:SetScript("OnHide", function() if A.rec:IsVisible() then H.Draw() end end)
        recruitingSub:SetParent(A.pop); recruitingSub:ClearAllPoints()
        recruitingSub:SetPoint("TOPLEFT", A.pop, "TOPLEFT", 24, -60); recruitingSub:SetPoint("BOTTOMRIGHT", A.pop, "BOTTOMRIGHT", -24, 20)
        function H.details(title, openKey)
            A.popT:SetText(title)
            A.pop:Show(); A.pop:Raise()
            recruitingSub:Show()
            for _, s in ipairs(sections) do recruitingOpen[s.key] = (s.key == openKey) or nil end
            local cw = 1180 - 48 - UI.SCROLL_GUTTER
            layoutW = cw
            recruitContent:SetWidth(cw)
            for _, f in ipairs(flex) do f.widget:SetWidth(math.max(80, cw - f.left - f.reserve)) end
            GuildOS:SafeCall(recruitingRefresh)
            C_Timer.After(0.05, function()
                local target
                for _, s in ipairs(sections) do if s.key == openKey then target = s end end
                local top = recruitContent:GetTop()
                local y = (target and target.head:GetTop() and top) and math.max(0, top - target.head:GetTop()) or 0
                local r = recruitScroll:GetVerticalScrollRange() or 0
                recruitScroll:SetVerticalScroll(math.min(y, r))
            end)
        end

        ------------------------------------------------------------ the info windows (questions, recruit info, roles and events, links)
        A.ip = CreateFrame("Frame", "OutlawOSRecruitInfoWindow", UIParent)
        A.ip:SetSize(900, 700); A.ip:SetPoint("CENTER", 0, 10); A.ip:SetFrameStrata("DIALOG"); A.ip:SetToplevel(true)
        A.ip:EnableMouse(true); A.ip:SetMovable(true); A.ip:RegisterForDrag("LeftButton")
        A.ip:SetScript("OnDragStart", A.ip.StartMoving); A.ip:SetScript("OnDragStop", A.ip.StopMovingOrSizing)
        do
            local bg = A.ip:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.03, 0.05, 0.09, 0.97); bg:SetPoint("TOPLEFT", 6, -6); bg:SetPoint("BOTTOMRIGHT", -6, 6)
            local fr = Art.Ornate(A.ip, 28); fr:SetAllPoints(); fr:SetFrameLevel(A.ip:GetFrameLevel())
            A.ipT = T(A.ip, 26, K.HEAD, "serifBold"); A.ipT:SetPoint("TOPLEFT", 26, -20)
            A.ipSub = T(A.ip, 15, K.SOFT); A.ipSub:SetPoint("TOPLEFT", A.ipT, "BOTTOMLEFT", 0, -6)
            local close = btn(A.ip, 34, 30, "ld_btn_dark", "\195\151", 18); close:SetPoint("TOPRIGHT", -18, -14)
            close:SetScript("OnClick", function() A.ip:Hide() end)
            if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSRecruitInfoWindow") end
        end
        A.ipScroll, A.ipContent = UI:CreateScrollFrame(A.ip, "OutlawOSRecruitInfoScroll")
        A.ipScroll:SetPoint("TOPLEFT", 26, -86); A.ipScroll:SetPoint("BOTTOMRIGHT", -44, 22)
        UI:BindScrollChildWidth(A.ipScroll, A.ipContent)
        A.ip:Hide()
        A.ipPool = {}
        local function ipClear()
            for _, w in ipairs(A.ipPool) do w:Hide() end
        end
        local function ipKeep(w) A.ipPool[#A.ipPool + 1] = w; return w end
        -- A read-only box that selects its whole text on a click, ready for Ctrl+C.
        local function copyBox(par, text, h)
            local f = CreateFrame("Frame", nil, par); f:SetHeight(h or 34)
            local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.01, 0.03, 0.06, 0.9); bg:SetAllPoints()
            local e = CreateFrame("EditBox", nil, f); e:SetPoint("TOPLEFT", 10, -6); e:SetPoint("BOTTOMRIGHT", -10, 6)
            e:SetMultiLine((h or 34) > 40); e:SetAutoFocus(false); Art.RefFont(e, 15); e:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
            e:SetText(text or "")
            e:SetScript("OnTextChanged", function(self, typed) if typed then self:SetText(text or ""); self:HighlightText() end end)
            e:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
            e:SetScript("OnEscapePressed", e.ClearFocus)
            f:EnableMouse(true); f:SetScript("OnMouseDown", function() e:SetFocus(); e:HighlightText() end)
            f.edit = e
            return f
        end
        local function copyBtn(par, box)
            local b = btn(par, 90, 30, "ld_btn_dark", L["Select"], 15); b:Fit(80)
            b:SetScript("OnClick", function() box.edit:SetFocus(); box.edit:HighlightText(); GuildOS:Print(L["Selected: press Ctrl+C to copy."]) end)
            return b
        end
        -- The small window that edits one Recruit Info block, saved to every OutlawOS user.
        local function editBlock(key, title)
            local f = A.ipEdit
            if not f then
                f = CreateFrame("Frame", "OutlawOSRecruitInfoEditArt", UIParent); f:SetSize(620, 340); f:SetPoint("CENTER", 0, 40)
                f:SetFrameStrata("FULLSCREEN_DIALOG"); f:EnableMouse(true); f:SetToplevel(true)
                local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.03, 0.05, 0.09, 0.98); bg:SetPoint("TOPLEFT", 6, -6); bg:SetPoint("BOTTOMRIGHT", -6, 6)
                local fr = Art.Ornate(f, 24); fr:SetAllPoints(); fr:SetFrameLevel(f:GetFrameLevel())
                f.t = T(f, 22, K.HEAD, "serifBold"); f.t:SetPoint("TOPLEFT", 22, -18)
                f.box = CreateFrame("Frame", nil, f); f.box:SetPoint("TOPLEFT", 22, -60); f.box:SetPoint("BOTTOMRIGHT", -22, 66)
                local b2 = f.box:CreateTexture(nil, "BACKGROUND"); b2:SetColorTexture(0.01, 0.03, 0.06, 0.9); b2:SetAllPoints()
                f.e = CreateFrame("EditBox", nil, f.box); f.e:SetMultiLine(true); f.e:SetAutoFocus(false); f.e:SetMaxLetters(1000)
                f.e:SetPoint("TOPLEFT", 10, -8); f.e:SetPoint("BOTTOMRIGHT", -10, 8); Art.RefFont(f.e, 16); f.e:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
                f.e:SetScript("OnEscapePressed", f.e.ClearFocus)
                f.box:EnableMouse(true); f.box:SetScript("OnMouseDown", function() f.e:SetFocus() end)
                f.save = btn(f, 100, 36, "ld_btn_gold", L["Save"], 16); f.save:SetPoint("BOTTOMRIGHT", -22, 18)
                f.cancel = btn(f, 100, 36, "ld_btn_dark", L["Cancel"], 16); f.cancel:SetPoint("RIGHT", f.save, "LEFT", -10, 0)
                f.cancel:SetScript("OnClick", function() f:Hide() end)
                if UISpecialFrames then table.insert(UISpecialFrames, "OutlawOSRecruitInfoEditArt") end
                A.ipEdit = f
            end
            f.t:SetText(title)
            f.e:SetText(RI:Text(key) or "")
            f.save:SetScript("OnClick", function()
                if RI:Save(key, f.e:GetText() or "") then f:Hide(); H.info(A.ipMode)
                else GuildOS:Print(L["You may not edit this block."]) end
            end)
            f:Show(); f:Raise(); f.e:SetFocus()
        end

        function H.info(mode)
            A.ipMode = mode
            ipClear()
            local c = A.ipContent
            local w = 900 - 26 - 44 - 10
            local y = 0
            local function head(text)
                local fs = ipKeep(T(c, 20, K.HEAD, "serifBold")); fs:Show(); fs:SetText(text)
                fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", 0, -y); y = y + 30
                return fs
            end
            local function para(text, col, size)
                local fs = ipKeep(T(c, size or 16, col or K.IVORY)); fs:Show(); fs:SetWordWrap(true); fs:SetSpacing(4)
                fs:SetWidth(w); fs:SetText(text); fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", 0, -y)
                y = y + math.ceil(fs:GetStringHeight() or 18) + 8
                return fs
            end
            local function rule()
                local r = ipKeep(c:CreateTexture(nil, "ARTWORK")); r:Show(); r:SetColorTexture(0.75, 0.58, 0.32, 0.3); r:SetHeight(1)
                r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(y + 6)); r:SetPoint("TOPRIGHT", c, "TOPRIGHT", 0, -(y + 6)); y = y + 20
            end
            if mode == "faq" then
                A.ipT:SetText(L["Commonly Asked Questions"])
                A.ipSub:SetText(L["Ready-made answers for recruits. Click one, then press Ctrl+C to copy it."])
                for i, item in ipairs(FAQ or {}) do
                    if i > 1 then rule() end
                    head(item.q)
                    local box = ipKeep(copyBox(c, item.a, 76)); box:Show()
                    box:ClearAllPoints(); box:SetPoint("TOPLEFT", 0, -y); box:SetWidth(w - 100)
                    local cb = ipKeep(copyBtn(c, box)); cb:Show(); cb:ClearAllPoints(); cb:SetPoint("TOPRIGHT", c, "TOPLEFT", w, -y)
                    y = y + 84
                end
            elseif mode == "info" then
                A.ipT:SetText(L["Recruit Info"])
                A.ipSub:SetText(L["The guild's own words for recruits. Everyone sees the same text."])
                local BLOCKS = { { "schedule", L["Raid schedule"] }, { "expectations", L["What we expect"] },
                    { "ranks", L["Ranks"] }, { "progress", L["Content progress"] } }
                for i, b in ipairs(BLOCKS) do
                    if i > 1 then rule() end
                    local top = y
                    head(b[2])
                    if RI:CanEdit(b[1]) then
                        local e = ipKeep(btn(c, 90, 30, "ld_btn_dark", L["Edit"], 15)); e:Show(); e:Fit(80)
                        e:ClearAllPoints(); e:SetPoint("TOPRIGHT", c, "TOPLEFT", w, -top)
                        e:SetScript("OnClick", function() editBlock(b[1], b[2]) end)
                    end
                    local txt = RI:Text(b[1]) or ""
                    para(txt ~= "" and txt or L["Nothing written yet."], txt ~= "" and K.IVORY or K.SOFT)
                    local by, at = RI:Edited(b[1])
                    if by then para(string.format(L["Last edited by %s, %s"], by, GuildOS:LocalDate("%a %d %b %H:%M", at or 0)), K.SOFT, 13) end
                end
            elseif mode == "roles" then
                A.ipT:SetText(L["Roles & Events"])
                A.ipSub:SetText(L["What the Recruitment Beacon asks for, and what is on the guild calendar."])
                head(L["Roles we need"])
                local needs = RI:NeedsText()
                para(needs or L["No roles listed: turn the Recruitment Beacon on and pick roles in its Edit window."], needs and K.IVORY or K.SOFT)
                rule()
                head(L["Upcoming events"])
                local ev = RI:EventsText(10)
                para(#ev > 0 and table.concat(ev, "\n") or L["No events on the calendar."], #ev > 0 and K.IVORY or K.SOFT)
            elseif mode == "links" then
                A.ipT:SetText(L["Links"])
                A.ipSub:SetText(L["Click a link, then press Ctrl+C to copy it."])
                local LINKS = {
                    { L["OutlawOS addon (CurseForge)"], "https://www.curseforge.com/wow/addons/outlawos" },
                    { L["Eastern Kingdoms Outlaws on guildos.me"], "https://guildos.me/g/eastern-kingdoms-outlaws-normal-us" },
                    { L["Discord"], "https://discord.gg/AdD9kFnQWu" },
                }
                for i, ln in ipairs(LINKS) do
                    if i > 1 then rule() end
                    head(ln[1])
                    local box = ipKeep(copyBox(c, ln[2], 36)); box:Show(); box:ClearAllPoints(); box:SetPoint("TOPLEFT", 0, -y); box:SetWidth(w - 100)
                    local cb = ipKeep(copyBtn(c, box)); cb:Show(); cb:ClearAllPoints(); cb:SetPoint("TOPRIGHT", c, "TOPLEFT", w, -y)
                    y = y + 46
                end
            end
            c:SetHeight(math.max(10, y + 10))
            A.ipScroll:SetVerticalScroll(0)
            A.ip:Show(); A.ip:Raise()
        end
        if RI and RI.Listen then RI:Listen(function() if A.ip:IsShown() then H.info(A.ipMode) end end) end

        ------------------------------------------------------------ Recruit: Ad Poster
        A.ad = card(A.rec, L["Ad Poster"])
        A.adPill = pill(A.ad, function()
            if R then R:Toggle(); H.Draw() end
        end)
        A.adPill:SetPoint("TOPRIGHT", -20, -16)
        tip(A.adPill, L["Blizzard needs a click to post to channels, so a popup appears each interval."])
        A.adState = T(A.ad, 17, K.GREEN); A.adState:SetPoint("RIGHT", A.adPill, "LEFT", -10, 0)
        A.everyL = T(A.ad, 17, K.CREAM); A.everyL:SetText(L["Post every (sec):"]); A.everyL:SetPoint("TOPLEFT", 20, -72)
        A.every = input(A.ad, 96, 34, true, 5); A.every:SetPoint("LEFT", A.everyL, "RIGHT", 10, 0)
        A.everySave = btn(A.ad, 90, 34, "ld_btn_dark", L["Save"], 16); A.everySave:Fit(80); A.everySave:SetPoint("LEFT", A.every, "RIGHT", 10, 0)
        A.sendNow = btn(A.ad, 120, 34, "ld_btn_dark", L["Send Now"], 16); A.sendNow:Fit(110); A.sendNow:SetPoint("LEFT", A.everySave, "RIGHT", 10, 0)
        local function saveEvery()
            local val = tonumber(A.every.edit:GetText())
            if val and val >= 60 then
                GuildOS.db.recruitment.interval = val
                if R then R:MarkEdited() end
                GuildOS:Print(string.format(L["Interval set to %ds."], val))
            else
                A.every.edit:SetText(tostring(GuildOS.db.recruitment.interval or 120))
                GuildOS:Print(L["At least 60 seconds."])
            end
            A.every.edit:ClearFocus()
        end
        A.everySave:SetScript("OnClick", saveEvery); A.every.edit:SetScript("OnEnterPressed", saveEvery)
        A.sendNow:SetScript("OnClick", function() if R then R:DoSendRecruitmentMessage(); C_Timer.After(0.5, H.Draw) end end)
        A.last = T(A.ad, 14, K.SOFT); A.last:SetPoint("LEFT", A.sendNow, "RIGHT", 14, 0)
        A.msgL = T(A.ad, 17, K.CREAM); A.msgL:SetText(L["Message:"])
        A.msgSave = btn(A.ad, 80, 28, "ld_btn_dark", L["Save"], 14); A.msgSave:Fit(70)
        A.msgBox = CreateFrame("Frame", nil, A.ad)
        do
            local bg = A.msgBox:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.01, 0.03, 0.06, 0.9); bg:SetAllPoints()
            local ln = A.msgBox:CreateTexture(nil, "BORDER"); ln:SetColorTexture(0.75, 0.58, 0.32, 0.45)
            ln:SetPoint("TOPLEFT", -1, 1); ln:SetPoint("BOTTOMRIGHT", 1, -1)
            bg:SetDrawLayer("BACKGROUND", 1); ln:SetDrawLayer("BACKGROUND", 0)
        end
        A.msg = CreateFrame("EditBox", nil, A.msgBox); A.msg:SetMultiLine(true); A.msg:SetAutoFocus(false)
        A.msg:SetPoint("TOPLEFT", 10, -8); A.msg:SetPoint("BOTTOMRIGHT", -10, 8); A.msg:SetMaxLetters(255)
        Art.RefFont(A.msg, 16); A.msg:SetTextColor(K.IVORY[1], K.IVORY[2], K.IVORY[3])
        A.msg:SetScript("OnEscapePressed", A.msg.ClearFocus)
        A.msgBox:EnableMouse(true); A.msgBox:SetScript("OnMouseDown", function() A.msg:SetFocus() end)
        local function saveMsg()
            local txt = (A.msg:GetText() or ""):gsub("[\r\n]+", " ")
            if txt == "" then return end
            local problem = R and R.ChatTextProblem and R.ChatTextProblem(txt)
            if problem then return GuildOS:Print(problem) end
            GuildOS.db.recruitment.message = txt
            if R then R:MarkEdited() end
            GuildOS:Print(L["Recruitment message updated."])
            A.msg:ClearFocus(); A.dirty = nil; H.Draw()
        end
        A.msgSave:SetScript("OnClick", saveMsg)
        A.msg:SetScript("OnEnterPressed", saveMsg)
        A.msg:SetScript("OnTextChanged", function(self, typed)
            if typed then
                local t = self:GetText() or ""
                if t:find("[\r\n]") then self:SetText((t:gsub("[\r\n]+", " "))) end
                A.dirty = true
                H.paintPreview()
            end
        end)
        A.prevL = T(A.ad, 17, K.CREAM); A.prevL:SetText(L["Live Preview"])
        A.prevBox = CreateFrame("Frame", nil, A.ad)
        do
            local bg = A.prevBox:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.01, 0.03, 0.06, 0.9); bg:SetAllPoints()
        end
        A.prev = T(A.prevBox, 14, K.IVORY); A.prev:SetPoint("TOPLEFT", 10, -8); A.prev:SetPoint("BOTTOMRIGHT", -10, 8)
        A.prev:SetWordWrap(true); A.prev:SetJustifyV("TOP"); A.prev:SetSpacing(2)
        A.count = T(A.ad, 14, K.SOFT, nil, "RIGHT")
        A.checkL = T(A.ad, 17, K.CREAM); A.checkL:SetText(L["Ad Check:"])
        A.checkChips = {}
        for i = 1, 4 do
            local c = CreateFrame("Frame", nil, A.ad); c:SetHeight(28)
            local bg = c:CreateTexture(nil, "BACKGROUND"); bg:SetColorTexture(0.10, 0.14, 0.10, 0.85); bg:SetAllPoints(); c.bg = bg
            c.ic = c:CreateTexture(nil, "ARTWORK"); c.ic:SetSize(16, 16); c.ic:SetPoint("LEFT", 6, 0)
            c.t = T(c, 14, K.IVORY); c.t:SetPoint("LEFT", c.ic, "RIGHT", 6, 0)
            c:EnableMouse(true)
            tip(c, function() return c.full end)
            A.checkChips[i] = c
        end
        local function previewLine(text)
            local name, num, label
            for _, ch in ipairs(GuildOS.db.recruitment.channels or {}) do
                local n = R:ChannelName(ch)
                local id, full = GetChannelName(n)
                if (tonumber(id) or 0) > 0 then name, num, label = n, tonumber(id), full; break end
            end
            local msg = GuildOS:SanitizeUserText(R:ExpandFields(text), R.MSG_MAX)
            if not name then return nil, msg end
            if GuildOS.Compat.ChannelHidesRaidIcons(name, num) then msg = R:_StripRaidIcons(msg) end
            return string.format("[%d. %s] %s:", num, type(label) == "string" and label ~= "" and label or name, GuildOS.Compat.PlayerName() or ""), msg
        end
        function H.paintPreview()
            local text = A.msg:GetText() or ""
            local head, msg = previewLine(text)
            A.prev:SetText((head and ("|cff9c8f78" .. head .. "|r ") or ("|cff9c8f78" .. L["(not in any of its channels)"] .. "|r ")) .. (msg or ""))
            local n = #R:ExpandFields(text)
            A.count:SetText(string.format("%d/%d", n, R.MSG_MAX))
            if n > R.MSG_MAX then A.count:SetTextColor(K.RED[1], K.RED[2], K.RED[3]) else A.count:SetTextColor(K.SOFT[1], K.SOFT[2], K.SOFT[3]) end
            local x = 0
            for i, item in ipairs(R:AdChecklist(text)) do
                local c = A.checkChips[i]
                if c then
                    c.full = item.label
                    c.t:SetText((item.label:match("^([^:]+):") or item.label))
                    c.ic:SetTexture(item.ok and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\RaidFrame\\ReadyCheck-NotReady")
                    if item.ok then c.bg:SetColorTexture(0.10, 0.18, 0.10, 0.85) else c.bg:SetColorTexture(0.22, 0.10, 0.08, 0.85) end
                    c:SetWidth(math.ceil(c.t:GetStringWidth() or 60) + 40)
                    c:ClearAllPoints(); c:SetPoint("LEFT", A.checkL, "RIGHT", 12 + x, 0)
                    x = x + c:GetWidth() + 8
                end
            end
        end

        ------------------------------------------------------------ Recruit: This Week
        A.wk = card(A.rec, L["This Week"])
        A.wkN, A.wkL = {}, {}
        for i, lbl in ipairs({ L["Posts"], L["Join Requests"], L["Invites"] }) do
            A.wkN[i] = T(A.wk, 44, K.CREAM, "serifBold"); A.wkL[i] = T(A.wk, 18, K.IVORY); A.wkL[i]:SetText(lbl)
        end
        A.wkRule = A.wk:CreateTexture(nil, "ARTWORK"); A.wkRule:SetColorTexture(0.75, 0.58, 0.32, 0.35); A.wkRule:SetHeight(1)
        A.byL = T(A.wk, 17, K.CREAM); A.byL:SetText(L["By Channel:"])
        A.by = T(A.wk, 17, K.IVORY); A.by:SetWordWrap(true)
        A.wkLast = T(A.wk, 14, K.SOFT); A.wkLast:SetWordWrap(true); A.wkLast:SetSpacing(4)

        ------------------------------------------------------------ Recruit: Channels & Posting
        A.ch = card(A.rec, L["Channels & Posting"])
        A.chBtns = {}
        for _, ch in ipairs(R:PresetChannels()) do
            local b = btn(A.ch, 150, 36, "ld_btn_dark", ch, 16, "Interface\\RaidFrame\\ReadyCheck-Ready")
            b._ch = ch
            b:SetScript("OnClick", function()
                local chs = GuildOS.db.recruitment.channels
                if not R:RemoveChannel(chs, ch) then R:AddChannel(chs, ch) end
                if R.MarkEdited then R:MarkEdited() end
                H.Draw()
            end)
            A.chBtns[#A.chBtns + 1] = b
        end
        A.custom = {}
        A.otherL = T(A.ch, 17, K.CREAM); A.otherL:SetText(L["Other channel:"])
        A.other = input(A.ch, 150, 34, false, 31)
        A.otherAdd = btn(A.ch, 80, 34, "ld_btn_dark", L["Add"], 16); A.otherAdd:Fit(70)
        local function addOther()
            local txt = A.other.edit:GetText() or ""
            if R:AddChannel(GuildOS.db.recruitment.channels, txt) then
                A.other.edit:SetText(""); if R.MarkEdited then R:MarkEdited() end
            elseif strtrim(txt) ~= "" then
                GuildOS:Print(L["Already posting to: |cffFFFFFF"] .. strtrim(txt) .. "|r")
            end
            A.other.edit:ClearFocus(); H.Draw()
        end
        A.otherAdd:SetScript("OnClick", addOther); A.other.edit:SetScript("OnEnterPressed", addOther)
        A.whoL = T(A.ch, 17, K.CREAM); A.whoL:SetText(L["Who posts the ad:"])
        A.who = T(A.ch, 16, K.IVORY); A.who:SetText(table.concat(R.POST_RANKS or {}, ", "))
        A.bcast = btn(A.ch, 240, 40, "ld_btn_dark", L["Broadcast to Staff"], 17, "Interface\\Icons\\Spell_Holy_PrayerOfSpirit"); A.bcast:Fit(220)
        A.bcast:SetScript("OnClick", function() if R then R:BroadcastStatus() end end)
        A.bcastN = T(A.ch, 14, K.SOFT); A.bcastN:SetText(L["Share your ad and settings with all officers and recruiters."]); A.bcastN:SetWordWrap(true)

        ------------------------------------------------------------ Recruit: Welcome & Beacon
        A.wb = card(A.rec, L["Welcome & Beacon"])
        A.wbSep = A.wb:CreateTexture(nil, "ARTWORK"); A.wbSep:SetColorTexture(0.75, 0.58, 0.32, 0.35); A.wbSep:SetWidth(1)
        A.wT = T(A.wb, 19, K.CREAM, "serifBold"); A.wT:SetText(L["Welcome Message"]); A.wT:SetWordWrap(true)
        A.wPill = pill(A.wb, function()
            GuildOS.db.recruitment.welcomeEnabled = not GuildOS.db.recruitment.welcomeEnabled
            GuildOS:Print(string.format(L["Welcome message %s."], GuildOS.db.recruitment.welcomeEnabled and L["enabled"] or L["disabled"]))
            H.Draw()
        end)
        A.wD = T(A.wb, 15, K.IVORY); A.wD:SetWordWrap(true); A.wD:SetSpacing(4); A.wD:SetText(L["Greets new members in guild chat and shares the Discord link."])
        A.wEdit = btn(A.wb, 90, 34, "ld_btn_dark", L["Edit"], 16); A.wEdit:Fit(80)
        A.wEdit:SetScript("OnClick", function() H.details(L["Welcome Message (New Members)"], "welcome") end)
        A.wCopy = btn(A.wb, 90, 34, "ld_btn_dark", L["Copy Info"], 16); A.wCopy:Fit(90)
        tip(A.wCopy, L["The Discord and OutlawOS line to paste or whisper to a recruit."])
        A.wCopy:SetScript("OnClick", function()
            local msg = R and R:InfoMessage()
            if not msg then return GuildOS:Print(L["Set the Discord link first."]) end
            GuildOS:ShowExportPopup(L["Discord and OutlawOS info"], msg, 120)
        end)
        A.bT = T(A.wb, 19, K.CREAM, "serifBold"); A.bT:SetText(L["Recruitment Beacon"])
        A.bPill = pill(A.wb, function()
            local RB = GuildOS.RecruitBeacon
            local ad = RB and RB:GetAd()
            if not ad then return end
            RB:SetAdField("enabled", not ad.enabled)
            if ad.enabled and RB.Broadcast then pcall(RB.Broadcast, RB) end
            H.Draw()
        end)
        A.bS = T(A.wb, 16, K.GREEN)
        A.bD = T(A.wb, 15, K.IVORY); A.bD:SetWordWrap(true); A.bD:SetSpacing(4); A.bD:SetText(L["An ad for players with the OutlawOS addon. It keeps spreading even while you're offline."])
        A.bEdit = btn(A.wb, 90, 34, "ld_btn_dark", L["Edit"], 16); A.bEdit:Fit(80)
        A.bEdit:SetScript("OnClick", function() if GuildOS.ShowRecruitBeacon then GuildOS:ShowRecruitBeacon() end end)

        ------------------------------------------------------------ Recruit: FAQ & Recruit Info
        A.fq = card(A.rec, L["FAQ & Recruit Info"])
        A.fqBtns = {
            btn(A.fq, 240, 52, "ld_btn_dark", L["Commonly Asked Questions"], 17, "Interface\\Icons\\INV_Misc_QuestionMark"),
            btn(A.fq, 200, 52, "ld_btn_dark", L["Recruit Info"], 17, "Interface\\Icons\\INV_Misc_Book_09"),
            btn(A.fq, 220, 52, "ld_btn_dark", L["Roles & Events"], 17, "Interface\\Icons\\INV_Misc_Note_01"),
            btn(A.fq, 160, 52, "ld_btn_dark", L["Links"], 17, "Interface\\Icons\\INV_Letter_15"),
            btn(A.fq, 240, 52, "ld_btn_dark", L["All Recruiting Settings"], 17, "Interface\\Icons\\INV_Misc_Gear_01"),
        }
        for _, b in ipairs(A.fqBtns) do b:Fit(150) end
        A.fqBtns[1]:SetScript("OnClick", function() H.info("faq") end)
        A.fqBtns[2]:SetScript("OnClick", function() H.info("info") end)
        A.fqBtns[3]:SetScript("OnClick", function() H.info("roles") end)
        A.fqBtns[4]:SetScript("OnClick", function() H.info("links") end)
        A.fqBtns[5]:SetScript("OnClick", function() H.details(L["Recruiting"], nil) end)
        tip(A.fqBtns[5], L["Every recruiting setting on one page, as it was before."])

        ------------------------------------------------------------ paint and layout
        function H.paint()
            local s = GuildOS.db.recruitment
            local on = s.enabled and true or false
            A.adPill:Paint(on)
            A.adState:SetText(on and L["Posting"] or "")
            if not A.every.edit:HasFocus() then A.every.edit:SetText(tostring(s.interval or 120)) end
            if not A.msg:HasFocus() and not A.dirty then A.msg:SetText(s.message or "") end
            H.paintPreview()
            local sum = R:Summary()
            A.last:SetText(sum.last and string.format(L["Last posted %s by %s"], date("%a ", sum.last.at) .. date("%H:%M", sum.last.at), sum.last.by or "") or L["No posts logged yet."])
            local vals = { sum.posts, sum.requests, sum.invited }
            for i = 1, 3 do A.wkN[i]:SetText(tostring(vals[i] or 0)) end
            local chans = {}
            for ch, n in pairs(sum.perChannel or {}) do chans[#chans + 1] = { ch, n } end
            table.sort(chans, function(a, b) return a[2] > b[2] end)
            local parts = {}
            for _, c in ipairs(chans) do parts[#parts + 1] = c[1] .. "  |cffe6c271" .. c[2] .. "|r" end
            A.by:SetText(#parts > 0 and table.concat(parts, "     ") or "|cff9a9a9a" .. L["none yet"] .. "|r")
            A.wkLast:SetText(L["Joins are not counted by channel: WoW does not say which channel a player read the ad in."])
            -- channels
            for _, b in ipairs(A.chBtns) do
                local onC = R:HasChannel(s.channels, b._ch)
                b:SetFace(onC and "ld_btn_gold" or "ld_btn_dark")
                b.icon:SetTexture(onC and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\Buttons\\UI-CheckBox-Up")
                b:Fit(120)
            end
            local customs = {}
            for _, ch in ipairs(s.channels or {}) do
                local preset = false
                for _, b in ipairs(A.chBtns) do if R:HasChannel({ b._ch }, ch) then preset = true end end
                if not preset then customs[#customs + 1] = ch end
            end
            for i = 1, math.max(#customs, #A.custom) do
                local ch = customs[i]
                local b = A.custom[i]
                if ch and not b then
                    b = btn(A.ch, 120, 36, "ld_btn_gold", "", 16, "Interface\\RaidFrame\\ReadyCheck-Ready")
                    b:SetScript("OnClick", function(self) R:RemoveChannel(GuildOS.db.recruitment.channels, self._ch); if R.MarkEdited then R:MarkEdited() end; H.Draw() end)
                    tip(b, L["Click to stop posting to this channel."])
                    A.custom[i] = b
                end
                if b then
                    b:SetShown(ch ~= nil)
                    if ch then b._ch = ch; b.label:SetText(ch); b:Fit(100) end
                end
            end
            A.customN = #customs
            -- welcome and beacon
            A.wPill:Paint(s.welcomeEnabled and true or false)
            local RB = GuildOS.RecruitBeacon
            local bad = RB and RB:GetAd()
            local bOn = bad and bad.enabled and true or false
            A.bPill:Paint(bOn)
            A.bS:SetText(bOn and L["Broadcasting"] or "|cff9a9a9a" .. L["Off"] .. "|r")
        end

        function H.layout()
            local W = (A.rec:GetWidth() or 1500)
            local Ht = (A.rec:GetHeight() or 900)
            local GAPc = 14
            local lW = math.floor((W - GAPc) * 0.62)
            local rW = W - lW - GAPc
            local adH = 352
            A.ad:ClearAllPoints(); A.ad:SetPoint("TOPLEFT", 0, 0); A.ad:SetSize(lW, adH)
            A.wk:ClearAllPoints(); A.wk:SetPoint("TOPLEFT", A.ad, "TOPRIGHT", GAPc, 0); A.wk:SetSize(rW, adH)
            -- ad internals
            local half = math.floor((lW - 60) * 0.55)
            A.msgL:ClearAllPoints(); A.msgL:SetPoint("TOPLEFT", 20, -124)
            A.msgSave:ClearAllPoints(); A.msgSave:SetPoint("TOPRIGHT", A.ad, "TOPLEFT", 20 + half, -118)
            A.msgBox:ClearAllPoints(); A.msgBox:SetPoint("TOPLEFT", 20, -152); A.msgBox:SetSize(half, 132)
            A.prevL:ClearAllPoints(); A.prevL:SetPoint("TOPLEFT", 20 + half + 20, -124)
            A.prevBox:ClearAllPoints(); A.prevBox:SetPoint("TOPLEFT", 20 + half + 20, -152); A.prevBox:SetSize(lW - half - 60, 132)
            A.count:ClearAllPoints(); A.count:SetPoint("TOPRIGHT", A.prevBox, "BOTTOMRIGHT", 0, -4)
            A.checkL:ClearAllPoints(); A.checkL:SetPoint("TOPLEFT", 20, -310)
            -- this week
            local third = math.floor((rW - 40) / 3)
            for i = 1, 3 do
                A.wkN[i]:ClearAllPoints(); A.wkN[i]:SetPoint("TOPLEFT", A.wk, "TOPLEFT", 20 + (i - 1) * third, -72)
                A.wkL[i]:ClearAllPoints(); A.wkL[i]:SetPoint("TOPLEFT", A.wkN[i], "BOTTOMLEFT", 2, -2)
            end
            A.wkRule:ClearAllPoints(); A.wkRule:SetPoint("TOPLEFT", 18, -170); A.wkRule:SetPoint("TOPRIGHT", -18, -170)
            A.byL:ClearAllPoints(); A.byL:SetPoint("TOPLEFT", 20, -188)
            A.by:ClearAllPoints(); A.by:SetPoint("TOPLEFT", A.byL, "BOTTOMLEFT", 0, -8); A.by:SetWidth(rW - 40)
            A.wkLast:ClearAllPoints(); A.wkLast:SetPoint("BOTTOMLEFT", 20, 18); A.wkLast:SetWidth(rW - 40)
            -- middle row
            local midH = 250
            local cW = math.floor((W - GAPc) * 0.55)
            A.ch:ClearAllPoints(); A.ch:SetPoint("TOPLEFT", A.ad, "BOTTOMLEFT", 0, -GAPc); A.ch:SetSize(cW, midH)
            A.wb:ClearAllPoints(); A.wb:SetPoint("TOPLEFT", A.ch, "TOPRIGHT", GAPc, 0); A.wb:SetSize(W - cW - GAPc, midH)
            local x = 20
            for _, b in ipairs(A.chBtns) do b:ClearAllPoints(); b:SetPoint("TOPLEFT", A.ch, "TOPLEFT", x, -66); x = x + b:GetWidth() + 10 end
            for i = 1, (A.customN or 0) do local b = A.custom[i]; b:ClearAllPoints(); b:SetPoint("TOPLEFT", A.ch, "TOPLEFT", x, -66); x = x + b:GetWidth() + 10 end
            A.otherL:ClearAllPoints(); A.otherL:SetPoint("TOPLEFT", 20, -122)
            A.other:ClearAllPoints(); A.other:SetPoint("LEFT", A.otherL, "RIGHT", 10, 0)
            A.otherAdd:ClearAllPoints(); A.otherAdd:SetPoint("LEFT", A.other, "RIGHT", 10, 0)
            A.whoL:ClearAllPoints(); A.whoL:SetPoint("TOPLEFT", 20, -164)
            A.who:ClearAllPoints(); A.who:SetPoint("LEFT", A.whoL, "RIGHT", 10, 0); A.who:SetWidth(cW - 60 - (A.whoL:GetStringWidth() or 150))
            A.bcast:ClearAllPoints(); A.bcast:SetPoint("BOTTOMLEFT", 20, 18)
            A.bcastN:ClearAllPoints(); A.bcastN:SetPoint("LEFT", A.bcast, "RIGHT", 14, 0); A.bcastN:SetPoint("RIGHT", A.ch, "RIGHT", -20, 0)
            -- welcome & beacon
            local wbW = W - cW - GAPc
            local hw = math.floor((wbW - 40) / 2)
            A.wbSep:ClearAllPoints(); A.wbSep:SetPoint("TOP", A.wb, "TOPLEFT", 20 + hw, -62); A.wbSep:SetPoint("BOTTOM", A.wb, "BOTTOMLEFT", 20 + hw, 18)
            A.wT:ClearAllPoints(); A.wT:SetPoint("TOPLEFT", 20, -66); A.wT:SetWidth(hw - 120)
            A.wPill:ClearAllPoints(); A.wPill:SetPoint("TOPRIGHT", A.wb, "TOPLEFT", 20 + hw - 14, -62)
            A.wD:ClearAllPoints(); A.wD:SetPoint("TOPLEFT", 20, -112); A.wD:SetWidth(hw - 20)
            A.wEdit:ClearAllPoints(); A.wEdit:SetPoint("BOTTOMRIGHT", A.wb, "BOTTOMLEFT", 20 + hw - 14, 18)
            A.wCopy:ClearAllPoints(); A.wCopy:SetPoint("RIGHT", A.wEdit, "LEFT", -8, 0)
            local bx = 20 + hw + 16
            A.bT:ClearAllPoints(); A.bT:SetPoint("TOPLEFT", bx, -66)
            A.bPill:ClearAllPoints(); A.bPill:SetPoint("TOPRIGHT", -20, -62)
            A.bS:ClearAllPoints(); A.bS:SetPoint("TOPLEFT", A.bT, "BOTTOMLEFT", 0, -4)
            A.bD:ClearAllPoints(); A.bD:SetPoint("TOPLEFT", bx, -124); A.bD:SetWidth(hw - 24)
            A.bEdit:ClearAllPoints(); A.bEdit:SetPoint("BOTTOMRIGHT", -20, 18)
            -- faq
            A.fq:ClearAllPoints(); A.fq:SetPoint("TOPLEFT", A.ch, "BOTTOMLEFT", 0, -GAPc); A.fq:SetSize(W, 140)
            local fx = 20
            local need = 0
            for _, b in ipairs(A.fqBtns) do b:Fit(150); need = need + b:GetWidth() + 12 end
            local sc = math.min(1, (W - 40) / need)
            for _, b in ipairs(A.fqBtns) do
                b:SetWidth(math.floor(b:GetWidth() * sc))
                b:ClearAllPoints(); b:SetPoint("TOPLEFT", A.fq, "TOPLEFT", fx, -68); fx = fx + b:GetWidth() + 12
            end
        end

        function H.Draw()
            if not A.rec:IsVisible() then return end
            for _, fn in ipairs({ H.paint, H.layout }) do
                local ok, err = pcall(fn)
                if not ok and not H.warned then H.warned = true; GuildOS:Print("Recruitment: " .. tostring(err)) end
            end
        end
        A.rec:SetScript("OnShow", function() H.Draw(); C_Timer.After(0.05, H.Draw) end)
        A.rec:SetScript("OnSizeChanged", function() H.Draw() end)
        local since = 0
        A.rec:SetScript("OnUpdate", function(_, el) since = since + el; if since >= 3 then since = 0; H.Draw() end end)
        if Art.OnFontsRedrawn then Art.OnFontsRedrawn(A.rec, function() H.Draw() end) end
        if GuildOS.JoinRequests and GuildOS.JoinRequests.Listen then GuildOS.JoinRequests:Listen(function() if A.ppl:IsVisible() then H.paintChips() end end) end

        -- The old sub-tab keys still land: Recruiting is the Recruit view, Scanner its own, the rest People.
        root.SelectSub = function(key)
            if key == "scanner" then H.setView("scanner")
            elseif PLUS_SET[key] then H.setView(key)
            elseif key == "requests" or key == "trials" or key == "claim" then
                if subOffered(key) then A.pplKey = key end
                H.setView("people")
            else H.setView("recruit") end
        end
        root:SetScript("OnShow", function() H.setView(A.view or "recruit") end)
        recruitingSub:Hide()
        H.setView("recruit")
        end)
        if not okArt then GuildOS:Print("Recruitment art could not start: " .. tostring(errArt)) end
    end
end


----------------------------------------------------------------------
-- The outlaw art for the Ledger (the reference): framed KPI cards with their glyphs, the filter rail in
-- four framed boxes (Filters, Quick, Ranks with groups that open, Classes) and Clear Filters, a framed
-- toolbar of cut buttons, and the table in an ornate frame under its gold header band. Only the look
-- changes: every button, filter and column is the one the roster built.
----------------------------------------------------------------------
local LEDGER_LABELS = {
    name = "Member", level = "Lvl", class = "Class", avgIlvl = "iLvl", race = "Race", lastSeen = "Last Seen",
    professions = "Professions", zone = "Zone", note = "Note", officerNote = "Officer Note", rank = "Rank",
    offline = "Offline", spec = "Spec", roles = "Roles", main = "Main", version = "Version",
    enchants = "Enchants", mplus = "M+", attendance = "Att.", core = "Core", dkp = "DKP", loot = "Loot",
    trial = "Trial", gosNote = "GOS Note", joined = "Joined", lvlgain = "Gained", discord = "Discord", playtimes = "Plays",
}
local KPI_ART = {
    members = { "ld_k1", "Members" }, players = { "ld_k2", "Players" }, online = { "ld_k3", "Online" },
    offon = { "ld_k4", "Officer+ Online" }, recon = { "ld_k5", "Recruiters Online" },
    activity = { "ld_k3", "Avg Activity" }, ilvl = { "ld_k6", "Avg iLvl at 60" }, att = { "ld_k4", "Avg Attendance" },
    addon = { "ld_k7", "With OutlawOS" },
}
local GROUP_ICON = { Leadership = "ld_r6", Oathsworn = "ld_r7", Prospects = "ld_r8", Alts = "ld_r9", Other = "ld_r10" }
local LW8 = "Interface\\Buttons\\WHITE8x8"
local LIVORY, LCREAM = { 0.93, 0.90, 0.83 }, { 0.98, 0.94, 0.85 }

local function ltex(p, name, layer, sub)
    local t = p:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetTexture(GuildOS.Art.Tex(name))
    return t
end
-- A texture cut into nine: corners keep their size, the edges and the middle stretch.
local function lslice(f, name, cw, ch, fx, fy, layer, sub)
    local function mk(l, r, t, b)
        local x = ltex(f, name, layer or "BACKGROUND", sub or 0); x:SetTexCoord(l, r, t, b); return x
    end
    local TL, TR = mk(0, fx, 0, fy), mk(1 - fx, 1, 0, fy)
    local BL, BR = mk(0, fx, 1 - fy, 1), mk(1 - fx, 1, 1 - fy, 1)
    local T, B = mk(fx, 1 - fx, 0, fy), mk(fx, 1 - fx, 1 - fy, 1)
    local Lf, Rt = mk(0, fx, fy, 1 - fy), mk(1 - fx, 1, fy, 1 - fy)
    local M = mk(fx, 1 - fx, fy, 1 - fy)
    TL:SetPoint("TOPLEFT"); TL:SetSize(cw, ch); TR:SetPoint("TOPRIGHT"); TR:SetSize(cw, ch)
    BL:SetPoint("BOTTOMLEFT"); BL:SetSize(cw, ch); BR:SetPoint("BOTTOMRIGHT"); BR:SetSize(cw, ch)
    T:SetPoint("TOPLEFT", TL, "TOPRIGHT"); T:SetPoint("BOTTOMRIGHT", TR, "BOTTOMLEFT")
    B:SetPoint("TOPLEFT", BL, "TOPRIGHT"); B:SetPoint("BOTTOMRIGHT", BR, "BOTTOMLEFT")
    Lf:SetPoint("TOPLEFT", TL, "BOTTOMLEFT"); Lf:SetPoint("BOTTOMRIGHT", BL, "TOPRIGHT")
    Rt:SetPoint("TOPLEFT", TR, "BOTTOMLEFT"); Rt:SetPoint("BOTTOMRIGHT", BR, "TOPRIGHT")
    M:SetPoint("TOPLEFT", TL, "BOTTOMRIGHT"); M:SetPoint("BOTTOMRIGHT", BR, "TOPLEFT")
end
-- The Tavern's filigree frame on a navy ground, as a frame of its own under `parent`'s other children.
local function lornate(parent, c)
    c = c or 28
    local f = CreateFrame("Frame", nil, parent)
    f:SetFrameLevel(math.max(0, parent:GetFrameLevel()))
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetTexture(LW8)
    bg:SetPoint("TOPLEFT", 3, -3); bg:SetPoint("BOTTOMRIGHT", -3, 3)
    if bg.SetGradient and CreateColor then
        pcall(bg.SetGradient, bg, "VERTICAL", CreateColor(0.01, 0.04, 0.07, 0.95), CreateColor(0.03, 0.08, 0.13, 0.95))
    else bg:SetVertexColor(0.02, 0.06, 0.10, 0.95) end
    local e = math.max(5, math.floor(c * 0.22))
    local tl = ltex(f, "tv_fr_tl", "BORDER"); tl:SetSize(c, c); tl:SetPoint("TOPLEFT")
    local tr = ltex(f, "tv_fr_tr", "BORDER"); tr:SetSize(c, c); tr:SetPoint("TOPRIGHT")
    local bl = ltex(f, "tv_fr_bl", "BORDER"); bl:SetSize(c, c); bl:SetPoint("BOTTOMLEFT")
    local br = ltex(f, "tv_fr_br", "BORDER"); br:SetSize(c, c); br:SetPoint("BOTTOMRIGHT")
    local t = ltex(f, "tv_fr_t", "BORDER"); t:SetHeight(e); t:SetPoint("TOPLEFT", tl, "TOPRIGHT"); t:SetPoint("TOPRIGHT", tr, "TOPLEFT")
    local b = ltex(f, "tv_fr_b", "BORDER"); b:SetHeight(e); b:SetPoint("BOTTOMLEFT", bl, "BOTTOMRIGHT"); b:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    local l = ltex(f, "tv_fr_l", "BORDER"); l:SetWidth(e); l:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); l:SetPoint("BOTTOMLEFT", bl, "TOPLEFT")
    local r = ltex(f, "tv_fr_r", "BORDER"); r:SetWidth(e); r:SetPoint("TOPRIGHT", tr, "BOTTOMRIGHT"); r:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    return f
end
local function lshadow(fs, a) fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, a or 0.9) end
-- A button the roster made, worn on one of the cut faces; its click and its label stay its own.
local function lface(b, name, w, h, size)
    if not b then return end
    if w then b:SetWidth(w) end
    if h then b:SetHeight(h) end
    pcall(function() b:SetBackdropColor(0, 0, 0, 0); b:SetBackdropBorderColor(0, 0, 0, 0) end)
    local f = ltex(b, name, "ARTWORK", 6); f:SetAllPoints()
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(LW8); hl:SetVertexColor(1, 0.95, 0.8, 0.08)
    hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
    local lb = b.label or b.text or (b.GetFontString and b:GetFontString())
    if lb then
        GuildOS.Art.RefFont(lb, size or 15); lb:SetTextColor(LCREAM[1], LCREAM[2], LCREAM[3]); lshadow(lb)
        if lb.SetDrawLayer then lb:SetDrawLayer("OVERLAY", 7) end
    end
    b.artFace = f
    return f
end

-- A rail button in the reference's look: an icon, the label, the count, and the gold bar when it is the
-- one in use. The roster's own SetActive is replaced; nothing else about the button changes.
local function lrail(b, icon, indent)
    indent = indent or 0
    if not b.artDone then
        b.artDone = true
        pcall(function() b:SetBackdropColor(0, 0, 0, 0); b:SetBackdropBorderColor(0, 0, 0, 0) end)
        local act = ltex(b, "ld_rail_active", "BACKGROUND", 2); act:SetAllPoints(); act:Hide(); b.artAct = act
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture(LW8); hl:SetVertexColor(1, 0.9, 0.7, 0.07); hl:SetAllPoints()
        b.artIcon = ltex(b, icon or "ld_r1", "ARTWORK"); b.artIcon:SetSize(18, 18)
        GuildOS.Art.RefFont(b.label, 15); GuildOS.Art.RefFont(b.count, 14)
        b:SetScript("OnEnter", nil); b:SetScript("OnLeave", nil)
        b.SetActive = function(self, active)
            self.active = active
            self.artAct:SetShown(active and true or false)
            if active then
                self.label:SetTextColor(1, 0.97, 0.88); self.count:SetTextColor(1, 0.95, 0.85)
            else
                local c = self.artChild and { 0.80, 0.77, 0.70 } or LIVORY
                self.label:SetTextColor(c[1], c[2], c[3]); self.count:SetTextColor(0.82, 0.79, 0.72)
            end
        end
    end
    if icon then b.artIcon:SetTexture(GuildOS.Art.Tex(icon)) end
    b.artIcon:SetShown(icon ~= false)
    b.artIcon:ClearAllPoints(); b.artIcon:SetPoint("LEFT", 6 + indent, 0)
    b.label:ClearAllPoints(); b.label:SetPoint("LEFT", (icon == false and 12 or 30) + indent, 0)
    b.label:SetWidth(math.max(40, b:GetWidth() - 80 - indent))
    b.count:ClearAllPoints(); b.count:SetPoint("RIGHT", b.artArrow and -26 or -10, 0)
    b:SetActive(b.active)
end

function GuildOS:_ArtLedger(parent, host, r)
    local Art = GuildOS.Art
    local railW = r.rail:GetWidth()
    local btnW = railW - 18

    ---------------- KPI cards ----------------
    for key, card in pairs(host.kpiCards or {}) do
        pcall(function() card:SetBackdropColor(0, 0, 0, 0); card:SetBackdropBorderColor(0, 0, 0, 0) end)
        lslice(card, "ld_kpi", 14, 14, 14 / 256, 14 / 128, "BACKGROUND", 3)
        local spec = KPI_ART[key] or { "ld_k1", "" }
        local ic = ltex(card, spec[1], "ARTWORK"); ic:SetSize(48, 48); ic:SetPoint("LEFT", 14, 0)
        local lbl, value, sub = card.kpiTexts[1], card.kpiTexts[2], card.kpiTexts[3]
        Art.RefFont(value, 26); value:SetTextColor(LIVORY[1], LIVORY[2], LIVORY[3]); lshadow(value)
        Art.RefFont(lbl, 16); lbl:SetTextColor(LIVORY[1], LIVORY[2], LIVORY[3]); lshadow(lbl)
        lbl:SetText(spec[2])
        value:ClearAllPoints(); lbl:ClearAllPoints()
        if sub then
            Art.RefFont(sub, 14); sub:SetTextColor(LIVORY[1], LIVORY[2], LIVORY[3]); lshadow(sub)
            sub:ClearAllPoints()
            value:SetPoint("TOPLEFT", 72, -9); lbl:SetPoint("TOPLEFT", value, "BOTTOMLEFT", 0, -1)
            sub:SetPoint("TOPLEFT", lbl, "BOTTOMLEFT", 0, -1)
        else
            value:SetPoint("BOTTOMLEFT", card, "LEFT", 72, 0); lbl:SetPoint("TOPLEFT", card, "LEFT", 72, -2)
        end
    end
    r.bandLine:Hide()

    ---------------- The filter rail ----------------
    r.railBg:Hide(); r.railDiv:Hide()
    local rail = r.rail
    local function box(top, bottom, fromBottom)
        local f = lornate(rail, 26)
        f:SetPoint("TOPLEFT", rail, fromBottom and "BOTTOMLEFT" or "TOPLEFT", 2, top)
        f:SetPoint("BOTTOMRIGHT", rail, "BOTTOMRIGHT", -6, bottom)
        return f
    end
    local gridRows = host.classGridRows or 5
    local CHIP_ROW = 30
    local classBottom = 54                                   -- above Clear Filters
    local classTop = classBottom + gridRows * CHIP_ROW + 34  -- its header and padding
    -- Filters (All, Online), Quick and Ranks run down from the top; Classes sits on Clear Filters.
    local b1 = lornate(rail, 26); b1:SetPoint("TOPLEFT", 2, -4); b1:SetPoint("TOPRIGHT", -6, -4); b1:SetHeight(108)
    local QX = 5 * 24   -- 1.51.28: five more quick filters
    local b2 = lornate(rail, 26); b2:SetPoint("TOPLEFT", 2, -116); b2:SetPoint("TOPRIGHT", -6, -116); b2:SetHeight(104 + QX)
    local b3 = lornate(rail, 26); b3:SetPoint("TOPLEFT", 2, -224 - QX); b3:SetPoint("BOTTOMRIGHT", rail, "BOTTOMRIGHT", -6, classTop + 4)
    local b4 = lornate(rail, 26); b4:SetPoint("BOTTOMLEFT", 2, classBottom - 4); b4:SetPoint("BOTTOMRIGHT", -6, classBottom - 4); b4:SetHeight(classTop - classBottom + 2)

    local plaque = ltex(b1, "ld_filters", "ARTWORK"); plaque:SetPoint("TOPLEFT", 0, 0); plaque:SetPoint("TOPRIGHT", 0, 0); plaque:SetHeight(48)
    local ft = b1:CreateFontString(nil, "OVERLAY"); Art.SetSerif(ft, 17, "", "caps"); ft:SetText("FILTERS")
    ft:SetTextColor(LCREAM[1], LCREAM[2], LCREAM[3]); lshadow(ft); ft:SetPoint("CENTER", plaque, "CENTER", 0, 1)

    local heads = host.railHeaders or {}
    if heads[1] then heads[1]:Hide() end                      -- VIEW: the plaque says FILTERS
    local function head(fs, y, anchor)
        if not fs then return end
        Art.RefFont(fs, 15); fs:SetTextColor(LIVORY[1], LIVORY[2], LIVORY[3]); lshadow(fs)
        fs:SetText((fs:GetText() or ""):upper())
        fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", anchor or rail, "TOPLEFT", 12, y)
    end
    head(heads[2], -128)                                      -- QUICK
    head(heads[3], -236 - QX)                                 -- RANKS

    local seg = host.segBtns
    local function place(b, y, icon) if not b then return end b:SetWidth(btnW); b:SetHeight(24); b:ClearAllPoints(); b:SetPoint("TOPLEFT", 8, y); lrail(b, icon) end
    place(seg.all, -54, "ld_r1"); place(seg.online, -80, "ld_r2")
    place(seg.trial, -148, "ld_r3"); place(seg.noaddon, -172, "ld_r4"); place(seg.stale, -196, "ld_r5")
    place(seg.ready, -220, "ld_r7"); place(seg.ending, -244, "ld_r3"); place(seg.outdated, -268, "ld_r4")
    place(seg.nodiscord, -292, "ld_r5"); place(seg.mains, -316, "ld_r9")

    r.rankBox:ClearAllPoints()
    r.rankBox:SetPoint("TOPLEFT", rail, "TOPLEFT", 0, -256 - QX)
    r.rankBox:SetPoint("BOTTOMRIGHT", rail, "BOTTOMRIGHT", 0, classTop + 10)

    -- The rank groups: the group's own button (its ranks together) and an arrow that opens it.
    host.groupBtns, host.rankOpen = host.groupBtns or {}, host.rankOpen or {}
    function host:ArtRankGroups(groups, mk, RH)
        local y, slot = 0, 0
        for gi, g in ipairs(groups) do
            local gb = self.groupBtns[gi]
            if not gb then
                gb = mk(self.rankList); gb:SetWidth(btnW); gb:SetHeight(24)
                local arrow = CreateFrame("Button", nil, gb); arrow:SetSize(20, 20); arrow:SetPoint("RIGHT", -4, 0)
                local at = ltex(arrow, "chevron_gold", "ARTWORK"); at:SetSize(10, 14); at:SetPoint("CENTER")
                arrow.tex = at; gb.artArrow = arrow
                arrow:SetScript("OnEnter", function(a)
                    GameTooltip:SetOwner(a, "ANCHOR_RIGHT"); GameTooltip:AddLine(a.title or "", 1, 0.82, 0.2)
                    GameTooltip:AddLine(host.rankOpen[a.title] and "Click to fold the ranks away." or "Click to show the ranks inside.", 1, 1, 1, true)
                    GameTooltip:Show()
                end)
                arrow:SetScript("OnLeave", function() GameTooltip:Hide() end)
                self.groupBtns[gi] = gb
            end
            local total = 0
            for _, it in ipairs(g.items) do total = total + (it.count or 0) end
            gb:ClearAllPoints(); gb:SetPoint("TOPLEFT", 8, y)
            gb.segId = "group:" .. g.title
            gb.rankIndex = nil
            gb.label:SetText(g.title); gb.count:SetText(total)
            lrail(gb, GROUP_ICON[g.title] or "ld_r10")
            local open = self.rankOpen[g.title] and true or false
            gb.artArrow.title = g.title
            if gb.artArrow.tex.SetRotation then pcall(gb.artArrow.tex.SetRotation, gb.artArrow.tex, open and -math.pi / 2 or 0) end
            gb:SetScript("OnClick", function() host:SetSegment("group:" .. g.title) end)
            gb.artArrow:SetScript("OnClick", function()
                host.rankOpen[g.title] = not host.rankOpen[g.title]
                host:UpdateRail()
            end)
            gb:Show()
            y = y - RH
            if open then
                for _, it in ipairs(g.items) do
                    slot = slot + 1
                    local b = self.rankBtns[slot]
                    if not b then b = mk(self.rankList); self.rankBtns[slot] = b end
                    b:SetWidth(btnW); b:SetHeight(24)
                    b.artChild = true
                    b:ClearAllPoints(); b:SetPoint("TOPLEFT", 8, y)
                    b.rankIndex = it.idx; b.segId = it.seg
                    b.label:SetText(it.label); b.count:SetText(it.count)
                    lrail(b, false, 22)
                    b:SetScript("OnClick", function() host:SetSegment(it.seg) end)
                    b:Show()
                    y = y - RH
                end
            end
        end
        for i = #groups + 1, #self.groupBtns do self.groupBtns[i]:Hide() end
        self.rankListH = -y
        return slot
    end

    -- Classes: the glyph and its count, two to a row, sitting on Clear Filters.
    if host.classHeader then
        head(host.classHeader, 0)
        host.classHeader:ClearAllPoints()
        host.classHeader:SetPoint("BOTTOMLEFT", rail, "BOTTOMLEFT", 12, classBottom + gridRows * CHIP_ROW + 8)
    end
    local chipW = math.floor((btnW - 6) / 2)
    for _, chip in pairs(host.classChips or {}) do
        pcall(function() chip:SetBackdropColor(0, 0, 0, 0); chip:SetBackdropBorderColor(0, 0, 0, 0) end)
        chip:SetSize(chipW, 28)
        chip:ClearAllPoints()
        chip:SetPoint("BOTTOMLEFT", rail, "BOTTOMLEFT", 10 + (chip.gridCol or 0) * (chipW + 6), classBottom + 6 + (chip.gridRow or 0) * CHIP_ROW)
        chip.icon:SetSize(24, 24); chip.icon:ClearAllPoints(); chip.icon:SetPoint("LEFT", 6, 0)
        chip.icon:SetSize(18, 18); chip.icon:ClearAllPoints(); chip.icon:SetPoint("LEFT", 2, 0)
        if not chip.nameText then
            chip.nameText = chip:CreateFontString(nil, "OVERLAY")
            chip.nameText:SetJustifyH("LEFT"); chip.nameText:SetWordWrap(false)
        end
        Art.RefFont(chip.nameText, 11); chip.nameText:SetTextColor(LIVORY[1], LIVORY[2], LIVORY[3])
        Art.RefFont(chip.count, 12); chip.count:ClearAllPoints(); chip.count:SetPoint("RIGHT", chip, "RIGHT", -2, 0)
        chip.nameText:ClearAllPoints(); chip.nameText:SetPoint("LEFT", chip.icon, "RIGHT", 3, 0)
        chip.nameText:SetPoint("RIGHT", chip.count, "LEFT", -3, 0)
        local sel = chip:CreateTexture(nil, "BACKGROUND", nil, 2); sel:SetTexture(GuildOS.Art.Tex("ld_rail_active")); sel:SetAllPoints(); sel:SetAlpha(0.55); sel:Hide()
        chip.SetActive = function(self, active)
            self.active = active
            sel:SetShown(active and true or false)
            self.count:SetTextColor(LIVORY[1], LIVORY[2], LIVORY[3])
        end
        chip:SetScript("OnLeave", function() GameTooltip:Hide() end)
        local onEnter = chip:GetScript("OnEnter")
        chip:SetScript("OnEnter", function(self)
            pcall(onEnter, self)
            pcall(function() self:SetBackdropBorderColor(0, 0, 0, 0) end)
        end)
        chip:SetActive(chip.active)
    end

    local clear = CreateFrame("Button", nil, rail); clear:SetSize(btnW, 36); clear:SetPoint("BOTTOMLEFT", 8, 10)
    local cf = ltex(clear, "ld_btn_clear", "BACKGROUND"); cf:SetAllPoints()
    local chl = clear:CreateTexture(nil, "HIGHLIGHT"); chl:SetTexture(LW8); chl:SetVertexColor(1, 0.95, 0.8, 0.08); chl:SetPoint("TOPLEFT", 4, -4); chl:SetPoint("BOTTOMRIGHT", -4, 4)
    local cl = clear:CreateFontString(nil, "OVERLAY"); Art.SetSerif(cl, 18, "", "serif"); cl:SetText("Clear Filters")
    cl:SetTextColor(LCREAM[1], LCREAM[2], LCREAM[3]); lshadow(cl); cl:SetPoint("CENTER", 0, 0)
    clear:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    clear:SetScript("OnClick", function(self, btn)
        if btn == "RightButton" then if host.ShowViewsMenu then host:ShowViewsMenu(self) end return end
        host.segment, host.classFilter = "all", nil
        if host.RememberLedger then pcall(host.RememberLedger) end
        if host.searchBox and (host.searchBox:GetText() or "") ~= "" then host.searchBox:SetText("") end
        if host.UpdateRailActive then host:UpdateRailActive() end
        host:RefreshRoster()
    end)
    clear:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine("Clear Filters", 1, 0.82, 0.2)
        GameTooltip:AddLine("Back to every member: no rank, class or search filter.", 1, 1, 1, true)
        GameTooltip:AddLine("Right-click: saved views (save the current filter, class, search and sort; right-click a view to remove it).", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    clear:SetScript("OnLeave", function() GameTooltip:Hide() end)

    ---------------- Toolbar ----------------
    r.statsBg:Hide()
    local tb = lornate(r.statsBar, 22); tb:SetPoint("TOPLEFT", 2, -2); tb:SetPoint("BOTTOMRIGHT", -6, 6)
    Art.SetSerif(r.resultText, 18, "", "serif"); r.resultText:SetTextColor(LIVORY[1], LIVORY[2], LIVORY[3]); lshadow(r.resultText)
    lface(r.analyticsBtn, "ld_btn_gold", 112, 30)
    lface(r.compactBtn, "ld_btn_gold", 140, 30)
    lface(r.copyVisBtn, "ld_btn_gold", 126, 30)
    lface(r.columnsBtn, "ld_btn_dark", 112, 30)
    lface(r.offlineBtn, "ld_btn_dark", 150, 30)
    if r.analyticsBtn and r.analyticsBtn.label then r.analyticsBtn.label:SetText("Analytics") end
    if r.copyVisBtn and r.copyVisBtn.label then r.copyVisBtn.label:SetText("Copy Visible") end
    local chk = ltex(r.offlineBtn, "ld_chk", "OVERLAY"); chk:SetSize(22, 22); chk:SetPoint("RIGHT", -6, 0)
    local function paintChk()
        local on = r.offlineBtn.isToggled and true or false
        chk:SetShown(on)
        if r.offlineBtn.label then
            r.offlineBtn.label:ClearAllPoints()
            r.offlineBtn.label:SetPoint("CENTER", on and -12 or 0, 0)
        end
        pcall(function() r.offlineBtn:SetBackdropColor(0, 0, 0, 0) end)
    end
    r.offlineBtn:HookScript("OnClick", paintChk); paintChk()
    local function relabelCompact()
        if r.compactBtn.label then
            r.compactBtn.label:SetText(GuildOS.db.settings.compactRows and "Roomy Rows" or "Compact Rows")
        end
    end
    r.compactBtn:HookScript("OnClick", relabelCompact); relabelCompact()
    -- Buttons the roster repaints on hover keep the cut face clear of that flat fill.
    for _, b in ipairs({ r.analyticsBtn, r.compactBtn, r.copyVisBtn, r.columnsBtn, r.offlineBtn }) do
        b:HookScript("OnEnter", function(self) pcall(function() self:SetBackdropColor(0, 0, 0, 0); self:SetBackdropBorderColor(0, 0, 0, 0) end) end)
        b:HookScript("OnLeave", function(self) pcall(function() self:SetBackdropColor(0, 0, 0, 0); self:SetBackdropBorderColor(0, 0, 0, 0) end) end)
    end
    local sb = r.searchBox
    if sb then
        sb:SetSize(430, 30)
        pcall(function() sb:SetBackdropColor(0, 0, 0, 0); sb:SetBackdropBorderColor(0, 0, 0, 0) end)
        local sf = ltex(sb, "ld_search", "BACKGROUND", 7); sf:SetAllPoints()
        if sb.SetTextInsets then sb:SetTextInsets(34, 34, 0, 0) end
        if sb.SetFont then pcall(Art.RefFont, sb, 15) end
        for _, reg in ipairs({ sb:GetRegions() }) do
            if reg.GetObjectType and reg:GetObjectType() == "FontString" then
                local t = reg:GetText() or ""
                if t:find("Search", 1, true) then
                    reg:SetText("Search... (name, class, zone, rank)")
                    Art.RefFont(reg, 15); reg:SetTextColor(0.62, 0.60, 0.55)
                    reg:ClearAllPoints(); reg:SetPoint("LEFT", sb, "LEFT", 36, 0)
                end
            end
        end
        sb:HookScript("OnEditFocusGained", function(self) pcall(function() self:SetBackdropBorderColor(0, 0, 0, 0) end) end)
    end

    ---------------- The table ----------------
    r.headerBg:Hide(); r.headerLine:Hide()
    local th = lornate(r.tableArea, 30)
    th:SetPoint("TOPLEFT", r.tableArea, "TOPLEFT", 0, -(r.statsBar:GetHeight() - 2))
    th:SetPoint("BOTTOMRIGHT", r.tableArea, "BOTTOMRIGHT", -4, 0)
    local hf = r.headerFrame
    hf:ClearAllPoints()
    hf:SetPoint("TOPLEFT", r.tableArea, "TOPLEFT", 8, -(r.statsBar:GetHeight() + 6))
    hf:SetPoint("TOPRIGHT", r.tableArea, "TOPRIGHT", -12, -(r.statsBar:GetHeight() + 6))
    local band = ltex(hf, "ld_header", "BACKGROUND", 2); band:SetAllPoints()
    for key, btn in pairs(host.headerButtons or {}) do
        Art.RefFont(btn.text, 15)
        btn.text:SetText(LEDGER_LABELS[key] or btn.text:GetText())
        btn.text:SetTextColor(0.86, 0.83, 0.76); lshadow(btn.text)
        btn:HookScript("OnLeave", function(self) self.text:SetTextColor(0.86, 0.83, 0.76) end)
        if btn.sortArrow then Art.RefFont(btn.sortArrow, 13); btn.sortArrow:SetTextColor(0.91, 0.76, 0.47) end
    end
    local rc = r.rosterContainer
    rc:ClearAllPoints()
    rc:SetPoint("TOPLEFT", hf, "BOTTOMLEFT", 0, -2)
    rc:SetPoint("BOTTOMRIGHT", r.tableArea, "BOTTOMRIGHT", -12, 8)
end

-- A row in the reference's look: clear on the navy, gold-brown rules, larger type, the gold bar when chosen.
function GuildOS:_ArtLedgerRow(row)
    local Art = GuildOS.Art
    pcall(function() row:SetBackdropColor(0, 0, 0, 0) end)
    if row.rule then
        if row.rule.SetColorTexture then row.rule:SetColorTexture(0.62, 0.50, 0.30, 0.30)
        else row.rule:SetVertexColor(0.62, 0.50, 0.30, 0.30) end
    end
    local sel = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    sel:SetTexture(Art.Tex("ld_sel")); sel:SetAllPoints(); sel:Hide()
    row.artSel = sel
    local big = { row.nameText, row.levelText, row.classText, row.ilvlText, row.raceText, row.zoneText }
    for _, fs in ipairs(big) do if fs then Art.RefFont(fs, 15) end end
    for _, fs in ipairs({ row.profText, row.lastSeenText }) do if fs then Art.RefFont(fs, 14) end end
    for _, fs in pairs(row.textCells or {}) do Art.RefFont(fs, 14) end
    if row.classIcon then row.classIcon:SetSize(20, 20) end
end
