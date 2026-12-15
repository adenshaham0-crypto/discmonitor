---
tags: [glowyard, research, balance, simulation]
status: runs of 2026-12-14 on Balance v0.3, plus the D28 refit of 2026-12-15 (last section)
updated: 2026-12-15
---
# Economy Simulation

> [!note] 2026-12-15
> These are the runs of 2026-12-14, kept as they were. A later check with the same tools found a hole in minutes 2 to 10 and a long curve that breaks once time away is in the loop. What changes is in [[Economy and Balance]] and [[Replan (Dec 2026)]].
>
> The hole in minutes 2 to 10 was refitted the same day (D28). Balance has changed since the runs below, so they no longer reproduce. The runs before and after that refit are in the last section of this note, "2026-12-15: the D28 refit".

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
`tests/specs/Pacing.spec.luau` plays the casual bot for 30 minutes and the engaged bot for 45 on every run of `tools/verify.sh`. It fails if the opening drags, a long dead wait opens up, the Aurora becomes permanent, stars dominate income, or a Sunrise is offered within half an hour. Since D28 it also checks the first-ten-minutes targets, that derived prices match `tools/lab/Derive.luau`, and that the five upgrade prices frozen by D29 are unchanged (see "What the pacing spec asserts now" below).

## Reproduce
```
lune run tools/lab/pacing.luau casual engaged expert --minutes=120 --sunrises=0
lune run tools/lab/cadence.luau engaged 90
lune run tools/lab/days.luau casual 15 2 3
lune run tools/lab/log.luau engaged 10        # every purchase, to read by eye
lune run tools/lab/fit.luau 8 8               # refit (about 4 minutes; see the D28 section)
lune run tools/lab/tables.luau                # the tables in Economy and Balance
```

## Limits
- The bots are not people. They never get bored, confused or distracted, and their layout skill is a guess.
- Only one seed per player type is shown. Other seeds move milestones by a minute or two early on.
- Nothing past the second Sunrise has been tuned.
- Passes, Time Skips, friends and Spark Posts are not in these runs. A Double Glow owner will reach everything a little sooner (x2 is less than one tier).

## 2026-12-15: the D28 refit (the first ten minutes)
This section was added after the runs above and does not replace them. It records what I changed for D28 and D54 items 24 and 25, and the same measurements before and after. Nothing here has run in Roblox and no person has played it.

### What I changed
- **Rules.** The first prism is free: growing the yard to 7x7 puts one in the bag (`Balance.unlockGift`, given by `Game.expand`), and the prism price ladder starts at the second prism (`Balance.prism.free`). It is given again in every run after a Sunrise. There are specs for all of this in `Game.spec` and `Costs.spec`.
- **Simulator.** The bot's first star now follows the script (D27): it lands at `Balance.firstMinute.starAt` (45 s) and waits, so a bot that catches stars at all catches it one reaction time later. The bot also keeps a list of "new things" as D54 item 24 defines them: a yard expansion, the first placement of a kind of piece that was not in the yard at the start, the first star caught, and a reward that unlocks something (the free prism). A new crystal tier is not on the list. The starter crystal is already in the yard, so the first crystal a player buys is not counted either.
- **Where prices come from.** The rules that turn upgrade prices into expansion and piece prices moved out of the fit into `tools/lab/Derive.luau`, so the pacing spec can check that Balance agrees with them. Three rules changed: 7x7 is `3 x c[2]` (was `4 x c[3]`), 8x8 is `4 x c[3]` (was `4 x c[6]`), the first lens is `3 x c[4]` (was `3 x c[6]`). One was added: the prism base price is `24 x c[4]`, which is what the second prism used to cost, because the base price now belongs to the second prism. Here `c[t]` is the price of taking a crystal from tier t to tier t + 1. The rules for 9x9, 10x10, 11x11 and tunnels are as they were.
- **Targets.** The tier targets of the fit did not change. What changed is when the yard should grow: 7x7 at about minute 3 to 4, 8x8 about three minutes later, the first lens about three minutes after that.

### How the fit behaved
The first attempt ran away. Within five rounds every price had collapsed and the tiers were all arriving at minute 13. The cause was in the fit, not in the new rules: a tier that was not reached within the run counted as "very late", so the fit made it cheaper; cheaper prices grew the yard sooner; a big yard holds many crystals that the bot never upgrades, so the "half of the crystals at tier k" mark was then never reached at all; and the next round cut the prices again.

