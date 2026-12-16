# tools/cloud: publish the place and run code inside real Roblox

These are the tools for Route A in the vault note "Real Engine Testing": I upload the place file that Rojo builds to the private DEV experience through Roblox's Open Cloud, ask Roblox to run a Luau script inside that exact version, and read the answer back. Nothing in this folder is part of the game. It is never shipped.

**Status on 2026-12-15.** I wrote these scripts without access to Roblox. Later that day they were used against Roblox from another session: after a refused key, a missing publish permission and an open Team Create session were fixed, `publish.sh` published place version 5, and `task.sh` ran SMOKE-1 and SMOKE-2 on it, both passing (vault note "Verified in Engine"). Since then I changed the scripts after a review (a private copy of the place file is uploaded, exit code 5, the committed `live.json`, the stricter `dev.env` reader, the spec-run skip rule) and added `session.sh`. Those changes, `specs.sh`, `session.sh` and `tasks/smoke3.luau` have run only against the stand-in on this machine. The last section lists what is and is not covered.

**Chunk 1 of the Yard Toy (later on 2026-12-15).** `ToyWorld.buildStage0` is gone, so SMOKE-2 is retired. Its job (build the yard in a task and compare with Lune) moved to `tasks/chunk1.luau`, the Route A check of chunk 1. The boot lines are now the chunk 1 lines, and `session.sh logs` looks for those. Chunk 1 later passed on place version 7 (vault note "Verified in Engine"). On that version `session.sh restart` worked and `session.sh logs 7` found no failure, but no BOOT-OK line either: they were `print` lines then, and Roblox's logs keep only Warning and Error. They are `warn` lines now, which no real log has shown yet.

**Chunk 2 of the Yard Toy (still 2026-12-15, not run in Roblox).** `tasks/chunk2.luau` is the Route A check of chunk 2: it sends a fixed list of actions through `YardService.act` and compares every outcome, `Layout` and `Rate` with Lune and with the values the contract names. `tasks/chunk1.luau` stays as a regression check. The boot lines now say `chunk=2`. The chunk number is written once, as `local CHUNK = 2` in each `Main` file; `make_golden.luau` checks the two agree and writes it to `golden.json` (`boot.chunk`), where `session.sh logs` reads it. `session.sh logs` also lists the `[Glowyard] ACT` lines (one per action). Roblox keeps only Warning and Error entries in the server and client logs, so every line a check reads is a `warn`. `dryrun_chunk1.luau` became `dryrun_chunk2.luau`, which also taps the yard through a stand-in camera. Chunk 2 later passed on place version 10: CHUNK-1 and CHUNK-2 equal to Lune, and the owner's phone run, whose `ACT` lines `session.sh logs` read back (vault note "Verified in Engine").

**Chunk 3 of the Yard Toy (still 2026-12-15, not run in Roblox).** `tasks/chunk3.luau` is the Route A check of chunk 3. It runs the contract's script through `YardService.act` and `YardService.tick` with fixed `now` values: light the crystal, tick 11 s, buy and place a crystal at (3,4), try an upgrade too early, tick until it is affordable, upgrade, one tick of 1000 s. It compares every outcome and the Glow, `Rate` and `Layout` after each step with Lune and with the contract's own numbers (`Kit.chunk3Contract`). It also builds the HUD into a Folder of its own and reads back its names and sizes, so Kit's instances and properties meet the real engine for the first time. `tasks/chunk1.luau` and `tasks/chunk2.luau` stay as regression checks. The boot lines now say `chunk=3`. `session.sh logs` also lists the client's `[Glowyard] TAPMS` lines (one per tap the phone drew before the server answered) and prints their median. `dryrun_chunk3.luau` is new: the HUD under the stand-in, a crystal bought and upgraded through HUD buttons, the Glow label against the server, and the tap-to-redraw steps.

## What the owner provides, once

| What | Secret? | Where it goes |
|---|---|---|
| Universe ID of "DEV - Glowyard" | no | `tools/cloud/dev.env`, line `ROBLOX_UNIVERSE_ID=` |
| Place ID of its start place | no | `tools/cloud/dev.env`, line `ROBLOX_PLACE_ID=` |
| The API key | **yes** | Only the secure form (host `apis.roblox.com`, header `x-api-key`). Never a file, never chat |
| Optional: Place ID of a second place for the spec run | no | `tools/cloud/dev.env`, line `ROBLOX_SPECS_PLACE_ID=` |

