---
tags: [glowyard, engineering, testing]
status: living
updated: 2026-12-15
---
# Testing Without Studio

The checks that run on the build machine, with no Roblox involved. They take seconds and run before every engine run. They are a guard, not a finish line: since 2026-12-15 a piece of work is "done" only when it has run inside real Roblox (D23 in [[Decisions]]). How that is done is in [[Real Engine Testing]], and what has actually run is in [[Verified in Engine]].

This note used to say that anything beyond these checks needed a person with Studio. That is out of date. Roblox can now run my code on its servers with an API key, and Studio can be driven by an agent.

## The checks
`tools/verify.sh` runs the first four in this order and stops at the first failure. Today it passes: formatting clean, type-check clean, 521 specs in 22 files, place file built.

| Check | Tool | What it catches | What it cannot catch |
|---|---|---|---|
| Formatting | `stylua --check src tests tools` | style drift | anything about behaviour |
| Strict type-check against the Roblox API | `rojo sourcemap`, then `luau-lsp analyze` with Roblox's API definitions | misspelled members, wrong argument types, bad instance paths, modules that do not fit the signatures they were written against | whether a call works at run time: timing, yields, limits, what a service really returns |
| Unit tests of the pure modules | `lune run tests/run.luau` | wrong rules, wrong maths, edge cases; the pacing regression (`Pacing.spec`) | anything in a glue module. No glue module has a spec. |
| Place build | `rojo build` to `build/game.rbxl` | a broken project tree | whether Roblox accepts the file, and whether anything in it loads or runs |
| World preview (not part of `verify.sh`) | `lune run tools/preview.luau <scene> <out.png>` | wrong layout, scale or palette in Blueprint data | how it looks under Roblox lighting, and whether `BlueprintBuilder` turns the data into parts correctly |

Run one spec with `lune run tests/run.luau <NameFragment>`.

## What a pass here does not mean
- **It does not mean the code loads in Roblox.** Lune and the type-checker resolve `require` paths on disk. Roblox resolves them in its own tree. [[First Playable Contract]] records one pattern (a relative string require from `src/server/Logic` into `src/shared`) that passes every check here and would fail in Roblox. Whether the relative string requires inside one folder tree work in Roblox has never been checked either. SMOKE-1 in [[Real Engine Testing]] settles it.
- **It says nothing about a client:** camera, touch, UI layout, how the beam reads, frame rate on a phone.
- **It says nothing about live services:** DataStores, purchases, policy, analytics.
- **The glue code has never been executed anywhere.** The save and store services (`DataService`, `MonetizationService`, `StoreService`, `Telemetry`) are type-checked only. A stand-in for the Roblox services they use exists at `tests/lib/ServerSandbox.luau`, but no spec uses it. It stays parked and untouched until the Stage 2 review of the save and store services. That review either uses it for unit tests of the locking and retry logic or deletes it. It is not extended before then (D54 item 11).

## The headless runtime was abandoned (D24)
The earlier plan was to build an imitation of Roblox under Lune in `tools/harness/`: a virtual-time scheduler, mocked services, separate server and client contexts, so that the real boot scripts could be run and driven by scripted scenarios without Studio.

It grew to about 7,600 lines and never ran. It was removed in commit `a05f07d`. The last copy is in commit `ed25a4f`.

Why it was dropped:
- Finishing it meant imitating data stores, the marketplace and the network by hand.
- A pass would still have said nothing about Roblox itself, only about my imitation of it.
- The premise behind it was wrong. Open Cloud lets me publish a place and run Luau in it on Roblox's servers, and Studio's built-in MCP server lets an agent start a playtest, read the console, take screenshots and send input.

One thing was given up with it: a fully scripted session with both a server and a client, run on the build machine with nobody present. The cloud route has no client. A client now needs either the owner's phone or the owner's computer ([[Real Engine Testing]], Routes C1 and B).

## Solver and economy bot
These also run here, on the pure rules, and their results are reported in their own notes:
- **Layout solver** (`tools/lab/Solver`, `solve`, `report`): [[Layout Solver Results]].
- **Economy bot** (`tools/lab/Bot`, `pacing`, `cadence`, `days`, `log`, `fit`, `tables`): [[Economy Simulation]] and [[Economy and Balance]].

Under D29 this work is frozen until real play data exists. The two exceptions are the first-ten-minutes targets that change before the Yard Toy is built (D28) and the Sunrise ladder in Stage 2 (D30). The bots play as invented players; recorded playtests will replace those (D33).