Two changes to `tools/lab/fit.luau` fixed it:
- A tier that is not reached counts as late by exactly the length of the run, no more.
- The prices of reaching tiers 12 to 16 are frozen. Their targets lie after the first Sunrise (minute 80 and later), and D29 freezes everything after the first Sunrise. They still take part in the smooth curve as fixed points, so the fitted part joins them without a step.

I also raised the number of seeds from 1 or 2 to 8. With 4 seeds the late tiers swung by 20% from round to round. With 8 the last four rounds agreed with each other:

```
round 5: minutes to reach tiers 2-11: 1.8 3.6 6.2 9.3 11.2 15.1 23.4 30.7 41.3 59.6
round 6: minutes to reach tiers 2-11: 1.8 3.6 6.3 9.4 11.2 15.2 20.9 31.1 42.5 61.4
round 7: minutes to reach tiers 2-11: 1.8 3.6 6.2 9.5 11.2 15.1 20.5 29.6 41.1 57.3
round 8: minutes to reach tiers 2-11: 1.8 3.5 6.2 9.3 11.1 14.8 21.1 29.6 38.8 57.8
target:                               2   3.5 5.5 8.2 11.8 16.6 23   32   43   59
```

The result, pasted into Balance:

| | Before | After |
|---|---|---|
| Upgrade prices, tier 1 to 11 | 350, 1.5K, 6.5K, 27.5K, 120K, 500K, 2.25M, 9.25M, 40M, 170M | 250, 1.2K, 5.5K, 25K, 110K, 500K, 2.25M, 9.75M, 42.5M, 175M |
| Upgrade prices, tier 11 to 16 | 750M, 3.25B, 14B, 60B, 275B | the same (frozen) |
| Yard 7x7 / 8x8 / 9x9 | 26K / 2M / 37M | 3.6K / 22K / 39M |
| Yard 10x10 / 11x11 | 3B / 56B | the same |
| First prism / second prism | 82.5K / 660K | free / 600K |
| First lens | 1.5M | 75K |
| Tunnel pair | 360K | 360K (the refit moved it to 330K; put back after review, see below) |

Tiers 4 and 5 still arrive later than their targets (6.2 against 5.5 and 9.3 against 8.2), and tiers 7 to 10 a little earlier than theirs. The fit draws one smooth curve through all the prices and cannot bend it enough to close both. I left it.

### How jumpy the simulator is
This matters for reading the tables. As a check I restarted the fit from the new Balance for two more rounds. It came back with the same table except for one price one rounding step lower (5.25K instead of 5.5K, which also makes 8x8 21K instead of 22K). With that single change the eight-seed averages for tiers 9, 10 and 11 moved from minutes 32, 39 and 55 to minutes 36, 48 and 64.

So: early in a run the bots are steady, and the first ten minutes below can be trusted as far as a bot can be trusted. After about minute 20, a difference of 15 to 20% between "before" and "after" is no more than a 5% change in one price produces, and I do not read anything into it. I kept the table from the full fit and did not chase the rounding step.

### Before and after
"Before" is commit 4c13fcc (the state of the morning of 2026-12-15) with only the recording of new things added to the bot, so that both sides are measured by the same tool. "After" is Balance as it stands now. One sitting of 180 minutes, no Sunrise taken. "(k of 5)" means only k of the five seeds got there, and the average covers only those.

**Milestones, average of seeds 1 to 5, one sitting of 180 minutes (minutes:seconds)**