Where to find the two numbers is written as comments in `dev.env`. The steps for the owner are O3 and O4 in the vault note "Owner Track".

The key needs these permissions, granted for the DEV experience only: `universe:publish` (publish a place), `universe-places:write` (save a version without publishing), `universe.place.luau-execution-session:write` and `:read` (run a script and read its result). It must be a key of the owner's own account, not of a group: Roblox's guide says a group key cannot be given the publish permission.

## How the key reaches Roblox

The key is never written to disk by these scripts and never printed.

- **Normal case, in this build environment:** the owner pastes the key into the secure form. The network proxy then adds the `x-api-key` header to every request to `apis.roblox.com`. The scripts send the placeholder text `PLACEHOLDER_THE_NETWORK_PROXY_ADDS_THE_KEY` in that header, and the proxy replaces it. I never see the key.
- **Other case:** if the variable `ROBLOX_API_KEY` is set in the environment, the scripts send its value instead of the placeholder. The value is handed to curl through a pipe, so it is not on a command line either. A dry run shows it as `********`.
- The scripts stop if they find a key in `dev.env`.
- The scripts do not follow redirects, so the key header cannot be carried to another address.

### If Roblox refuses the key

Run `tools/cloud/check_access.sh --diagnose`. It sends one harmless read three ways (no key header, the placeholder, and `ROBLOX_API_KEY` if it is set) and prints Roblox's status and message for each, then says what that pattern means. What was seen on 2026-12-15 from another session: no header gave 401 "Invalid Token Scheme"; a real key and a made-up key both gave 403 "Invalid authentication data provided". So Roblox answers 403 for a key it does not accept, not only for a missing permission. The likely causes are listed by the script. The ones only the owner can check: the key is disabled or expired (an unused key expires after 60 days), "Restrict IP addresses" is on, or the secure form was saved under a header other than `x-api-key`.

## The first real run, in order

Run from `/home/user/discmonitor/roblox-game`. Each step stops with a clear sentence if it fails. Adding `--dry-run` to any of them prints the exact requests and sends nothing.

```
# 0. Once: put the two ids into tools/cloud/dev.env (done for DEV - Glowyard).
#    Every time: close Roblox Studio on the DEV place. An open Team Create session makes Roblox refuse
#    the upload ("Server is busy", PlaceOngoingTeamCreateSession), as it did on 2026-12-15.

# 1. Is the key accepted, and do the ids point at the DEV experience? Changes nothing on Roblox.
tools/cloud/check_access.sh

# 2. Verify, build, publish build/game.rbxl, wait. Prints the new version number.
N=$(tools/cloud/publish.sh)

# 3. SMOKE-1: the pure modules load in Roblox and compute what Lune computes.
tools/cloud/task.sh tools/cloud/tasks/smoke1.luau "$N"

# 4. CHUNK-1: plots are built, opened, freed and reused by the real ToyWorld and YardService (a regression check now).
tools/cloud/task.sh tools/cloud/tasks/chunk1.luau "$N"

# 4b. CHUNK-2: place, flip, flip back, bag empty, junk and a closed slot, through YardService.act (regression).
tools/cloud/task.sh tools/cloud/tasks/chunk2.luau "$N"

# 4c. CHUNK-3: Glow ticks, a crystal is bought and upgraded, the 1000 s tick pays 300 s; the HUD builds.
tools/cloud/task.sh tools/cloud/tasks/chunk3.luau "$N"

# 5. The spec run. Does not change the published game (see "The spec run" below).
tools/cloud/specs.sh

# 6. Before the phone test: restart the servers so the next join gets version N. Needs universe:write.
tools/cloud/session.sh restart

# 7. After the owner has joined and played a minute: the boot lines and errors of that real session.
#    Needs universe:read. Exits 0 only with both BOOT-OK lines of the chunk the boot files name (chunk=3 now;
#    client pieces and beam equal to the Lune counts, 5 and 2 for the starter yard) and no failure: no Error
#    entry, and no warning from a caught handler failure ("[Signal] handler error", "[Net] handler") or
#    "[Glowyard] BOOT-FAIL" / "MIRROR-FAIL". Also lists every "[Glowyard] ACT" line, so the taps of the phone
#    test (for chunk 3: the crystal bought with type=place, the upgrade) can be read from the log, and every
#    "[Glowyard] TAPMS" line of the client logs with the medians: "tap to redraw: median ms=... release=... frame=... down=...".
#    ms runs from the finger going down to the redrawn yard, release from the finger lifting to the redrawn
#    yard, both measured on the phone with os.clock().
#    --chunk N looks for the lines of another chunk.
tools/cloud/session.sh logs "$N"
```

