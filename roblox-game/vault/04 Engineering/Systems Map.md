---
tags: [glowyard, engineering, status]
status: living
updated: 2026-12-15
---
# Systems Map

Every module of the game, what it is for, where it stands, and which stage of the plan it belongs to. Conventions are in [[Architecture]]. The stages are in [[Roadmap]]. Checked against the repository on 2026-12-15.

> [!warning] What "In Roblox" means
> A row changes only when there is a line for it in [[Verified in Engine]]. On 2026-12-15 place version 5 ran: "loaded on v5" means SMOKE-1 required the module in a Roblox task without an error; "ran on v5" means its results were also checked against Lune there (SMOKE-1 probe values, or the SMOKE-2 starter yard). The files have changed since version 5 (the D28 refit in `Balance`, the client boot line), so the current code of a row has not necessarily run. A tick in "Here" means the checks on the build machine pass ([[Testing Without Studio]]); it does not mean the module is done (D23).

**"Here" key**
- ✅ built and verified here: formatted, type-checked against the Roblox API, unit-tested.
- 🟡 written, but not reviewed. Glue marked 🟡 type-checks and has never been executed anywhere.
- 🔲 skeleton: a typed file whose functions throw "not implemented".
- ⬜ no file.

**"Stage" key**
- **Stage 0**: Stage 0 - Engine smoke. One starter yard drawn in a real place.
- **Stage 1 Toy**: Stage 1 - Yard Toy. One yard, no saving, no other players, no shop (D26).
- **Stage 2**: Stage 2 - Thin public build.
- **later**: the backlog for Stage 3 - Data-chosen updates (D40).
- **not planned**: dropped.

The stage is where the module is first needed. For the glue modules it is my reading of the chunk list in the plan. Which of them the Toy uses, and in what reduced form, is settled by [[Yard Toy Contract]], which is the first step of Stage 1 and builds on [[First Playable Contract]].

**Counts today:** 54 source files. 12 are skeletons. `tools/verify.sh` passes with 574 specs in 25 files and builds the place file.

> [!note] Yard Toy chunk 1 (2026-12-15, later)
> Chunk 1 is written and passes every check on the build machine (Lune specs, the CHUNK-1 task against a stand-in, a dry run of both boot scripts). It then passed on place version 7: the CHUNK-1 task, and the owner's iPhone 16 drew the yard and beam from the `data` key ([[Verified in Engine]]).

> [!note] Yard Toy chunk 2 (2026-12-15, later still)
> Chunk 2 is written and passes every check on the build machine: Lune specs, the CHUNK-2 task against a stand-in, and a dry run in which a tap on tile (3,3) goes through the camera, BuildController, SessionController, the `Act` remote and YardService. **None of chunk 2 has run in Roblox.** The rows below marked "chunk 2" describe code that is newer than anything in [[Verified in Engine]].
>
> What chunk 2 added, in one place:
> - **New module:** `Shared/World/YardView` (pure, 12 cases): the fixed camera pose, the tap-to-tile maths and the tile size on screen.
> - **Changed modules:** `Game.bestOrientation` (pure); `YardService` handles the `Act` remote and writes one `ACT` line per call; `SessionController.act` (rules S1 to S5); `BuildController` (Yard View camera, tap and hold, place and flip); `YardRenderer.flash` and `origin`; `YardBlueprint` makes the `BeamEnd_<n>` marker a small cap.
> - **State:** no new state keys. The client still gets `ready`, `plot`, `data` and `glow`. New remote: `Act` (client to server, answers with the outcome, 10 a second, bursts of 20). The client's mirror may run ahead of `data` while an `Act` waits, and goes back to the server's `data` when the server refuses.
> - **Project file:** default touch and computer controls off (`Scriptable`), screen pinned to landscape (`LandscapeSensor`).
> - **Not yet built:** HUD, tray, Glow ticking, buying (chunk 3 on).

