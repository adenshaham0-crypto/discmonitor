---
tags: [glowyard, log, roadmap]
status: living
---
# Roadmap

Per-module status is in [[Systems Map]]. Scope of each release is in [[Game Design Document]].

## M0 — Groundwork
- [x] Project skeleton, toolchain, `tools/verify.sh`
- [x] Engineering contract ([[Architecture]])
- [x] Pure utilities (Signal, Rng, Format, TableUtil, Guard, RateLimiter)
- [x] Blueprint format and PNG preview
- [x] Research, four concepts, judging, concept chosen
- [x] Design written down in this vault

## M1 — Rules proven off-platform
- [x] `Balance` config
- [x] `BeamSim` with tests for every piece and edge case
- [x] `Layout`, `YardGen`
- [x] `Costs`, `Accrual`
- [x] `Game` reducer covering every player action, fuzz-tested
- [x] Layout solver: confirm no dominant pattern, tune [[Beam Rules]] → [[Layout Solver Results]] (rule changes D11, D12, D14)
- [x] Economy bot: fit costs, measure pacing → [[Economy Simulation]] (D15-D19); pacing regression test
- [x] A yard as Blueprint data, rendered to PNG
- [ ] `Catalog` entries, `Entitlements`
- [ ] Goal chip (`Progress`), `Hint`, calendar, Daily Beam
- [ ] Yard traits for Sunrise choices
- [ ] "Upgrade all I can afford" action (needed since D15)
- [ ] Tune the economy past the second Sunrise

## M2 and M3 are being built together
The interfaces for both are fixed in [[First Playable Contract]]. One build run does: skeletons → server data, server game, client world, client UI and the headless runtime → boot it all headlessly → three reviews → fixes.

## M2 — Foundation finished
- [ ] Review the unreviewed networking and state modules
- [ ] Save data: envelope, migrations, ledger, `DataService`
- [ ] `MonetizationService`, `Telemetry`
- [ ] UI kit: `Theme`, `Kit`, `Toast`
- [ ] Headless runtime finished and self-tested

## M3 — First playable (v0.1)
- [ ] World: sea, ring of yards, Beacon, plaza (previewed as PNG)
- [ ] `YardService`, `YardRenderer`, `BuildController`
- [ ] HUD, piece tray, goal chip, shop
- [ ] Stars, Beacon, Aurora
- [ ] Lantern and return screen
- [ ] Boot scripts; full server and client boot under the headless runtime
- [ ] **First Studio playtest** (owner)

## M4 — Launch candidate (v0.2)
- [ ] Sunrise with yard choice and traits
- [ ] Atlas
- [ ] Daily Beam, Today's modifier, calendar
- [ ] Spark Posts, friend bonus, boards
- [ ] Hint, constellations, Meteor Showers
- [ ] Analytics funnel
- [ ] [[Publishing Checklist]] (owner)

## After launch
- [ ] First-week tuning from live numbers
- [ ] [[Idea Backlog]]