After steps 4, 4b and 4c pass, version N is the one for the owner's phone test (route C1 of chunk 3 in the Yard Toy Contract). Steps 6 and 7 need two permissions the key does not have yet (`universe:write`, `universe:read`); each is one owner request (D54 item 17). If Roblox refuses the log calls for a private one-player game, a Studio console (Route B) is the fallback.

`publish.sh` records the published game build in `tools/cloud/live.json`. Commit that file after a publish: `task.sh` reads it to tell whether the files you are testing are the ones that are live, and warns when it cannot tell.

Later, not part of Stage 0: `tools/cloud/task.sh tools/cloud/tasks/smoke3.luau "$N"` for a DataStore round trip.

## What each file is

| File | What it does |
|---|---|
| `dev.env` | The two ids (three with the optional one). Not secret. The DEV ids are filled in. Any line other than the three names stops the scripts |
| `lib.sh` | Shared by the scripts: reads the ids, builds the key header, sends one request with curl, waits out HTTP 429, prints the request in a dry run |
| `check_access.sh` | Two read-only calls: is the key accepted, are the ids right. `--diagnose` for a refused key |
| `publish.sh` | Runs `tools/verify.sh`, copies `build/game.rbxl` to a private folder and uploads the copy, waits for Roblox to process it, prints the version number and records it in `live.json`. `--saved` saves without publishing. `--legacy` uses the older endpoint if the first is refused |
| `live.json` | Committed. The last game build published to the DEV place: place, version, sha256 of the bytes, size, time. The entry for version 5 was reconstructed by rebuilding commit 71da360 (same size as the upload) |
| `session.sh restart`, `session.sh logs [--chunk N] [version]` | Restarts the servers; reads the `[Glowyard]` lines and failures (errors and caught handler failures) from the live server and client logs of a version, checks both BOOT-OK lines of the chunk in `golden.json` (`boot.chunk`), and lists the `ACT` lines and the client's `TAPMS` lines with their median |
| `task.sh <script.luau> [version]` | Bundles the script, creates a Luau Execution task on that version, waits, prints the returned table (stdout, JSON) and the log lines (stderr), then has `compare.luau` judge the result |
| `specs.sh` | Uploads the spec place, runs every spec in it, compares with Lune, puts the game build back |
| `tasks/kit.luau` | The code both sides share: the probe that computes the golden values, the comparison, and the pass rules. It runs under Lune and is pasted into every task |
| `tasks/smoke1.luau` | SMOKE-1. Requires the pure modules by instance path (27 today), runs the probe, reports the environment |
| `tasks/chunk1.luau` | CHUNK-1, the Route A check of Yard Toy chunk 1. Requires every module the chunk 1 boot scripts require. Calls `ToyWorld.init()`, opens two slots with `YardService.open` and fixed values (`Kit.CHUNK1`), describes both plots, closes the first, opens again (it must get Plot1 back), opens until the ninth returns nil, counts the instances by class, looks for anything the server must not draw, closes everything. Returns the facts, the plot each open got, the owner attributes and the Lighting values |
| `tasks/chunk2.luau` | CHUNK-2, the Route A check of Yard Toy chunk 2. Requires every module the chunk 2 boot scripts require (BuildController is new). Reads the three project-file properties (`DevTouchMovementMode`, `DevComputerMovementMode`, `ScreenOrientation`). Opens one slot and sends the twelve actions of `Kit.CHUNK2` through `YardService.act` with fixed `now` values: place a mirror at (3,3) with `o = 1`, flip, flip back, the other two bag mirrors, a fourth (`none_in_bag`), five junk actions (nil, a number, `{}`, a bad code, a NaN coordinate), then an act on the closed slot. Returns every outcome, the `Layout`, `Rate` and `YardSize` after it, and the `ACT` line `YardService.actLine` makes. Judged against Lune and against the contract's own values (`Kit.chunk2Contract`: Layout `m1@3,3;c1@3,5`, `m0@3,3;c1@3,5`, back; Rate 1.15, 0, 1.15) |
| `tasks/chunk3.luau` | CHUNK-3, the Route A check of Yard Toy chunk 3. Requires every module the chunk 3 boot scripts require (Hud is new, with Kit and Theme). Opens one slot and runs the seven steps of `Kit.CHUNK3` through `YardService.act` and `YardService.tick` with fixed `now` values; "tick until affordable" ticks one second at a time until the session's Glow pays `Game.upgradePrice`. Returns every outcome, the Glow, `Rate`, `Layout` and `YardSize` after each step, what each tick paid and the `ACT` line of each act. Then calls `YardService.second` (the one-second loop) once as a smoke check: it must run without an error. It says nothing about the loop's own work, because the task's slot belongs to no player and so is not in the loop's list. Then `Hud.init(folder)` into a Folder that is never parented: the ScreenGui's `ResetOnSpawn` and `ScreenInsets`, the U5 names, every TextButton's `UISizeConstraint.MinSize` and any size or position with a pixel part. Judged against Lune and against the contract's own values (`Kit.chunk3Contract`: Glow 12.65 after 11 s, the crystal costs 12, the early upgrade `cant_afford`, `c2@3,4` after the upgrade, the long tick pays 300 s of income) |
| `tasks/smoke3.luau` | SMOKE-3. One DataStore key set, read, removed and read again in a throwaway store. Belongs to chunk 6 |
| `tasks/run_specs.luau` | Runs the spec modules of the spec place with TestKit and returns counts and failure messages per spec |
| `make_golden.luau` | Lune. Computes every expected value from the real modules and writes `build/cloud/golden.json` |
| `engine_standin.luau` | Lune. Lets the real game modules run against the built place file: stands in for the few engine methods Lune lacks (GetPivot, GetBoundingBox, WaitForChild, GetServerTimeNow, the remotes, Players, RunService with BindToRenderStep, UserInputService input events, TweenService, a pinhole `Camera:ScreenPointToRay` on a 667 x 375 screen, and a `CFrame.lookAt` that matches Roblox's, since Lune's points the wrong way). It can hold an `InvokeServer` back, which stands in for network delay. Every remote hands the receiver copies of its tables, both ways, as Roblox does. One DataModel for server and client. Not Roblox |
| `dryrun_chunk2.luau` | Lune. Both boot scripts through `engine_standin.luau`: the server boots, one player joins, the client draws, the redraw rule, then taps. A touch on the screen point of tile (3,3) goes through BuildController, the camera ray, `YardView.tileUnder`, `SessionController.act`, the Act remote and `YardService.act`. While the remote call is held back, the client must already show the new beam (rule S1) and the server must not; afterwards both must agree. A second tap flips the mirror; then the four corner tiles must reach the server as exactly those tiles. Then rule S5 (a flip the server refuses is undone at once and the tile flashes), rule S4 (an older `data` during a wait does not undo a place), the `Act` handler's key limit (8 keys refused, 7 accepted) and the cleaning of the `ACT` line's fields. `no_reply` is not covered (it takes 10 s). `selftest.luau` runs it. Not Roblox |
| `dryrun_chunk3.luau` | Lune. Both boot scripts with the HUD through `engine_standin.luau`. The HUD's ScreenGui, `Safe` frame, U5 names, 44 px minimums and Scale-only sizes. Three taps on (3,3) (place, flip, flip back) with the answer held back: the yard must already be redrawn when the release handler returns (0 render steps, 0 Heartbeats, 0 waits), with one `TAPMS` line each, written at the next render step. A touch that begins on (3,3) and lifts over (4,3) acts on (3,3). Two quick taps on a purchase (the crystal tile, Upgrade) send one Act call. The Glow label read three times over about two seconds of real time: within one second of income of the server's Glow, and its text is `HudModel.glowText` of it. A tap on `Tray_crystal` with too little Glow does nothing; with enough it selects the crystal tool, and the tap on (3,4) is not shown until the server answers (S3). Then select it, a greyed Upgrade sends nothing, a usable one gives `c2@3,4` after the answer, Pick up shows at once (S1), and putting it back from the bag is drawn at once. A button tap is `world.activate(button)`: no screen, no layout. `selftest.luau` runs it. Not Roblox |
| `bundle.luau` | Lune. Pastes the kit and the expected values into a task script, and checks that the result compiles |
| `compare.luau` | Lune. Applies the pass rules on the build machine to what Roblox returned |
| `selftest.luau` | Lune. Runs the task scripts against the built place file with stand-ins. `tools/verify.sh` runs it. Not an engine run |
| `mock_cloud.luau`, `mocktest.sh` | A stand-in for the Open Cloud calls that listens on this machine only, and a test that drives the shell scripts against it. Run `tools/cloud/mocktest.sh` after changing a `.sh` file. Not Roblox |

