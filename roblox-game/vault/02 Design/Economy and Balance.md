---
tags: [glowyard, design, balance]
status: v0.4. Refitted by simulation on 2026-12-15 for the first ten minutes (D28). Not yet run in Roblox, not yet played by a person
updated: 2026-12-15
---
# Economy and Balance

Every number here lives in `Shared/Config/Balance`, so tuning is a data change. The tables below are printed from that file by `tools/lab/tables.luau`; do not edit them by hand. How the numbers were arrived at, and what the simulated players do with them, is in [[Economy Simulation]]. Part of [[Game Design Document]]; rules in [[Beam Rules]].

## Known problems and what changes
Everything below this section describes Balance as it stands today. On 2026-12-15 a retention critique ran my own simulator and found four problems ([[Plan Critiques (Dec 2026)]]). The same day I fixed most of the first one (D28). The other three are untouched and wait for Stage 2.

How to read the figures: the bots are not people, and one seed is one story. Where I give "seed 1" it is the single run the older notes quote. Where I give "five seeds" it is the same bot played five times with different luck, which is the steadier figure. All of it comes from `tools/lab`; none of it has run in Roblox and nobody has played it.

### 1. Minutes 2 to 10 had nothing new in them (mostly fixed on 2026-12-15, D28)
Casual bot, `tools/lab/curve.luau`:

| Milestone | Before, seed 1 | After, seed 1 | Before, five seeds | After, five seeds |
|---|---|---|---|---|
| First star caught | 3:09 | 0:49 | 1:52 | 0:49 |
| Expand to 6x6 | 1:19 | 0:57 | 1:25 | 1:25 |
| Expand to 7x7 | 7:26 | 3:18 | 7:28 | 3:57 |
| First prism placed | 25:46 (bought at 19:12) | 3:26 | 21:27 | 3:58 |
| Expand to 8x8 | 22:48 | 6:25 | 21:55 | 7:02 |
| First lens placed | 25:46 | 11:19 | 24:50 | 11:18 |
| Longest stretch with nothing new, first 10 minutes | 4:17 | 3:35 | 5:07 (4:06 to 7:56) | 3:19 (2:58 to 4:04) |

"Nothing new" uses the definition of D54 item 24. A new thing is a yard expansion, the first placement of a new kind of piece, the first star caught, or a reward that unlocks something. A new crystal tier does not count.

What I changed:
- **The first prism is free.** Growing the yard to 7x7 puts one prism in the bag ("Grow to 7x7: unlocks Prisms"). It happens in every run, because a Sunrise starts the yard small again. The second prism is the first one with a price.
- **7x7 costs 3.6K instead of 26K**, and **8x8 costs 22K instead of 2M**. The first lens costs 75K instead of 1.5M, so it follows the 8x8 yard by a few minutes.
- **The first five upgrade prices are 8 to 29% lower** (250, 1.2K, 5.5K, 25K, 110K instead of 350, 1.5K, 6.5K, 27.5K, 120K). The fit did this to keep the tiers on their target minutes now that the player also pays for two expansions early. The prices to reach tiers 7 and 8 did not change, the prices to reach tiers 9 to 11 rose by 3 to 6%, and the prices from tier 12 up were not touched (D29).
- **The simulator's first star follows the script.** It lands at 45 s and waits, so every bot that catches stars at all catches it a few seconds later. Before, it was an ordinary random star, and the casual bot's first catch on seed 1 came at 3:09.

Nobody typed a price by hand. I changed the rules that derive expansion and piece prices from the upgrade prices (`tools/lab/Derive.luau`), ran the fit, and pasted what it printed (D16). A spec now fails if Balance and those rules disagree.

What this does for the other two bots, longest stretch with nothing new in the first 10 minutes:

| Bot | Before, seed 1 | After, seed 1 | Before, five seeds | After, five seeds |
|---|---|---|---|---|
| Engaged | 4:34 | 2:53 | 4:35 (4:13 to 4:48) | 2:48 (2:29 to 2:53) |
| Expert | 5:01 | 4:30 | 5:04 (4:59 to 5:33) | 4:39 (3:49 to 5:01) |

