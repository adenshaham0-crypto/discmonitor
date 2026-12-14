---
tags: [glowyard, log]
status: living
---
# Build Log

Dated record of what actually happened, including what went wrong.

## 2026-12-14 — session 1

**Setup**
- The repository was empty. No computer was connected to the session, so the project could not be placed on the Desktop; it went into `roblox-game/` on branch `claude/gifted-ride-i3jf6d`.
- Installed a Luau toolchain that works without Studio: Rojo 7.7.0, Lune 0.10.4, StyLua 2.7.0, luau-lsp 1.71.0. Selene could not fetch its Roblox definitions through the session's network proxy and was dropped; luau-lsp's own lints cover the same ground.
- Wrote `tools/verify.sh`, a small test kit, the engineering contract, the Blueprint format and a software renderer that draws a Blueprint to PNG.

**Design** (workflow: research → 4 concepts → 3 judges → synthesis)
- Both research briefs, all four concepts and all three judgments completed. They are filed under `01 Ideas` and `03 Research`.
- The final synthesis agent did not run (usage limit). I wrote the design myself from the concepts and verdicts: [[Game Design Document]].
- One research agent cloned Roblox's public documentation repository (commit of 2026-12-12) into the build machine, which made exact API and policy checks possible.

**Foundation** (workflow: build 5 units → review each → integrate)
- Completed: the six pure utility modules with 181 tests.
- Cut off by the usage limit: data layer, monetization, telemetry, UI kit, all five reviews and the integration pass. The networking and replicated-state modules were written before the cut-off but never reviewed.

**Headless runtime** (workflow: build → harden)
- Cut off by the usage limit. About 3,800 lines of core exist (scheduler, signals, instance layer, serializer, datatypes); no mocks, entry point or self-test. It does not run.

**What went wrong**
- I ran three agent workflows at the same time. Together they used the account's whole 5-hour allowance in under an hour, and 12 of 23 agents were stopped mid-task. Their partial output is on disk and marked as unreviewed in [[Systems Map]].

**After the interruption**
- Set up this vault at the owner's request, moved the architecture contract into it, and recorded the chosen design, rules, economy, monetization, risks and launch checklist.
- State of the tree at the end of this entry: formatting clean, strict type-check clean, 191 unit tests passing, place file builds. Nothing has run inside Roblox.

**Rules and layout solver** (solo, no agents)
- Wrote the beam simulation, layout format and yard generator, then a solver that searches for the best layout of a yard. It found an unbounded lens loop and a geode problem in the first rules; both were changed. [[Layout Solver Results]], D11-D13.

**Economy** (solo)
- Wrote the game as one reducer (`Game`) with prices, caps, time away, stars and Sunrise, and fuzz-tested it.
- Wrote scripted players that play it. The first run reached Sunrise in 4 minutes 34 seconds against a target of 60-90 minutes. Fixed in five steps: stars, costs, the geode rule again, 16 tiers instead of 10, and a bot that buys cheap things the way people do. Costs are now fitted automatically to target timings. [[Economy Simulation]], D14-D19.
- Outcome: a purchase every 6-13 seconds in the first ten minutes, first Sunrise after about 68 minutes of continuous play or on the morning of day 2 with breaks.

**First picture of the game**
- A yard is now plain Blueprint data and renders to PNG. ![[yard-9x9.png]]
- The first render showed a 5x5 yard lost on an 11x11 slab, so the island now grows with the yard (D20).

**State of the tree at the end of this entry**
- Formatting clean, strict type-check clean, 363 unit tests passing, place file builds. The place file contains the modules only; there are no boot scripts yet, so opening it in Studio shows nothing. Nothing has run inside Roblox.

**Next**
- See [[Roadmap]]. In short: the store data and goal chip (M1 leftovers), then the save-data and purchase services (M2), then the server and client code that puts the yard on screen (M3).