The spec place is described by `specs.project.json` in the repository root and built to `build/specs.rbxl`.

## Settings

| Variable | Meaning |
|---|---|
| `ROBLOX_UNIVERSE_ID`, `ROBLOX_PLACE_ID` | The DEV experience and its start place. From `dev.env`, or from the environment, which wins |
| `ROBLOX_SPECS_PLACE_ID` | Optional second place for the spec run |
| `ROBLOX_API_KEY` | Optional. Only when the proxy does not add the key. Never in a file |
| `ROBLOX_ENV_FILE` | Another file to read the ids from instead of `dev.env` |
| `ROBLOX_API_BASE` | Only `http://127.0.0.1:<port>` is accepted. Points the scripts at `mock_cloud.luau`. The real key is never sent there, and results go to `build/cloud/mock/` |
| `CLOUD_MAX_RETRIES` | Tries per request for 429 and 503 (default 6) |

Exit codes of every script: 0 passed. 1 Roblox ran it and the answer is no (FAILED task, a result that is not ok, a difference from Lune, a boot not confirmed by the logs). 2 something is missing here (an id, a file, a failed verify). 3 gave up waiting. 4 the request was refused or could not be sent. 5 (`publish.sh` only) Roblox refused the upload or did not accept the file, so no new version exists.

