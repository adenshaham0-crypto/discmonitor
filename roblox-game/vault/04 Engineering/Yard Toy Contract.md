---
tags: [glowyard, engineering, contract]
status: binding for Stage 0 and Stage 1; the Stage 0 code ran on place version 5, the files have changed since, and Stage 1 has not been built
updated: 2026-12-16
---
# Yard Toy Contract

The engineering contract for Stage 0 - Engine smoke and Stage 1 - Yard Toy ([[Roadmap]]). It replaces the definition of done of the [[First Playable Contract]] (D26 in [[Decisions]]) and keeps that contract's names, state keys and remotes wherever they still fit. General conventions are in [[Architecture]]. How a build gets run inside real Roblox is in [[Real Engine Testing]].

> [!warning] What has run in Roblox, and what has not
> I wrote this on 2026-12-15, before any engine run. Later the same day the Stage 0 code of section 2 was published as place version 5, SMOKE-1 and SMOKE-2 passed on it, and the owner saw the yard and beam on an iPhone 16. Those results, and the failed attempts before them, are in [[Verified in Engine]], which is the record; this page is the plan.
>
> The files have changed since version 5 (the D28 refit in `Balance`, the pivot in the client boot line, the cloud tools), so what is in the repository now has not run. Still unverified in Roblox: the client `BOOT-OK` line and "no errors" from a real boot (section 3.4: `tools/cloud/session.sh logs` has not run, or a Route B console); the in-engine spec run (section 3.3), which is also the first test of `../../` requires; whether a task can run on a saved, unpublished version; DataStores (SMOKE-3); every Stage 1 chunk.
>
> The word **unconfirmed** marks a statement about how Roblox behaves that I could not find in Roblox's documentation (local copy, commit of 2026-12-12) or in the API type definitions. Each one is something the first engine runs have to settle.

## 1. Rules that apply to both stages

- **Done means it ran in Roblox (D23).** `tools/verify.sh` is the guard before every engine run. Each behaviour that actually ran gets a line in [[Verified in Engine]].
- **One chunk per session (D46):** plan, code, `tools/verify.sh`, engine run, commit, a line in [[Verified in Engine]], a short note for the owner. For Route B the code is pushed to the work branch before the run (D54 item 15).
- **Routes.** A is a Luau task on Roblox's servers. C1 is the owner's phone. B is Studio on the owner's computer through its MCP server. A build goes to the owner's phone only after a Route A task has passed on that same version.
- **Staged boot (D54 item 14).** `Main.server.luau` and `Main.client.luau` start only what the current stage or chunk has built, and list it in the file. The full boot order stays in the [[First Playable Contract]] for Stage 2.
- **Rules live in pure modules.** Glue never computes a price, a reward or a rate. A pure addition comes with a Lune spec and is also run in the engine by the spec run of section 3.3.
- **Log lines.** Every line the game prints for a log reader starts with `[Glowyard] `, then a word in capitals, then `key=value` pairs. A reader searches for the capital word.
- **No secret in any file.** The driver scripts never write the key to a file or print it. Normally they send a placeholder and the network proxy adds the real key, saved through the secure form described in [[Owner Track]]. If `ROBLOX_API_KEY` is set in the environment, they send that instead, through a pipe so it is not on a command line (`tools/cloud/README.md`).

## 2. Stage 0 - Engine smoke

**Intent.** The built place boots without an error in real Roblox and shows one hard-coded starter yard with its beam. No saving, no networking, no UI, no custom camera. The yard is the starter state of `Game.newData`, drawn by the existing `YardBlueprint` and `BlueprintBuilder`.

Needs the owner: O3 and O4 for Route A, O5 for the phone ([[Owner Track]], D54 item 1).

### 2.1 Files

| File | Change | Notes |
|---|---|---|
| `src/server/Services/ToyWorld.luau` | new, glue, server | about 190 lines: about 55 build the yard, the rest describe it for tests |
| `src/server/Main.server.luau` | replaced | 16 lines, section 2.4 |
| `src/client/Main.client.luau` | replaced | 33 lines, section 2.4 |
| `default.project.json` | one block added | section 2.2 |
| `specs.project.json` | new | the spec place, section 3.3 (named `tests.project.json` in my first draft) |
| `tests/lib/SpecRunner.luau` | **not built** | `tools/cloud/tasks/run_specs.luau` carries its own loop, section 3.3 |
| `tests/run.luau` | unchanged | no `--json` mode was needed |
| `tools/verify.sh` | one step added | builds `specs.project.json` to `build/specs.rbxl`, checks the cloud scripts' syntax, type-checks `tools/cloud/tasks` and runs the stand-in selftest, so none of it can rot |
| `tools/cloud/*` | new | task scripts and the driver, section 3. Used for version 5 on 2026-12-15 |

Untouched and not required by anything that runs: the 16 skeletons (`WorldGen`, `Stars`, `Goals`, `WorldService`, `YardService`, `EventsService`, `SessionController`, `YardRenderer`, `BuildController`, `FxController`, `Kit`, `Toast`, `Hud`, `ShopPanel`, `AwayPanel`, `SunrisePanel`) and every finished service (`Net`, `DataService`, `MonetizationService`, `StateService`, `StoreService`, `Telemetry`, `StateController`). They stay in the place file. A skeleton only throws when one of its functions is called.

### 2.2 `default.project.json`

Add this block next to `Workspace`. Nothing else changes in Stage 0.

```json
"Lighting": {
	"$properties": {
		"ClockTime": 0,
		"GlobalShadows": false,
		"Ambient": [0.6, 0.6, 0.75]
	}
}
```

Why in the project file: Rojo checks property names and types when it builds, so this is checked by `tools/verify.sh` and adds no Luau. Why these values: Roblox's documentation says that with `GlobalShadows` off the `Ambient` colour is applied everywhere, so the yard is lit whatever the sky does. Night fits the "neon on midnight" look ([[World and Visual Language]]). The values are a greybox guess; the art pass in Stage 2 owns the real lighting. I built a place with this block on the build machine and read the properties back out of the file.

### 2.3 `ToyWorld` (Stage 0 surface)

`ToyWorld` is the world of Stage 0 and Stage 1: one folder, plots in a row. It stands in for `WorldService` and `WorldGen`, which stay skeletons until Stage 2 (D54 item 13).

```lua
-- Server/Services/ToyWorld          requires Shared.Logic.Game, Shared.World.YardBlueprint, Shared.World.BlueprintBuilder by instance path
ToyWorld.ROOT_NAME = "Glowyard"
ToyWorld.PLOT_SPACING = 120          -- studs between plot origins along world X (a full 11 x 11 slab is 75 wide)
ToyWorld.SPAWN_TILE_X = 0            -- the spawn pad: west porch, north of the Sunseed
ToyWorld.SPAWN_TILE_Y = 1

ToyWorld.origin(index: number): CFrame        -- CFrame.new((index - 1) * PLOT_SPACING, 0, 0); unrotated, slab top at world Y = 0
ToyWorld.buildStage0(): Facts                 -- the entry point for the boot Script and for a Luau Execution task
ToyWorld.describe(plot: Model): Facts         -- reads the plot back; changes nothing

export type Facts = {                         -- plain values only, so a task can return it as JSON
	plotName: string,                         -- "Plot1"
	plotPath: string,                         -- plot:GetFullName()
	index: number, yardSize: number, yardSeed: number, layout: string, rate: number,   -- the plot's attributes
	parts: number,                            -- every BasePart under the plot, Spawn included
	baseParts: number, pieceParts: number, beamParts: number,   -- BaseParts under Base / Pieces / Beam (0 when the child is absent)
	tiles: number,                            -- parts named Tile_<x>_<y>
	lights: number,                           -- PointLights
	unanchored: number,                       -- must be 0
	boundsMin: { number }, boundsMax: { number },   -- world box { x, y, z } from Model:GetBoundingBox()
	pivot: { number },                        -- plot:GetPivot().Position
	spawn: { number },                        -- Spawn.Position
	sunseed: { number },                      -- Position of the part named "Sunseed"
}
```

`buildStage0` does not yield and reads no clock, so it gives the same result in a boot Script and in a task. Its body is the exact Stage 0 specification:

```lua
function ToyWorld.buildStage0(): Facts
	local existing = Workspace:FindFirstChild(ToyWorld.ROOT_NAME)
	local existingPlots = existing and existing:FindFirstChild("Plots")
	local existingPlot = existingPlots and existingPlots:FindFirstChild("Plot1")
	if existingPlot and existingPlot:IsA("Model") then
		return ToyWorld.describe(existingPlot)     -- a second call builds nothing
	end

	local session = Game.open(Game.newData(0, 0))  -- fixed seed and time: no player, no clock
	local data = session.data
	local origin = ToyWorld.origin(1)

	local root = Instance.new("Folder")
	root.Name = ToyWorld.ROOT_NAME
	local plots = Instance.new("Folder")
	plots.Name = "Plots"
	plots.Parent = root

	local plot = Instance.new("Model")
	plot.Name = "Plot1"
	plot.WorldPivot = origin
	plot:SetAttribute("Index", 1)
	plot:SetAttribute("OwnerUserId", 0)
	plot:SetAttribute("OwnerName", "")
	plot:SetAttribute("YardSeed", data.yardSeed)
	plot:SetAttribute("YardSize", data.yardSize)
	plot:SetAttribute("Layout", data.layout)
	plot:SetAttribute("Rate", session.baseRate)

	local size, terrain = data.yardSize, session.terrain
	BlueprintBuilder.build(YardBlueprint.base(size, terrain), origin, plot, { name = "Base" })
	BlueprintBuilder.build(YardBlueprint.pieces(size, terrain, session.pieces, session.result), origin, plot, { name = "Pieces" })
	BlueprintBuilder.build(YardBlueprint.beam(session.result), origin, plot, { name = "Beam" })

	-- Sunk into the slab with its top flush, facing east across the yard.
	local x, z = YardBlueprint.tileCenter(ToyWorld.SPAWN_TILE_X, ToyWorld.SPAWN_TILE_Y)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.Anchored = true
	spawn.Transparency = 1
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.CFrame = origin * CFrame.lookAt(Vector3.new(x, -0.5, z), Vector3.new(x + 1, -0.5, z))
	spawn.Parent = plot

	plot.Parent = plots
	root.Parent = Workspace                        -- last, so a client receives the finished yard in one piece
	return ToyWorld.describe(plot)
end
```

`describe` walks `plot:GetDescendants()` once (counts, `Anchored`, names), calls `plot:GetBoundingBox()` once, and reads the attributes through two small typed helpers, because `GetAttribute` returns an untyped value and the strict checker refuses it otherwise.

The tree after the call:

```
Workspace
└── Glowyard            Folder
    └── Plots           Folder
        └── Plot1       Model   pivot = ToyWorld.origin(1); attributes Index, OwnerUserId, OwnerName, YardSeed, YardSize, Layout, Rate
            ├── Base    Model   slab, keel, trim, 25 tiles, geode shell, Sunseed
            ├── Pieces  Model   Stage 0 only: the server draws them. From chunk 1 the client does
            ├── Beam    Model   Stage 0 only, same
            └── Spawn   SpawnLocation
```

What the starter state is, computed under Lune today: layout `c1@3,5`, size 5, rate 0 (the crystal is not lit yet), three mirrors in the bag, the Sunseed on the west side firing along row 3, one geode at tile (4, 4), no rocks inside the 5 x 5.

### 2.4 Boot scripts

`src/server/Main.server.luau`, whole file:

```lua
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
```

`src/client/Main.client.luau`, whole file:

