---
tags: [glowyard, design, balance]
status: v0.3 — fitted by simulation on 2026-12-14, not yet play-tested
updated: 2026-12-15
---
# Economy and Balance

Every number here lives in `Shared/Config/Balance`, so tuning is a data change. The tables below are printed from that file by `tools/lab/tables.luau`; do not edit them by hand. How the numbers were arrived at, and what the simulated players do with them, is in [[Economy Simulation]]. Part of [[Game Design Document]]; rules in [[Beam Rules]].

## Known problems and what changes
Everything below this section describes Balance as it stands today. On 2026-12-15 a retention critique ran my own simulator and found four problems ([[Plan Critiques (Dec 2026)]]). I re-ran the tools the same day and the figures here are from those runs. The bots are not people and each run uses one seed, so exact minutes and days will move. But these results follow from the formulas, not from how the bots play.

### 1. Minutes 2 to 10 have nothing new in them
Casual bot, `tools/lab/log.luau`:

| Milestone | Time today |
|---|---|
| Expand to 6x6 | 1:19 |
| Expand to 7x7 | 7:26 |
| First prism | 19:12 |

Between 1:19 and 7:26 the player only adds crystals, mirrors and tiers to the same 6x6 yard. The step from the first expansion to the second is 250 to 26K Glow, a jump of about 104 times. The prism, the first piece that changes how a player routes the beam, arrives after a median Roblox session has ended.

### 2. The Lantern swamps play
- A five-minute session followed by five hours away returns to 300 minutes of income. A night away returns to 480 minutes.
- A star is worth 20 seconds of income. A night is 28,800 seconds.
- One return takes the casual bot from a 7x7 yard at tier 7 to a 9x9 yard at tier 10 in a single sitting. That is well over a hundred single upgrade taps.
- So the "something to buy every 8-13 seconds" pacing in the table below only exists in the first session.

### 3. Far too many Sunrises and Rays by day 7
Casual bot, two 15-minute sessions a day, `tools/lab/days.luau casual 15 2 7`, at the end of each day:

| Day | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
|---|---|---|---|---|---|---|---|
| Sunrises | 0 | 1 | 2 | 4 | 5 | 6 | 8 |
| Rays | 0 | 5 | 33 | 68 | 93 | 153 | 365 |

- 365 Rays is a permanent x37.5 on income. By day 7 the bot returns to Lanterns of about 20T Glow against a threshold of 20B.
- The engaged bot (one 30-minute session a day) has the largest yard, 11x11, at tier 15 on day 5 after 150 minutes of play, and 209 Rays on day 6.
- A casual player in four 5-minute sessions a day gets a first Sunrise after 20-25 minutes of play, worth 15 Rays instead of the designed 5. The overnight Lantern (about 180B) overshoots the 20B threshold ninefold, and the square-root formula pays for the overshoot.
- Run 2 takes the same three sessions as run 1. After that, runs collapse to one per session. There is no hour 5 and no hour 20.

### 4. A Sunrise leaves an empty Lantern
A Sunrise clears every piece and leaves 3 mirrors and 1 crystal in the bag. Until the player rebuilds, the yard earns almost nothing, and so does the Lantern.
- The engaged bot ended day 3 just after a Sunrise at 2.77K Glow/s and came back to 79.85M. The two nights before it came back to 27.2B and 15.25B.
- The casual bot ended day 4 just after a Sunrise at 66 Glow/s and came back to 1.9M.

That is an upgrade that pays worse than not taking it.

### What changes, and when
| When | Change | Decision |
|---|---|---|
| Now, before the Yard Toy is built | New targets for the first ten minutes: the casual persona reaches 7x7 by about minute 3-4 and places a first prism by about minute 5-6. The first prism is a free goal reward ("Grow to 7x7: unlocks Prisms"). The pacing spec asserts that in the first 10 minutes no stretch longer than about 3 minutes passes without a new thing. | D28 |
| Stage 2 - Thin public build | Sunrise becomes a ladder: the threshold rises with each Sunrise; Rays per Sunrise cannot snowball from an overnight overshoot (a cap or a flatter formula); the first run tops out around 9x9 and tier 12; each of the first five or six Sunrises unlocks one named thing (tunnels, 10x10, a trait family, 11x11, tiers 13-16). Targets: run 2 takes at most 60-70% of the time of run 1, and an engaged player does not reach full content before about day 14-21. | D30 |
| Stage 2 | After a Sunrise the Lantern must not come back empty: either an "afterglow" floor or Sunrise only offered at the start of a session. Not decided yet; the simulator decides. | D30 |
| Stage 2 | "Upgrade all I can afford" as one action in the game rules. | D31 |
| Stage 2 | The Beacon counts active players, and the Aurora uptime check is re-run. | D38 |
| Not until people have played | Everything else. No new personas, wall tables or big-spender runs. | D29 |

The method does not change: targets go in, the fit produces the costs, and nobody edits a cost by hand (D16). The Lantern stays at 100% for 8 hours. It is the reason to come back on day 2; the curve around it is what gets fixed.

The ladder is fitted from recorded playtests (D33), not from the three invented players. Two misses in the table below are known and deliberately left alone until then: the casual player's first Sunrise in one sitting takes about 125 minutes against a 60-90 target, and late waits reach 6-8 minutes.

### Which tables get regenerated
- **After the D28 refit, before the Toy is built:** the pacing table, with new rows for 7x7 and the first prism, and the three tables printed by `tools/lab/tables.luau` (crystal tiers, pieces, yard sizes). Expansion and piece prices are derived from the upgrade curve, so I cannot say in advance which rows move. The Prism row changes in any case: the first one stops being a purchase. The runs printed in [[Economy Simulation]] will no longer match after the refit and need re-running then.
- **In Stage 2, once the ladder is fitted:** the Sunrise section, the Beacon and Aurora section, the first-Sunrise rows of the pacing table, and the upper rows of the tier and yard-size tables (10x10, 11x11 and tiers 13-16 become ladder unlocks).
- **Not before people have played:** the multiplier stack, stars and the Atlas.

One row below is already out of date. "First star: lands at about 1:19" is the bot's ordinary random star. In the game the first star is scripted near 45 s and waits until it is caught (D27). The bot's first star has to match that script when the D28 refit is run; until then the row shows the old behaviour.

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
- Stars supply 16% of all Glow for the casual player, 26% for the engaged one, 33% for the expert. In the first draft (60 s per catch, x3 charged, up to +100% streak) they supplied 73%.

## Beacon and Aurora
- As built today, the Beacon fills at **10 charges per player present**. In Stage 2 that becomes 10 charges per player who caught a star in the last few minutes, with a minimum of 1, and a new player's catches count double until their first Aurora (D38). The Aurora lasts 180 s; charges earned during an Aurora count toward the next.
- Playing alone, the Aurora is up 13% of the time for the casual player, 35% for the engaged one, 45% for the expert. With 6 charges it was up 57-78% of the time and stopped being an event. This check is re-run when D38 is built.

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
