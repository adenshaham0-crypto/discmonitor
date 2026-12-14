---
tags: [glowyard, moc]
status: living
---
# Glowyard — project home

> **You get one beam of light. Bend it through everything.**
> A calm, neon puzzle-incremental for Roblox, built entirely from code. Working title: **Glowyard** (the name still has to be checked in Roblox's own search before any branding).

This vault is the single source of truth for the project: the ideas I considered, the design I chose, the research behind it, the engineering contract, the launch checklist and a running build log. Open the folder `vault/` in Obsidian ("Open folder as vault").

## Start here
- [[Ideas Overview]] — the four concepts, how they scored, which one I picked and why
- [[Game Design Document]] — the game as it will be built
- [[Roadmap]] — what is done, what is next
- [[Build Log]] — dated record of what actually happened

## Map of the vault
| Area | Notes |
|---|---|
| **01 Ideas** | [[Ideas Overview]] · [[Glowyard (chosen concept)]] · [[Tiny Suns (runner-up)]] · [[Glowswarm (runner-up)]] · [[Chainbloom (runner-up)]] · [[Judges' Verdicts]] · [[Idea Backlog]] |
| **02 Design** | [[Game Design Document]] · [[Beam Rules]] · [[Economy and Balance]] · [[Monetization]] · [[Retention and Social]] · [[World and Visual Language]] |
| **03 Research** | [[Market Landscape (Dec 2026)]] · [[Monetization and Policy (Dec 2026)]] · [[Layout Solver Results]] · [[Economy Simulation]] |
| **04 Engineering** | [[Architecture]] · [[First Playable Contract]] · [[Systems Map]] · [[Testing Without Studio]] |
| **05 Launch** | [[Publishing Checklist]] · [[Risks]] |
| **06 Log** | [[Build Log]] · [[Decisions]] · [[Roadmap]] |

## Where things stand (updated 2026-12-14)
- **Concept chosen:** Glowyard, with fixes grafted from the other three concepts and the judges. See [[Decisions]].
- **The rules are written and tested:** beam, pieces, prices, time away, stars, Sunrise and the Atlas all exist as code that runs outside Roblox, with 363 passing tests.
- **The rules have been played by machines:** a solver searched for degenerate layouts (it found two; both rules were changed) and scripted players tuned the prices. See [[Layout Solver Results]] and [[Economy Simulation]].
- **Being built now:** everything that touches Roblox itself: saving, the store, the server, the screen. The interfaces are fixed in [[First Playable Contract]]; progress is in [[Systems Map]] and [[Roadmap]].
- **Nothing has run inside Roblox.** There is no playable build.
- **Blocked on a person:** everything in [[Publishing Checklist]] (account verification, creating passes and products, publishing).

![[yard-9x9.png]]
*A 9x9 yard laid out by the solver, drawn by the project's own preview renderer from the data the game will build from.*

## The one-paragraph pitch
Every player keeps a small yard floating on a dark glass sea, with one caged spark that fires a single beam of light. Crystals only glow, and only pay, while the beam passes through them. You bend the beam with mirrors, split it with prisms and strengthen it with lenses, so the route *is* the economy. Stars fall into the yards; catching them charges a shared Beacon that brings the Aurora back for everyone on the server. When a yard has given all it can, a Sunrise trades it for a new one you choose, with a permanent bonus. Nothing is random to buy, nobody can hurt anybody else, and the yard keeps glowing while you are away.
