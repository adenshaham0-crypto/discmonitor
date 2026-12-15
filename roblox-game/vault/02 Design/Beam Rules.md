---
tags: [glowyard, design, rules]
status: v0.3 — validated by the layout solver and the economy bot on 2026-12-14
updated: 2026-12-15
---
# Beam Rules

> [!note] 2026-12-15
> The rules below are unchanged by the replan. Two sources of variety named under "Why these rules" do not exist yet. Yard traits are not built: a trait family is a later rung of the Sunrise ladder (D30), not part of the first Sunrise, which offers three plain yards that differ in rock and geode layout only (D54 item 5 in [[Decisions]]). Today's modifier is deferred to an update after launch (D40). See [[Replan (Dec 2026)]].

The exact rule set implemented by the pure module `Shared/Logic/BeamSim`. The server uses it as the authority for income; the client uses the same function to draw the beam and preview edits. Part of [[Game Design Document]].

## Grid
- A yard is an `N x N` grid, `N` from 5 to 11. Tile `(1, 1)` is the north-west corner; `x` grows east, `y` grows south.
- The **Sunseed** sits just outside one edge and fires inward along one row or column. In the starting yard it is on the west edge, middle row, firing east.
- A tile holds at most one piece.

## Pieces
| Piece | Effect on a beam entering the tile |
|---|---|
| Empty | Passes straight through. |
| Rock | Stops the beam. Part of the yard, cannot be moved. |
| Mirror `/` or `\` | Turns the beam 90°. Tap to flip. |
| Crystal (tier 1-16) | Beam passes through and lights it. |
| Geode | Fixed in the yard. Beam passes through and lights it. Worth 10% of the combined tier value of all your lit crystals. Holds a species for the Atlas. |
| Prism (orientation: left or right) | Splits: one branch continues straight, one turns 90° to the prism's side. Each branch has 70% of the incoming power. |
| Lens | Beam passes through and is **focused**: the next 6 tiles it travels are worth x2. Focus does not stack; another lens only restarts the count. |
| Tunnel A/B (after first Sunrise) | Beam entering one end leaves the other end in the same direction. |

## Strength and payout
- A beam has **power**, starting at 1.0. Prisms multiply it by 0.7 per branch. While a beam is focused by a lens its strength is power x2.
- A beam has **reach**, the number of tiles it has travelled since the Sunseed. Branches inherit the reach of the beam they split from.
- A pass through a crystal is worth `tierValue x strength x (1 + RUNUP x reach)`, with `RUNUP = 0.03`. For a geode, `tierValue` is 10% of the sum of the tier values of every crystal the beam lights.
- A crystal keeps its **best horizontal pass** and its **best vertical pass** and pays their sum per second. A crystal on a self-crossing is therefore paid twice. A second pass on the same axis does not add.
- Yard rate = sum over all crystals and geodes. Multipliers (Rays, passes, Aurora, bonuses) are applied afterwards by `Accrual`, never inside the beam function.

## Termination
A branch ends when it leaves the grid, hits a rock, drops below 1% power, or re-enters a tile in a direction it has already travelled there (a loop). A trace is capped at 256 segments in total. The function always terminates and never errors on any layout.

## Why these rules (and what has to be checked)
The original concept paid `+3%` per tile with enough mirrors for a full back-and-forth snake, which makes one layout dominant and copyable. The changes:
1. **Mirror cap is `N + 3`,** far below the `2(N - 1)` a full snake needs. Length now competes with everything else.
2. **Payment per axis** rewards routes that cross themselves, which a snake never does.
3. **Prisms and lenses** make branch order and placement matter.
4. **Rocks and geodes** differ per yard, and each Sunrise yard has a trait (entry side, rock density, a favoured piece).
5. **Today's modifier** changes one constant per day.

> [!success] Validated
> The solver check has been run: [[Layout Solver Results]]. It broke rules v0.1 in two places (lens boosts stacked without limit when a beam was looped through one lens; geodes supplied more than half of all income), and both are fixed in v0.2. Under v0.2 the best layouts are self-crossing weaves that differ from yard to yard, every piece type is worth buying up to its cap, and best income grows smoothly with yard size.

## Changes since v0.1
- **Lens:** was "everything downstream x1.5", now "the next 6 tiles x2, no stacking".
- **Geode:** was "one tier above your best crystal", then "your best tier, x3" (v0.2), now "10% of all lit crystals" (v0.3). Both earlier rules rewarded upgrading one crystal far ahead of the rest.
- **Mirrors work from both sides** and a beam may pass the same mirror several times. The cap of `N + 3` therefore does not stop long routes; it limits how many turns you can place, not how long the beam gets. This is where most of the puzzle's depth comes from.

## Limits per yard size
| Yard | Mirrors (`N + 3`) | Crystals (`floor(N² / 4)`) | Prisms | Lenses |
|---|---|---|---|---|
| 5x5 | 8 | 6 | 0 | 0 |
| 6x6 | 9 | 9 | 0 | 0 |
| 7x7 | 10 | 12 | 1 | 0 |
| 8x8 | 11 | 16 | 2 | 1 |
| 9x9 | 12 | 20 | 3 | 2 |
| 10x10 | 13 | 25 | 4 | 2 |
| 11x11 | 14 | 30 | 4 | 3 |

Costs and tier values are in [[Economy and Balance]].
