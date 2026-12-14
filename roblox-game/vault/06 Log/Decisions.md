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

### D14 — A geode pays 10% of all lit crystals (2026-12-14, replaces D12)
**Why:** under D12 the economy bot still rushed a single crystal, because one upgrade lifted every geode. Tying a geode to the sum of lit crystals makes every upgrade lift it equally, so broad upgrading wins on cost. Side effect: on a small yard the geode is not worth lighting for Glow alone, which leaves the Atlas as the reason to light it.

### D15 — 16 crystal tiers at about x3, not 10 at x6.5 (2026-12-14)
**Why:** with x6.5 steps the first upgrade of each tier cost about 13 times the previous purchase and left 2-4 minute dead waits. Smaller steps give a purchase every 6-13 seconds early on and about one a minute near the first Sunrise. **Cost:** more taps per run, so the interface needs "upgrade all I can afford".

### D16 — Costs come from the fit, never from hand edits (2026-12-14)
The upgrade cost curve is produced by `tools/lab/fit.luau` against target timings, and expansion and piece prices are derived from it. **Why:** the hand-written first draft was wrong by a factor of ten. To change the pace, change the targets and refit. Evidence: [[Economy Simulation]].

### D17 — Stars are a bonus, not the income (2026-12-14)
20 s of base rate per catch, x2 charged, streak to +50%. **Why:** at the first-draft values stars supplied 73% of all Glow, which made the yard itself almost irrelevant.

### D18 — Sunrise at 20B run Glow, worth 5 Rays (2026-12-14)
**Why:** 20B is about 68 minutes of continuous engaged play, or the morning of day 2 with normal breaks. One Ray (+10%) for resetting an hour of progress was a trap; five (+50%) plus tunnels and a chosen yard is a real trade.

### D19 — The Aurora needs 10 charges per player, not 6 (2026-12-14)
**Why:** at 6 it was up 57-78% of the time for one active player, so it was not an event and the bought Aurora was nearly worthless.

### D20 — The island grows with the yard (2026-12-14)
The slab is drawn at the current yard size plus a porch for the Sunseed. **Why:** a 5x5 start on a full 11x11 slab looked lost in the first render, and a growing island is a visible reward for expanding.

### D21 — The client mirrors the server's session instead of receiving computed values (2026-12-14)
The server sends a player their whole save data after each action; the client runs `Game.open` on it and computes prices, caps, the beam and Sunrise offers with the same pure code the server enforces. Public yard facts are attributes on the plot, so every client draws every yard itself. **Why:** one source of rules, no drift between what the screen says and what the server allows, and almost no bespoke networking. **Cost:** a few hundred bytes per action. See [[First Playable Contract]].

### D22 — Skeletons before builders (2026-12-14)
Before parallel work starts, one pass turns the contract into typed module skeletons, so the type-checker, not prose, holds the interfaces between modules that are written at the same time. **Why:** in the first session, modules written in parallel against a prose contract were cut off before anyone checked that they fit together.

