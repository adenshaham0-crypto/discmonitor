---
tags: [glowyard, design, rules]
status: v0.1 — to be validated by the layout solver
---
# Beam Rules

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
| Crystal (tier 1-10) | Beam passes through and lights it. |
| Geode | A fixed crystal, one tier above your best owned tier. Holds a species for the Atlas. |
| Prism (orientation: left or right) | Splits: one branch continues straight, one turns 90° to the prism's side. Each branch has 70% of the incoming power. |
| Lens | Beam passes through; everything downstream on that branch is x1.5. |
| Tunnel A/B (after first Sunrise) | Beam entering one end leaves the other end in the same direction. |

## Strength and payout
- A beam has **power**, starting at 1.0. Prisms multiply it by 0.7 per branch, lenses by 1.5.
- A beam has **reach**, the number of tiles it has travelled since the Sunseed. Branches inherit the reach of the beam they split from.
- A pass through a crystal is worth `tierValue x power x (1 + RUNUP x reach)`, with `RUNUP = 0.03`.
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

> [!todo] Validation before balance is locked
> Write a solver (simulated annealing over layouts, using `BeamSim` as the score) and run it on a sample of seeds and piece budgets. The rules pass if the best layouts found are visibly different across seeds and traits, are not plain snakes, and beat a hand-built snake by a clear margin. If one pattern still dominates, tune `RUNUP`, the mirror cap and rock density, and re-run.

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