What is not fixed, and I want it read as a gap, not as done:
- **The three-minute rule holds in the middle case, not every time.** For the casual bot the middle seed of five is 3:19 and the worst is 4:04. With eight seeds, five were inside 3:20 and the worst was 4:04. The reason is arithmetic. After the first minute the rules have three new things to give before the 9x9 yard: 7x7 with its prism, 8x8, and the first lens. They have nine minutes to cover. That only works when they land at about minutes 4, 7 and 10, so any player a little faster or slower gets one stretch over three minutes. The pacing spec asserts what is true: 3:30 for the middle seed (three minutes plus 30 s of tolerance) and 4:30 for the worst seed.
- **A fast player runs out early.** The expert bot has all three by about minute 5:30 and then sees nothing new until the 9x9 yard at about minute 15. Cheaper or dearer prices cannot fix that. It needs more kinds of new thing. The goals of Stage 2 (D39) could supply them; that is my suggestion, not a decision.
- **Part of the hole moved later.** To meet the rule I pulled the 8x8 yard from about minute 22 to about minute 7 for the casual bot (16 to 5 for the engaged one, 12 to 4 for the expert). I did not touch 9x9 and above. So after the first lens there is now nothing new until 9x9: about minute 11 to 35 for the casual bot, 8 to 22 for the engaged one. Before, the casual bot's two longest such stretches were about 14 and 16 minutes; now there is one of about 24. The price step from 8x8 to 9x9 is 22K to 39M. I judged this the lesser harm, because most first sessions end before minute 10 and the Sunrise ladder (D30) rebuilds everything after it. The lead may judge otherwise. Undoing it is one line in `tools/lab/Derive.luau` and a refit.
- **The middle of the run may be a little faster, with slightly longer waits. I cannot tell this from noise.** In the five-seed averages the engaged bot has half of its crystals at tier 9 at 30:42 instead of 37:12 (target 32), and between minutes 20 and 60 the longest wait in a ten-minute window is up to about 50 s longer (minutes 30 to 40: 102 s before, 155 s after). For the casual bot the waits grew between minutes 20 and 40 and shrank after that. But this simulator is jumpy late in a run: when I changed one early price by 5% as a check, the eight-seed average for tier 10 moved from minute 39 to minute 48. So differences of this size after about minute 20 are not evidence either way. The time to the first Sunrise barely moved: 111 to 104 minutes for the casual bot, 62 to 64 for the engaged one, 43 to 44 for the expert.
- **The bots are slow to expand.** They buy a bigger yard only when it pays back as well as an upgrade. A person who sees "Grow to 7x7: unlocks Prisms" may well buy it the moment they can afford it. If so, real players get everything earlier than these tables say and the empty stretch at the end of the first ten minutes is longer. Only play data can tell (D33).

### 2. The Lantern swamps play
- A five-minute session followed by five hours away returns to 300 minutes of income. A night away returns to 480 minutes.
- A star is worth 20 seconds of income. A night is 28,800 seconds.
- One return takes the casual bot from an 8x8 yard at tier 7 to a 9x9 yard at tier 11 in a single sitting. That is well over a hundred single upgrade taps.
- So the "something to buy every few seconds" pacing in the table below only exists in the first session.

### 3. Far too many Sunrises and Rays by day 7
Casual bot, two 15-minute sessions a day, `tools/lab/days.luau casual 15 2 7`, at the end of each day:

| Day | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
|---|---|---|---|---|---|---|---|
| Sunrises, before the D28 refit | 0 | 1 | 2 | 4 | 5 | 6 | 8 |
| Rays, before | 0 | 5 | 33 | 68 | 93 | 153 | 365 |
| Sunrises, after | 0 | 1 | 2 | 4 | 6 | 8 | 10 |
| Rays, after | 0 | 6 | 21 | 114 | 241 | 746 | 1,032 |