| Milestone | casual before | casual after | engaged before | engaged after | expert before | expert after |
|---|---|---|---|---|---|---|
| First star caught | 1:52 | 0:49 | 1:19 | 0:47 | 1:05 | 0:46 |
| Yard 6x6 | 1:25 | 1:25 | 1:08 | 0:59 | 1:02 | 0:47 |
| Yard 7x7 | 7:28 | 3:57 | 5:51 | 3:04 | 4:47 | 2:32 |
| Yard 8x8 | 21:55 | 7:02 | 16:07 | 5:20 | 12:24 | 4:07 |
| Yard 9x9 | 40:49 | 35:15 | 26:22 | 21:49 | 19:27 | 15:06 |
| Yard 10x10 | 95:03 | 88:57 | 51:37 | 51:06 | 36:50 | 35:55 |
| Yard 11x11 | 158:49 (3 of 5) | 145:29 (4 of 5) | 92:47 | 100:54 | 64:56 | 68:54 |
| First prism owned | 17:42 | 3:57 | 11:08 | 3:04 | 8:15 | 2:32 |
| First prism placed | 21:27 | 3:58 | 14:04 | 3:06 | 12:26 | 2:33 |
| First lens owned | 24:23 | 11:10 | 16:59 | 7:56 | 13:05 | 5:26 |
| First lens placed | 24:50 | 11:18 | 16:59 | 7:56 | 13:05 | 5:26 |
| Half of the crystals at tier 2 | 2:35 | 2:25 | 2:25 | 1:47 | 1:51 | 1:33 |
| Half of the crystals at tier 3 | 4:16 | 4:57 | 3:34 | 3:41 | 2:53 | 2:53 |
| Half of the crystals at tier 4 | 7:03 | 8:19 | 6:46 | 6:51 | 4:38 | 4:27 |
| Half of the crystals at tier 5 | 13:17 | 13:04 | 9:50 | 9:39 | 7:23 | 6:44 |
| Half of the crystals at tier 6 | 17:20 | 15:41 | 12:41 | 11:18 | 9:25 | 7:35 |
| Half of the crystals at tier 7 | 31:20 | 22:38 | 19:32 | 15:36 | 14:15 | 9:58 |
| Half of the crystals at tier 8 | 45:14 | 30:36 | 27:30 | 21:12 | 16:38 | 13:29 |
| Half of the crystals at tier 9 | 57:37 | 51:24 | 37:12 | 30:42 | 24:24 | 21:39 |
| Half of the crystals at tier 10 | 71:46 | 67:43 | 44:03 | 38:47 | 28:39 | 27:00 |
| Half of the crystals at tier 11 | 99:49 | 95:41 (4 of 5) | 59:42 | 52:40 | 37:00 | 44:42 |
| Half of the crystals at tier 12 | 129:48 (4 of 5) | 121:41 (4 of 5) | 83:18 | 80:01 | 52:57 | 59:14 (4 of 5) |
| Half of the crystals at tier 13 | 141:48 (2 of 5) | 137:46 (2 of 5) | 102:29 (4 of 5) | 95:41 (3 of 5) | 71:18 | 83:31 (4 of 5) |
| Half of the crystals at tier 14 | - | 157:07 (1 of 5) | 148:23 (3 of 5) | 138:32 (3 of 5) | 111:48 | 107:37 (4 of 5) |
| Half of the crystals at tier 15 | - | - | 159:56 (2 of 5) | 174:30 (2 of 5) | 124:38 | 126:27 (4 of 5) |
| Half of the crystals at tier 16 | - | - | - | - | 137:40 | 144:15 (4 of 5) |
| Sunrise available (20B) | 110:51 | 103:36 | 61:43 | 63:31 | 43:02 | 44:23 |
| Purchases | 222 | 291 | 343 | 287 | 433 | 431 |

**Longest wait between two purchases, by 10-minute window, average of seeds 1 to 5 (seconds)**

| Minutes | casual before | casual after | engaged before | engaged after | expert before | expert after |
|---|---|---|---|---|---|---|
| 0-10 | 49 | 45 | 48 | 44 | 39 | 47 |
| 10-20 | 114 | 85 | 87 | 88 | 74 | 91 |
| 20-30 | 115 | 154 | 107 | 139 | 97 | 111 |
| 30-40 | 160 | 189 | 102 | 155 | 154 | 196 |
| 40-50 | 219 | 196 | 140 | 191 | 132 | 140 |
| 50-60 | 204 | 200 | 209 | 230 | 158 | 221 |
| 60-70 | 225 | 199 | 200 | 185 | 263 | 275 |
| 70-80 | 284 | 245 | 198 | 301 | 184 | 239 |
| 80-90 | 240 | 207 | 304 | 234 | 165 | 188 |
| 90-100 | 342 | 390 | 311 | 359 | 295 | 198 |
| 100-110 | 296 | 227 | 301 | 355 | 238 | 263 |
| 110-120 | 243 | 307 | 225 | 350 | 164 | 218 |
| 120-130 | 386 | 228 | 416 | 230 | 144 | 192 |
| 130-140 | 344 | 216 | 269 | 275 | 124 | 144 |
| 140-150 | 325 | 402 | 375 | 404 | 274 | 235 |
| 150-160 | 403 | 286 | 322 | 403 | 430 | 213 |
| 160-170 | 388 | 386 | 258 | 374 | 560 | 386 |
| 170-180 | 448 | 257 | 227 | 317 | 600 | 584 |

