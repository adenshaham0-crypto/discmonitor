--!strict
-- Server entry point: the only Script on the server. Boot is staged (D54 item 14): this file starts only
-- what the current stage has built, and names it here.
--
-- STAGE 0 - Engine smoke starts exactly one thing: ToyWorld.buildStage0().
-- Not started yet, and not required: Net, DataService, MonetizationService, StateService, WorldService,
-- YardService, EventsService, StoreService. Their boot order is in the First Playable Contract.

local ToyWorld = require(script.Parent.Services.ToyWorld)

local facts = ToyWorld.buildStage0()

-- The one line a log reader looks for. If the build throws, the engine logs the error and this never prints.
print(
	`[Glowyard] BOOT-OK side=server stage=0 plot={facts.plotName} parts={facts.parts} size={facts.yardSize} layout={facts.layout} placeVersion={game.PlaceVersion}`
)
