---
tags: [glowyard, engineering, status]
status: living
---
# Systems Map

Every module of the game, what it is for, and where it stands. Conventions are in [[Architecture]]. Updated 2026-12-14.

**Status key:** ✅ built and verified here (formatted, type-checked against the Roblox API, unit-tested) · 🟡 written but not reviewed or not yet executed · ⬜ not started. Nothing has run inside Roblox yet.

## Foundation (concept-independent)
| Module | Kind | Purpose | Status |
|---|---|---|---|
| `Shared/Util/Signal` | pure | events between modules | ✅ 26 tests |
| `Shared/Util/Rng` | pure | deterministic random numbers, identical on server, client and in tests | ✅ 47 tests |
| `Shared/Util/Format` | pure | 1.23K, durations, percentages | ✅ 30 tests |
| `Shared/Util/TableUtil` | pure | deep copy, reconcile save data with the template | ✅ 33 tests |
| `Shared/Util/Guard` | pure | validate arguments arriving from clients | ✅ 20 tests |
| `Shared/Util/RateLimiter` | pure | per-player token bucket | ✅ 25 tests |
| `Shared/Logic/Blueprint` | pure | plain-data description of world geometry | ✅ 8 tests |
| `Shared/World/BlueprintBuilder` | glue | turns a Blueprint into parts | 🟡 type-checked, never executed |
| `Shared/Net/Net` | glue | remotes with rate limits and error isolation | 🟡 written by an agent that was cut off before review |
| `Server/Services/StateService` | glue | per-player replicated key/value state | 🟡 same |
| `Client/Controllers/StateController` | glue | client side of the same | 🟡 same |
| `Server/Logic/ProfileEnvelope`, `Migrations`, `ReceiptLedger` | pure | save-data envelope, schema upgrades, purchase idempotency | ⬜ |
| `Server/Services/DataService` | glue | session-locked saving | ⬜ |
| `Server/Services/MonetizationService` | glue | passes, products, receipts, policy | ⬜ |
| `Server/Services/Telemetry` | glue | analytics wrappers | ⬜ |
| `Client/UI/Theme`, `Kit`, `Toast` | glue | code-built UI kit | ⬜ |

## Game rules (all pure)
| Module | Purpose | Status |
|---|---|---|
| `Shared/Config/Balance` | every tuning number | ✅ beam rules validated by the solver; economy numbers still first guesses |
| `Shared/Config/Catalog` | what can be bought | 🟡 empty shell |
| `Shared/Logic/BeamSim` | trace the beam, compute each crystal's pay ([[Beam Rules]]) | ✅ 36 tests incl. 600 random yards |
| `Shared/Logic/Layout` | yard layout data and its compact string form | ✅ 9 tests |
| `Shared/Logic/YardGen` | rocks, geodes and the fixed starter yard from a seed | ✅ 13 tests (traits not yet) |
| `Shared/Logic/Costs` | prices and caps | ⬜ |
| `Shared/Logic/Accrual` | Glow from rate x time, Lantern, multiplier stack | ⬜ |
| `Shared/Logic/Entitlements` | live ownership to effective perks | ⬜ |
| `Shared/Logic/Actions` | one reducer for every player action | ⬜ |
| `Shared/Logic/Progress` | goals, Sunrise, calendar, star schedule | ⬜ |
| `Shared/Logic/Atlas` | crystal species | ⬜ |
| `Shared/Logic/Daily` | Daily Beam and Today's modifier from the date | ⬜ |
| `Shared/Logic/Hint` | best single-move improvement | ⬜ |
| `Shared/Logic/TileMath` | camera ray to tile | ⬜ |
| `Server/Logic/ProfileSchema` | default save data and migrations | ⬜ |

## Game glue
| Module | Purpose | Status |
|---|---|---|
| `Server/Main.server` | boot order | ⬜ |
| `Server/Services/YardService` | plots, intents, replication of layouts | ⬜ |
| `Server/Services/EventsService` | stars, Beacon, Aurora, Meteor Showers, Spark Posts | ⬜ |
| `Server/Services/StoreService` | product handlers on top of MonetizationService | ⬜ |
| `Server/Services/LeaderboardService` | boards | ⬜ |
| `Client/Main.client` | boot order | ⬜ |
| `Shared/World/WorldGen` | sea, ring of yards, Beacon, plaza as Blueprints | ⬜ |
| `Client/Controllers/YardRenderer` | pieces and beams from a layout | ⬜ |
| `Client/Controllers/BuildController` | Yard View, tap to tile, edits | ⬜ |
| `Client/UI/Hud`, `Shop`, panels | interface | ⬜ |
| `Client/Controllers/Fx` | stars, Aurora, number pops | ⬜ |

## Tooling
| Tool | Purpose | Status |
|---|---|---|
| `tools/verify.sh` | one command: format, type-check, tests, build | ✅ |
| `tests/` kit and runner | unit tests under Lune | ✅ 191 passing |
| `tools/preview.luau` | render a Blueprint to PNG | ✅ |
| `tools/harness/` | headless Roblox runtime to execute server and client scripts | 🟡 about 3,800 lines of core (scheduler, signals, instance layer, serializer) written by an agent that was cut off; no mocks, entry point or self-test yet, so it does not run |
| `tools/lab/Solver`, `solve`, `report` | search for the best layout of a yard; compare rule variants ([[Layout Solver Results]]) | ✅ |
| `tools/showyard.luau` | print a yard's terrain as text | ✅ |
| economy bot | play the economy with a scripted player and assert the pacing targets | ⬜ |
