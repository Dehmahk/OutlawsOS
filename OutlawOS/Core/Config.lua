----------------------------------------------------------------------
-- Guild OS - Configuration
-- Single source of truth for all addon-wide constants.
-- This file is loaded first (before Core.lua) so every module can
-- safely reference GuildOS.* constants from the start.
----------------------------------------------------------------------

-- Create the primary namespace. Using "or {}" is idempotent — safe to
-- call even if a future loader has already created the table.
--
_G.GuildOS = _G.GuildOS or {}
-- The addon is OutlawOS now. GuildOS stays as the internal name, so saved data, the guild's sync and
-- every addon that reads GuildOS keep working; this is the same table under its new name.
_G.OutlawOS = _G.GuildOS

-- ── Product identity ─────────────────────────────────────────────
GuildOS.ADDON_NAME        = "OutlawOS"
GuildOS.NAMESPACE         = "GuildOS"

-- ── Version ───────────────────────────────────────────────────────
-- One version number: the .toc's "## Version" is the only place it is written (tools/release_check.py sets it).
-- The literal is only a fallback for a client that cannot read addon metadata.
do
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ok, v = pcall(function() return get and get("OutlawOS", "Version") end)
    GuildOS.VERSION = (ok and type(v) == "string" and v:match("^%d+%.%d+%.%d+$") and v) or "2.04.00"
end
-- A build being tested on the author's PC: it does not tell the guild its version, so nobody gets an "OutlawOS might
-- be outdated" pop-up for a build that is not on CurseForge yet. Set to false in the build that is uploaded.
GuildOS.TEST_BUILD        = false
-- Private testing: no version check-in or check-in list to the guild. Set to false before releasing.
GuildOS.QUIET_CHECKIN     = false   -- the version check-in is ON (it tells the guild which OutlawOS you run)
GuildOS.COMM_VERSION      = 1

-- ── SavedVariables ────────────────────────────────────────────────
GuildOS.DB_GLOBAL         = "GuildOSDB"

-- ── Communication prefixes ────────────────────────────────────────
GuildOS.PREFIX            = "GUILDOS"

-- ── Slash commands ────────────────────────────────────────────────
GuildOS.SLASH_PRIMARY     = "/outlawos"

-- The channel OutlawOS sound files play on. WoW has no volume per sound, so the setting "Play on the Sound Effects channel" puts them
-- under the game's own Sound Effects volume slider (default channel unchanged when it is off).
function GuildOS:SoundChannel(default)
    local st = self.db and self.db.settings
    if st and st.soundSfx then return "SFX" end
    return default or "Master"
end
