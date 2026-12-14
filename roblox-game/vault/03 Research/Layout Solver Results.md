---
tags: [glowyard, research, balance, solver]
status: run 2026-12-14 on rules v0.2
---
# Layout Solver Results

The check that [[Beam Rules]] asked for. `tools/lab/Solver.luau` searches for the highest-earning layout of a yard by simulated annealing, scoring every candidate with the real `BeamSim` (about 250,000 layouts per second on a 5x5). `tools/lab/report.luau` runs it over several yards per size and prints the tables below.

**How to read the tables.** Every number is income in units of *one plain crystal lit once* (all crystals tier 1). "Line" is a player who uses no mirrors. "300 tries" and "3,000 tries" are a player who makes that many random edits and keeps whatever is not worse, which is a crude stand-in for tinkering. "Best" is the solver, averaged over 4 yards, with the lowest and highest yard in brackets. Tunnels are switched off (they unlock after the first Sunrise).

## What it found

> [!bug] Rules v0.1 were broken
> With the original lens rule ("everything downstream is x1.5") the solver built mirror boxes that sent the beam through the same lens from several directions. The boost stacked each time. Best income at 9x9 was **858** (one yard reached 1,603) against **161** for 3,000 random tries. One trick would have decided the whole late game, and it is exactly the kind of layout that spreads by video.

> [!success] Rules v0.2 fix it
> A lens now **focuses** the beam: the next 6 tiles are worth double. Focus does not stack; passing a lens again only restarts the count. Best income now grows smoothly with yard size and no single piece dominates.

The second problem was the geode. "One tier above your best crystal" makes a geode worth about 6 crystals, more than half of a small yard's income, and it would have made upgrading a single crystal the only purchase worth making (one upgrade lifts every geode a whole tier). A geode is now **your best tier, x3**. Its share of income drops to 19-35%, and filling in the other crystals becomes better value than rushing one.

## Rules v0.2 (current)

| Yard | Best (min-max) | Line | 300 tries | 3,000 tries | Mirrors | Crystals lit | Crossed | Prisms | Lenses | Geode share | Reach |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 5x5 | 19.2 (17.2-20.8) | 5.4 | 9.1 | 15.3 | 8.0/8 | 6.0/6 | 3.8 | 0.0/0 | 0.0/0 | 35% | 21.2 |
| 6x6 | 32.4 (20.7-39.3) | 5.8 | 11.4 | 27.3 | 9.0/9 | 9.0/9 | 5.2 | 0.0/0 | 0.0/0 | 35% | 29.8 |
| 7x7 | 40.6 (32.6-50.3) | 7.8 | 10.5 | 25.3 | 10.0/10 | 12.0/12 | 8.5 | 1.0/1 | 0.0/0 | 19% | 40.5 |
| 8x8 | 81.4 (72.0-85.6) | 7.9 | 14.8 | 41.7 | 11.0/11 | 16.0/16 | 9.8 | 2.0/2 | 1.0/1 | 34% | 48.5 |
| 9x9 | 118.4 (108.1-129.4) | 8.8 | 13.4 | 58.3 | 12.0/12 | 20.0/20 | 8.0 | 3.0/3 | 2.0/2 | 31% | 58.8 |
| 10x10 | 149.5 (133.7-162.4) | 8.8 | 16.1 | 73.4 | 13.0/13 | 25.0/25 | 11.5 | 4.0/4 | 2.0/2 | 27% | 71.2 |
| 11x11 | 191.5 (172.3-218.3) | 7.6 | 10.0 | 78.2 | 14.0/14 | 30.0/30 | 10.8 | 3.8/4 | 3.0/3 | 23% | 108.2 |

- Every piece type is bought up to its cap in the best layouts, so every purchase matters.
- The best layouts cross themselves constantly (4-11 crystals lit on both axes). None is a plain snake.
- Yards of the same size differ by roughly ±15-25%, so the choice of yard at Sunrise matters without being unfair.
- A tinkering player gets about half to three quarters of the best possible income. In an economy where one crystal tier is x6.5, that gap costs a casual player well under one tier.

## Comparisons

### Old geode (one tier above = x6)

| Yard | Best (min-max) | Line | 300 tries | 3,000 tries | Mirrors | Crystals lit | Crossed | Prisms | Lenses | Geode share | Reach |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 5x5 | 25.2 (20.2-29.2) | 5.4 | 12.0 | 20.1 | 8.0/8 | 6.0/6 | 3.0 | 0.0/0 | 0.0/0 | 54% | 20.8 |
| 6x6 | 45.7 (25.8-58.5) | 5.8 | 14.9 | 40.4 | 9.0/9 | 9.0/9 | 5.0 | 0.0/0 | 0.0/0 | 55% | 28.5 |
| 7x7 | 46.1 (34.2-57.6) | 7.8 | 12.5 | 23.4 | 10.0/10 | 12.0/12 | 5.8 | 1.0/1 | 0.0/0 | 41% | 36.0 |
| 8x8 | 98.0 (89.9-112.5) | 7.9 | 15.1 | 42.9 | 11.0/11 | 16.0/16 | 4.0 | 1.8/2 | 1.0/1 | 57% | 40.0 |
| 9x9 | 159.8 (122.2-201.1) | 8.8 | 19.5 | 72.7 | 11.8/12 | 20.0/20 | 5.8 | 3.0/3 | 2.0/2 | 56% | 52.2 |
| 10x10 | 181.7 (152.3-201.3) | 8.8 | 20.0 | 74.3 | 13.0/13 | 25.0/25 | 11.8 | 4.0/4 | 2.0/2 | 48% | 74.8 |
| 11x11 | 233.1 (178.6-290.3) | 7.6 | 11.7 | 92.6 | 14.0/14 | 30.0/30 | 8.8 | 4.0/4 | 3.0/3 | 46% | 81.2 |

