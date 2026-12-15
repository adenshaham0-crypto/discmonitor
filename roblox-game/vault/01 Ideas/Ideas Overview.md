---
tags: [glowyard, idea, decision]
status: decided
updated: 2026-12-15
---
# Ideas Overview

> [!note] 2026-12-15
> This note records how the concept was chosen on 2026-12-14. The build plan changed afterwards: Daily Beam, the daily modifier and several other features named below are now deferred to updates after launch, and "primitive parts only" is a default, not a rule. See [[Replan (Dec 2026)]].

How the concept was chosen: two research briefs ([[Market Landscape (Dec 2026)]], [[Monetization and Policy (Dec 2026)]]) fed four designer agents, each inventing one original game from a different angle. Three judges (revenue, engineering, player experience) then scored all four. The full text of every concept and verdict is filed in this folder.

## The constraints every idea had to meet
1. **Original** — genre conventions are fine, recreating a specific existing game is not.
2. **Built 100% from code** — no Studio art pass, no meshes, no uploaded images or audio. Only primitive parts, lights, beams, particles and code-built UI.
3. **Solo-buildable** — roughly 4-7k lines of Luau, with the rules in pure modules that can be tested without Roblox.
4. **Ethical monetization** — the audience includes minors. No paid randomness, no fake urgency, no pay-to-grief; free players reach all content.
5. **Policy-clean** and server-authoritative, fun alone and on a full server.

## The four ideas

| | Idea | One line | Weighted score |
|---|---|---|---|
| 1 | **[[Glowyard (chosen concept)\|Glowyard]]** | Route one beam of light through your yard with mirrors; lit crystals pay. | **40.4** |
| 2 | [[Tiny Suns (runner-up)\|Tiny Suns]] | Build a clockwork solar system from procedurally generated planets. | 37.1 |
| 3 | [[Glowswarm (runner-up)\|Glowswarm]] | Conduct a drone light show that paints shapes in the night sky. | 36.4 |
| 4 | [[Chainbloom (runner-up)\|Chainbloom]] | Tap the sky to launch blooms that chain with every other player's. | 33.2 |

### 1. Glowyard — chosen
A puzzle-incremental. One persistent beam is the whole economy: mirrors bend it, crystals pay while it touches them, and a longer or self-crossing route pays more. Falling stars and a shared Beacon give the server a co-operative goal.
- **Why it won:** top of two of three judges. The only concept whose first minute works exactly as written with no audio, no other players and no feel-tuning; the cleanest on policy (nothing random to buy); and the only line estimate the engineering judge believed. Its whole economy is one deterministic function, so I can test and balance it here without Roblox Studio.
- **Its real weakness:** the revenue judge ranked it third. A thinking game has a narrower audience, the obvious "snake" layout could make it a solved puzzle, and it had nothing to collect or show off.

### 2. Tiny Suns — best retention, rejected
Launch little Seekers into a nebula to find planets, set them orbiting your sun in lanes whose tempos resonate, prestige by Supernova.
- **Why not:** the player judge found a live Roblox game with nearly the same package (rocket to a mystery planet, rarity reveal, planets orbiting your base for cash), which fails the originality rule. Its core is a rarity roll sitting next to a purchasable currency, a policy grey area. Scope was already over budget.
- **What I took from it:** generous away earnings, a calendar that pauses instead of resetting, a daily date-seeded modifier, run-defining traits at prestige, a prestige everyone on the server enjoys, and the "economy bot as a test" idea.

### 3. Glowswarm — best revenue, rejected
A drone-show tycoon: tap in time to morph your swarm into shapes; fans on the plaza walk to the best show.
- **Why not:** under the picture it is a one-button cooldown clicker that a free autoclicker beats; fans are zero-sum (new players lose their crowd to veterans); several passes sold power above what free players can reach; and dozens of figurative shapes would have to be hand-drawn in code.
- **What I took from it:** a small mascot built from primitives, status you can read from across the map, a wall-clock server event every ten minutes, an Entitlements module that never saves pass benefits, and an onboarding funnel in analytics.

### 4. Chainbloom — most original, rejected
Everyone taps the same sky; blooms that touch chain together and a full chain wakes a constellation creature.
- **Why not:** the fun needs a full server and a new game launches to near-empty ones; the feel depends on sub-second timing that cannot be verified without Studio; phones cannot draw a full server's blooms.
- **What I took from it:** the Beacon gets a face (each Aurora draws a constellation creature), purchases that benefit the whole server are disabled when they would be wasted, Time Skips priced off an honest base rate, a Photo button, and designing to feel complete with the sound off.

## What I changed in the winner
The judges' objections to Glowyard were fair, so the design in [[Game Design Document]] is not the concept as first written:

| Objection | Change |
|---|---|
| A snake layout is a dominant, copyable solution | Mirrors are capped well below what a full snake needs, a crystal pays once **per axis** so self-crossings double it, each Sunrise yard has a visible trait, and a date-seeded daily modifier moves the optimum. A layout solver run off-platform confirmed that no single pattern dominates, after two rule changes. See [[Beam Rules]] and [[Layout Solver Results]]. |
| Re-routing to catch a star is a chore, and mastery removed the only active beat | Stars are caught by stepping on them or tapping them; a star on a lit tile is worth double (triple in the first draft; see [[Decisions]] D17). Coverage matters, nothing has to be dismantled, and the beat stays active at every skill level. |
| Nothing to own or show off | An Atlas of crystal species. Every geode in a yard holds one named, procedurally shaped species, shown before you pick the yard. No randomness at all. |
| Stingiest return hook of the four | Away earnings are 100% for 8 hours for everyone, with an itemised return screen. |
| Best day-2 hook was deferred | The Daily Beam (one seeded yard, same pieces for everyone, a board that purchases cannot move) is in the first release plan. |
| Tapping small tiles from a third-person camera on a phone | Editing happens in a top-down Yard View where a tap maps to a tile by plain geometry. |
| Weak revenue | Honest levers only: a visible cosmetic layer, a Roblox Plus perk, server-wide gift purchases, and a launch audience (age-checked 16+) that this kind of game suits. Expectations stay modest. See [[Monetization]] and [[Risks]]. |

Everything not in the first release is parked in [[Idea Backlog]].
