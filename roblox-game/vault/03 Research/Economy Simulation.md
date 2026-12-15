---
tags: [glowyard, research, balance, simulation]
status: run 2026-12-14 on Balance v0.3
updated: 2026-12-15
---
# Economy Simulation

> [!note] 2026-12-15
> These are the runs of 2026-12-14, kept as they were. A later check with the same tools found a hole in minutes 2 to 10 and a long curve that breaks once time away is in the loop. What changes is in [[Economy and Balance]] and [[Replan (Dec 2026)]].

The economy was tuned by playing it, not by guessing. `tools/lab/Bot.luau` is a scripted player that plays the real game rules one second at a time through the same `Game` functions the server will call. It catches stars with a given reliability, rearranges its yard with a given amount of effort (the layout solver from [[Layout Solver Results]]), and always buys whatever pays for itself soonest. Numbers that came out of this are in [[Economy and Balance]].

## The three players
| Player | Layout effort per purchase | Stars caught | Of those, charged | Seconds between purchases |
|---|---|---|---|---|
| casual | 200 random tries | 50% | 20% | 4 |
| engaged | 1,200 tries, annealed | 80% | 50% | 2 |
| expert | 6,000 tries, annealed | 95% | 85% | 1 |

These are stand-ins. Nobody knows yet where real players sit between them; the first playtest is what will tell.

## What the first draft got wrong
The first run of the bot with the numbers from the concept pitch:

> [!bug] First Sunrise after 4 minutes 34 seconds
> The target was 60-90 minutes. Three separate causes, each found by reading the bot's purchase log:

1. **Stars paid too much.** A charged catch was worth 3 minutes of income, once a minute: 73% of all Glow came from stars. Now 20 s per catch, x2 charged, streak up to +50%.
2. **Costs were about ten times too low** for what a well-laid-out yard really earns. The pitch assumed a crystal earns its tier value; with crossings, run-up and geodes a crystal earns three to five times that.
3. **Geodes followed the single best crystal**, so one upgrade lifted every geode a whole tier and rushing one crystal beat everything else. A geode now pays a share of all lit crystals, so every upgrade helps it equally and breadth wins. (This replaces decision D12; see [[Decisions]] D14.)

Then two structural problems:

4. **Ten tiers at x6.5 left dead waits.** The first upgrade of each new tier cost about 13 times the last purchase, so a player sat for 2-4 minutes with nothing to buy. There are now **16 tiers at about x3**: the same span of numbers in smaller, more frequent steps.
5. **The bot could not see what a mirror is for.** Judged by a quick random search, one more mirror looks worthless, so the bot never bought any. A person does see it. The bot now simply buys any piece that costs less than ten seconds of income and then works out where it goes, which is what people do.

## How the costs were fitted
`tools/lab/fit.luau` sets a target minute for "half of the crystals have reached tier k" for every tier, plays the engaged bot, compares, adjusts the upgrade costs and repeats. Expansion, prism, lens and tunnel prices are derived from the upgrade costs, so one curve drives everything.

- Adjusting each tier on its own oscillated and diverged, because tiers get bought out of order. Fitting a smooth curve (a quadratic in log cost) converged in seven rounds.
- Result, minutes reached / target: `2/2 3/3 6/5 8/8 10/11 18/16 25/23 32/32 46/43 58/59 84/80 106/108 144/145 188/196`.

## Results: one long sitting, no Sunrise taken
**casual, seed 1: 175 purchases, stars 16% of Glow, Aurora 13% of the time (0.4 s to simulate)**

| Minute | Base Glow/s | Glow earned so far | Yard | Best tier |
|---|---|---|---|---|
| 1 | 11.74 | 350.9 | 5x5 | 1 |
| 2 | 24.15 | 1.29K | 6x6 | 2 |
| 5 | 125.89 | 15.32K | 6x6 | 3 |
| 10 | 986.95 | 191.61K | 7x7 | 5 |
| 15 | 3.09K | 782.35K | 7x7 | 6 |
| 30 | 26.09K | 12.96M | 8x8 | 8 |
| 45 | 183.45K | 99.88M | 8x8 | 10 |
| 60 | 359.26K | 388.82M | 9x9 | 10 |
| 90 | 2.45M | 3.05B | 9x9 | 12 |
| 120 | 7.68M | 15.16B | 10x10 | 13 |

**engaged, seed 1: 270 purchases, stars 26% of Glow, Aurora 35% of the time (3.0 s to simulate)**

| Minute | Base Glow/s | Glow earned so far | Yard | Best tier |
|---|---|---|---|---|
| 1 | 13.51 | 447.15 | 5x5 | 1 |
| 2 | 38.38 | 2.8K | 6x6 | 2 |
| 5 | 318.4 | 38.66K | 6x6 | 4 |
| 10 | 2.88K | 723K | 7x7 | 6 |
| 15 | 10.75K | 3.31M | 7x7 | 7 |
| 30 | 395.24K | 214.38M | 9x9 | 10 |
| 45 | 3.63M | 3.14B | 9x9 | 12 |
| 60 | 7.47M | 11.38B | 10x10 | 12 |
| 90 | 47.87M | 92.9B | 10x10 | 14 |
| 120 | 119.72M | 349.08B | 11x11 | 15 |

