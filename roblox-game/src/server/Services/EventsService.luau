--!strict
-- EventsService: falling stars, the Beacon and the Aurora.
--
-- Responsible for the shared events of a server: one star at a time on every occupied plot, the CatchStar
-- remote, the Beacon's charge and the Aurora's clock. Timing and placement come from Shared.Logic.Stars, the
-- reward from Game.catchStar inside YardService.mutate; this service only keeps time and replicates.
--
-- A star is picked with Stars.pickTile, announced through the plot's StarId / StarX / StarY / StarEnds
-- attributes, and removed when caught or when StarEnds passes (then Game.missStar). CatchStar(starId) counts
-- only from the plot's owner, for the current StarId, before StarEnds. Each catch charges the Beacon; at
-- Charges >= Needed the Aurora runs for Balance.beacon.auroraSeconds and the surplus carries over.
-- Times that clients count down are Workspace:GetServerTimeNow().
--
-- SKELETON: signatures are the contract (First Playable Contract, "Server glue"); bodies are not written yet.

local EventsService = {}

function EventsService.init()
	error("not implemented: EventsService.init")
end

-- Starts the star timers (following YardService.onOpened / onClosing) and serves CatchStar.
function EventsService.start()
	error("not implemented: EventsService.start")
end

-- Adds `seconds` of Aurora: starting now, or queued behind the one that is running (the queue is capped by
-- Balance.beacon.queueCapSeconds). Also how StoreService delivers a bought Aurora.
function EventsService.startAurora(seconds: number)
	error("not implemented: EventsService.startAurora")
end

return EventsService
