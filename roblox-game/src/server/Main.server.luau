--!strict
-- Server entry point: the only Script on the server. Boot is staged (D54 item 14): this file starts only
-- what the current stage or chunk has built, and names it here.
--
-- STAGE 1, CHUNK 3 (Yard Toy Contract 4.6) starts, in this order (the same modules as chunks 1 and 2):
--   Net.setupServer()            the remotes; StateSync and GetState (chunk 1) and Act (chunk 2) are used
--   StateService.init/start      the `ready`, `plot`, `data` and `glow` keys reach the client through it
--   ToyWorld.init()              Workspace.Glowyard.Plots.Plot1 with its Base and Spawn, before anyone joins
--   YardService.init/start       one starter session and one plot per player who joins, and the Act handler,
--                                which logs one "[Glowyard] ACT" line per call with warn (chunk 2), and the
--                                one-second loop that settles Glow and sends `glow` every second (chunk 3)
--
-- ROUND TOY R1 (Round Toy Contract 3.12) adds, after YardService:
--   RoundService.init/start      the Round remote (play, done, home), the route that takes Act while a round is
--                                parked, the Heartbeat that ends a round on time, and the ROUND log lines
-- Not started, and not required: DataService, MonetizationService, WorldService, EventsService, StoreService,
-- Telemetry. Their boot order is in the First Playable Contract (Stage 2).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net.Net)
local StateService = require(script.Parent.Services.StateService)
local RoundService = require(script.Parent.Services.RoundService)
local ToyWorld = require(script.Parent.Services.ToyWorld)
local YardService = require(script.Parent.Services.YardService)

-- The stage and chunk this boot belongs to, in the log line (Round Toy Contract 3.11 and 3.12). Main.client.luau has
-- the same values, and make_golden.luau checks that the two agree.
local STAGE = "round"
local CHUNK = "R1"

Net.setupServer()
StateService.init()
StateService.start()
ToyWorld.init()
YardService.init()
YardService.start()
RoundService.init()
RoundService.start()

-- The one line a log reader looks for. If any step above throws, the engine logs the error and this never
-- prints. The facts are those of Plot1 as the boot left it: free, unless a player was already present.
local facts = ToyWorld.describe(ToyWorld.plot(1))
-- warn, not print: Roblox keeps only Warning and Error lines in the client and server logs that
-- tools/cloud/session.sh reads (Observability guide, "Read client logs"; seen on version 7, where print lines were absent).
warn(
	`[Glowyard] BOOT-OK side=server stage={STAGE} chunk={CHUNK} plots={#ToyWorld.plots()} maxPlots={ToyWorld.MAX_PLOTS} plot={facts.plotName} base={facts.baseParts} parts={facts.parts} pieces={facts.pieceParts} beam={facts.beamParts} placeVersion={game.PlaceVersion}`
)