## Foundation (concept-independent)
| Module | Kind | Purpose | Here | In Roblox | Stage |
|---|---|---|---|---|---|
| `Shared/Util/Signal` | pure | events between modules | ✅ 26 tests | loaded on v5 | Stage 1 Toy |
| `Shared/Util/Rng` | pure | deterministic random numbers, identical on server, client and in tests | ✅ 47 tests | ran on v5 | Stage 0 |
| `Shared/Util/Format` | pure | 1.23K, durations, percentages | ✅ 30 tests | ran on v5 | Stage 1 Toy |
| `Shared/Util/TableUtil` | pure | deep copy, reconcile save data with the template | ✅ 33 tests | loaded on v5 | Stage 2 (only the save code uses it) |
| `Shared/Util/Guard` | pure | validate arguments arriving from clients | ✅ 20 tests | loaded on v5 | Stage 1 Toy |
| `Shared/Util/RateLimiter` | pure | per-player token bucket | ✅ 25 tests | loaded on v5 | Stage 1 Toy |
| `Shared/Logic/Blueprint` | pure | plain-data description of world geometry | ✅ 8 tests | ran on v5 | Stage 0 |
| `Shared/World/BlueprintBuilder` | glue | turns a Blueprint into parts | 🟡 type-checked, never executed. Everything on screen depends on it. | ran on v5 | Stage 0 |
| `Shared/Net/RemoteNames` | data | the list of remotes | 🟡 lists the full contract's remotes | no | Stage 1 Toy |
| `Shared/Net/Net` | glue | remotes with rate limits and error isolation | 🟡 written by an agent that was cut off before review | no | Stage 1 Toy |
| `Server/Services/StateService` | glue | per-player replicated key/value state | 🟡 same | no | Stage 1 Toy |
| `Client/Controllers/StateController` | glue | client side of the same | 🟡 same | no | Stage 1 Toy |
| `Server/Logic/ProfileEnvelope` | pure | save-data envelope and session lock | 🟡 33 tests pass, not reviewed | loaded on v5 | Stage 2 |
| `Server/Logic/Migrations` | pure | ordered schema upgrades | 🟡 23 tests pass, not reviewed | loaded on v5 | Stage 2 |
| `Server/Logic/ReceiptLedger` | pure | purchase idempotency | 🟡 22 tests pass, not reviewed | loaded on v5 | Stage 2 |
| `Server/Services/DataService` | glue | session-locked saving | 🟡 781 lines, type-checks, no spec, not reviewed | no | Stage 2, after review and an engine test |
| `Server/Services/MonetizationService` | glue | passes, products, receipts, policy | 🟡 559 lines, type-checks, no spec, not reviewed | no | Stage 2 |
| `Server/Services/Telemetry` | glue | analytics wrappers | 🟡 88 lines, type-checks, no spec, not reviewed. D32 asks for more than it has: a shop funnel, step timing, acquisition source (D47). | no | Stage 2 |
| `Client/UI/Theme` | glue | colours, fonts and metrics for all UI | 🟡 first-pass values, never run. D52 makes it the one place all UI styling goes through. | no | Stage 1 Toy |
| `Client/UI/Kit` | glue | code-built UI kit | 🔲 | no | Stage 1 Toy |
| `Client/UI/Toast` | glue | short messages | 🔲 | no | Stage 1 Toy |

