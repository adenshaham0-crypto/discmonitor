---
tags: [glowyard, design, balance]
status: first guesses — untuned
---
# Economy and Balance

Every number here will live in `Shared/Config/Balance` so tuning is a data change. Nothing below has been simulated yet. Part of [[Game Design Document]]; rules in [[Beam Rules]].

## Pacing targets (what the economy bot must assert)
| Moment | Target |
|---|---|
| First reward | under 10 s |
| First star | under 60 s |
| First expansion (6x6) | under 2 min |
| Glow/s at minute 1 / 5 / 15 | about 3 / 80 / 4,000 |
| First Aurora, solo | about 7 min |
| First Sunrise | 60-90 min of total play (session 2 or 3) |
| Later Sunrises | 30-60 min each |

## Crystals
| Tier | Glow/s | Upgrade cost to reach it |
|---|---|---|
| 1 | 1 | — (bought as tier 1) |
| 2 | 6 | 120 |
| 3 | 40 | 1.5K |
| 4 | 250 | 20K |
| 5 | 1.6K | 250K |
| 6 | 10K | 3.2M |
| 7 | 65K | 40M |
| 8 | 420K | 520M |
| 9 | 2.7M | 6.8B |
| 10 | 18M | 90B |

- A new tier-1 crystal costs `10 x 1.18^owned`.
- Upgrades are per crystal. A geode is always at the tier of your best owned crystal and pays x3. (It was "one tier above" until the solver showed that made geodes half of all income and made rushing a single crystal the only sensible purchase. See [[Layout Solver Results]].)

## Other pieces
| Piece | First | Cost growth | Unlocks at |
|---|---|---|---|
| Mirror | 3 free | `25 x 1.6^(owned - 3)` | start |
| Prism | 5K | x8 each | 7x7 |
| Lens | 100K | x10 each | 8x8 |
| Tunnel pair | 2M | x20 each | first Sunrise |

Caps per yard size are in [[Beam Rules]].

## Yard expansion
| To | Cost |
|---|---|
| 6x6 | 250 |
| 7x7 | 6K |
| 8x8 | 150K |
| 9x9 | 4M |
| 10x10 | 120M |
| 11x11 | 4B |

## Yard generation
- About 8% of tiles are rocks (a yard trait can raise or lower this).
- 3 geodes per yard, placed away from the beam's entry line. A flood-fill check guarantees the entry row is clear and every geode can be reached.
- The first yard is a fixed seed for the scripted first minute.

## Multiplier stack
`income = yardRate x rays x pass x plus x aurora x sparks x friends x today`

| Source | Value | Notes |
|---|---|---|
| Rays | `1 + 0.10 x rays` | permanent, from Sunrise |
| Double Glow pass | x2 | applied live from ownership, never saved |
| Roblox Plus perk | x1.10 | read live from `HasRobloxSubscription` |
| Aurora | x2 | 3 min when the Beacon fills; 10 min when bought |
| Spark Posts | +5% each, max +25% | 10 min each |
| Friends in server | +10% each, max +30% | |
| Atlas pages | +5% per completed page | permanent |
| Today's modifier | varies | changes one rule constant, not a flat multiplier |

**Base rate** means yard rate x Rays x Atlas only. Time Skips, star rewards and the Brightest Yard board all use the base rate, so temporary boosts cannot be double-counted and purchases cannot move a board.

## Stars
- Interval 50-80 s per yard, lifetime 30 s.
- Catch = 60 s of base rate (minimum 25 Glow; the scripted first star pays at least 250).
- Charged catch (tile is lit) = x3 Glow and 2 Beacon charges instead of 1.
- Streak: +10% per consecutive catch, capped at +100%; a missed star resets it.
- Meteor Shower: every 10 minutes on the wall clock, 60 s, interval divided by 3.

## Beacon
- Fills at 6 charges per player present. Aurora lasts 180 s. Charges earned during an Aurora count toward the next one.

## Sunrise
- Available once the run has earned 25M Glow.
- `rays gained = floor(sqrt(runGlow / 25M))`.
- Resets: Glow, yard size, pieces, crystal tiers. Keeps: Rays, Atlas, goals, cosmetics, Starter Kit pieces, calendar.
- The three yards offered at Sunrise `n` are fixed by the player's seed and `n`, and are shown on the Sunrise panel from the start of the run.

## Away earnings (Lantern)
- 100% of base rate x permanent multipliers, for up to 8 hours (24 with the pass). Computed from saved timestamps. A full Lantern just stops filling.

## Atlas
- 48 species in 6 pages of 8. Each species has a generated name, a seeded shape, a colour pair and one harmless quirk shown on its card.
- A geode's species is added after the geode has been lit for 10 minutes in total. That timer runs only on play time with the geode lit and is the same for everyone; no purchase speeds it up.
- Completing a page gives +5% Glow permanently and a free cosmetic.

## Calendar
28 days, cumulative, shown in full. Rewards are minutes of base rate (5, 10, 15, 20, 30, 45, 60, repeating with a free cosmetic every 7th day).
