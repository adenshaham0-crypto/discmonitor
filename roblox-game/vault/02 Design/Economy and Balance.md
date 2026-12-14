---
tags: [glowyard, design, balance]
status: v0.3 — fitted by simulation on 2026-12-14, not yet play-tested
---
# Economy and Balance

Every number here lives in `Shared/Config/Balance`, so tuning is a data change. The tables below are printed from that file by `tools/lab/tables.luau`; do not edit them by hand. How the numbers were arrived at, and what the simulated players do with them, is in [[Economy Simulation]]. Part of [[Game Design Document]]; rules in [[Beam Rules]].

## Pacing targets and where the simulation lands
| Moment | Target | Simulated (casual / engaged / expert) |
|---|---|---|
| First Glow | under 10 s | 8 s for all (the scripted first mirror) |
| First purchase | under 30 s | 18 s / 17 s / 13 s |
| First expansion (6x6) | under 2 min | 1:19 / 1:09 / 1:04 |
| First star | under 90 s | the first star lands at about 1:19 |
| Wait between purchases, first 10 min | under 15 s on average | 8-13 s / 6-11 s |
| First Aurora, playing alone | 5-15 min | about 14 min / 8 min / 6 min |
| First Sunrise available, one sitting | 60-90 min | about 125 min / 68 min / 40 min |
| First Sunrise, normal play with breaks | day 2 | day 2 for both casual (2 x 15 min a day) and engaged (30 min a day) |

The original targets "3 / 80 / 4,000 Glow per second at minute 1 / 5 / 15" came from the concept pitch and were dropped: what a player feels is how often they can buy something and how long until the next milestone, and those are what is now measured.

### Crystal tiers

| Tier | Glow/s | Upgrade to reach it |
|---|---|---|
| 1 | 1 | bought as tier 1 |
| 2 | 3 | 350 |
| 3 | 9 | 1.5K |
| 4 | 28 | 6.5K |
| 5 | 80 | 27.5K |
| 6 | 250 | 120K |
| 7 | 750 | 500K |
| 8 | 2.25K | 2.25M |
| 9 | 6.5K | 9.25M |
| 10 | 20K | 40M |
| 11 | 60K | 170M |
| 12 | 180K | 750M |
| 13 | 550K | 3.25B |
| 14 | 1.6M | 14B |
| 15 | 4.75M | 60B |
| 16 | 14M | 275B |

### Pieces

| Piece | First one | Each further one | Unlocks |
|---|---|---|---|
| Crystal | 12 (you start with one) | x1.18 | start |
| Mirror | 3 free, then 25 | x1.6 | start |
| Prism | 82.5K | x8 | 7x7 yard |
| Lens | 1.5M | x10 | 8x8 yard |
| Tunnel pair | 360K | x20 | first Sunrise, 6x6 yard |

### Yard sizes

| Yard | Cost to grow to it | Mirrors | Crystals | Prisms | Lenses | Tunnel pairs |
|---|---|---|---|---|---|---|
| 5x5 | start | 8 | 6 | 0 | 0 | 0 |
| 6x6 | 250 | 9 | 9 | 0 | 0 | 1 |
| 7x7 | 26K | 10 | 12 | 1 | 0 | 1 |
| 8x8 | 2M | 11 | 16 | 2 | 1 | 1 |
| 9x9 | 37M | 12 | 20 | 3 | 2 | 2 |
| 10x10 | 3B | 13 | 25 | 4 | 2 | 2 |
| 11x11 | 56B | 14 | 30 | 4 | 3 | 2 |

- A geode is not a tier. Each lit geode pays **10% of the combined tier value of all lit crystals** per pass (see [[Beam Rules]]).
- New crystals are bought at tier 1, which is cheap but takes many taps late in a run. The interface needs an "upgrade all I can afford" button; see [[Roadmap]].

## Yard generation
- About 8% of tiles are rocks.
- 3 geodes per yard, one in each of the 5x5, 8x8 and 11x11 bands, never on the Sunseed's own line. A flood-fill check guarantees every open tile can be reached at every yard size.
- The first yard is fixed (`YardGen.starter`) so the first minute is the same for everyone.
- The island is drawn at the size of the current yard and grows with it.

## Multiplier stack
`income = yard rate x Rays x Atlas x pass x Plus x Aurora x Spark Posts x friends`

| Source | Value | Notes |
|---|---|---|
| Rays | `1 + 0.10 x rays` | permanent, from Sunrise |
| Atlas pages | +5% per completed page | permanent |
| Double Glow pass | x2 | applied live from ownership, never saved |
| Roblox Plus perk | x1.10 | read live |
| Aurora | x2 | 3 min when the Beacon fills; 10 min when bought |
| Spark Posts | +5% each, max +25% | 10 min each |
| Friends in server | +10% each, max +30% | |

**Base rate** means yard rate x Rays x Atlas. Star rewards and the Brightest Yard board use the base rate, so a temporary boost is never counted twice and no purchase can move a board. Time away and Time Skips use the base rate plus the multipliers the player owns (pass, Plus), never the social ones.

## Stars
- One lands every 50-80 s and waits 30 s.
- A catch pays **20 s of base rate** (at least 25 Glow; the first star ever pays at least 250, which is exactly the first expansion).
- A charged catch (the tile is lit by the beam) pays double and gives 2 Beacon charges instead of 1.
- Streak: +5% per catch in a row, up to +50%. A missed star resets it.
- Stars supply 16% of all Glow for the casual player, 26% for the engaged one, 33% for the expert. In the first draft (60 s per catch, x3 charged, up to +100% streak) they supplied 73%.

## Beacon and Aurora
- The Beacon fills at **10 charges per player present**. The Aurora lasts 180 s; charges earned during an Aurora count toward the next.
- Playing alone, the Aurora is up 13% of the time for the casual player, 35% for the engaged one, 45% for the expert. With 6 charges it was up 57-78% of the time and stopped being an event.

## Sunrise
- Available once the run has earned **20B Glow**.
- `rays gained = floor(5 x sqrt(run Glow / 20B))`: 5 Rays (+50%) at the threshold, 10 at four times the threshold.
- Resets Glow, yard size, pieces and tiers. Keeps Rays, the Atlas and records. Tunnels unlock after the first.
- The three yards offered are fixed by the player's seed and the number of Sunrises so far, so they can be shown from the first minute of a run.

## Away earnings (Lantern)
- 100% of base rate (plus owned multipliers) for up to 8 hours, 24 with the Long Lantern pass.
- This is the largest single source of Glow for anyone who plays in short sessions: the first night away pays more than the whole first session. See the day-by-day table in [[Economy Simulation]].

## Atlas
- 48 species in 6 pages of 8. A geode's species is recorded after the geode has been lit for 10 minutes of play time in total. No purchase speeds it up.
- Completing a page gives +5% Glow permanently.

## Calendar
28 days, cumulative, shown in full. Rewards are minutes of base rate (5, 10, 15, 20, 30, 45, 60, repeating with a free cosmetic every 7th day). Not built yet.