## Game rules (all pure)
| Module | Purpose | Here | In Roblox | Stage |
|---|---|---|---|---|
| `Shared/Config/Balance` | every tuning number | ✅ beam rules validated by the solver, costs fitted by the economy bot ([[Economy Simulation]]). The first-ten-minutes targets change and costs are refitted before the Toy (D28). The stall-hint delays are new keys added in Toy chunk 5 (D54 item 26). | ran on v5 | Stage 0 |
| `Shared/Config/Palette` | colours as plain numbers: tier ramp, species, beam, tunnels | ✅ | loaded on v5 | Stage 0 |
| `Shared/Config/Catalog` | what can be bought with Robux | 🟡 20 tests pass, not reviewed. Out of date: it lists four passes and the old Starter Kit. The launch shop has two passes, and the kit is reworked (D34, D36). Every id is 0. Ids will be held per environment and chosen by the running experience's id; the shape is fixed in Stage 2 (D54 item 16). | loaded on v5 | Stage 2 |
| `Shared/Logic/BeamSim` | trace the beam, compute each crystal's pay ([[Beam Rules]]) | ✅ 37 tests incl. 600 random yards | ran on v5 | Stage 0 |
| `Shared/Logic/Layout` | yard layout data, its compact string form, piece codes | ✅ 9 tests | loaded on v5 | Stage 0 |
| `Shared/Logic/YardGen` | rocks, geodes and the fixed starter yard from a seed | ✅ 13 tests (yard traits not yet; they are a later rung of the Sunrise ladder, not the first Sunrise, D54 item 5) | ran on v5 | Stage 0 |
| `Shared/Logic/Costs` | prices, caps and unlocks | ✅ 12 tests | ran on v5 | Stage 1 Toy |
| `Shared/Logic/Accrual` | Glow from rate x time, Lantern, multiplier stack, star rewards, Rays | ✅ 17 tests | loaded on v5 | Stage 1 Toy (Lantern and Rays parts: Stage 2) |
| `Shared/Logic/Game` | the whole game as one reducer: save data, buy, place, move, flip, pick up, upgrade, expand, stars, time away, Sunrise | ✅ 54 tests incl. a fuzz run that checks every invariant after every action. Not yet in it: "upgrade all" (D31) and the Sunrise ladder (D30), both Stage 2. | ran on v5 | Stage 1 Toy |
| `Shared/World/YardBlueprint` | a yard, its pieces and its beam as Blueprint data; also `tileAt`, which turns a point into a tile. Chunk 1 adds the marker parts `Waiting_<x>_<y>` (an unlit crystal) and `BeamEnd_<n>` (a beam end) | ✅ 26 tests. The markers are new since v5 | ran on v5 (without the chunk 1 markers) | Stage 0 |
| `Shared/World/PlotGrid` | new in chunk 1: plot names, plot origins 120 studs apart, the 8-plot limit. Server and client both use it, so the client can place the drawing without reading the plot's pivot | ✅ 3 tests | no | Stage 1 Toy (chunk 1) |
| `Shared/Logic/GlowClock` | new in chunk 1: reads a `glow` sample and moves Glow forward from it, capped at what one settle pays | ✅ 8 tests | no | Stage 1 Toy (chunk 1) |
| `Shared/Logic/Goals` | the goal chip | 🔲 The contract's version is one list of milestones. The Toy needs 6-8 goals; Stage 2 needs about 20 in three layers (D39). | loaded on v5 | Stage 1 Toy |
| `Shared/Logic/Stars` | when and where stars fall, Beacon charge | 🔲 The Toy needs a scripted first star (D27). The Beacon maths changes to count active players (D38). | loaded on v5 | Stage 1 Toy (Beacon part: Stage 2) |
| `Shared/Logic/Entitlements` | live ownership to effective perks | 🟡 18 tests pass, not reviewed | loaded on v5 | Stage 2 |
| `Shared/Logic/ShopRules` | Time Skip value, the daily Time Skip guard, the bought-Aurora queue cap, the Starter Kit allowance | 🟡 42 tests pass, not reviewed. The Starter Kit part describes the old kit (D36). The reworked kit's 1-hour skip must not count against the daily guard (D54 item 19); the code does not know that yet. | loaded on v5 | Stage 2 |
| Tap-to-tile | ray through the tap, plot-local plane, `tileAt` (D50) | 🟡 chunk 2: the pure module `YardView` (Shared/World) with a 12-case spec: camera pose, `hitPlane`, `tileUnder`, `tilePixels` ([[Yard Toy Contract]] 4.5). At 667 x 375 the smallest tile is 61.3 px at 5x5, 51.5 at 6x6, 44.5 at 7x7, 39.1 at 8x8 | no | Stage 1 Toy |
| Action recorder and replay | record each test session's actions; replay them offline through `Game` and the solver (D33) | ⬜ | no | Stage 1 Toy |
| Config flags reader | every product, pass perk and hint delay reads a remote flag, with a fallback to Balance (D32). The server sends overrides to the client in the existing `live` key of the state sync, and the client applies them to its copy of Balance before it computes prices (D54 item 30). | ⬜ | no | Stage 2 |
| `Shared/Logic/Daily` | Daily Beam and Today's modifier from the date | ⬜ | no | later (the default first update, D40) |
| `Shared/Logic/Hint` | best single-move improvement | ⬜ (the solver's `improve` is the starting point) | no | later, or Stage 2 if the Toy test shows people getting stuck (D40) |

The Atlas lives inside `Game` (lit seconds per species, pages, bonus) and has no module of its own. An Atlas screen has no file yet. It is built in Stage 2 as one page with 12-16 species, revealed at the first lit geode, and the mid goal layer uses it (D40, D45, D54 item 4).

Rows removed from the older map: `Shared/Logic/Progress` (split into `Goals` and `Stars` by the contract; its calendar is cut from launch, D39), `Shared/Logic/TileMath` (now the tap-to-tile row above), `Server/Logic/ProfileSchema` (not planned: the save template sits in `Main.server` and `Game.newData` and `Game.open` create and repair the data).

## Game glue
| Module | Purpose | Here | In Roblox | Stage |
|---|---|---|---|---|
| `Server/Main.server` | boot order | 🟡 Boot is staged (D54 item 14). Chunk 2 boot: the same modules as chunk 1 (`Net.setupServer`, `StateService`, `ToyWorld.init`, `YardService`, which now also handles `Act`), then the server `BOOT-OK ... chunk=2` line, a `warn`. The full Stage 2 boot order stays in [[First Playable Contract]]. | the chunk 1 version ran on v7 (no error in the server log; its `BOOT-OK` was a `print` then, so the log did not keep it); the chunk 2 version has not run | Stage 1 Toy (chunk 2) |
| `Client/Main.client` | boot order | 🟡 chunk 2 boot: `StateController`, `SessionController`, `YardRenderer`, `BuildController` (every init, then every start), then the client `BOOT-OK ... chunk=2` line (a `warn`) after the first draw, or `BOOT-FAIL` after 60 s. The project file turns the default controls off and pins landscape (contract 4.5). Ran only in the Lune dry run | the chunk 1 version drew the yard on the owner's iPhone 16 (v7); the chunk 2 version has not run | Stage 1 Toy (chunk 2) |
| `Server/Services/ToyWorld` | the world: plots in a row, each with a server-built Base and a Spawn; `init`, `plot`, `plots`, `rebuildBase`, `free`, `describe`, `origin` ([[Yard Toy Contract]] chunk 1). `buildStage0` is deleted | 🟡 276 lines, type-checks, passes the CHUNK-1 task against the stand-in | the Stage 0 version ran on v5; the chunk 1 version has not run | Stage 1 Toy; replaced by `WorldService` in Stage 2 |
| `Client/Controllers/YardRenderer` | draws the local player's `Client/Pieces` and `Client/Beam` from the mirror; redraws only when plot, size, seed or layout changed; `tileToWorld`, `drawn`, `lastDraw` | 🟡 type-checks. The dry run checks its part counts and the redraw rule (same data: no redraw; new layout: one redraw with Lune's counts). Chunk 2 adds `flash(x, y, "good" | "bad")` and `origin(plot)` | the chunk 1 version drew on the owner's iPhone 16 (v7) | Stage 1 Toy (chunks 1, 2, 5) |
| `Client/Controllers/BuildController` | Yard View camera, tap to tile, edits (D50) | 🟡 chunk 2: everything in contract 4.5 but the star branch. Type-checks; the Lune dry run drives it with simulated touches through a stand-in camera | no | Stage 1 Toy (chunks 2 to 5) |
| `Client/Controllers/SessionController` | the client's read-only mirror of the server's session; applies cheap reversible actions at once (D50) | 🟡 built: mirror, `changed`, `plotChanged`, `glow`, `lifetimeGlow`, `plot`, `owns`, and (chunk 2) `act` with rules S1 to S5. The dry run checks S1, S4 and S5; `no_reply` only by hand | the chunk 1 part ran on v7 | Stage 1 Toy |
| `Server/Services/YardService` | sessions and plots: the core `open`, `close`, `act`, `tick` (no Player needed) and the player layer `start`, `session`, `plotOf`, `publish`, `onOpened`, `onClosing` | 🟡 type-checks, passes the CHUNK-1 and CHUNK-2 tasks against the stand-in. Chunk 2 wires `act` to the `Act` remote (10 a second, bursts of 20) with one `ACT` log line per call. The line's fields keep only printable ASCII, so a client cannot write control codes into it. The dry run checks the 8-key limit. `tick` is wired in chunk 3. `setAurora` keeps throwing | the chunk 1 part passed CHUNK-1 on v7; chunk 2 has not run | Stage 1 Toy (8 plots, no saving); Stage 2 adds saving |
| `Client/UI/Hud` | Glow and rate, goal chip, piece tray, selected-piece bar | 🔲 The contract's HUD has about ten things on screen at once. D45 cuts the first session down and reveals the rest when relevant. | no | Stage 1 Toy (Beacon meter, Sunrise and Shop buttons: Stage 2) |
| `Client/Controllers/FxController` | bursts, number pops, Aurora sky | 🔲 | no | Stage 1 Toy for the star; Stage 2 for the Aurora |
| `Server/Services/WorldService` | builds the public world and each plot's base | 🔲 | no | Stage 2 (eight plots, a minimal ring) |
| `Shared/World/WorldGen` | sea, ring of yards, Beacon as Blueprints (pure) | 🔲 | loaded on v5 | Stage 2 for a minimal ring and the Beacon; plaza features, bridges and walk mode after launch (D54 item 3) |
| `Server/Services/EventsService` | stars, Beacon, Aurora | 🔲 | no | Stage 2 (Meteor Showers and Spark Posts: later, D40) |
| `Client/UI/AwayPanel` | the Lantern return screen; the main offer surface (D35) | 🔲 | no | Stage 2 |
| `Client/UI/SunrisePanel` | the Sunrise choice | 🔲 | no | Stage 2 |
| `Client/UI/ShopPanel` | the shop | 🔲 | no | Stage 2 |
| `Server/Services/StoreService` | product handlers on top of MonetizationService | 🟡 450 lines, type-checks, no spec, not reviewed. It requires `EventsService`, `WorldService` and `YardService`, which are skeletons. | no | Stage 2 |
| `Server/Services/LeaderboardService` | boards | ⬜ | no | later (plaza boards are deferred, D40) |