Everything else a run produces is under `build/cloud/`, which Git ignores: `golden.json`, the bundled scripts, `<name>.v<version>.task.json` (the task as Roblox reported it), `<name>.v<version>.logs.json`, `session.v<version>.server-logs.json` and `.client-logs.json`, `last-upload.json` and `last-operation.json`.

## How a check is judged

1. `make_golden.luau` computes the expected values under Lune from the files as they are now. Nothing is typed in: the probe values come from the real modules, the list of modules and the spec list come from the trees Rojo builds, the chunk 1 plot facts come from the same `Game` sessions and blueprint calls `YardService` and `ToyWorld` make (plot origins from `PlotGrid`), the boot module list is read from the two `Main` files, the Lighting values come from `default.project.json`. The fixed inputs of the chunk 1 script (player keys, names, `now`) are `Kit.CHUNK1`, shared by both sides. The chunk 2 actions are `Kit.CHUNK2`; under Lune they go straight through `Game.settle` and `Game.dispatch`, and `make_golden.luau` stops if Lune's own results differ from the values the contract names (`Kit.CHUNK2.contract`), so a change in the rules cannot quietly become the expected value.
2. `bundle.luau` pastes those values and `tasks/kit.luau` into the task script. A task can only require what is inside the place, so everything else has to travel with it.
3. Inside Roblox the task gathers facts, applies the pass rules, prints one line (`SMOKE-1 OK ...` or `SMOKE-1 FAIL ...` followed by the reasons) and returns one table with `ok` and `problems`.
4. Back here, `compare.luau` applies the same rules to the returned facts. So the verdict does not rest on the line the engine printed.

`task.sh` warns if the source files have changed since the version was published, and also when `live.json` has no record of that version, because then a difference could be an edit and not Roblox.