**expert, seed 1: 436 purchases, stars 33% of Glow, Aurora 45% of the time (19.4 s to simulate)**

| Minute | Base Glow/s | Glow earned so far | Yard | Best tier |
|---|---|---|---|---|
| 1 | 13.58 | 523.8 | 5x5 | 1 |
| 2 | 65.09 | 4K | 6x6 | 2 |
| 5 | 577.96 | 83.75K | 7x7 | 4 |
| 10 | 15.43K | 3.74M | 7x7 | 7 |
| 15 | 120.28K | 36.77M | 8x8 | 8 |
| 30 | 5.43M | 3.68B | 9x9 | 12 |
| 45 | 27.01M | 31.11B | 10x10 | 13 |
| 60 | 74.89M | 109.68B | 10x10 | 14 |
| 90 | 314.36M | 746.27B | 11x11 | 15 |
| 120 | 932.31M | 2.91T | 11x11 | 16 |

## Results: how often can you buy something?
**Engaged**

| Minutes | Purchases | Average wait | Longest wait |
|---|---|---|---|
| 0-2 | 19 | 6 s | 18 s |
| 2-5 | 17 | 11 s | 29 s |
| 5-10 | 34 | 9 s | 49 s |
| 10-20 | 44 | 14 s | 75 s |
| 20-40 | 59 | 20 s | 124 s |
| 40-60 | 30 | 40 s | 282 s |
| 60-90 | 22 | 82 s | 360 s |

**Casual**

| Minutes | Purchases | Average wait | Longest wait |
|---|---|---|---|
| 0-2 | 15 | 8 s | 22 s |
| 2-5 | 14 | 13 s | 28 s |
| 5-10 | 27 | 11 s | 51 s |
| 10-20 | 22 | 27 s | 118 s |
| 20-40 | 36 | 33 s | 198 s |
| 40-60 | 22 | 55 s | 260 s |
| 60-90 | 19 | 95 s | 486 s |

Fast at the start, slowing toward the first Sunrise, which resets the rhythm. The longest waits late in a run (5-8 minutes) are where stars, the Aurora, the Atlas and visiting other yards have to carry the session; that is a design requirement on [[Retention and Social]], not something the cost table can fix.

## Results: real days, with time away
Casual, two 15-minute sessions a day:

| Session | Came back to | Worth | Base Glow/s at the end | Yard | Best tier | Sunrises | Rays |
|---|---|---|---|---|---|---|---|
| Day 1, first | — | — | 5.84K | 7x7 | 7 | 0 | 0 |
| Day 1, second | 105M (5 h away) | 300 min of income | 950K | 9x9 | 10 | 0 | 0 |
| Day 2, first | 27.4B (8 h, Lantern full) | 480 min of income | 14.6K | 7x7 | 7 | 1 | 5 |
| Day 2, second | 263M (5 h) | 300 min of income | 1.23M | 9x9 | 11 | 1 | 5 |
| Day 3, first | 35.5B (8 h, full) | 480 min of income | 32.2M | 10x10 | 14 | 1 | 5 |

Engaged, one 30-minute session a day: ends day 1 at 944K/s on a 9x9 yard, comes back on day 2 to 27.2B and takes the first Sunrise at once.

- **The first Sunrise arrives on the morning of day 2 for both.** The return screen will say "Sunrise ready", which is the strongest reason to come back that the design has.
- **Time away is worth far more than time played.** A session is where you spend, rearrange and rebuild; the night is where the Glow comes from. That is normal for the genre, and it is what the Long Lantern pass sells.
- The bot's rule for later Sunrises is crude, so the numbers after day 2 only show that the loop keeps turning.

## Regression guard
`tests/specs/Pacing.spec.luau` plays the casual bot for 30 minutes and the engaged bot for 45 on every run of `tools/verify.sh`. It fails if the opening drags, a long dead wait opens up, the Aurora becomes permanent, stars dominate income, or a Sunrise is offered within half an hour.

## Reproduce
```
lune run tools/lab/pacing.luau casual engaged expert --minutes=120 --sunrises=0
lune run tools/lab/cadence.luau engaged 90
lune run tools/lab/days.luau casual 15 2 3
lune run tools/lab/log.luau engaged 10        # every purchase, to read by eye
lune run tools/lab/fit.luau 7 1               # refit the cost curve (about 10 minutes)
lune run tools/lab/tables.luau                # the tables in Economy and Balance
```

## Limits
- The bots are not people. They never get bored, confused or distracted, and their layout skill is a guess.
- Only one seed per player type is shown. Other seeds move milestones by a minute or two early on.
- Nothing past the second Sunrise has been tuned.
- Passes, Time Skips, friends and Spark Posts are not in these runs. A Double Glow owner will reach everything a little sooner (x2 is less than one tier).