Geodes supply about half of all income. Rejected.

### No run-up bonus

| Yard | Best (min-max) | Line | 300 tries | 3,000 tries | Mirrors | Crystals lit | Crossed | Prisms | Lenses | Geode share | Reach |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 5x5 | 13.5 (12.0-15.0) | 5.0 | 8.0 | 10.8 | 8.0/8 | 6.0/6 | 3.5 | 0.0/0 | 0.0/0 | 33% | 18.8 |
| 6x6 | 21.0 (14.0-25.0) | 5.2 | 9.0 | 17.2 | 9.0/9 | 9.0/9 | 6.0 | 0.0/0 | 0.0/0 | 31% | 30.8 |
| 7x7 | 24.2 (19.0-29.0) | 7.0 | 8.5 | 17.4 | 10.0/10 | 12.0/12 | 9.0 | 1.0/1 | 0.0/0 | 21% | 36.8 |
| 8x8 | 42.2 (38.9-45.3) | 7.0 | 7.0 | 30.4 | 10.8/11 | 16.0/16 | 6.8 | 2.0/2 | 1.0/1 | 38% | 39.8 |
| 9x9 | 63.4 (59.0-67.0) | 7.8 | 10.5 | 39.7 | 12.0/12 | 20.0/20 | 9.8 | 3.0/3 | 2.0/2 | 34% | 59.0 |
| 10x10 | 65.9 (65.0-66.5) | 7.8 | 13.2 | 41.3 | 13.0/13 | 25.0/25 | 11.8 | 3.8/4 | 2.0/2 | 28% | 61.5 |
| 11x11 | 82.1 (71.0-94.1) | 6.8 | 6.7 | 32.7 | 14.0/14 | 30.0/30 | 9.8 | 4.0/4 | 3.0/3 | 25% | 69.5 |

Without the +3% per tile the growth from 9x9 to 10x10 stalls (63 → 66), because there is nothing to gain from a longer route once every crystal is crossed. Run-up stays.

### Run-up 6% per tile

| Yard | Best (min-max) | Line | 300 tries | 3,000 tries | Mirrors | Crystals lit | Crossed | Prisms | Lenses | Geode share | Reach |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 5x5 | 23.6 (20.1-26.6) | 5.9 | 10.5 | 17.7 | 7.2/8 | 6.0/6 | 3.0 | 0.0/0 | 0.0/0 | 37% | 20.8 |
| 6x6 | 41.9 (25.0-52.4) | 6.3 | 13.6 | 36.0 | 9.0/9 | 9.0/9 | 4.8 | 0.0/0 | 0.0/0 | 37% | 28.2 |
| 7x7 | 59.5 (46.4-74.0) | 8.7 | 13.6 | 41.0 | 10.0/10 | 12.0/12 | 8.5 | 1.0/1 | 0.0/0 | 22% | 40.5 |
| 8x8 | 118.6 (79.5-140.1) | 8.7 | 15.6 | 58.3 | 11.0/11 | 16.0/16 | 10.5 | 2.0/2 | 1.0/1 | 33% | 49.8 |
| 9x9 | 203.3 (151.6-224.2) | 9.9 | 16.4 | 97.9 | 12.0/12 | 20.0/20 | 8.8 | 3.0/3 | 2.0/2 | 30% | 83.8 |
| 10x10 | 235.7 (220.2-262.4) | 9.9 | 19.9 | 98.4 | 13.0/13 | 25.0/25 | 9.8 | 4.0/4 | 2.0/2 | 22% | 103.0 |
| 11x11 | 277.6 (194.4-347.3) | 8.5 | 12.2 | 106.3 | 14.0/14 | 30.0/30 | 7.2 | 4.0/4 | 3.0/3 | 25% | 100.5 |

Income depends too much on route length (yards of the same size differ by almost x2). 3% stays.

## Example best layouts
```
Starter yard 5x5, income 24.8        Yard 3, 7x7, income 51.9
  . / \ . .                            . / O + + + T
  + O O \ .                            / O G o + \ .
> + O O O \                          > O O O + + O \
  . \ O G /                            O \ O + + O /
  . . \ / .                            O # O < # + #
                                       \ G / # T / .
                                       . . . . \ # .
```
`/ \` mirror, `o` crystal, `O` crystal lit on both axes, `G` geode, `#` rock, `<` prism, `T` tunnel, `+` lit empty tile, `>` Sunseed.

## Reproduce
```
lune run tools/lab/solve.luau starter 5        # one yard, with a picture
lune run tools/lab/report.luau 4 current       # the table above (about 3 minutes)
lune run tools/lab/report.luau 4 geode6 norunup runup6 cross15 lens125
```

## Limits of this check
- The solver is a search, not a proof. More restarts rarely move the best result by more than a few percent, but a better layout may exist.
- Every crystal is the same tier here. Real players have mixed tiers, which adds the question of which tile gets the best crystal.
- "Random tries" is not a person. Real players will sit somewhere between the 300 and the best column; only a playtest can say where.