The 12 skeletons are (BuildController stopped being one in chunk 2): `Goals`, `Stars`, `WorldGen`, `WorldService`, `EventsService`, `FxController`, `Kit`, `Toast`, `Hud`, `ShopPanel`, `AwayPanel`, `SunrisePanel`.

## Tooling
| Tool | Purpose | Status |
|---|---|---|
| `tools/verify.sh` | one command: format, type-check, tests, build. The fast guard before every engine run ([[Testing Without Studio]]). | ✅ passes |
| `tests/` kit and runner | unit tests under Lune | ✅ 574 passing in 25 spec files |
| `tests/specs/Pacing.spec` | fails the build if the pacing drifts | ✅ 20 tests. Since the D28 refit it asserts the first-ten-minutes targets, that every derived price matches `tools/lab/Derive.luau`, and that the five upgrade prices frozen by D29 are unchanged. Its reading of the three-minute rule is open for the lead ([[Yard Toy Contract]] chunk 4). "A new thing" in its assertion is defined in D54 item 24. It needs Lune, so the in-engine spec run lists it as skipped (D54 item 12). |
| `tests/lib/ServerSandbox` | stand-ins for Roblox services, meant to run the save and store services under Lune | 🟡 594 lines, used by no spec. Parked and untouched until the Stage 2 review of the save and store services, which either uses it for unit tests of the locking and retry logic or deletes it. It is not extended before then (D54 item 11). |
| `tools/preview.luau` | render a Blueprint to PNG | ✅ |
| `tools/scenes/yard`, `demo` | scenes for the PNG renderer | ✅ |
| `tools/showyard.luau` | print a yard's terrain as text | ✅ |
| `tools/lab/Solver`, `solve`, `report` | search for the best layout of a yard; compare rule variants ([[Layout Solver Results]]) | ✅ frozen (D29) |
| `tools/lab/Bot`, `pacing`, `cadence`, `days`, `log` | scripted players that play the real rules; pacing, purchase rhythm and day-by-day reports ([[Economy Simulation]]) | ✅ frozen (D29), except the D28 refit and the Sunrise ladder (D30). In the D28 refit the bot's first star is made to match the script, fixed near 45 s (D54 item 25). |
| `tools/lab/fit`, `Derive`, `curve` | fits the upgrade cost curve to target timings; the rules that derive every other price; the first-ten-minutes report | ✅ refit for D28 on 2026-12-15 |
| `tools/lab/tables` | prints the tables in [[Economy and Balance]] from the config | ✅ |
| `tools/cloud/publish.sh`, `task.sh`, `check_access.sh` | publish the place, run a Luau task in a version, check the key ([[Real Engine Testing]], Route A) | ✅ used on 2026-12-15 for version 5 (SMOKE-1, SMOKE-2 passed). Changed after a review since; the changes have run only against a stand-in on this machine |
| `tools/cloud/tasks/smoke1`, `kit`, `make_golden`, `compare` | the task scripts and the expected values, computed from the files | ✅ SMOKE-1 passed on version 5. `smoke2` is deleted: chunk 1 removed `buildStage0`, and `tasks/chunk1` took over its job |
| `tools/cloud/tasks/chunk1` | CHUNK-1, the Route A check of chunk 1: plots opened, freed, reused, full at 8. Kept as a regression check | ✅ passed on version 7 |
| `tools/cloud/tasks/chunk2` | CHUNK-2, the Route A check of chunk 2: place, flip, flip back, the bag runs out, junk, a closed slot, through `YardService.act`; compared with Lune and with the values the contract names | 🟡 passes against the stand-in; not yet run in Roblox |
| `tools/cloud/dryrun_chunk2`, `engine_standin` | runs both boot scripts under Lune against a stand-in DataModel: one player joins, the client draws, the redraw rule, taps on the yard through a stand-in camera and the `Act` remote, rules S4 and S5 with the server changed behind the client's back, the `Act` key limit, the player leaves. Every remote copies its tables, as Roblox does. Replaces `dryrun_chunk1` | ✅ part of `tools/verify.sh`. Proves nothing about Roblox |
| `tools/cloud/specs.sh`, `tasks/run_specs`, `specs.project.json` | the in-engine spec run (D54 item 12) | ✅ passed on a saved version (8): 22 specs, 508 cases, same counts as Lune |
| `tools/cloud/session.sh` | restart the servers; read the boot lines (of the chunk the boot files name, via `golden.json`), the `ACT` lines and the failures of a real session's server and client logs. A failure is an Error entry, or a warning from a caught handler failure (`[Signal] handler error`, `[Net] handler`) or `BOOT-FAIL` / `MIRROR-FAIL` | 🟡 on version 7 `restart` passed and `logs` read 4 servers and 3 phone sessions with no failure, but found no `BOOT-OK` line (they were `print` then; now `warn`). Reading a `chunk=2` boot line and `ACT` lines from a real log has not happened yet |
| `tools/cloud/tasks/smoke3` | one DataStore round trip (chunk 6) | 🟡 not yet run in Roblox |

The home-made headless runtime (`tools/harness/`) is no longer in the tree: it was abandoned under D24 and removed in commit `a05f07d`.