```lua
--!strict
-- Client entry point: the only LocalScript. Boot is staged (D54 item 14): this file starts only what the
-- current stage has built, and names it here.
--
-- STAGE 0 - Engine smoke starts nothing. It waits for the yard the server built and reports what arrived.
-- Not started yet, and not required: StateController, SessionController, YardRenderer, BuildController,
-- FxController and every UI module. Their boot order is in the First Playable Contract.

local Workspace = game:GetService("Workspace")

local function findPlot(): Instance?
	local root = Workspace:WaitForChild("Glowyard", 30)
	local plots = root and root:WaitForChild("Plots", 10)
	return plots and plots:WaitForChild("Plot1", 10)
end

local plot = findPlot()
if plot == nil then
	warn("[Glowyard] BOOT-FAIL side=client stage=0 reason=no-plot")
else
	local parts = 0
	for _, item in plot:GetDescendants() do
		if item:IsA("BasePart") then
			parts += 1
		end
	end
	-- The server set the plot's WorldPivot to (0, 0, 0). The engine reference tags Model.WorldPivot
	-- NotReplicated, so this line reports what the client actually sees (Yard Toy Contract 2.6). "+ 0"
	-- turns a negative zero into "0".
	local pivot = if plot:IsA("Model") then plot:GetPivot().Position else Vector3.zero
	local where = string.format("%g,%g,%g", pivot.X + 0, pivot.Y + 0, pivot.Z + 0)
	print(`[Glowyard] BOOT-OK side=client stage=0 plot={plot.Name} parts={parts} pivot={where}`)
end
```

The client line is not UI and not networking. It is there because it proves three things a phone run cannot show any other way: the LocalScript that Rojo built runs on a real device, the yard reached the client, and client log lines can be read back.

**Expected log lines today:**
- server: `[Glowyard] BOOT-OK side=server stage=0 plot=Plot1 parts=45 size=5 layout=c1@3,5 placeVersion=<N>`
- client: `[Glowyard] BOOT-OK side=client stage=0 plot=Plot1 parts=45 pivot=0,0,0` (the pivot was added after version 5, see section 2.6)

### 2.5 What a Luau Execution task calls

Scripts do not run inside a task, so a task builds the same yard itself:

```lua
local ToyWorld = require(game:GetService("ServerScriptService").Server.Services.ToyWorld)
return ToyWorld.buildStage0()
```

### 2.6 What Stage 0 assumes about Roblox

| Assumption | Status |
|---|---|
| A LocalScript outside ReplicatedFirst does not run until the first instances have reached the client | stated in the `DataModel:IsLoaded` reference |
| Contents of StarterPlayerScripts are copied into the player's PlayerScripts | stated in `projects/data-model.md` |
| A `Neutral` SpawnLocation lets any player spawn above it; `Duration = 0` means no ForceField | stated in the `SpawnLocation` reference |
| With `GlobalShadows` off, `Ambient` lights everything | stated in the `Lighting` reference |
| `Model:GetBoundingBox()` is aligned with the model's pivot, and `WorldPivot` can be set from a script | stated in the `Model` reference; both are in the type definitions |
| `Workspace.StreamingEnabled` cannot be set from a script, so it stays in the project file | stated in the `Workspace` reference |
| Relative string requires (`require("./Sibling")`, `require("../Util/Rng")`) resolve between ModuleScripts as they do under Lune | **confirmed** for `./` and `../` by SMOKE-1 on place version 5 ([[Verified in Engine]]). `../../`, which only the specs use, is first tested by the spec run (section 3.3) |
| A Script inside a Folder under ServerScriptService runs at server start, and a LocalScript inside a Folder under PlayerScripts runs | Script: stated in the `Script` reference (it runs as any descendant of ServerScriptService), and the yard the owner saw on version 5 can only have been built by it. LocalScript: **unconfirmed** until the client `BOOT-OK` line is read (section 3.4) |
| The server Script finishes building before the first player's character is spawned | **unconfirmed**. The build does not yield, which is the most I can do |
| Publishing a Rojo-built file over the Baseplate place leaves no Baseplate and no old SpawnLocation behind, and services missing from the file get their defaults | **unconfirmed** |
| Where a character appears when a place has no SpawnLocation | **unconfirmed**, which is why Stage 0 makes one |
| A character spawns on top of a SpawnLocation that is sunk into another part, faces the way the pad faces, and the default camera starts behind it | **unconfirmed**. If the yard is behind the camera, the owner drags to look round and tells me |
| A character that walks off the island falls, is removed at `FallenPartsDestroyHeight` and reappears on the pad after `Players.RespawnTime` (5 s by default) | the two properties are documented; the default height is **unconfirmed** |
| `print` and `warn` from a live server and a live client can be read back through Open Cloud for a private game with one player | **unconfirmed**. `tools/cloud/session.sh logs` is written for it and has not run; it needs the `universe:read` permission on the key (see [[Real Engine Testing]], Route C1) |
| `Model.WorldPivot` set on the server is what `GetPivot()` returns on a client | **unconfirmed**. The `Model` reference tags `WorldPivot` NotReplicated, and a model whose pivot was never set uses the centre of its bounding box, which here would be about (-21, -2.9, -21). The client boot line prints the pivot it sees (expected 0,0,0). If it is wrong, chunk 2 computes the origin from the `Index` attribute with the same formula as `ToyWorld.origin` instead of calling `GetPivot` |
| Rojo's property syntax for `Lighting` | checked on the build machine by building and reading the file back; not yet loaded by Roblox |

## 3. Stage 0 engine checks

Order: SMOKE-1, SMOKE-2, the spec run, then SMOKE-4. SMOKE-1, SMOKE-2 and SMOKE-4 run on the same published version N. The publish and task calls are in [[Real Engine Testing]], Route A.

**Tools (all under `tools/cloud/`, never shipped).**

| File | What it is |
|---|---|
| `publish.sh` | Verifies, uploads `build/game.rbxl` (or only saves a version with `--saved`), waits, prints the version number N, and records the published game build in `tools/cloud/live.json` |
| `task.sh <task.luau> [N]` | Bundles a task script with the kit and the expected values, creates a task on version N, waits, prints the returned JSON and the log, and judges the result. Warns when the files differ from what was published as N |
| `specs.sh` | The spec run of section 3.3: uploads the spec place, runs the specs in it, puts the game build back |
| `session.sh restart`, `session.sh logs [N]` | Restarts the servers, and reads the `[Glowyard]` lines and errors of the live server and client logs of version N (section 3.4) |
| `tasks/kit.luau` | The probe that computes the golden values from the real modules, and the pass rules. One source for both sides |
| `make_golden.luau` | Lune script: runs the probe, the Stage 0 blueprint counts and the specs against the files, writes `build/cloud/golden.json` |
| `compare.luau` | Lune script: applies the pass rules to what Roblox returned. Strings and counts exact, numbers within 1e-6 |
| `tasks/smoke1.luau`, `tasks/smoke2.luau`, `tasks/run_specs.luau` | the three task scripts below (`tasks/smoke3.luau` belongs to chunk 6) |

`tools/cloud/README.md` has the first-run order, the exit codes and what each script does and does not prove. My first draft of this section named the files `run_task.sh`, `probe.luau`, `golden.luau` and `*.task.luau`; the jobs are the same.

A task returns the facts and also judges them with the rules in `tasks/kit.luau`, so its own log line (`SMOKE-1 OK` or `SMOKE-1 FAIL` with the reasons) means something. The build machine then judges the returned facts again with `compare.luau`, so the verdict does not rest on the line the engine printed.

### 3.1 SMOKE-1: the modules load and compute what Lune computes

Route A. The task sweeps `require` in a `pcall` over every ModuleScript under `ReplicatedStorage.Shared.Util`, `Shared.Config`, `Shared.Logic` and `ServerScriptService.Server.Logic` (23 today), then over `Shared.World.YardBlueprint` and `Shared.World.WorldGen` (pure, 2 more). It then runs the probe (`Kit.probe`) and returns:

```lua
{ placeVersion: number, isServer: boolean, isStudio: boolean, isRunning: boolean, streaming: boolean,
  loaded: number, failed: { string }, hasServerMain: boolean, hasClientMain: boolean, golden: { [string]: any } }
```

The probe values, with today's Lune answers:

| Key | Value under Lune today |
|---|---|
| `rng` | the first five `Rng.new(12345):nextInt(1, 1000000)` |
| `format` | `Format.abbreviate(1234) = "1.23K"`, `Format.duration(3725) = "1h 2m"`, `Format.clock(65) = "01:05"` |
| `starter` | layout `c1@3,5`, yard rate 0, 3 mirrors in the bag |
| `firstMirror` | after `{ type = "place", code = "m", x = 3, y = 3, o = 1 }`: layout `m1@3,3;c1@3,5`, yard rate 1.15 |
| `crossing` | mirrors at (4,3) `\`, (4,5) `/`, (2,5) `\` and the crystal moved to (2,3): layout `c1@2,3;m1@4,3;m1@2,5;m0@4,5`, yard rate 2.475, `crossLit` 1 |
| `costs` | next crystal 12, first expansion 250 |

**Pass:** the publish finishes with a version number N; the task state is `COMPLETE`; `failed` is empty; `loaded` equals the number of ModuleScripts in those folders in `sourcemap.json` plus 2; `compare.luau` finds no difference in `golden`; `hasServerMain` and `hasClientMain` are true; `streaming` is false; `isServer` is true; the log holds `SMOKE-1 OK`.
**A failure means:** entries in `failed` point at the relative requires not resolving. A golden difference means numbers or strings differ between Lune and Roblox.

### 3.2 SMOKE-2: the Stage 0 yard is built

Route A, same version N. The task calls `ToyWorld.buildStage0()` (section 2.5), calls it a second time, and returns `{ first = Facts, second = Facts, lighting = { clockTime, globalShadows, ambient = { r, g, b } } }`. It does not call `WorldService` (D54 item 13).

Expected values come from `make_golden.luau` at run time. Today they are:

| Fact | Expected today | Tolerance |
|---|---|---|
| `plotName`, `plotPath` | `Plot1`, `Workspace.Glowyard.Plots.Plot1` | exact |
| `yardSize`, `yardSeed`, `layout`, `rate` | 5, 0, `c1@3,5`, 0 | exact |
| `baseParts`, `pieceParts`, `beamParts` | 39, 4, 1 | exact |
| `parts` | 45 (44 plus the Spawn) | exact |
| `tiles`, `lights`, `unanchored` | 25, 1, 0 | exact |
| `boundsMin`, `boundsMax` | (-40.5, -10, -40.5), (-1.5, 4.2, -1.5) | 0.05 |
| `pivot` | (0, 0, 0) | 0.001 |
| `spawn` | (-36, -0.5, -30) | 0.001 |
| `sunseed` | (-36, 2.4, -18) | 0.001 |
| `second` | equal to `first` (the second call built nothing) | exact |
| `lighting` | clockTime 0, globalShadows false, ambient (0.6, 0.6, 0.75) | 0.01 |

**Pass:** task `COMPLETE` and no difference. This is the first proof that `BlueprintBuilder`, which nothing has ever called, creates parts the engine accepts.

### 3.3 The in-engine spec run

Route A. Decided by D54 item 12.

**The spec place.** `specs.project.json` builds `build/specs.rbxl`, a place that mirrors the repository layout so that a spec's `require("../../src/shared/Util/Rng")` and `require("../lib/TestKit")` resolve unchanged:

```
ReplicatedStorage
└── Repo                    Folder
    ├── src                 Folder
    │   ├── shared          $path src/shared
    │   └── server          Folder
    │       └── Logic       $path src/server/Logic
    └── tests               Folder
        ├── lib             $path tests/lib
        └── specs           $path tests/specs      (Rng.spec.luau becomes a ModuleScript named "Rng.spec")
