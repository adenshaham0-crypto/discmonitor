--!strict
-- FunnelService: the onboarding funnel and the yard milestones (D59 item 9, build/pass2/spec.md 3.7.2).
--
-- What P5 builds here: the 7 ordered funnel steps (joined, lit, round, finished, medal, next, returned), each
-- reported once per profile through Telemetry.funnel, and only after every earlier step; the yard milestones
-- crystal2 and crossed, each reported once per profile through Telemetry.custom; and the `[Glowyard] FUNNEL ` lines.
-- FunnelSteps (a pure shared module, P5) decides what is due.
--
-- STUB (pass 2 scaffold, build/pass2/spec.md 6.2 item 11): compile-safe no-ops, so the lead can wire init and start
-- into Main.server (6.3 b) before P5 lands. Requiring it touches nothing. Body: P5.

local FunnelService = {}

-- Body: P5.
function FunnelService.init() end

-- Body: P5 (follows the yard, rounds and visits, and reports what FunnelSteps says is due).
function FunnelService.start() end

return FunnelService