**Milestones, seed 1, one sitting of 180 minutes (minutes:seconds)**

| Milestone | casual before | casual after | engaged before | engaged after | expert before | expert after |
|---|---|---|---|---|---|---|
| First star caught | 3:09 | 0:49 | 1:19 | 0:47 | 1:19 | 0:46 |
| Yard 6x6 | 1:19 | 0:57 | 1:09 | 0:49 | 1:04 | 0:46 |
| Yard 7x7 | 7:26 | 3:18 | 5:53 | 3:10 | 4:59 | 2:39 |
| Yard 8x8 | 22:48 | 6:25 | 16:53 | 5:36 | 11:41 | 4:29 |
| Yard 9x9 | 46:13 | 39:28 | 25:32 | 24:16 | 18:30 | 15:06 |
| Yard 10x10 | 112:52 | 93:03 | 54:53 | 50:07 | 35:29 | 33:42 |
| Yard 11x11 | - | 150:20 | 99:28 | 98:23 | 65:47 | 69:12 |
| First prism owned | 19:12 | 3:18 | 14:20 | 3:10 | 7:57 | 2:39 |
| First prism placed | 25:46 | 3:26 | 14:20 | 3:14 | 11:42 | 2:40 |
| First lens owned | 25:46 | 10:36 | 17:42 | 8:29 | 12:05 | 5:30 |
| First lens placed | 25:46 | 11:19 | 17:42 | 8:29 | 12:05 | 5:30 |
| Half of the crystals at tier 2 | 2:50 | 1:56 | 2:02 | 1:44 | 1:41 | 1:29 |
| Half of the crystals at tier 3 | 4:32 | 4:56 | 3:26 | 3:37 | 2:44 | 3:03 |
| Half of the crystals at tier 4 | 8:50 | 7:35 | 5:35 | 6:31 | 4:20 | 4:44 |
| Half of the crystals at tier 5 | 14:26 | 11:19 | 9:42 | 9:48 | 6:49 | 7:04 |
| Half of the crystals at tier 6 | 20:04 | 13:34 | 12:08 | 11:42 | 8:34 | 7:40 |
| Half of the crystals at tier 7 | 37:02 | 24:36 | 20:46 | 16:37 | 12:38 | 9:28 |
| Half of the crystals at tier 8 | 48:18 | 30:52 | 30:04 | 20:41 | 14:53 | 13:14 |
| Half of the crystals at tier 9 | 67:38 | 51:57 | 40:10 | 28:24 | 21:48 | 22:22 |
| Half of the crystals at tier 10 | 68:24 | 66:30 | 48:29 | 35:35 | 25:54 | 27:19 |
| Half of the crystals at tier 11 | 115:39 | 109:08 | 70:07 | 46:05 | 31:08 | 44:52 |
| Half of the crystals at tier 12 | 121:03 | 128:01 | 90:26 | 68:06 | 44:34 | 61:32 |
| Half of the crystals at tier 13 | 156:54 | 172:44 | - | 87:30 | 58:19 | 85:14 |
| Half of the crystals at tier 14 | - | - | - | 127:57 | 108:22 | 112:56 |
| Half of the crystals at tier 15 | - | - | - | 174:59 | 126:38 | 127:21 |
| Half of the crystals at tier 16 | - | - | - | - | 138:23 | 142:46 |
| Sunrise available (20B) | 126:10 | 105:58 | 67:23 | 63:59 | 41:27 | 42:13 |
| Purchases | 191 | 275 | 291 | 266 | 503 | 502 |

**Longest wait between two purchases, by 10-minute window, seed 1 (seconds)**

| Minutes | casual before | casual after | engaged before | engaged after | expert before | expert after |
|---|---|---|---|---|---|---|
| 0-10 | 52 | 55 | 49 | 50 | 27 | 29 |
| 10-20 | 118 | 126 | 75 | 71 | 61 | 89 |
| 20-30 | 137 | 188 | 124 | 176 | 56 | 96 |
| 30-40 | 198 | 173 | 93 | 134 | 138 | 193 |
| 40-50 | 260 | 142 | 136 | 218 | 108 | 164 |
| 50-60 | 194 | 150 | 282 | 294 | 192 | 218 |
| 60-70 | 239 | 112 | 175 | 139 | 263 | 354 |
| 70-80 | 234 | 276 | 360 | 315 | 191 | 200 |
| 80-90 | 252 | 226 | 247 | 241 | 125 | 161 |
| 90-100 | 223 | 275 | 475 | 437 | 373 | 272 |
| 100-110 | 370 | 191 | 488 | 450 | 230 | 262 |
| 110-120 | 172 | 217 | 325 | 289 | 179 | 132 |
| 120-130 | 276 | 124 | 204 | 191 | 119 | 125 |
| 130-140 | 219 | 212 | 234 | 226 | 91 | 90 |
| 140-150 | 399 | 600 | 597 | 409 | 129 | 100 |
| 150-160 | 155 | 305 | 474 | 357 | 253 | 101 |
| 160-170 | 361 | 422 | 372 | 265 | 600 | 600 |
| 170-180 | 326 | 172 | 334 | 242 | 600 | 600 |

