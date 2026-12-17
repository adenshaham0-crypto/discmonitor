--!strict
-- SettingsService: the player's sound settings (D59 item 7, build/pass2/spec.md 3.6).
--
-- What P5 builds here: the SetSettings handler (Net.onServerEvent, 2 calls a second, bursts of 4). It accepts exactly
-- two booleans (music; all other sounds) from a player whose profile is loaded and ignores anything else; then it
-- writes profile.settings, sets the `settings` state key, calls DataService.saveSoon and warns
-- `[Glowyard] SETTINGS plot=<i> music=<bool> sounds=<bool>`.
--
-- STUB (pass 2 scaffold, build/pass2/spec.md 6.2 item 11): compile-safe no-ops, so the lead can wire init and start
-- into Main.server (6.3 b) before P5 lands. Requiring it touches nothing. Body: P5.

local SettingsService = {}

-- Body: P5 (nothing to set up before start).
function SettingsService.init() end

-- Body: P5 (registers the SetSettings handler).
function SettingsService.start() end

return SettingsService