**What a task is, and what the scripts avoid.** A task is not a running game: no Script has run, there is no player, and `RunService:IsRunning()` is false. Nobody has confirmed that a waiting call is ever resumed there. So SMOKE-1, CHUNK-1, CHUNK-2 and the spec run do not wait for anything: no `task.wait`, no `WaitForChild`, no DataStore call. SMOKE-3 has to wait, because DataStore calls do. Its guard is the task's own time limit (90 seconds, the `--@timeout` line in the script): if a call never comes back, Roblox ends the task and the log shows the last step reached.

## The spec run

`specs.project.json` builds a place that holds a folder `ReplicatedStorage.Repo` with `src` and `tests` side by side, laid out as on disk:

```
ReplicatedStorage.Repo
├── src
│   ├── shared        (src/shared)
│   └── server
│       └── Logic     (src/server/Logic)
└── tests
    ├── lib           (tests/lib)
    └── specs         (tests/specs; Rng.spec.luau becomes a ModuleScript named "Rng.spec")
```

A spec's `require("../../src/shared/Util/Rng")` and `require("../lib/TestKit")` are meant to resolve there exactly as they do on disk.

**Skipped specs.** `make_golden.luau` reads each spec and everything it requires. A spec that needs something that is not in the spec place is skipped with the reason, and is never loaded. Today that is `Pacing` (requires `tools/lab/Bot`, which is deliberately not mirrored) and `Signal` (requires `@lune/fs`, which only exists under Lune). Those two are the only skips allowed (`Kit.ALLOWED_SKIPS`): a skip of any other spec, or a run in which no spec ran, fails, and `make_golden.luau` stops if every spec would be skipped. 22 specs run in the engine (24 under Lune, less those two). The exact number of cases is computed at run time and printed by `make_golden.luau`, since other work keeps adding cases.

**Where the spec place is uploaded, and what it means for the phone.** `specs.sh` has three ways:

1. **Default: a saved, unpublished version of the DEV place.** The published version, which is what a phone gets, does not change. Afterwards the game build is saved again, so the newest saved version is the game. Not confirmed: whether Roblox lets a task run on a version that was saved but never published. If it does not, the script stops and says so, and nothing has changed for players.
2. **A second place** (set `ROBLOX_SPECS_PLACE_ID`). The DEV place is never touched. It costs the owner one step: in Studio, File > Publish to Roblox As, pick DEV - Glowyard, "Add as a new place". The same key covers it.
3. **`--publish-over-dev`.** The spec place is published over the DEV place for a few minutes, then the game is published again. Anyone opening the game in that window gets an empty place. The game comes back under a new version number, so SMOKE-1 and CHUNK-1 must be run again on that number before the phone test. Never while someone is testing.

In ways 1 and 3 the game build is put back even when the run fails, unless the spec place never reached Roblox (exit code 5 or 2 from the upload), in which case there is nothing to put back. If putting it back fails too, the script prints a boxed warning with the one command that fixes it. Both place files are copied right after the verify, and only the copies are uploaded.

## Do Lune and Roblox agree on relative requires?

For `./` and `../`, yes: SMOKE-1 passed on place version 5 with all 25 modules loaded (vault note "Verified in Engine"). The local copy of Roblox's documentation (commit of 2026-12-12) has no reference page for `require`, so that run is the only evidence. `../../` is used only by the specs and is first tested by the spec run.

What I can say for certain is the Lune side: under Lune, `./X` is a file next to the requiring file and `../X` is one folder up, and all specs pass that way. What I expect of Roblox, from memory and not from the documentation I have: `./X` is a sibling of the requiring script, `../X` a child of the folder above, and `@self` is the script itself. If that is right, the two agree for this repository, because it has no `init.luau` files. An `init.luau` is where they could differ (Rojo turns it into the folder itself, and `./` then means something different), so none should be added before this is settled.

If the requires do not resolve, SMOKE-1 lists every module under `failed` with the engine's own error message, and every spec reports "failed to load spec".

## Differences from the Yard Toy Contract, section 3

The contract was written the same day by the architect and names files slightly differently. Same jobs, different names:

| Contract | Here |
|---|---|
| `run_task.sh <place> <task> [--saved]` | `publish.sh` and `task.sh`, with `specs.sh` for the spec run |
| `probe.luau` | `Kit.probe` in `tasks/kit.luau` |
| `golden.luau` | `make_golden.luau` |
| `smoke1.task.luau`, `smoke2.task.luau`, `specs.task.luau` | `tasks/smoke1.luau`, `tasks/smoke2.luau` (retired in chunk 1, replaced by `tasks/chunk1.luau`), `tasks/run_specs.luau` |
| `tests.project.json` | `specs.project.json` (same tree) |
| `tests/lib/SpecRunner.luau`, used by the task | Not used. `run_specs.luau` carries the same loop and returns the same report shape, so it does not depend on a file that does not exist yet |
| "A task only returns facts" | A task returns the facts and also judges them itself, so its log line is meaningful. The build machine judges them again |

The contract has since been updated to these names.

## What is and is not verified

Checked on the build machine:
- The shell scripts pass `bash -n` and ShellCheck 0.11.
- The task scripts pass the strict type check against Roblox's API definitions, bundle, and compile.
- `selftest.luau`: SMOKE-1, CHUNK-1, CHUNK-2, CHUNK-3 and the spec run execute under Lune against the place files Rojo built, report OK, and report FAIL when one expected value is changed. CHUNK-1, CHUNK-2 and CHUNK-3 run the real `ToyWorld` and `YardService` (CHUNK-3 also `Hud`) from the place's module sources, through `engine_standin.luau`; only the engine methods Lune lacks are stood in for (the list is at the top of that file). It also changes one contract value at a time in a copy of Lune's chunk 2 and chunk 3 steps and requires `Kit.chunk2Contract` and `Kit.chunk3Contract` to object.
- `dryrun_chunk2.luau` (run by `selftest.luau`): both boot scripts run under the same stand-in, one player joins, both BOOT-OK lines print with the chunk the boot files name (`chunk=3` now), the client's parts under `Plot1.Client.Pieces` and `Plot1.Client.Beam` equal the Lune counts, and the taps described in the table above behave. Server and client share one DataModel there, so it cannot show that the `Client` folder stays on the client; route B of chunk 1 checks that. The stand-in camera has no top-bar inset and the tap's screen point is worked out with the same pinhole model, so the dry run proves the wiring, not Roblox's camera.
- `mocktest.sh`: the shell scripts, driven against a stand-in on this machine, send the upload as the guide describes it, follow the polling, wait out a 429, read a two-page log, put the game back after a spec run, and exit with the documented codes on a rejected file, a refused key, a failed task and a task that never finishes.
- Every endpoint, field name, permission and limit was taken from Roblox's Open Cloud description and publishing guide. The operation names are quoted at the top of each script.

Confirmed against Roblox on 2026-12-15, with the scripts as they were then (vault note "Verified in Engine"): the Assets upload with `published: true` and its operation, the key sent from `ROBLOX_API_KEY` (the Build Log says so), a task on a named version returning its table and its log, `game.PlaceVersion` 5 inside a task on version 5, and `./` and `../` requires.

Not verified:
- A `TAPMS` line read from a real session's log. (BOOT-OK, PIVOT and ACT lines were read by `session.sh logs 10` on version 10.)
- Anything of chunk 3 in Roblox: `tasks/chunk3.luau` (and the HUD it builds), the `chunk=3` boot lines, the `TAPMS` lines in a real client log and their median. `mocktest.sh` covers `chunk3` and the `TAPMS` listing against the local stand-in only. (Chunk 2 passed on version 10; see the chunk 2 paragraph at the top.)
- Anything changed since: the private copy, exit code 5, the committed `live.json`, the stricter `dev.env` reader, the skip rule. Only the stand-in has seen them.
- `session.sh`: that the restart and the three log endpoints (two BETA, one EXPERIMENTAL) accept the key and answer in the shape the description gives, and that a private one-player game's logs are kept at all.
- The proxy route for the key (a placeholder replaced by the network proxy), `--saved`, `--legacy`, and a 429 from the real service.
- That a task can run on a saved, unpublished version.
- That DataStore calls work and return inside a task (SMOKE-3), and whether any experience setting must be on for them.
- That the newest saved version is what Studio opens. That is from memory.
- `selftest.luau` and `mocktest.sh` are stand-ins I wrote. They prove the scripts are consistent with my reading of the documentation, not that the reading is right.