```

I built this file on the build machine (157 KB) and checked the tree in its sourcemap. The glue modules under `src/shared` (`Net`, `BlueprintBuilder`) come along and are never required there.

**The runner, as built.** My first draft asked for a new pure module `tests/lib/SpecRunner.luau` and a `--json` mode for `tests/run.luau`. Neither was built, because nothing needs them: `tools/cloud/tasks/run_specs.luau` walks `ReplicatedStorage.Repo.tests.specs:GetChildren()` (name = the ModuleScript's name without `.spec`), runs each spec with `TestKit` and returns, per spec, its status (`ok`, `failed` or `skipped`), the passed and failed counts and the failure messages. `make_golden.luau` runs the same specs under Lune for the expected counts.

- Skipped in the engine, listed with a reason and not counted as failed: `Pacing` (drives the economy bot in `tools/lab`, D54 item 12) and `Signal` (loads its subject through Lune's own libraries).

**Which version it runs on.** `tools/cloud/specs.sh` decides. First choice: save the spec place as a version of the DEV place without publishing it and run the task on that version number. Whether a saved, unpublished version can be the target of a task is **unconfirmed**. Fallback: publish the spec place, run the task, publish the game build again straight after. The game build is always the last thing published, and the owner is never asked to open the game while the spec place is live.

**Pass:** for every spec that is not skipped, `passed` equals the Lune count and `failed` is 0 on both sides. The counts are computed by `make_golden.luau` at run time; on 2026-12-15 they were 20 specs and 491 cases in the engine, out of 22 specs and 537 cases under Lune. Only `Pacing` and `Signal` may be skipped: any other skip, or a run in which no spec ran at all, is a failure (`Kit.ALLOWED_SKIPS` in `tools/cloud/tasks/kit.luau`).
**Known gap:** `Signal` is not checked in the engine by this run. It first runs for real in chunk 1.

### 3.4 SMOKE-4: the owner opens the place on a phone

Route C1, version N, after SMOKE-1 and SMOKE-2 passed on N. I restart the servers (`tools/cloud/session.sh restart`) so the next join gets version N, then tell the owner "version N is live".

**The owner (one minute):** open DEV - Glowyard in the Roblox app. Wait until the avatar is standing. Look. Walk a few steps onto the tiles. Take one screenshot. Leave.
**Send back:** the time you opened it, one sentence on what you saw, the screenshot.

**What the owner should see:** a night sky. A dark square island with thin bright cyan edges. Your avatar standing on the left edge of the island. A golden ball in a small cage near you, with a golden beam going straight across a 5 by 5 grid of dark tiles and stopping at the far edge. A dull bluish crystal two tiles to one side of the beam. One dark ball (a geode). No buttons of ours, no text. If you walk off the edge you fall and come back on the island after a few seconds. That is expected.

**What I look for:** `tools/cloud/session.sh logs N` reads it for me. In that session's server log, the line `[Glowyard] BOOT-OK side=server stage=0` once, with `parts=45`. In its client log, `[Glowyard] BOOT-OK side=client stage=0 plot=Plot1 parts=45 pivot=0,0,0`. No error-level entry. The script exits 0 only when all three hold. I also record the session's platform, lowest frame rate and memory. The script needs the `universe:read` permission on the key and `restart` needs `universe:write`; neither is on the key today, so each is one owner request (D54 item 17).
**If the logs cannot be read** (those endpoints are beta): the screenshot and the sentence still answer "the yard is visible", and the "no errors" item waits for a Route B playtest.

Route B gives the same proof without a phone once O6 is done: open `build/game.rbxl`, start a playtest, the console must hold both `BOOT-OK` lines and no error, and a screenshot must show the yard.

### 3.5 The Stage 0 gate

| Gate item | Met when |
|---|---|
| The place loads with no errors in the Output or log | SMOKE-1 and SMOKE-2 pass, and one real boot (SMOKE-4 logs, or a Route B console) shows both `BOOT-OK` lines and no error |
| The yard is visible | the owner's sentence and screenshot from SMOKE-4, or a Route B screenshot |
| The in-engine spec run matches the Lune run | section 3.3 passes |

SMOKE-3 (a DataStore round trip) is not part of this gate. It moves to chunk 6, where the recorder needs it.

**Where the gate stands on 2026-12-15** (from [[Verified in Engine]]): SMOKE-1 and SMOKE-2 passed on version 5. The yard is visible: the owner said so for version 5, with no screenshot yet. Not met: no real boot's log has been read, so neither `BOOT-OK` line from a live server or client and "no errors" are confirmed; the spec run has not run.

## 4. Stage 1 - Yard Toy: what all six chunks share

One yard per player, no saving, no shop, no Beacon. The server still owns every session.

### 4.1 Modules

| Module | In the Toy | Chunk |
|---|---|---|
| `ToyWorld` (new, server) | the world: plots in a row | 0, 1, 4 |
| `YardService` (skeleton) | built as a Toy subset, section 4.4 | 1 to 6 |
| `SessionController` (skeleton) | built, with the D50 rule, section 4.5 | 1 to 3 |
| `YardRenderer` (skeleton) | built for the local player's plot only | 1, 2, 5 |
| `BuildController` (skeleton) | built | 2 to 5 |
| `Kit` (skeleton) | `new`, `screen`, `safeArea` (new), `panel`, `label`, `button`, `progressBar`, `tween`; polish pass 1 adds the functions in build/polish/spec.md 4.4. `playSound` calls the registered SoundController; `modal` keeps throwing | 3, P1 |
| `SceneController`, `DressController`, `FxController`, `OnboardingController`, `TransitionController`, `SoundController`, `ShellController`, `HoldRing` (client) | built in polish pass 1 (D57): lighting and scenery, dressed pieces and beam, crystal-lit effects, the ghost cue, fades, sound, CoreGui trims | P1 |
| `Scenery`, `YardDress` (`Shared/World`); `FxModel`, `Ceremony`, `TextRoles`, `Quality`, `Onboarding` (`Shared/Logic`); `Sounds`, `HudLayout` (`Shared/Config`) | pure modules of polish pass 1 (D57), each with a Lune spec | P1 |
| `Hud` (skeleton) | Toy subset: Glow, rate, tray, selected-piece bar, Expand, goal chip | 3 to 5 |
| `Goals` (skeleton, pure) | `current` built. `sunriseProgress` keeps throwing | 5 |
| `Stars` (skeleton, pure) | `nextDelay`, `pickTile`, `isCharged` built. `beaconNeeded` and `beaconCharge` keep throwing (D38 changes them) | 5 |
| `YardView` (new, pure, `Shared/World`) | camera pose and tap-to-tile maths | 2 |
| `Onboarding` (new, pure, `Shared/Logic`) | tray reveal, ghost and stall cues | 4, 5 |
| `Recording` (new, pure, `Shared/Logic`), `Recorder` (new, server) | the action recorder (D33) | 6 |
| `Net`, `RemoteNames`, `StateService`, `StateController`, `Theme`, `BlueprintBuilder` | used as they are. `RemoteNames` gains `Ready`. `Theme` gains `safeMargin: UDim` and `touchMin = 44` | 1 on |
| `Game`, `BeamSim`, `YardBlueprint`, `Balance`, `Costs` | small pure additions named in the chunks | 1 to 5 |
| **Not used at all:** `WorldGen`, `WorldService`, `EventsService`, `Toast`, `ShopPanel`, `AwayPanel`, `SunrisePanel` | stay skeletons, never required | |
| **Finished but not started:** `DataService`, `MonetizationService`, `StoreService`, `Telemetry`, `Entitlements`, `ShopRules`, `Catalog`, `Server/Logic/*` | never required | |

### 4.2 World tree and plot attributes

```
Workspace
└── Glowyard                 Folder      built by ToyWorld.init() at boot
    └── Plots                Folder
        └── Plot1 … Plot8    Model       pivot = ToyWorld.origin(index), unrotated. Plot1 exists from boot, the rest on first use
            ├── Base         Model       server-built, rebuilt on expand
            ├── Spawn        SpawnLocation
            └── Client       Folder      made by the owner's client, not replicated: Pieces, Beam, Ghost, Star, Dress, Scenery, Fx
```

Attributes, same names as the First Playable Contract: `Index`, `OwnerUserId`, `OwnerName`, `YardSeed`, `YardSize`, `Layout`, `Rate`, and from chunk 5 `StarId`, `StarX`, `StarY`, `StarEnds`. `StarEnds = 0` means the star waits until it is caught. `Rays` is not written.

A free plot has `OwnerUserId = 0`, `OwnerName = ""`, `Layout = ""`, `YardSize = 5`, `Rate = 0`. Its Base stays the starter base, so Plot1 never looks empty. This differs from the First Playable Contract, where a free plot's Base is empty.

### 4.3 State and remotes

| State key (`StateService`) | Value | Written |
|---|---|---|
| `ready` | `true` once the session exists, `false` if no plot was free | at open |
| `plot` | plot index 1-8 | at open |
| `data` | the full `Game.Data` table | at open and after every successful action or catch |
| `glow` | `{ value, rate, at }`: Glow, base rate, `Workspace:GetServerTimeNow()` of the sample | with every `data` write, and every second from chunk 3 |

Not written in the Toy: `live`, `owns`, `away`.

| Remote | Kind | Direction | Arguments | Limit | From |
|---|---|---|---|---|---|
| `StateSync`, `GetState` | as in [[Architecture]] | | | existing | chunk 1 |
| `Act` | function | client to server | `(action: table) -> Game.Outcome` | 10/s, burst 20 | chunk 2 |
| `CatchStar` | event | client to server | `(starId: number)` | 4/s, burst 8 | chunk 5 |
| `Ready` (new) | event | client to server | `()` | 1/s, burst 2 | chunk 5 |

`Net.setupServer()` also creates `Toast`, `PromptPurchase`, `DismissAway` and `Fx`. Nothing listens to them in the Toy.

### 4.4 `YardService` in the Toy

The service has a core that needs no Player, so a Route A task can drive it, and a thin layer that connects players and remotes to that core.

```lua
export type Star = { id: number, x: number, y: number, ends: number }        -- ends = 0: waits until caught
export type Slot = {
	index: number, plot: Model, session: Game.Session,
	openedAt: number,                    -- the `now` passed to open
	readyAt: number?,                    -- chunk 5
	star: Star?, starCount: number, nextStarAt: number?,   -- chunk 5
	rec: Recording.Stream?,              -- chunk 6
}

-- the core: what a task calls. `now` is whole unix seconds, os.time() in the live game
YardService.open(key: number, name: string, now: number): Slot?     -- claims the lowest free plot 1..8; nil when all are taken
YardService.close(slot: Slot, now: number)                           -- frees the plot (attributes and Base reset)
YardService.act(slot: Slot, action: any, now: number): Game.Outcome  -- Game.settle, Game.dispatch, then attributes; rebuilds Base if the size changed; never throws on bad input
YardService.tick(slot: Slot, now: number)                            -- Game.settle; from chunk 5 also the star schedule
YardService.ready(slot: Slot, now: number)                           -- chunk 5: starts the first-minute clock, once
YardService.catch(slot: Slot, starId: any, now: number): boolean     -- chunk 5

-- the player layer: First Playable names
YardService.init()
YardService.start()                                  -- PlayerAdded / PlayerRemoving (and players already present), Act, CatchStar, Ready, the one-second loop
YardService.session(player: Player): Game.Session?
YardService.plotOf(player: Player): Model?
YardService.mutate(player: Player, fn: (session: Game.Session, now: number) -> ())
YardService.publish(player: Player)                  -- data + glow to the player
YardService.live(player: Player): Accrual.Live       -- returns an empty table in the Toy
YardService.onOpened, YardService.onClosing          -- Signal<Player, Game.Session>
-- YardService.setAurora keeps throwing
```

**Join:** `open(player.UserId, player.DisplayName, os.time())`, which runs `Game.open(Game.newData(key, now))`, makes or reuses the plot, writes the attributes. Then `player.RespawnLocation = plot.Spawn`, the four state keys, `onOpened`. No `DataService`, no `MonetizationService`.
**Leave:** `onClosing`, then `close`.
**The Act handler** checks only that the argument is a table with fewer than 8 keys, calls `act`, and publishes on success.

**How plots are assigned, minimally.** Lowest free index wins. Plot1 is built at boot, so a spawn pad exists before anyone joins and the first player's whole path is fixed. A second player gets Plot2, built when they join, 120 studs east. Their avatar may first appear on Plot1's pad, because whether `RespawnLocation` set inside `PlayerAdded` applies to the very first spawn is **unconfirmed**. Their camera and their yard are on Plot2 either way. That is accepted in the Toy. A ninth player gets `ready = false`, a warning in the log, and no yard. Each client draws only its own pieces: another player's plot shows its Base and nothing on it.

### 4.5 Client rules (D50)

**Mirror session and optimistic apply.** `SessionController` restates `act` as [[Architecture]] section 7 asks:

```lua
SessionController.init()
SessionController.start()                              -- observes data, glow, plot
SessionController.session(): Game.Session?            -- the mirror: Game.open on a deep copy of the newest server data, plus optimistic edits
SessionController.changed: Signal<Game.Session>
SessionController.glow(): (number, number)            -- value extrapolated from the last sample; rate = the mirror's baseRate
SessionController.lifetimeGlow(): number              -- new: data.lifetimeGlow moved forward by the same extrapolation
SessionController.plot(): Model?
SessionController.act(action: { [string]: any }): Game.Outcome     -- yields
SessionController.owns(passKey: string): boolean      -- always false in the Toy
```

| Rule | |
|---|---|
| S1 | Optimistic actions are `flip`, `pickup`, `move`, and `place` with a `code` (from the bag). `act` applies them to the mirror with `Game.dispatch` first and fires `changed`, so the yard redraws before the server answers |
| S2 | Every action is sent to the server, also one the mirror refused. The server's answer is what `act` returns. No answer returns `{ ok = false, reason = "no_reply" }` |
| S3 | Purchases (`place` with a `kind`, `buy`, `upgrade`, `expand`) are not applied early. The yard changes when the server's `data` arrives |
| S4 | While any `act` is waiting for its answer, an arriving `data` is kept but the mirror is not rebuilt. When nothing is waiting, the mirror is rebuilt from the newest `data` as it arrives |
| S5 | If the server refuses an optimistic action, the mirror is rebuilt at once from the newest `data`, which undoes the edit |

That the `Act` answer reaches the client before the `StateSync` that carries the new `data` follows from `StateService` flushing on the next Heartbeat. The order in which Roblox delivers the two is **unconfirmed**; S4 and S5 are written so that either order ends in the right picture.

Affordability on screen is judged with `SessionController.glow()`. `session.data.glow` is only as fresh as the last `data` write. (Chunk 3 changed this to `SessionController.paidGlow()`, the Glow the server has paid at whole seconds; see the chunk 3 note.)

**Yard View.** A Scriptable camera, fixed, no rotate, no pan. It is on from the first frame and the Toy has no button to leave it.

```lua
-- Shared/World/YardView (pure; plot-local studs; { x, y, z } tables)
YardView.PITCH = 75                    -- degrees below the horizon
YardView.FOV = 30                      -- vertical field of view in degrees
YardView.pose(size: number, aspect: number): { eye: { number }, target: { number }, fov: number }
        -- frames tile columns 0..size (the Sunseed's porch and the avatar included) and rows 1..size, plus a quarter tile of margin
YardView.hitPlane(origin: { number }, direction: { number }, planeY: number): (number?, number?)
YardView.tileUnder(origin: { number }, direction: { number }, size: number): (number?, number?)    -- nil outside the current yard
YardView.tilePixels(size: number, aspect: number, viewportHeight: number): number                  -- shortest on-screen side of the smallest tile
```

- Glue in `BuildController`: `RunService:BindToRenderStep("GlowyardYardView", Enum.RenderPriority.Camera.Value, fn)`. Each frame `fn` sets `CameraType` to Scriptable if it is not, and sets `camera.CFrame = plot:GetPivot() * CFrame.lookAt(eye, target)` and `camera.FieldOfView`. Whether the default camera scripts set `CameraType` back when a character respawns is **unconfirmed**, hence the per-frame guard.
- **Controls are off** through the project file, because the Toy never leaves Yard View: `StarterPlayer.DevTouchMovementMode = "Scriptable"` and `DevComputerMovementMode = "Scriptable"`. The enum reference says a character then does not respond to default controls. That the on-screen thumbstick and jump button are also hidden is **unconfirmed** and is on the chunk 2 phone checklist.
- **Orientation** is pinned in the project file: `StarterGui.ScreenOrientation = "LandscapeSensor"`. The default is `Sensor`, which would follow the phone into portrait.
- I built a place with these three properties on the build machine; Rojo accepts them.

**Tap to tile.** One handler for touch and mouse: `UserInputService.InputBegan` and `InputEnded` for `Touch` and `MouseButton1`, ignored when `gameProcessedEvent` is true. On release: `camera:ScreenPointToRay(input.Position.X, input.Position.Y)`, the ray moved into plot space with the plot's pivot, then `YardView.tileUnder`. Roblox's reference says `InputObject.Position` and `ScreenPointToRay` both account for the top-bar inset; that the two agree on a real phone is on the chunk 2 checklist (corner taps). A press held 0.45 s or longer is a hold.

```lua
BuildController.init()
BuildController.start()
BuildController.setTool(kind: string?)        -- "mirror" is selected when the session starts
BuildController.tool(): string?
BuildController.toolChanged: Signal<string?>
BuildController.tapTile(x: number, y: number)
BuildController.holdTile(x: number, y: number)     -- new
BuildController.selection(): (number?, number?)
BuildController.selectionChanged: Signal<number?, number?>
BuildController.setYardView(on: boolean)      -- `false` restores the default camera; not reachable in the Toy and not part of any check
BuildController.yardViewChanged: Signal<boolean>
```

What `tapTile` does, first match wins:

| The tile holds | Result |
|---|---|
| a star (chunk 5) | `CatchStar` |
| a mirror or prism | `flip` |
| a crystal or lens | select it. The bar offers Upgrade (crystals, with the price) and Pick up |
| nothing, free, a tool is selected | place from the bag if the bag has that kind, otherwise buy and place. A new mirror or prism takes `Game.bestOrientation` |
| nothing else | clear the selection; a rock or geode flashes |

`holdTile` selects any piece, which is how a mirror gets picked up. There is no Move button in the Toy: pick up, then place.

**UI.**

| Rule | |
|---|---|
| U1 | Every size and position is Scale. A UIScale may exist only as an animation driver (named `Press` or `Pop`); it rests at Scale 1, every animation re-asserts the rest value when it ends, and no layout depends on it (D57). Each button is a hit box with a `UISizeConstraint` of at least `Theme.touchMin` (44); its look is its `Face`. Text has a `UITextSizeConstraint` whose maximum is its text role's size (`TextRoles`) |
| U2 | `Kit.screen` makes a ScreenGui with `ResetOnSpawn = false` and `ScreenInsets = CoreUISafeInsets`, holding one full-size Frame named `Safe` padded by `Theme.safeMargin` on every side. `Kit.safeArea(screen)` returns it and everything is parented to it. Full-screen layers (`Fx`, `Touch`, `Fade`) use `Kit.overlay`: ScreenInsets None, no Safe frame, nothing a player taps. The `Loading` screen in ReplicatedFirst is the one ScreenGui not built by Kit (Kit has not replicated when it runs); its colours are Palette values, checked by `p5_shell` (D57) |
| U3 | All colours and fonts come from `Theme` (D52). Fonts: display Fredoka One, body Builder Sans (`Theme.fonts`). Gold means the gold medal or the top tier; the arena hue is violet (`arena`), and the hot timer is `ember` (D57) |
| U4 | Landscape layout: the yard keeps the full height of the screen. Glow, rate and the goal chip sit in the left column, the tray and Expand in the right column, the selected-piece bar bottom left |
| U5 | Stable names: ScreenGui `Hud`; `Glow`, `Rate`, `RatePop`, `Chip` (`ChipText`, `ChipBar`), `Tray` (`Tray_mirror`, `Tray_crystal`, `Tray_prism`, `Tray_lens`), `Expand`, `Bar` (`Upgrade`, `PickUp`). Polish pass 1 adds the names in build/polish/spec.md section 4.9; none of them may reuse a name in this row or in the Round Toy Contract's 3.9 list (D57) |
| U6 | No words of instruction anywhere. Hints are ghost pieces and pulsing highlights (D54 item 23). A refusal flashes the tile or button; there is no Toast. A refusal also wobbles the button and plays `refuse`. The first-minute hint is the ghost mirror with its pulsing ring (`YardRenderer.setCue`, D57) |

**Tile size on a small phone.** With pitch 75 and field of view 30, on a 667 x 375 screen, `YardView.tilePixels` (chunk 2, measured under Lune on the pose the code builds) gives the shortest side of the smallest tile as 61.3 px at 5x5, 51.5 at 6x6, 44.5 at 7x7 and 39.1 at 8x8. (My first estimate here, before the code existed, was 58, 49, 42 and 37, and said 7x7 falls just short of 44 px; the code's pose fills the screen height more tightly, so 7x7 now measures 44.5.) On an iPhone 16 in landscape (852 x 393 points) the same sizes give 64.2, 54.0, 46.6 and 41.0. So 8x8 still falls short of 44 px on the smallest phones. These numbers ignore Roblox's top bar, which covers part of the top row (see the chunk 2 note); no engine measurement exists yet. The Toy accepts this at 7x7 and measures mis-taps there. Larger yards need zoom or pan, which is Stage 2.

### 4.6 Boot per chunk

| Chunk | `Main.server.luau` adds | `Main.client.luau` adds | Project file adds |
|---|---|---|---|
| 1 | `Net.setupServer()`, `StateService.init/start`, `ToyWorld.init()`, `YardService.init/start` | `StateController`, `SessionController`, `YardRenderer` (every `init`, then every `start`) | |
| 2 | | `BuildController` | the two `StarterPlayer` properties, `StarterGui.ScreenOrientation` |
| 3 | | `Hud.init()` after the controllers' `init`, before any `start` | |
| 4, 5 | | | |
| 6 | `Recorder.init/start` | | |

Boot lines: `[Glowyard] BOOT-OK side=server stage=1 chunk=<n>` and, after the first draw, `[Glowyard] BOOT-OK side=client stage=1 chunk=<n> plot=<name> pieces=<parts> beam=<parts>`.

Until the recorder exists the server also prints one line per call, so that a phone run can be checked from the log without seeing the screen: `[Glowyard] ACT plot=<i> type=<t> x=<x> y=<y> ok=<bool> reason=<r> layout=<text>` and from chunk 5 `[Glowyard] STAR plot=<i> id=<n> x=<x> y=<y> event=shown|caught|missed`. Chunk 6 replaces the `ACT` lines with the recorder.

### 4.7 Which engine runs a chunk needs

A chunk is done when its Route A task passes and at least one route with a client passes (B or C1). Chunks 2 and 6 need C1 in any case, because only a phone proves touch. In Route B, state is changed by real simulated input and checked by reading attributes and instances. I do not change state by requiring game modules from `execute_luau`: whether that shares state with the running scripts is **unconfirmed**. Route B's `user_mouse_input` can aim at an instance (documented); that such a click arrives as a normal click on a 3D tile is **unconfirmed**.

Each Route A task for a chunk runs a short script of `open`, `act`, `tick` calls with fixed `now` values. The same script is run under Lune straight through `Game`, and the two results are compared with `compare.luau`.

## 5. The six chunks

### Chunk 1. Draw the yard and beam from state

**After it:** a player joins and sees their own yard, drawn on their own device from the state the server sent. It looks like Stage 0 plus a marker where the beam ends. Nothing can be tapped. Camera and walking are still Roblox's defaults.

| Builds | |
|---|---|
| `YardBlueprint` (pure) | every unlit crystal gets one extra part named `Waiting_<x>_<y>`; every beam segment end that is not the start of another segment gets one part named `BeamEnd_<n>`. How they look is decided on screen in this chunk's engine run ([[World and Visual Language]]); the names are fixed so checks can count them |
| `ToyWorld` | `MAX_PLOTS = 8`, `init()`, `plot(index): Model`, `plots(): { Model }`, `rebuildBase(plot, size, terrain: YardGen.Terrain)`, `describe`, `origin`. `buildStage0` is deleted; this chunk's task replaces SMOKE-2 |
| `YardService` | `init`, `start`, `open`, `close`, `session`, `plotOf`, `publish`, `onOpened`, `onClosing` |
| `SessionController` | everything in 4.5 except `act` |
| `YardRenderer` | `init()`, `start()`, `tileToWorld(plot, x, y): Vector3`. Draws `Client/Pieces` and `Client/Beam` for the local player's plot from the mirror session, and redraws only when size, seed or layout text changed |

**State and remotes:** `ready`, `plot`, `data`, `glow`; `StateSync`, `GetState`.

| Route | Check | Pass |
|---|---|---|
| A | `ToyWorld.init()`; open two slots; `describe` both; close the first; open again; open until full | Plot1 and Plot2 pivots 120 studs apart; `baseParts` equals the Lune count; no `Pieces` or `Beam` on the server; attributes match the sessions; the closed plot is free again and is reused; the ninth `open` returns nil; requiring every module this chunk boots throws nothing |
| C1 | Owner: open, look, walk onto the tiles, screenshot | The picture of SMOKE-4 plus the beam's end marker. I find both chunk 1 `BOOT-OK` lines, with `pieces` and `beam` equal to the Lune counts |
| B | Playtest; console; screenshot; `execute_luau` on the Client counts the parts under `Plot1.Client.Pieces` and `Client.Beam`; on the Server checks that `Plot1` has no `Client` child | counts equal Lune; the folder exists only on the client |

**Acceptance:** a joining player sees a yard whose pieces and beam were drawn on their own device from the `data` key, with part counts equal to the Lune counts for the starter state, and two slots can be open at once without an error.
**Leaves out:** input, camera, HUD, Glow ticking, drawing other players' pieces.

> [!note] What the chunk 1 builders did differently (2026-12-15, not yet run in Roblox)
> - Two new pure modules, not in 4.1: `Shared/World/PlotGrid` (plot names, origins 120 studs apart, 8 plots) and `Shared/Logic/GlowClock` (reads a `glow` sample and moves Glow forward). Both have Lune specs.
> - `ToyWorld` also has `free(plot)`, which `YardService.close` uses to reset the attributes and the Base.
> - `YardService.act`, `tick`, `mutate`, `live` and `actLine` (the `ACT` log line) are written already. No remote calls `act` until chunk 2.
> - Extra members: `SessionController.plotChanged`, `YardRenderer.drawn` and `YardRenderer.lastDraw`. `Main.client` uses them for its boot line.
> - The client places the drawing from the plot's `Index` attribute (through `PlotGrid`), not from `GetPivot()`, because WorldPivot replication is **unconfirmed** (2.6). The client prints `[Glowyard] PIVOT ... match=<bool>` once, so the engine run settles it.
> - The boot lines carry more fields than 4.6 names: the server adds `plots`, `maxPlots`, `base`, `parts`, `placeVersion`; the client adds `pivot`. The client prints `[Glowyard] BOOT-FAIL ... reason=no-draw` if nothing is drawn after 60 s, and `[Glowyard] MIRROR-FAIL` if the mirror cannot be built.
> - SMOKE-2 is retired with `buildStage0`; `tools/cloud/tasks/chunk1.luau` (CHUNK-1) replaces it.
> - Route A "requiring every module this chunk boots" reads the list from both Main files, so CHUNK-1 also requires the client modules inside a server task, where there is no local player. **Rule from chunk 2 on:** a client module must not touch `Players.LocalPlayer`, the camera or `PlayerGui` when it is required. It does that in `init` or `start`. Otherwise CHUNK-1 fails with "require failed" although the game works.

### Chunk 2. Camera, tap a tile, place and flip through the server

**After it:** the game opens looking down at the yard. A tap on an empty tile places a mirror from the bag. A tap on a mirror flips it. The beam redraws at once. The avatar stands still.

| Builds | |
|---|---|
| `YardView` (pure, with a spec) | section 4.5. The spec asserts `tilePixels >= 44` for sizes 5 and 6 at 667 x 375, `>= 40` for size 7, and prints the value for size 8 |
| `Game` (pure) | `Game.bestOrientation(session: Session, kind: string, x: number, y: number): number`: 0 or 1, whichever gives the higher yard rate if the piece were placed there now; 0 on a tie. Changes nothing |
| `YardService` | `act`, `mutate`, the `Act` handler, the `ACT` log line |
| `SessionController` | `act` with rules S1 to S5 |
| `BuildController` | everything in 4.5 except the star branch |
| `YardRenderer` | `flash(x: number, y: number, kind: "good" | "bad")` |
| Project file | the three properties of 4.5 |

**State and remotes:** adds `Act`.

| Route | Check | Pass |
|---|---|---|
| A | Script: place a mirror at (3,3) with `o = 1`; flip it; flip it back; place the other two bag mirrors, then try a fourth; junk (`nil`, a number, `{}`, a bad code, a NaN coordinate); an `act` on a closed slot | `Layout` goes `m1@3,3;c1@3,5`, `m0@3,3;c1@3,5`, back; `Rate` goes 1.15, 0, 1.15; the fourth mirror returns `none_in_bag`; no junk throws; every outcome equals the Lune run |
| C1 | Owner: (1) is the whole yard in view from above, nothing hidden by the notch or corners? (2) tap the middle tile, where the beam passes; (3) tap that mirror twice; (4) tap the four corner tiles of the grid; (5) is there a thumbstick or jump button, does the avatar move? (6) one sentence on how fast a tap feels, one screenshot | The mirror appears on the tapped tile each time and the crystal lights and goes dull. My `ACT` lines show a place at (3,3), two flips, then places or refusals at exactly (1,1), (5,1), (1,5), (5,5). No thumbstick. I record lowest frame rate and memory |
| B | Playtest; screenshot; click the instance `Plot1.Base.Tile_3_3`; read the `Layout` attribute on the Server; click again; Device Simulator on an entry-level phone for the frame; optionally a slow-network profile and a short recording of a flip | `Layout` changes as in Route A; the yard is fully in frame on the simulated phone |

**Acceptance:** on a real phone, a tap on the centre tile and on each corner tile acts on exactly that tile, the beam redraws before the server answers, the server's `Layout` matches what is on screen, and the avatar never moves.
**Leaves out:** tray, Glow, buying, the selected-piece bar (a hold selects, nothing shows yet), the ghost.

> [!note] What the chunk 2 builders did differently (2026-12-15, not yet run in Roblox)
> - **Plot frame.** The camera and the taps use `YardRenderer.origin(plot)`, not `plot:GetPivot()`. It is worked out from the plot's `Index`, the same frame the drawing uses, because whether WorldPivot replicates is still **unconfirmed** (2.6). The plots are not rotated, so if the pivot does replicate the two are the same.
> - **Extra public members.** `YardView.PLANE_Y` (0.2, the tile tops where taps are read), `YardView.MARGIN` (a quarter tile), `YardView.project` and `YardView.screenRay` (screen maths in units of -1 to 1, used by the spec), the types `YardView.Vec3` and `YardView.Pose`, `YardBlueprint.BEAM_END_EXTRA`, `YardRenderer.origin`. The camera looks north: north is the top of the screen, east the right.
> - **BeamEnd.** After the owner's note on the v7 screenshot, `BeamEnd_<n>` is a small cap: the thickness of its beam plus 0.2 studs (0.65 for a full beam, at most 1.1). Names and counts did not change. The big ball with orange bars in that screenshot may be the Sunseed (2.4 studs), which did not change.
> - **The Act handler** also writes an `ACT` line when the argument fails the shape check, so there is one line per call. A player with no plot gets `bad_request` and no line. Each field of the line is cut to 24 bytes and every byte that is not a printable ASCII letter, digit or punctuation mark becomes `_`, so an action sent by a client cannot add words or lines to the log, nor control codes that change how the line looks in a terminal (fixer, after a review: at first only white space was replaced). For a normal action the line reads exactly as in 4.6.
> - **SessionController.** No answer within 10 s gives `no_reply` (the number is my choice). `no_reply` is treated like a refusal under S5: an early edit is undone. One addition to S4: when the last waiting `act` gets its answer and a `data` came during the wait, the mirror is rebuilt then. If that `data` looks older than edits the server accepted, it waits for the next `data` instead (at most 2 s), so a quick double tap does not flicker.
> - **BuildController.** A release of the other input type (touch after mouse, or the reverse) within 0.1 s of one already handled is ignored: whether a phone reports one tap as both is **unconfirmed**. Yard View does not take the camera until the plot and the mirror exist. A tap outside the yard does nothing; a hold on an empty tile clears the selection; flips flash only when refused, placements also flash green when accepted.
> - **Boot.** Both `Main` files hold `local CHUNK = 2`, which their `BOOT-OK` lines print. `make_golden.luau` checks the two agree and writes the number to `golden.json`, where `session.sh logs` reads it, so the number is written down once. Every log line a check reads is a `warn`: Roblox keeps only Warning and Error lines in the server and client logs.
> - **Route A** is `tools/cloud/tasks/chunk2.luau` (CHUNK-2). "The other two bag mirrors" go to (1,1) and (5,5) with `o = 0`, the fourth try is at (2,2). Every outcome, `Layout` and `Rate` is compared with Lune, and also with the values this section names, so a change in the rules cannot pass by moving Lune and the engine together. It also reads the three project-file properties back from the place. It calls `YardService.act` directly, so the remote, its rate limit and the `warn` of the `ACT` line are left to the phone run. `tasks/chunk1.luau` stays as a regression check.
> - **Dry run.** `tools/cloud/dryrun_chunk2.luau` replaces `dryrun_chunk1.luau`. Besides the chunk 1 checks, a touch on tile (3,3) goes through BuildController, the camera ray, `YardView.tileUnder`, `SessionController.act`, the `Act` remote and `YardService.act`. While the remote call is held back, the client must already draw the new beam and the server must not have it (S1); afterwards both agree. A second tap flips; then the four corner tiles must reach the server as exactly those tiles. The stand-in camera is a plain pinhole camera on a 667 x 375 screen with no top-bar inset, so this proves the wiring, not Roblox's camera. (Lune's own `CFrame.lookAt` points the wrong way, so the stand-in supplies one that follows Roblox's reference.)
> - **Added by the fixer after two reviews.** The dry run also checks rule S5 (the server refuses a flip the client already showed: the client goes back to the server's picture at once and flashes `Flash_3_3`), rule S4 (an older `data` that arrives while a place is waiting does not undo it), the `Act` handler's key limit (a valid flip with 8 keys is refused with `bad_request`, with 7 keys it goes through, one `ACT` line each), and the field cleaning of the `ACT` line. `no_reply` (10 s) is still checked only by hand. The stand-in now copies tables on every remote, both ways, as Roblox does. Before, the client's copy of `data` was the server's own table, so a change on the server showed on the client without being sent.
> - **Top bar (open, for C1).** `YardView.pose` fills the whole height of `Camera.ViewportSize`, which includes Roblox's top bar. On a 667 x 375 screen at 5x5 the top row, tiles (1,1) to (5,1), runs from about 15 to 76 px below the top edge (centre about 45 px), so part or most of it lies under the top bar (the `StarterGui` reference still names 36 px; a reviewer recalls about 58 px for the current top bar, which I could not find in the docs, so its height is **unconfirmed**). The tap maths still works there (`InputObject.Position` and `ScreenPointToRay` use the same space), but whether Roblox's own buttons cover that row or take its taps is **unconfirmed**. It is an explicit item on the chunk 2 phone checklist (Build Log). I did not change the framing: leaving room for a 58 px bar would shrink every tile by about 15 %, and 6x6 would drop to about 43.5 px on a 667 x 375 screen, below the 44 px the spec asserts, which is a design choice for the lead. If C1 shows the top row covered, `YardView.pose` gets a top-inset share that `BuildController` reads from `GuiService.TopbarInset`.

### Chunk 3. Glow ticking, buy a crystal, upgrade

**After it:** a Glow counter and a rate count up. The tray shows Mirror and Crystal with the price of the next one and owned / cap. A crystal can be bought and placed, selected, upgraded and picked up. Each change of rate pops the difference next to the rate.

| Builds | |
|---|---|
| `YardService` | `tick`, the one-second loop, `glow` every second |
| `Kit`, `Theme` | the subset and additions of 4.1 and 4.5 |
| `Hud` | `Hud.init()`: `Glow`, `Rate`, `RatePop`, `Tray_mirror`, `Tray_crystal`, `Bar` with `Upgrade` and `PickUp`. Prices and caps from `Game.price`, `Game.owned`, `Costs` on the mirror session; greyed when unaffordable or at the cap |
| `BuildController` | the crystal tool and the selection |

**State and remotes:** no new ones.

| Route | Check | Pass |
|---|---|---|
| A | Script: light the crystal; tick 11 s; buy and place a crystal at (3,4); try an upgrade too early; tick until it is affordable; upgrade; one tick of 1000 s | Glow 12.65 after 11 s, the crystal costs 12, the early upgrade returns `cant_afford`, the later one succeeds and `Layout` shows `c2`; the long tick pays 300 s only (`Game.MAX_ONLINE_GAP`); all equal to Lune |
| C1 | Owner: (1) does the counter start after the first mirror? (2) when it passes the Crystal price, tap Crystal, then an empty tile on the beam; (3) tap a crystal: do Upgrade and Pick up appear, with a price? (4) Pick up, then place it again; (5) can every button be read and reached, clear of notch and corners? screenshot | The counter drops by the price; my `ACT` lines show `kind=crystal` and the upgrade |
| B | Click `Tray_crystal`, then a tile; on the Client compare the `Glow` label with the server's Glow; on a simulated entry-level phone at physical size, loop over every button and read `AbsoluteSize` | label within one second of income of the server; every button at least 44 px both ways |

**Acceptance:** the number on screen stays within one second of income of the server's Glow, a crystal is bought or upgraded only when the server agrees, and every button measures at least 44 px on an entry-level phone profile.
**Leaves out:** Expand, prism, button reveal (both tray buttons are visible from the start in this chunk), goal chip, star.

> [!note] What the chunk 3 builders did differently (2026-12-15, not yet run in Roblox)
> - **The numbers hold.** Under Lune the Route A script gives exactly the numbers above with the current `Balance` (after the D28 refit): Glow 12.65 after 11 s, the crystal costs 12, the early upgrade is `cant_afford`, the upgrade costs 250 and is affordable after 109 more seconds, then `Layout` shows `c2@3,4`, and the 1000 s tick pays 1353 Glow, which is 300 s at the rate of 4.51. Nothing in this section had to change.
> - **Route A** is `tools/cloud/tasks/chunk3.luau` (CHUNK-3). "Tick until it is affordable" ticks one second at a time until the session's Glow pays `Game.upgradePrice`. Glow is not a plot attribute (4.2), so the task reads it from the slot's session. The task also calls the one-second loop once (`YardService.second`); that only shows it runs without an error (see the fixer's point below). It also builds the HUD into a Folder of its own and reads back the names of U5, `ResetOnSpawn`, `ScreenInsets` and each button's 44 px minimum. `tasks/chunk1.luau` and `tasks/chunk2.luau` stay as regression checks.
> - **The ACT line has no `kind=` field.** A bought crystal shows as `type=place` with the new crystal in `layout` (for example `c1@3,4`). The C1 pass line above ("my `ACT` lines show `kind=crystal`") is read that way. I kept the 4.6 shape so the chunk 2 checks did not change.
> - **The one-second loop** runs on `RunService.Heartbeat` and does its work once each time `os.time()` moves to a new whole second, not in a `task.wait(1)` loop. It ticks only slots that belong to a player. It sends `glow` every second and `data` only when something besides Glow changed. `YardService.tick` returns whether that happened, and `YardService.second(now)` is public so a check can drive the loop.
> - **Theme** stays at `Client/UI/Theme`, not `Shared/Config`: it builds colours and fonts, which a pure module may not. `Theme.safeMargin` is 8 pixels of padding, not a Scale value: it is a gap, not a size, and a Scale gap would be uneven on a wide phone. Sizes and positions stay Scale-only, and `Kit` refuses any with a pixel part.
> - **Extra public members:** `Kit.setDimmed` (greys a button but keeps it tappable, and sets a `Dimmed` attribute), `Kit.SAFE_NAME`, an optional `parent` for `Kit.screen` and `Hud.init` (so a task can build the HUD without a player), `Hud.screen`, `Game.upgradePrice`, `YardRenderer.press` and `select`, `BuildController.clearSelection`, `upgradeSelection`, `pickUpSelection`, and from the fixer `BuildController.purchasePending`, `SessionController.paidGlow`, `GlowClock.paidAt`. New pure module `Shared/Logic/HudModel` (with a Lune spec): every number and greyed button on the HUD comes from it.
> - **Builder choices the contract does not fix.** After a placement the tool goes back to Mirror once the bag holds none of that kind, so each crystal is bought with one tap on Crystal. Pick up makes the picked kind the tool, so the next tap puts it back. A tap on a greyed button flashes it and sends nothing.
> - **Tap speed.** The action still happens when the finger lifts, so a hold (0.45 s) is still a hold and one tap is still one tile. **The path from lift to redraw is the same as in chunk 2.** Chunk 2 already ran the action at once on release, and nothing waited before the redraw; the code was not slow there, and the dry run's "0 render steps, 0 Heartbeats, 0 waits" would read the same on the chunk 2 code. The only thing a player can see that is new: the tile under the finger lights when the finger touches. The redraw still rebuilds every piece part (about 10). So the pause the owner felt may be the time the finger is down (the action waits for the lift by design), or the phone itself, not the game's code. The phone run now measures which: each tap drawn before the server answers writes `[Glowyard] TAPMS tile=<x>,<y> ms=<n> release=<n> frame=<n> down=<n> action=<type>` with `warn`, at the start of the next frame. All in milliseconds from `os.clock()`: `ms` finger down to the end of the redraw, `release` finger up to the end of the redraw (the game's code), `frame` finger up to the start of the next frame (the first frame that shows the new yard), `down` how long the finger was held. What the phone adds before Roblox reports the touch and after the frame starts is in none of them. `session.sh logs` prints these lines and the median of each number. If `release` or `frame` is large, redrawing only what changed is the next step; if `down` is most of `ms`, acting on touch for flips is the lead's design choice (it would make a hold flip first).
> - **Fixer, after two reviews (2026-12-16).**
>   - *The lit tile is the acted tile.* At first the tile that lit on touch and the tile acted on at lift could differ if the finger slid over a tile edge. Now the action is on the tile that lit. If no tile lit (the touch began outside the yard), the tile under the lift is used, as in chunk 2. The dry run checks a touch that begins on (3,3) and lifts over (4,3): (3,3) is flipped and nothing lands on (4,3).
>   - *Greyed buttons are judged on paid Glow, not the counter* (a change to 4.5, which says `glow()`). The server adds Glow only at whole seconds, so the smooth counter runs up to one second of income ahead of what the server will accept. Judged on the counter, Crystal or Upgrade lit up while the server would still answer `cant_afford`. Now buttons are greyed against `SessionController.paidGlow()` (new; `GlowClock.paidAt`, new, with specs): the last sample plus income for whole seconds only. The counter itself still counts smoothly. A button can now light up to one second after the counter passes its price. The acceptance line still holds: the number on screen stays within one second of income of the server.
>   - *The counter no longer steps back after an action.* Each `glow` sample's `at` is now the server time of the whole second its value was settled for (`YardService` keeps it when the one-second loop runs), not the time of sending. The Act handler and `mutate` first run the loop if a new second has begun, so every settle is at a second the loop has sampled. Before, a flip or placement in the middle of a second sent a value settled at the start of the second with the time of sending, and the counter dropped by up to one second of income, then jumped. One small step back remains by design: when an action lowers the rate (a flip that darkens a crystal), the server pays the new rate for the whole second, so the counter loses what it had shown at the old rate within that second.
>   - *A purchase cannot be sent twice.* From the moment a purchase (a place with `kind`, an upgrade) is sent until the server refuses it or its result is in the mirror (at most 2 s after an accepted answer), `BuildController.purchasePending()` is true. Meanwhile a tap on an empty tile that would buy sends nothing, and Upgrade is greyed and sends nothing. The dry run checks that two quick taps on the crystal tile, and two on Upgrade, each send one `Act` call. Edge case not covered: a flip made while a purchase waits can end the wait early.
>   - *Route A loop check, worded truthfully.* CHUNK-3's call of `YardService.second` only shows that the loop runs without an error in the engine. The task's slot belongs to no player, so it is not in the loop's list at all; the check cannot show that the loop leaves a task's clock alone.
>   - *HUD and taps on the yard.* Chunk 3 is the first time a full-screen frame (`Safe`) and see-through frames sit over the yard. Roblox's reference says only `Active` objects sink input, and `Kit` now sets `Active = false` on `Safe`, panels and labels so this is written down. That a tap on a tile still reaches the game with the HUD on screen is **unconfirmed**; it is on the phone checklist (an `ACT` line per tile tap).
>   - *Not changed, recorded:* the column widths are fixed shares of the screen. On a 4:3 tablet in landscape the right-hand tray covers the north-east tiles (a reviewer's projection at 1024 x 768). Phones are clear (iPhone 16: tray from x 684, yard ends about x 663). When tablets matter, work the widths out from the projected yard edges (`YardView.project`).
> - **Unconfirmed:** that Roblox sets `gameProcessedEvent` for a touch on a HUD button, so a tap on the tray or bar does not also act on the yard under it (the chunk 2 code already relies on this); that `CoreUISafeInsets` keeps the HUD clear of the top-bar buttons on the iPhone; that every button measures at least 44 px on a real phone.

### Chunk 4. Expand, prism, progressive tray

**Before the engine part:** the D28 refit must be in `Balance`. If it has not landed, it is this chunk's first step. It is pure work, fitted by `tools/lab/fit.luau` and never edited by hand (D16).

**After it:** the tray starts with Mirror alone. Crystal appears at 10 Glow. Expand appears next. Expanding grows the island to 6x6 and 7x7 without moving anything. At 7x7 one prism arrives free and the Prism button appears.

| Builds | |
|---|---|
| `Balance`, `Pacing.spec` (D28) | Targets: the casual bot reaches 7x7 at about minute 3 to 4 and places its first prism at about minute 5 to 6; in the first 10 minutes no stretch of about 3 minutes passes without a new thing. A new thing is: an expansion, the first placement of a new kind of piece, the first star caught, a goal reward that unlocks something. A new crystal tier does not count (D54 item 24). I read "about" as: 7x7 between 150 and 270 s, prism by 390 s, longest stretch 200 s. **Settled by D55 item 2: the spec's reading counts.** The pacing spec as built asserts a looser reading: the longest quiet stretch at most 210 s on the middle of seeds 1 to 5 and at most 270 s on the worst, for casual and engaged, nothing for expert (`QUIET_MIDDLE`, `QUIET_WORST`). Casual seed 1 is 215 s. Until the lead rules which reading counts, "the pacing spec meets the D28 targets" below means the spec's reading |
| `Balance`, `Costs`, `Game` | The free prism: `Balance.unlockGift = { [7] = { p = 1 } }`, and `Game.expand` puts those bag pieces in the bag when the yard reaches that size. `Balance.prism.free = 1`, and `Costs.piece("prism", owned)` discounts it the way mirrors are discounted, so the next prism costs the base price |
| `Onboarding` (pure, new) | `Onboarding.tray(session: Game.Session, lifetimeGlow: number): { mirror: boolean, crystal: boolean, prism: boolean, lens: boolean, expand: boolean }`. Mirror: always. Crystal: lifetime Glow at or above `Balance.firstMinute.crystalAtGlow` (10), or two crystals owned. Expand: a star was caught, or lifetime Glow reached the first expansion's price, or the yard has grown. Prism, lens: `Costs.unlocked`. Every rule only ever turns on |
| `YardService` | `act` calls `ToyWorld.rebuildBase` when the size changed |
| `Hud`, `BuildController` | `Expand` with its price, `Tray_prism`, `Tray_lens`, visibility from `Onboarding.tray`; the camera follows `yardSize` |

**State and remotes:** no new ones.

| Route | Check | Pass |
|---|---|---|
| A | Script: earn by ticks; expand; expand again; place the prism from the bag; flip it | `YardSize` 6 then 7; 36 then 49 tiles; the box grows 6 studs east and south each time; `pivot` and `spawn` do not move; the bag holds one `p` after the second expansion; `Layout` shows the prism; all equal to Lune |
| C1 | Owner: (1) is Mirror the only button at the start? (2) does Crystal appear by itself soon after the first mirror? (3) does Expand appear; tap it when it lights up: does the island grow, do the pieces stay put, can the new tiles be tapped? (4) play to 7x7 (about 3 to 4 minutes): does Prism appear with one to place; place it on the beam; tap it; (5) tap the four corners at 7x7; screenshot at 7x7 | Buttons appear in order and stay. My `ACT` lines show the corner tiles (7,7) and so on |
| B | The same by clicks; on the Client check that `Plot1.Client` survived the Base rebuild and still holds the pieces, and that each tray button's `Visible` equals `Onboarding.tray`; at 7x7 on a simulated small phone, project two neighbouring tile centres to the screen and measure | the folder survives; flags match; tile at least 40 px |

**Acceptance:** buttons appear in the order Mirror, Crystal, Expand, Prism and never disappear; after each expansion every old piece is where it was and every new tile can be tapped; the pacing spec meets the D28 targets.
**Leaves out:** tuning of the lens and of sizes above 7 (both are reachable through the same code and are part of no check), "upgrade all" (D31), goal chip.

**Settled by D55 item 1: option (a).** Background: the refit makes the 8x8 yard (casual bot about minute 6 to 7) and the first lens (about minute 11) two of the three new things that keep the three-minute rule, but this chunk checks nothing above 7x7, 8x8 tiles are about 40 x 37 px on a small phone (section 4.5), zoom and pan are Stage 2, and the goal chip (chunk 5) stops at `prism`. One of two choices is needed before this chunk is built. (a) Keep the refit: 8x8 and the lens join this chunk's checks (a tap and corner check at 8x8 on a small phone, tiles at least 40 px or a zoom), a goal row `grow8 | Grow to 8x8: unlocks Lenses | yardSize >= 8` goes before `rate`, and the Roadmap's Stage 1 list says "7x7 and 8x8, first prism, first lens". (b) Revert the 8x8 rule in `tools/lab/Derive.luau` (`[8] = 4 * c[6]`, `lens = 3 * c[6]`), refit, and accept that the three-minute rule is missed for the casual player.

### Chunk 5. First-minute script, star, goal chip

**After it:** a ghost mirror pulses on tile (3,3) from the first frame. A star falls near second 45 and waits. Catching it pays for the first expansion. A chip names the next goal. A stalled player sees a pulsing highlight. Inside two minutes a ghost shows a move that lights one crystal from two directions, and that crystal looks different.

| Builds | |
|---|---|
| `Balance.firstMinute` (D54 item 26) | `ghost = { x = 3, y = 3, o = 1 }`, `crystalAtGlow = 10`, `starAt = 45`, `starTile = { x = 5, y = 1 }`, `readyTimeout = 15`, `crossingFrom = 60`, `crossingPatternFrom = 90`, `hint = { idle = 12, star = 8, flipNotBefore = 120 }`. Seconds. First guesses; the five testers tune them |
| `Onboarding` (pure) | `Onboarding.cue(session, context): Cue?` returns the one thing to point at now, or nil. `Onboarding.crossingMove(session): Cue?` returns the best single move (place a bag piece or move a placed one) that takes `crossLit` from 0 to 1 or more. Types below |
| `Stars` (pure) | `nextDelay`, `pickTile`, `isCharged`, as in the First Playable Contract |
| `Goals` (pure) | `Goals.current(session): Goal`, goals checked as states (D39), table below. The spec asserts every text is 28 characters or fewer |
| `BeamSim`, `YardBlueprint` (pure) | **D59:** `BeamSim` is not changed. `YardDress.crossed(result, pieces)` derives the crossed crystals from `result.segments`, and its spec proves the count equals `crossLit` on all 120 par layouts. A crossed crystal gets the client-only parts `Crossed_<x>_<y>_h` and `Crossed_<x>_<y>_v` in `Client.Board`, never in `Client.Pieces`. |
| `tools/lab/Bot` | its first star follows `starAt` and waits (D54 item 25) |
| `RemoteNames` | `Ready` |
| `YardService` | `ready`, `catch`, the star schedule inside `tick`, the `CatchStar` and `Ready` handlers, the `Star*` attributes, the `STAR` log line |
| `BuildController`, `YardRenderer`, `Hud` | `Ready` fired once after the first draw in Yard View; the star branch of `tapTile`; `YardRenderer.setCue(cue: Onboarding.Cue?)` draws `Client/Ghost`; `Client/Star` drawn from the attributes; `Chip`; pulsing of the button a cue names |

```lua
export type Cue = {
	id: string,                        -- "first_mirror" | "buy_crystal" | "catch_star" | "expand" | "upgrade" | "crossing"
	where: "tile" | "tray" | "bar",
	x: number?, y: number?,            -- for "tile"
	kind: string?, o: number?,         -- the ghost piece drawn on that tile, if any
	fromX: number?, fromY: number?,    -- set when the ghost asks to move a placed piece
	button: string?,                   -- for "tray" and "bar": the Hud name to pulse
}
export type Context = { t: number, idle: number, glow: number, lifetimeGlow: number, star: { x: number, y: number }? }
        -- t: seconds since Ready. idle: seconds since the player's last successful action
```

Cue rules, first match wins: (1) no crystal has ever been lit: the ghost mirror, from `t = 0`, no delay. (2) a star is waiting and `idle >= hint.star`: the star's tile. (3) `t >= crossingFrom`, nothing is crossed, and `crossingMove` finds a move: that ghost. (4) `t >= crossingPatternFrom` and nothing is crossed: the next missing piece of the fixed starter pattern `m1@4,3;m0@4,5;m1@2,5;c1@2,3`. (5) `idle >= hint.idle` and something is affordable: the button for the cheapest of crystal, expand, upgrade. No cue ever asks for a flip before `flipNotBefore`, so a flip in the first two minutes is the player's own idea. **Amended by D58 (2026-12-17):** while no crystal has ever been lit, rule (1) becomes the recovery list (ghost on (3,3) if it lights a crystal; else a ghost on the nearest tile that does; else `flipPiece` on a placed mirror whose flip lights one, the one early flip cue; else `holdPiece` with the looping hold hint; else nothing). **Amended by D59 (pass 2):**
- Rule (1b): while no crystal has ever been lit and no crystal is on the board, the cue is a ghost crystal on (3,5) when a crystal is in the bag.
- Once a crystal has been lit, rules (2)-(5) run only while the plot is at home. No Glow count ends them: the walk ends itself once a crossing is lit or a walk tile holds another piece, and rule (5) stops once any crystal has been upgraded.
- Rule (3)'s `crossingMove` is not built.
- Rule (4)'s starter pattern becomes the ordered walk `Balance.firstMinute.teach.walk`: crystal (2,3), `m1@4,3`, `m0@4,5`, pick up (3,3) (the `holdPiece` cue, then a pulse on `PickUp` once (3,3) is selected), `m1@2,5`. Its income never drops: 1.15 > 2.21 > 2.21 > 2.21 > 2.50 > 3.80 per second. A mirror step is done only at its own orientation; a walk mirror the player turned gets the flip cue. A tap on a cued tile places the cue's piece at the cue's orientation, and a crystal cue first points at `Tray_crystal` until the crystal is held. This walk is D27's crossing lesson (D59 item 4).
- Rule (5)'s cues are `Tray_crystal` (when a crystal is in the bag, or affordable under the cap) and an upgrade: a ring on the cheapest upgradable crystal, then `Upgrade` once it is selected (no Expand button exists yet). It never shows while the walk applies.
- In round mode, while `history.n < teach.roundCueRounds`, the round cue applies (build/pass2/spec.md 3.4).

**The star.** One at a time. The first appears `starAt` seconds after `Ready` (or after `readyTimeout` if `Ready` never came), on `starTile` or, if that is taken, on `Stars.pickTile`, with `StarEnds = 0`. `catch` accepts only the current id, pays `Game.catchStar(session, Stars.isCharged(...))`, and clears the attributes. Later stars come after `Stars.nextDelay(rng, false)` and fade after `Balance.star.lifetime`, then `Game.missStar`. No Beacon, no Aurora, no `Fx` remote: the client hides the star and plays its burst as it sends `CatchStar`, and the Glow jump arrives with the next `glow`.

**The goals on the chip** (first unmet one shows):

| id | Text | Met when |
|---|---|---|
| `light` | Light the crystal | `data.bestRate > 0` |
| `crystal2` | Add a crystal | two crystals owned |
| `star` | Catch the star | `data.starsCaught >= 1` |
| `grow6` | Grow to 6x6 | `yardSize >= 6` |
| `cross` | Cross the beam on a crystal | `result.crossLit >= 1` |
| `grow7` | Grow to 7x7: unlocks Prisms | `yardSize >= 7` |
| `prism` | Place your prism | a prism is placed |
| `rate` | Reach the next round Glow per second | never met: progress toward the next power of ten of `bestRate` |

`cross` and `prism` are states, so the chip can step back to them if the player undoes the thing. That is accepted in the Toy.

**State and remotes:** adds `Ready`, `CatchStar`, and the `Star*` attributes.

| Route | Check | Pass |
|---|---|---|
| A | `ready(slot, t0)`; tick each second; a `catch` with a wrong id; the right id; keep ticking past the next star and past its fade. Then a slot with no `ready` | `StarId` is 0 through `t0 + 44` and 1 at `t0 + 45` on (5,1) with `StarEnds = 0`; still there at `t0 + 345`; the wrong id returns false; the right one returns true, adds 250 Glow, sets `starsCaught` 1 and `StarId` 0; the second star comes inside the `Balance.star` interval and after its lifetime `starStreak` is 0; without `ready` the clock starts at `openedAt + 15`. The spec run of section 3.3 is repeated and now includes `Onboarding`, `Stars`, `Goals`, `YardView` |
| C1 | Owner, with a stopwatch started when the yard appears, or better one screen recording of the first two minutes: write down the second at which each row of the beat table happened | Times inside the table's windows. I match them against my `ACT` and `STAR` lines |
| B | Screenshot at second 1 (ghost on (3,3)); click that tile; wait to second 46; screenshot (star); click the star's tile; read `StarId` and Glow on the Server; read `ChipText` on the Client | the ghost, the star and the chip are there; `StarId` returns to 0 and Glow jumped |

**Acceptance:** the beat table of section 6.
**Leaves out:** Beacon and Aurora, a streak display, hint text, Glim, the Hint button, goal rewards other than the prism, the three goal layers of D39.

### Chunk 6. Recorder and the phone pass

**After it:** every session leaves a record that can be replayed through the same rules on the build machine, and the Stage 1 gate is measured from records as well as watched.

| Builds | |
|---|---|
| `Recording` (pure, with a spec) | types and functions below |
| `YardService` | `open`, `ready`, `act`, the star events and `close` each add one entry to `slot.rec`. Refused actions are recorded too. The `ACT` lines go |
| `Recorder` (server) | `init()`, `start()`, `key(slot): string`, `saveAsync(slot): boolean`. Saves on `onClosing`, every 60 s when the record changed, and in `game:BindToClose`. Every DataStore call is in a `pcall`; a failure prints `[Glowyard] REC-SKIP reason=<text>` and the game carries on |
| `tools/lab/replay.luau` | Lune: replays every file in `tools/lab/recordings/` and prints one row per session |
| `tools/cloud/tasks/smoke3.luau` (written), `tools/cloud/tasks/recordings.luau` (not yet) | the DataStore round trip, and the task that brings records back |

```lua
-- Shared/Logic/Recording (pure)
export type Entry = {
	t: number,                         -- seconds since the session opened
	now: number,                       -- the `now` that was passed to Game, so a replay is exact
	kind: "open" | "ready" | "act" | "star" | "catch" | "miss" | "close",
	action: { [string]: any }?, ok: boolean?, reason: string?,     -- for "act"
	id: number?, x: number?, y: number?,                           -- for the star kinds
}
export type Stream = { v: number, placeVersion: number, openedAt: number, entries: { Entry }, truncated: boolean? }
export type Milestones = { firstMirror: number?, firstBuy: number?, firstFlip: number?, firstStar: number?, firstExpand: number?, firstCross: number?, firstPrism: number?, lastAct: number?, longestGap: number }
        -- seconds since the "ready" entry
Recording.MAX_ENTRIES = 5000
Recording.new(placeVersion: number, openedAt: number): Stream
Recording.add(stream: Stream, entry: Entry)
Recording.replay(stream: Stream): { session: Game.Session, milestones: Milestones, mismatches: number }
        -- re-runs every entry through Game.settle and Game.dispatch from Game.newData(0, openedAt); a mismatch is an entry whose `ok` differs
```

**Where the stream is stored (D33).** While the player is in the game: in the server's memory, in `slot.rec`. Then in a DataStore of the DEV game named `GlowyardToyRec_v1`, one key per session: `<openedAt>_<first 8 characters of game.JobId>_<plot index>`. The record holds no user id and no name, so it holds no personal data. A session is told apart by its start time, which the owner notes for each tester.

**How it gets back to me.** A Route A task (`tasks/recordings.luau`) lists the keys with `ListKeysAsync`, reads each with `GetAsync` and returns them. The driver writes one JSON file per session into `tools/lab/recordings/`, which is committed. `lune run tools/lab/replay.luau` then prints each session's milestones. That a task reads the same DataStore the live servers write is what the Open Cloud description says ("engine APIs that read and/or modify data stored in the cloud, such as those for DataStores"); it is **unconfirmed** until SMOKE-3 and one real record have come back.
**Fallbacks.** At close the server also prints `[Glowyard] REC key=<key> entries=<n> saved=<bool> firstMirror=<s> firstBuy=<s> firstFlip=<s> lastAct=<s>`, which carries the gate numbers through the log route. Behind that is the owner's stopwatch.

| Route | Check | Pass |
|---|---|---|
| A | SMOKE-3: set, get and remove one throwaway key. Then a scripted slot session; `Recording.replay(slot.rec)`; `Recorder.saveAsync(slot)`; read the key back; list; remove | the round trip works; zero mismatches; milestones equal the Lune run; the stored record equals the one in memory |
| C1 | The phone pass, below | |
| B | Playtest, five clicks, stop | the console shows a `REC` line, or `REC-SKIP` if Studio has no DataStore access. Neither path errors |

**The phone pass (C1), in this order:**
1. The owner plays five minutes alone on their own phone, following the chunk 2 to 5 checklists in one go, and leaves. I pull the record, replay it and send back one table of milestones. The owner confirms it matches what they did.
2. The device is written down: phone model, lowest frame rate, memory, from the play-session data. If the phone is not a low-end Android, this is a note and not the D49 gate.
3. Once: a second account or device joins while the owner is in. Both get a yard, neither sees an error.
4. The five testers (O7): sound off, no help, the owner watches silently and notes each start time. Between testers the owner leaves the game completely, so each one starts from a fresh yard.

**Acceptance:** a five-minute session on the owner's phone comes back as a record that replays with zero mismatches and gives first-mirror, first-purchase, first-flip and last-action times the owner recognises.
**Leaves out:** anything only the client knows (taps that hit nothing, which cue was on screen), telemetry and the onboarding funnel (D32), any player identity.

## 6. The first-minute beat table

The acceptance test for chunk 5 (D54 item 31), and later the step list of the onboarding funnel (D32). Second 0 is `Ready`: the first frame in which the player sees their yard from above. "Script" rows must happen by themselves. "Player" rows show the window I expect and what the game must do in answer. Values assume today's `Balance`; the spec reads them from `Balance`, not from this table.

| Second | Event | Who | Checked by |
|---|---|---|---|
| 0 | Yard View. The beam crosses row 3 and ends at the east edge with its end marker. The crystal at (3,5) has its waiting look. A ghost mirror `\` pulses on (3,3). The tray shows Mirror only. The chip says "Light the crystal" | script | `Onboarding.cue` at `t = 0` is `first_mirror` at (3,3) with `o = 1`; `Onboarding.tray` shows mirror only |
| 0 to 20 (expected 5 to 10) | Tap (3,3). A mirror lands as `\`, the beam turns into the crystal, the crystal lights, the counter starts at 1.15 per second, the ghost is gone | player | after the place: yard rate 1.15, cue is no longer `first_mirror`. Gate: 4 of 5 testers inside 20 s |
| when lifetime Glow reaches 10 (about 9 s after the mirror) | The Crystal button appears | script | `tray.crystal` is false at 9.99 and true at 10 |
| about 2 s later | A crystal is affordable (12). After 12 s without an action the Crystal button pulses | script | cue `buy_crystal` at `idle >= 12` with Glow at or above 12 |
| 15 to 60 (expected 17 to 25) | The player buys a crystal and places it on the beam | player | Gate: 4 of 5 buy something inside 60 s |
| 25 to 45 | Free play with the remaining mirrors. No cue asks for a flip | player | no `flip` cue before second 120 |
| 45 | The star appears on (5,1), or on the nearest free tile if that one is taken. It does not fade | script | Route A: `StarId` 0 at 44, 1 at 45, still 1 at 345 |
| 53 if not caught | The star's tile pulses | script | cue `catch_star` at `idle >= 8` |
| on the catch | 250 Glow, which is the price of the first expansion. The Expand button appears. The chip moves on | player, then script | after the catch: Glow at or above `Costs.expand(5)`; `tray.expand` true |
| from 60 | If one move can cross the beam on a crystal, a ghost shows it | script | cue `crossing` when `crossingMove` is not nil |
| from 90 | Otherwise the ghost walks through the fixed pattern, one piece at a time | script | cue `crossing` with the next missing pattern piece |
| by 120 | A player who followed every ghost has one crystal lit from two directions, and it looks different | script | spec: a follower that obeys every cue at once has `crossLit >= 1` by `t = 120`. Gate: 3 of 5 flip a mirror unprompted inside 2 minutes |

## 7. The Stage 1 gate and how each line is measured

| Gate line ([[Roadmap]]) | Measured by |
|---|---|
| 4 of 5 place the first mirror within 20 s unaided | `milestones.firstMirror <= 20` |
| 4 of 5 buy something within 60 s | `milestones.firstBuy <= 60` |
| 4 of 5 can say what they are doing and why at 60 s | the owner asks; no record can show this |
| 3 of 5 flip a mirror unprompted within 2 minutes | `milestones.firstFlip <= 120` (no cue asks for a flip before then) |
| 3 of 5 are still playing at 5 minutes | `milestones.lastAct >= 300`, and the owner's eyes |
| "Was there a point you wanted to stop?", "did you miss seeing your avatar?", "does it look like a finished game?" | the owner asks |

## 8. What this contract does not cover

All of it is Stage 2 - Thin public build or later, and none of it is built before the Stage 1 gate passes (D25).

- Saving: `DataService` and the save modules, after a review and an engine test. The Toy forgets everything when the player leaves.
- The Lantern and the return screen (`AwayPanel`, the `away` key).
- Beacon and Aurora (`EventsService`, D38), the `Fx` remote, `FxController`.
- Eight plots in a ring, `WorldGen` and `WorldService`, the light column, and every client drawing every plot from its attributes.
- Goals in three layers and about 20 of them (D39), the Atlas page (D54 item 4).
- Sunrise and its ladder (D30), `SunrisePanel`, `Goals.sunriseProgress`.
- "Upgrade all I can afford" (D31).
- Telemetry, the onboarding funnel and config flags (D32), and the `live` key (D54 item 30).
- The shop and offer timing (D34 to D36): `StoreService`, `MonetizationService`, `ShopPanel`, test purchases.
- Words on screen: `Toast`, the glossary, Glim (D54 item 23), the HUD cut-down (D45).
- The art pass, real lighting and sound (D52, D44, D54 item 6).
- Zoom or pan for yards above 7x7, the Input Action System decision (D50), portrait layout.
- The device gate on a low-end Android phone (D49), the store page (D48), the production experience and its own key (D51, D54 item 16).
- Walk mode, plaza and bridges: after launch (D54 item 3).

## 9. Choices I made that the brief did not fix

The lead or the owner can overrule any of these; each is cheap to change before its chunk is built.

1. A new module `ToyWorld` instead of a partly built `WorldService`. Both produce `Workspace.Glowyard.Plots.PlotN` with `Base` and `Spawn`, so clients will not notice the swap in Stage 2.
2. Lighting in `default.project.json`, not in code. The spawn pad in code, because its position comes from `YardBlueprint`.
3. Night with a strong flat ambient light for Stage 0, instead of Roblox's default daylight.
4. The spawn pad on the west porch at tile (0, 1), invisible, sunk into the slab, facing east. This keeps the avatar inside the Yard View frame.
5. A client boot line in Stage 0, although Stage 0 has "no UI".
6. Tasks return facts and judge them; the same judgement runs again under Lune on the build machine.
7. The spec place is saved as an unpublished version of the DEV place when possible.
8. Plots in a row 120 studs apart, lowest free index, Plot1 built at boot, each client drawing only its own pieces.
9. The Toy never leaves Yard View, so controls are switched off in the project file, and the screen is pinned to landscape.
10. Camera pitch 75 degrees and field of view 30, chosen for tile size on small phones.
11. A new mirror takes the orientation that earns more right now. Without this the first tap on the ghost tile would not light the crystal.
12. Hold to select a mirror; no Move button; no Toast; one cue at a time.
13. The free prism as a rule of `Game.expand` driven by `Balance.unlockGift`, with no claim step.
14. A new `Ready` remote so the first-minute clock starts when the player can see the yard, not when the server noticed them.
15. The Toy's one star lives in `YardService`, on the server, using the contract's `Star*` attributes and `CatchStar` remote.
16. Records in a DataStore without any user id, pulled back by a Route A task and committed as JSON.
17. Until the recorder exists, one `ACT` log line per action, so a phone run can be checked without seeing the screen.

## 10. What I could not verify

- Anything inside Roblox beyond what [[Verified in Engine]] records for place version 5 (SMOKE-1, SMOKE-2, the owner's look on a phone). The repository has changed since, and no Stage 1 line has run.
- Every item marked **unconfirmed** above. The ones that could change the design, not just a detail: relative string requires in Roblox; where and when a character spawns in a Rojo-built place; whether a saved, unpublished version can run a task; whether live logs of a private game can be read back; whether a task and a live server share a DataStore; the delivery order of an `Act` answer and its `StateSync`; whether Scriptable movement hides the touch controls.
- How any of it looks. The lighting values, the three marker parts, the ghost and the HUD layout are guesses until a screenshot or the owner's eyes say otherwise.
- The tile sizes in section 4.5. They come from my own arithmetic, not from a spec that exists yet.
- The crossing pattern beyond the two cases I ran under Lune (rate 2.475 with the starter crystal moved, 3.8 with a second crystal).
- Whether people match the D28 refit. It has run under Lune only (the pacing spec and `tools/lab`), and the three-minute rule holds there only in the reading marked open in chunk 4.
- Stage 1 code. Only the Stage 0 code was type-checked. Every Stage 1 signature here is a design, not a file.