- The refit did not cause this problem and did not fix it. In this one run it comes out worse: 1,032 Rays is a permanent x104 on income. (Figures after the tunnel price was put back to 360K; with 330K it was 1,190.) The curve snowballs, so one earlier Sunrise compounds, and each rebuild is a little quicker now (a free prism, cheaper 7x7 and 8x8). I did not tune anything after the first Sunrise (D29).
- The engaged bot (one 30-minute session a day) has 217 Rays on day 6 (383 with the 330K tunnel). Before the refit it had 209.
- A casual player in four 5-minute sessions a day gets a first Sunrise at the start of day 2, after 20 minutes of play, worth 20 Rays instead of the designed 5. The overnight Lantern (about 310B) overshoots the 20B threshold fifteen times, and the square-root formula pays for the overshoot.
- Run 1 takes three sessions and run 2 takes two. After that, runs collapse to one per session or faster. There is no hour 5 and no hour 20.

### 4. A Sunrise leaves an empty Lantern
A Sunrise clears every piece and leaves 3 mirrors and 1 crystal in the bag. Until the player rebuilds, the yard earns almost nothing, and so does the Lantern.
- The casual bot in four 5-minute sessions ended day 2 just after a Sunrise at 13.5K Glow/s and came back to 390M. The night before, it came back to 308B.
- The engaged bot ended day 4 just after a Sunrise at 735K Glow/s and came back to 21B. The night before, it came back to 7.1T.

That is an upgrade that pays worse than not taking it.

### What changes, and when
| When | Change | Decision |
|---|---|---|
| Done on 2026-12-15 | New targets for the first ten minutes: the casual persona reaches 7x7 by about minute 3-4 and places a first prism by about minute 5-6. The first prism is a free reward ("Grow to 7x7: unlocks Prisms"). The pacing spec asserts that in the first 10 minutes no stretch longer than about 3 minutes passes without a new thing, with the tolerance and the gap described in problem 1. | D28 |
| Stage 2 - Thin public build | Sunrise becomes a ladder: the threshold rises with each Sunrise; Rays per Sunrise cannot snowball from an overnight overshoot (a cap or a flatter formula); the first run tops out around 9x9 and tier 12; each of the first five or six Sunrises unlocks one named thing (tunnels, 10x10, a trait family, 11x11, tiers 13-16). Targets: run 2 takes at most 60-70% of the time of run 1, and an engaged player does not reach full content before about day 14-21. | D30 |
| Stage 2 | After a Sunrise the Lantern must not come back empty: either an "afterglow" floor or Sunrise only offered at the start of a session. Not decided yet; the simulator decides. | D30 |
| Stage 2 | "Upgrade all I can afford" as one action in the game rules. | D31 |
| Stage 2 | The Beacon counts active players, and the Aurora uptime check is re-run. | D38 |
| Not until people have played | Everything else. No new personas, wall tables or big-spender runs. | D29 |

The method does not change: targets go in, the fit produces the costs, and nobody edits a cost by hand (D16). The Lantern stays at 100% for 8 hours. It is the reason to come back on day 2; the curve around it is what gets fixed.

The ladder is fitted from recorded playtests (D33), not from the three invented players. Two misses in the table below are known and deliberately left alone until then: the casual player's first Sunrise in one sitting takes about 105 minutes against a 60-90 target, and late waits reach 6-8 minutes.

### Which tables get regenerated
- **Done on 2026-12-15, with the D28 refit:** the pacing table, with new rows for 7x7, the first prism, 8x8, the first lens and the longest stretch with nothing new, and the three tables printed by `tools/lab/tables.luau` (crystal tiers, pieces, yard sizes). The older runs printed in [[Economy Simulation]] no longer match Balance. They are kept as a record, and the same note has a dated section with the runs before and after.
- **In Stage 2, once the ladder is fitted:** the Sunrise section, the Beacon and Aurora section, the first-Sunrise rows of the pacing table, and the upper rows of the tier and yard-size tables (10x10, 11x11 and tiers 13-16 become ladder unlocks).
- **Not before people have played:** the multiplier stack, stars and the Atlas.