### The first ten minutes, seed by seed
The longest stretch with nothing new in the first 10 minutes, before and after, and what the new run contained. The stretch from the last new thing to minute 10 counts too.

| Bot | Seed | Before | After | New things after the refit, first 10 minutes |
|---|---|---|---|---|
| casual | 1 | 4:17 | 3:35 | mirror 0:08, star 0:49, 6x6 0:57, 7x7 3:18, free prism 3:18, prism placed 3:26, 8x8 6:25 |
| casual | 2 | 4:06 | 3:19 | mirror 0:08, star 0:49, 6x6 1:20, 7x7 3:16, free prism 3:16, prism placed 3:16, 8x8 5:46, lens placed 9:05 |
| casual | 3 | 7:56 | 4:04 | mirror 0:08, star 0:49, 6x6 1:21, 7x7 4:24, free prism 4:24, prism placed 4:24, 8x8 8:28 |
| casual | 4 | 5:42 | 3:13 | mirror 0:08, star 0:49, 6x6 1:42, 7x7 4:17, free prism 4:17, prism placed 4:17, 8x8 7:30 |
| casual | 5 | 5:07 | 2:58 | mirror 0:08, star 0:49, 6x6 1:46, 7x7 4:29, free prism 4:29, prism placed 4:29, 8x8 7:02 |
| engaged | 1 | 4:34 | 2:53 | mirror 0:08, star 0:47, 6x6 0:49, 7x7 3:10, free prism 3:10, prism placed 3:14, 8x8 5:36, lens placed 8:29 |
| engaged | 2 | 4:13 | 2:43 | mirror 0:08, star 0:47, 6x6 1:24, 7x7 3:40, free prism 3:40, prism placed 3:42, 8x8 6:16, lens placed 8:59 |
| engaged | 3 | 4:42 | 2:29 | mirror 0:08, star 0:47, 6x6 1:01, 7x7 3:02, free prism 3:02, prism placed 3:04, 8x8 5:06, lens placed 7:31 |
| engaged | 4 | 4:35 | 2:48 | mirror 0:08, star 0:47, 6x6 0:51, 7x7 2:39, free prism 2:39, prism placed 2:43, 8x8 4:43, lens placed 7:31 |
| engaged | 5 | 4:48 | 2:49 | mirror 0:08, star 0:47, 6x6 0:49, 7x7 2:49, free prism 2:49, prism placed 2:49, 8x8 5:00, lens placed 7:11 |
| expert | 1 | 5:01 | 4:30 | mirror 0:08, star 0:46, 6x6 0:46, 7x7 2:39, free prism 2:39, prism placed 2:40, 8x8 4:29, lens placed 5:30 |
| expert | 2 | 5:04 | 4:50 | mirror 0:08, star 0:46, 6x6 0:47, 7x7 2:31, free prism 2:31, prism placed 2:32, 8x8 3:53, lens placed 5:10 |
| expert | 3 | 5:27 | 4:39 | mirror 0:08, star 0:46, 6x6 0:47, 7x7 2:29, free prism 2:29, prism placed 2:29, 8x8 4:02, lens placed 5:21 |
| expert | 4 | 5:33 | 5:01 | mirror 0:08, star 0:46, 6x6 0:47, 7x7 2:22, free prism 2:22, prism placed 2:24, 8x8 3:32, lens placed 4:59 |
| expert | 5 | 4:59 | 3:49 | mirror 0:08, star 0:46, 6x6 0:47, 7x7 2:40, free prism 2:40, prism placed 2:40, 8x8 4:38, lens placed 6:11 |

| Bot | Middle seed before | Middle seed after | Worst seed before | Worst seed after |
|---|---|---|---|---|
| casual | 5:07 | 3:19 | 7:56 | 4:04 |
| engaged | 4:35 | 2:48 | 4:48 | 2:53 |
| expert | 5:04 | 4:39 | 5:33 | 5:01 |

