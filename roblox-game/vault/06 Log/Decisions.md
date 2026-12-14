---
tags: [glowyard, log, decision]
status: living
---
# Decisions

Short records of choices that would be expensive to reverse, newest last.

### D1 — Build everything from code (2026-12-14)
No Studio art pass, no meshes, no uploaded assets. **Why:** the build environment has no Studio, and a procedural world plus code-built UI can be version-controlled, tested and previewed here. **Cost:** the look is limited to primitives, and there is no custom audio.

### D2 — Rules in pure modules, thin glue (2026-12-14)
Every rule is a pure Luau module that loads both in Roblox and under Lune. **Why:** it is the only way to prove correctness without Studio, and it lets the server and client share one beam function. See [[Architecture]].

### D3 — Project lives in `roblox-game/` of the `discmonitor` repository (2026-12-14)
**Why:** no computer was connected to the build session, so nothing could be written to the Desktop; this repository was the only place available. **To move it:** copy the `roblox-game/` folder anywhere; it is self-contained.

### D4 — Concept: Glowyard (2026-12-14)
Chosen over Tiny Suns, Glowswarm and Chainbloom. **Why:** highest judged score, cleanest policy position, the only concept verifiable without Studio, and it suits the 16+ launch audience. **Accepted weakness:** lowest revenue ceiling of the four. Reasoning in [[Ideas Overview]].

### D5 — No randomness of any kind in rewards a purchase can reach (2026-12-14)
Atlas species are fixed per geode and shown before a yard is chosen; Sunrise yard offers are fixed per player and shown in advance. **Why:** Roblox's paid-random-items policy covers currencies that Robux can buy, and Time Skips buy Glow. Removing randomness removes the whole compliance surface.

### D6 — Stars are caught by touch, not by re-routing (2026-12-14)
**Why:** judges called re-routing every minute a chore, and the original mastery state removed the game's only active beat. A star on a lit tile is worth triple, so coverage still matters.

### D7 — Editing in a top-down Yard View (2026-12-14)
A tap is mapped to a tile by intersecting the camera ray with the yard plane. **Why:** reliable on small phones, and the mapping is pure math that can be unit-tested.

### D8 — Leaderboards use base rate (2026-12-14)
**Why:** so no purchase can move a board.

### D9 — Planning lives in an Obsidian vault (2026-12-14)
Requested by the owner. The vault is `roblox-game/vault/`; the engineering contract moved into it from `docs/`.

### D10 — One agent workflow at a time (2026-12-14)
**Why:** three concurrent workflows exhausted the 5-hour usage limit and 12 of 23 agents were cut off mid-task.

### D11 — A lens focuses the next 6 tiles instead of boosting everything downstream (2026-12-14)
**Why:** the layout solver found that a beam looped through one lens from several directions stacked the old x1.5 boost without limit (best income 858 at 9x9 against 161 for a tinkering player). The new rule cannot stack, is easy to see on screen (the beam is thick for six tiles), and makes lens placement a real choice. Evidence: [[Layout Solver Results]].

### D12 — A geode is your best tier x3, not one tier above (2026-12-14)
**Why:** one tier above is about x6, which made geodes half of a yard's income and made upgrading a single crystal the only purchase worth making. At x3 geodes supply 19-35% of income and filling in the other crystals is better value than rushing one.

### D13 — Rule changes are decided by the solver, not by taste (2026-12-14)
Any change to [[Beam Rules]] or piece caps is run through `tools/lab/report.luau` first and the table is recorded. **Why:** D11 and D12 were both invisible on paper and obvious in the numbers.

