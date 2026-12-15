---
tags: [glowyard, moc]
status: living
updated: 2026-12-15
---
# Glowyard — project home

> **You get one beam of light. Bend it through everything.**
> A calm, neon puzzle-incremental for Roblox, built from code. Working title: **Glowyard** (the name still has to be checked in Roblox's own search before any branding; that is step O1 in [[Owner Track]]).

This vault is the single source of truth for the project: the ideas I considered, the design I chose, the research behind it, the engineering contract, the launch checklist and a running build log. Open the folder `vault/` in Obsidian ("Open folder as vault").

## Start here
- [[Replan (Dec 2026)]]: what the research changed, the four stages, and what stays. One page, plain words.
- [[Owner Track]]: what I need from the owner, in steps of 15 minutes or less. O3 and O4 unblock Stage 0 (D54 item 1).
- [[Roadmap]]: the stages, their gates, and what is ticked
- [[Game Design Document]]: the game as it will be built
- [[Build Log]]: a dated record of what actually happened
- [[Ideas Overview]]: the four concepts, how they scored, which one I picked and why

## Map of the vault
| Area | Notes |
|---|---|
| **01 Ideas** | [[Ideas Overview]] · [[Glowyard (chosen concept)]] · [[Tiny Suns (runner-up)]] · [[Glowswarm (runner-up)]] · [[Chainbloom (runner-up)]] · [[Judges' Verdicts]] · [[Idea Backlog]] |
| **02 Design** | [[Game Design Document]] · [[Beam Rules]] · [[Economy and Balance]] · [[Monetization]] · [[Retention and Social]] · [[World and Visual Language]] |
| **03 Research** | [[Game-Building Research (Dec 2026)]] · [[Plan Critiques (Dec 2026)]] · [[Research Sources (Dec 2026)]] · [[Market Landscape (Dec 2026)]] · [[Monetization and Policy (Dec 2026)]] · [[Layout Solver Results]] · [[Economy Simulation]] |
| **04 Engineering** | [[Architecture]] · [[Real Engine Testing]] · [[Verified in Engine]] · [[Testing Without Studio]] · [[Systems Map]] · [[First Playable Contract]] · [[Yard Toy Contract]] |
| **05 Launch** | [[Owner Track]] · [[Publishing Checklist]] · [[Risks]] |
| **06 Log** | [[Replan (Dec 2026)]] · [[Roadmap]] · [[Decisions]] · [[Build Log]] |

## Where things stand (updated 2026-12-15)
- **Research done.** At the owner's request I read 99 sources on how profitable games are built and how Roblox games are built with AI, and had the old plan reviewed three times. See [[Game-Building Research (Dec 2026)]], [[Plan Critiques (Dec 2026)]] and [[Research Sources (Dec 2026)]].
- **The plan changed.** The game is the same; the order of work is not. There are now four stages, each with a gate: Stage 0 - Engine smoke, Stage 1 - Yard Toy, Stage 2 - Thin public build, Stage 3 - Data-chosen updates. A thing counts as done only when it has run inside real Roblox. The summary is [[Replan (Dec 2026)]]; the records are D23 to D53 in [[Decisions]].
- **The home-made imitation of Roblox is removed.** It was about 7,600 lines and never ran. Roblox's own documentation says an agent can now publish a place, run code in it on Roblox's servers and drive Studio, so the real engine becomes the test loop. Route A (publish and run code on Roblox's servers) and the owner's phone were first used on 2026-12-15. See [[Real Engine Testing]].
- **The checks here are green.** Formatting, strict type-check, 537 specs, and the place file builds. The rules (beam, pieces, prices, time away, stars, Sunrise, the Atlas) are written and tested outside Roblox. That is a guard, not proof ([[Testing Without Studio]]).
- **What is not written.** 16 modules are still skeletons, most of them the glue that puts a yard on screen and takes a tap. The save and shop code is written but unreviewed. See [[Systems Map]].
- **Known problems in the numbers.** My own simulator shows that minutes 2 to 10 have nothing new in them and that the long curve breaks once time away is in the loop. The first is refitted before the Yard Toy is built, the second in Stage 2. See [[Economy and Balance]].
- **First runs inside Roblox (2026-12-15).** Place version 5 was published, the pure modules and the Stage 0 starter yard ran in a Roblox task (SMOKE-1 and SMOKE-2 passed), and the owner saw the yard and its beam on an iPhone 16. The record, with the failed attempts before it, is [[Verified in Engine]]. Not yet: the boot logs of a real session, the in-engine spec run, and anything a person can do in the game. The files have changed since version 5, so the current build has not run. No person has played the game.
- **Owner steps.** O3 and O4 are what Stage 0 needs; O1, O2 and O5 are wanted at the same time (D54 item 1). The records in [[Verified in Engine]] show that the DEV experience, a working key and the phone were in place on 2026-12-15; the boxes in [[Owner Track]] are ticked when the owner confirms. The first five steps, about 35 minutes in all:
  1. O1: search Roblox for the name "Glowyard" (2 min).
  2. O2: check that the account is age-checked and has 2-step verification (5 min).
  3. O3: install Roblox Studio and create a private "DEV - Glowyard" experience (15 min, on a computer).
  4. O4: create an API key for that experience (10 min). The key is never pasted into chat.
  5. O5: install the Roblox app on a phone and say which phone it is (2 min).

![[yard-9x9.png]]
*A 9x9 yard laid out by the solver, drawn by the project's own preview renderer from the data the game will build from. It is a preview made outside Roblox, not a screenshot of the game.*

## The one-paragraph pitch
Every player keeps a small yard floating on a dark glass sea, with one caged spark that fires a single beam of light. Crystals only glow, and only pay, while the beam passes through them. You bend the beam with mirrors, split it with prisms and strengthen it with lenses, so the route *is* the economy. Stars fall into the yards; catching them charges a shared Beacon that brings the Aurora back for everyone on the server. When a yard has given all it can, a Sunrise trades it for a new one you choose, with a permanent bonus. Nothing is random to buy, nobody can hurt anybody else, and the yard keeps glowing while you are away.