- **Casual:** the D28 targets are met. 7x7 comes at 3:16 to 4:29 (average 3:57) and the prism is placed within seconds of it. The three-minute rule is met on the middle seed only with tolerance (3:19) and missed on the worst (4:04).
- **Engaged:** every one of the five seeds is inside three minutes. With eight seeds, six were inside 3:20 and the worst was 4:10.
- **Expert:** not fixed. The expert has the 8x8 yard and the lens by minute 5 to 6 and then nothing new until 9x9 at about minute 15.

Why it cannot be better with what the rules have today: after the first minute there are three new things before 9x9, and nine minutes to cover. I also tried other prices for 7x7, 8x8 and the lens (24 combinations, eight seeds each). The casual bot's middle value stayed between 3:06 and 3:39 and the worst seed between 3:50 and 4:45, whatever I chose. The bots decide when to expand mostly by whether it pays back, not by the price alone, and the casual bot buys its first lens late because its weak layout search does not see what a lens is worth. So I kept the plain rules (3, 4 and 3 upgrades) and did not tune them to the second.

### What the refit cost
- The 8x8 yard now comes at about minute 7 for the casual bot (was 22), 5 for the engaged one (was 16) and 4 for the expert (was 12). 9x9 was not moved by a rule; in these runs it comes about 5 minutes earlier for all three, which is within the noise described above. So the stretch with nothing new after the first lens is long: about minute 11 to 35 for the casual bot, 8 to 22 for the engaged one, 5 to 15 for the expert.
- In the day-by-day run (`days.luau casual 15 2 7`) the casual bot ends day 7 with 10 Sunrises and 1,032 Rays (1,190 before the tunnel price was put back); before the refit it was 8 and 365. That curve was already broken and is to be replaced by the Sunrise ladder (D30). The first Sunrise still arrives at the start of day 2.
- The second and third lens are far cheaper than before (750K and 7.5M, were 15M and 150M), because the ladder starts from a cheaper first lens.
- The refit moved tunnel pairs to 330K, because their rule followed an upgrade price that the fit lowered. Tunnels belong to the time after the first Sunrise, which D29 leaves untuned, so after review the rule in `tools/lab/Derive.luau` became a fixed 360K, the price before the refit. The first ten minutes do not change (checked with `curve.luau`).

### What the pacing spec asserts now
`tests/specs/Pacing.spec.luau`, on every run of `tools/verify.sh`:
- The casual bot (seed 1) catches the scripted star within the first minute, reaches 6x6 within 2 minutes, 7x7 between 2:30 and 4:30, has its free prism placed by 6:30, reaches 8x8 within 10 minutes and places a lens within 15.
- For the casual and the engaged bot, over seeds 1 to 5, the longest stretch with nothing new in the first 10 minutes is at most 3:30 on the middle seed (three minutes plus a tolerance of 30 seconds) and at most 4:30 on the worst seed. Today's values: casual 3:19 and 4:04, engaged 2:48 and 2:53. The casual bot passes the first bound by 11 seconds, so a small change to the bot can trip it.
- Every expansion, prism, lens and tunnel price in Balance equals what `tools/lab/Derive.luau` works out from the upgrade prices.
- The older guards (something to buy soon, an Aurora but not a permanent one, stars not dominating, no Sunrise in the first half hour, the first night away) are unchanged and still pass.

### Reproduce
```
lune run tools/lab/curve.luau --seeds=1            # the seed 1 tables above (about 25 s)
lune run tools/lab/curve.luau --seeds=5            # the five-seed tables (about 2 minutes)
lune run tools/lab/fit.luau 8 8                    # the refit (about 4 minutes)
lune run tools/lab/tables.luau                     # the tables in Economy and Balance
lune run tools/lab/days.luau casual 15 2 7         # the day-by-day run
```

### What I could not verify
- Anything in Roblox. These are Lune runs of the pure rules.
- Anything about people. Whether a real player reaches 7x7 in three to four minutes, places the prism at once, or cares about an 8x8 yard at minute 7 is unknown until the Yard Toy is played and its replays are run through these tools (D33).
- Whether the middle of the run changed. See "How jumpy the simulator is".
- Whether the casual bot's late first lens is how a person behaves. I think a person buys the first lens sooner than this bot does, which would shorten the casual player's last stretch, but that is a guess.