## Pacing targets and where the simulation lands
Simulated values are seed 1, as casual / engaged / expert. Where five seeds differ much from seed 1, the five-seed average follows in brackets.

| Moment | Target | Simulated (casual / engaged / expert) |
|---|---|---|
| First Glow | under 10 s | 8 s for all (the scripted first mirror) |
| First purchase | under 30 s | 18 s / 17 s / 13 s |
| First star caught | under 60 s | 49 s / 47 s / 46 s (scripted at 45 s, plus the bot's reaction time) |
| First expansion (6x6) | under 2 min | 0:57 / 0:49 / 0:46 (five seeds: 1:25 / 0:59 / 0:47) |
| Second expansion (7x7), with the free prism | casual: about minute 3-4 | 3:18 / 3:10 / 2:39 (five seeds: 3:57 / 3:04 / 2:32) |
| First prism placed | casual: by about minute 5-6 | 3:26 / 3:14 / 2:40 |
| Third expansion (8x8) | about three minutes after 7x7 | 6:25 / 5:36 / 4:29 (five seeds: 7:02 / 5:20 / 4:07) |
| First lens placed | about three minutes after 8x8 | 11:19 / 8:29 / 5:30 (casual: about 5 minutes after 8x8 on seed 1, 4:16 on five seeds; missed) |
| Longest stretch with nothing new, first 10 min | about 3 min | 3:35 / 2:53 / 4:30 (middle of five seeds: 3:19 / 2:48 / 4:39) |
| Wait between purchases, first 10 min | under 15 s on average | 6-10 s / 5-8 s |
| First Aurora, playing alone | 5-15 min | 9:33 / 8:29 / 6:30 |
| First Sunrise available, one sitting | 60-90 min | about 106 min / 64 min / 42 min (five seeds: 104 / 64 / 44) |
| First Sunrise, normal play with breaks | day 2 | day 2 for both casual (2 x 15 min a day) and engaged (30 min a day) |

The original targets "3 / 80 / 4,000 Glow per second at minute 1 / 5 / 15" came from the concept pitch and were dropped: what a player feels is how often they can buy something and how long until the next milestone, and those are what is now measured.

### Crystal tiers

| Tier | Glow/s | Upgrade to reach it |
|---|---|---|
| 1 | 1 | bought as tier 1 |
| 2 | 3 | 250 |
| 3 | 9 | 1.2K |
| 4 | 28 | 5.5K |
| 5 | 80 | 25K |
| 6 | 250 | 110K |
| 7 | 750 | 500K |
| 8 | 2.25K | 2.25M |
| 9 | 6.5K | 9.75M |
| 10 | 20K | 42.5M |
| 11 | 60K | 175M |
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
| Prism | 1 free with the 7x7 yard, then 600K | x8 | 7x7 yard |
| Lens | 75K | x10 | 8x8 yard |
| Tunnel pair | 360K | x20 | first Sunrise, 6x6 yard |

### Yard sizes

| Yard | Cost to grow to it | Mirrors | Crystals | Prisms | Lenses | Tunnel pairs |
|---|---|---|---|---|---|---|
| 5x5 | start | 8 | 6 | 0 | 0 | 0 |
| 6x6 | 250 | 9 | 9 | 0 | 0 | 1 |
| 7x7 | 3.6K | 10 | 12 | 1 | 0 | 1 |
| 8x8 | 22K | 11 | 16 | 2 | 1 | 1 |
| 9x9 | 39M | 12 | 20 | 3 | 2 | 2 |
| 10x10 | 3B | 13 | 25 | 4 | 2 | 2 |
| 11x11 | 56B | 14 | 30 | 4 | 3 | 2 |

- A geode is not a tier. Each lit geode pays **10% of the combined tier value of all lit crystals** per pass (see [[Beam Rules]]).
- The first prism is not bought. It arrives in the bag when the yard grows to 7x7, in every run. "Then 600K" is the second prism, which needs the 8x8 yard. That is about what the second prism cost before the free one (660K).
- Expansion, prism, lens and tunnel prices are not typed in. They are worked out from the upgrade prices by `tools/lab/Derive.luau`: 7x7 is three upgrades to tier 3, 8x8 is four upgrades to tier 4, 9x9, 10x10 and 11x11 are four upgrades to tier 9, 12 and 14, the first lens is three upgrades to tier 5.
- The second and third lens are much cheaper than before (750K and 7.5M instead of 15M and 150M), because the lens ladder starts from a first lens that is twenty times cheaper. By the time a second lens is allowed, at 9x9, it is small change either way.
- New crystals are bought at tier 1, which is cheap but takes many taps late in a run. "Upgrade all I can afford" becomes one action in the game rules in Stage 2 (D31).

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

**Base rate** means yard rate x Rays x Atlas. Star rewards and the Brightest Yard board use the base rate, so a temporary boost is never counted twice. That does not make the board purchase-proof, as I used to write here: Glow from a Time Skip counts toward the run, the run decides Rays, and Rays are part of base rate (D37, [[Monetization]]). Time away and Time Skips use the base rate plus the multipliers the player owns (pass, Plus), never the social ones.

Spark Posts and the friend bonus are deferred to updates after launch (D40). Their rows stay in the table because the values are still in Balance.

## Stars
- One lands every 50-80 s and waits 30 s. The first star ever is scripted instead: near 45 s, on a fixed tile, and it waits until it is caught (D27).
- A catch pays **20 s of base rate** (at least 25 Glow; the first star ever pays at least 250, which is exactly the first expansion).
- A charged catch (the tile is lit by the beam) pays double and gives 2 Beacon charges instead of 1.
- Streak: +5% per catch in a row, up to +50%. A missed star resets it.
- Stars supply 16% of all Glow for the casual player, 26% for the engaged one, 32% for the expert. In the first draft (60 s per catch, x3 charged, up to +100% streak) they supplied 73%.

## Beacon and Aurora
- As built today, the Beacon fills at **10 charges per player present**. In Stage 2 that becomes 10 charges per player who caught a star in the last few minutes, with a minimum of 1, and a new player's catches count double until their first Aurora (D38). The Aurora lasts 180 s; charges earned during an Aurora count toward the next.
- Playing alone, the Aurora is up 15% of the time for the casual player, 34% for the engaged one, 45% for the expert. With 6 charges it was up 57-78% of the time and stopped being an event. This check is re-run when D38 is built.

## Sunrise
This section is Sunrise as built today. It is replaced by the ladder in Stage 2 (D30); see "Known problems and what changes" above.
- Available once the run has earned **20B Glow**.
- `rays gained = floor(5 x sqrt(run Glow / 20B))`: 5 Rays (+50%) at the threshold, 10 at four times the threshold.
- Resets Glow, yard size, pieces and tiers. Keeps Rays, the Atlas and records. Tunnels unlock after the first.
- The three yards offered are fixed by the player's seed and the number of Sunrises so far, so they can be shown from the first minute of a run.

## Away earnings (Lantern)
- 100% of base rate (plus owned multipliers) for up to 8 hours, 24 with the Long Lantern pass.
- This is the largest single source of Glow for anyone who plays in short sessions: the first night away pays more than the whole first session. See the day-by-day table in [[Economy Simulation]].

## Atlas
- 48 species in 6 pages of 8. A geode's species is recorded after the geode has been lit for 10 minutes of play time in total. No purchase speeds it up. The launch build has 12-16 species; the rest are deferred (D40).
- Completing a page gives +5% Glow permanently.

## Calendar
Cut from launch (D39). The design was 28 days, cumulative, shown in full, with rewards in minutes of base rate (5, 10, 15, 20, 30, 45, 60, repeating with a free cosmetic every 7th day). Against a Lantern of 480 minutes those gifts are about 1% of a night. It was never built.
