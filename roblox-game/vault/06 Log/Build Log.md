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

**Next**
- See [[Roadmap]].
