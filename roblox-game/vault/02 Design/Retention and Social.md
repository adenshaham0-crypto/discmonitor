---
tags: [glowyard, design, retention]
status: v0.2
updated: 2026-12-15
---
# Retention and Social

Roblox's Home recommendations rank a game on how its players behave over three windows: day 1, days 2-7 and days 8-28 ([[Market Landscape (Dec 2026)]]). Each window needs its own reason to play. Part of [[Game Design Document]].

> [!note] Changed on 2026-12-15
> This note was a list of hooks. The research and a retention critique showed where the list did not hold up: the first minute existed only on paper, minutes 2 to 10 had nothing new in them, the return visit swamped everything played live, and most of the day 2-7 hooks needed features that are now cut from launch. The decisions are D27 to D31, D38 to D41 and D47 in [[Decisions]], and D54 for the points those left open; the evidence is in [[Plan Critiques (Dec 2026)]] and [[Replan (Dec 2026)]].
>
> Nothing here has run in Roblox and no person has played it. Every time below comes from my simulator or is a target.

## How I measure it
I use Roblox's own definitions, as it described its Recommended-for-You signals in June 2026 (D47; source: [Recommended for you algorithm Q&A (Jun 2026)](https://www.youtube.com/watch?v=B3R1ybI3yzs)).

| Signal | What Roblox counts |
|---|---|
| Play-through rate | Roughly, how many of the people shown the game go on to play it. My sources name the signal but do not give Roblox's exact formula. |
| First-play bounce | Left within 60 s, and left within 61-180 s. |
| Play days | Distinct days played, in three windows: day 1, days 2-7, days 8-28. |
| Playtime | Minutes played in the same three windows, capped at 60 minutes per player per day. |

- Play days rank above playtime. So the **north star is distinct days played within 28 days**, not session length.
- Only players who arrive from Home recommendations count toward ranking. Friends, testers, direct links and players bought with ads do not. Tester retention is never read as "the number", and telemetry tags where each player came from.
- There is no quarantine or penalty for a weak start. That is why the thin public build ships early.
- No paid ads before day-1 retention and first-session length are measured. Ads buy players to learn from; they do not train the algorithm.

The numbers the Stage 2 gate looks at, after a few hundred new players and at least 72 hours of data: first-play bounce, 5-minute survival (the one lead number for week one), day-1 retention, the share reaching the first expansion, the share of returners who collect a Lantern, the share reaching Sunrise by day 3, and the share of returning-day sessions that reach 10 minutes. Day-1 retention at or above the platform median of about 10% means keep investing; my target is 15-20%. For each of the others the pass mark is the benchmark line Roblox shows on that chart of the Home Recommendations dashboard, where one exists. They become numbers in [[Roadmap]] once the first 72 hours of data show what the dashboard offers (D54 item 8). I have not seen that dashboard yet.

## The first minute
The first minute is built into Stage 1 - Yard Toy. It is not a polish pass for later (D27).

| Time | What the player meets |
|---|---|
| 0-10 s | A ghost mirror on one tile of the beam. One tap, the beam turns into the crystal, Glow starts. No text. |
| at 10 Glow | The Crystal button appears. Until then the tray shows only Mirror. |
| near 45 s | The first star. It is scripted: a fixed time, a fixed tile, and it waits until it is caught. Today it pays exactly the cost of the first expansion. |
| next | Expand is the third button to appear. Prism and Lens stay hidden until they are unlocked. |
| inside 2 minutes | The crossing lesson: a ghost piece that lights one crystal from two directions. |

Written out second by second, this is the first-minute beat table. It is the acceptance test for Toy chunk 5, and later it gives the onboarding funnel its steps and their timing (D54 item 31). The full table is in [[Yard Toy Contract]].

- **The first star is scripted near 45 s.** The notes used to disagree. This note said "inside 60 s", the design document said 45-60 s, and the simulator used an ordinary random star that landed at about 1:19 and that the casual bot caught half the time, although the first expansion depended on it. D27 settles it, and the simulator's first star is made to match the script when the costs are refitted for D28 (D54 item 25).
- **Stall hints.** If a player stops, a hint points at the next move. A hint is a highlight or a ghost piece, never text. Glim, the mascot, says nothing in the Toy (D54 item 23). The delays are new Balance keys, added in Toy chunk 5 (D54 item 26). In the public build they are read from a config flag, so they can be tuned without a new version (D32).
- **The crossing lesson.** A crystal lit from two directions pays twice. That rule is what makes this a puzzle and not a snake, and nothing taught it before. The old line "Longer beam = more Glow" is dropped because it taught the weaker idea, and it was text.
- **The beam explains itself.** Strength is drawn as brightness or width, the end of the beam has a marker, an unlit crystal has a "waiting" look, and a crossed crystal looks different from a lit one. Detail in [[World and Visual Language]].

The test is five people on phones, sound off, no help, while the owner watches silently. The pass marks are in [[Roadmap]] under Stage 1. Five people find large problems; they are not statistics.

## Minutes 2 to 10
This is where the old plan had a hole (D28).

- **Before the refit (D28):** the casual bot expanded to 6x6 at 1:19, then got nothing new until 7x7 at 7:26, and placed its first prism at 19:12 (checked 2026-12-15 with `tools/lab/log.luau`). **After the refit (2026-12-15, seed 1):** 6x6 at 0:57, 7x7 with the free prism at 3:18, prism placed at 3:26, 8x8 at 6:25 ([[Economy and Balance]]). The rest of this point describes the state before the refit. Between 1:19 and 7:26 the player only adds crystals, mirrors and tiers to the same yard. That stretch contains the 5-minute mark, and the prism arrives after a median Roblox session (about 9.8 minutes) has ended.
- **Target:** the casual persona reaches 7x7 by about minute 3-4 and places a first prism by about minute 5-6.
- **The first prism is free.** It is a goal reward: "Grow to 7x7: unlocks Prisms". The prism is the first piece that changes how a player thinks about the route.
- **The guard:** the pacing spec asserts that in the first 10 minutes no stretch longer than about 3 minutes passes without a new thing. A new thing is one of four: a yard expansion; the first placement of a new kind of piece; the first star caught; or a goal reward that unlocks something. A new crystal tier does not count (D54 item 24).

The targets change before the Toy is built and the costs are refitted to them. These targets follow from the cost formulas, not from how well the bots imitate people, so they do not need to wait for human play. The numbers that move are in [[Economy and Balance]].

## The rest of day 1
- **The goal chip** always shows the next short goal, with the long goal under it. See "Goals in three layers".
- **Stars** land every 50-80 seconds after the scripted first one and keep hands busy in an otherwise idle economy. In the Toy the star is spawned locally and there is no Beacon.
- **The Beacon and the Aurora** arrive in Stage 2, and the Beacon counts active players (D38):
  - Charge needed = 10 x the number of players who caught a star in the last few minutes, with a minimum of 1. It used to be 10 x the players present, so idle players raised the bar without filling it.
  - A new player's catches count double until their first Aurora. The aim is a first Aurora around minute 5-6. In the simulator today a casual player alone waits about 14 minutes, which is after a median session has ended.
  - The Aurora uptime check from D19 is re-run when this is built, so the Aurora stays an event. "The last few minutes" starts at 3 minutes, the length of an Aurora, and is tuned in Stage 2 (D54 item 9).

Launch servers will be nearly empty, so nothing in the first session needs another player. The Beacon bar is the only shared thing a new player meets.

## The return visit is the main session
The simulator says it plainly: time away is worth far more than time played. A player who leaves for five hours comes back to 300 minutes of income, and after a night to 480. The live session is where that pile is spent. So I design the return visit as the main session, and the first one as its introduction (D30, D31, D41).

What the day-2 session is meant to be, in order:
1. **Collect the Lantern.** 8 hours of full income, free. The return screen leads with what the pile buys, not only a number, and says "Sunrise ready" when it is. The one offer a player may see that session is on this screen ([[Monetization]], D35).
2. **Spend it with "upgrade all I can afford".** A Lantern return funds over a hundred single upgrades, which nobody wants to tap one by one. It becomes one action in the game rules in Stage 2 (D31).
3. **Take the Sunrise and rebuild.** A new yard is a new puzzle.
4. **Catch stars to an Aurora.**

That session should reach **10 minutes** without anyone being asked to wait. The share of returning-day sessions that do is a headline number (D41), because Creator Rewards pay only for days with 10 minutes or more ([[Monetization]], D53), and a natural check-in on an idle game is 2-3 minutes. No reward is ever gated behind a 10-minute timer.

One trap has to go. A Sunrise clears the yard, so a player who takes it and leaves comes back to an empty Lantern. In the simulator the engaged bot ended a day just after a Sunrise and returned to 79.85M Glow, against 15-27B on the nights before. That is an upgrade that pays worse. D30 requires a fix, one of two: an "afterglow" floor (the first Lantern after a Sunrise pays at least a small share of the old yard's rate), or offering Sunrise only at the start of a session. Which one is not decided yet; the simulator decides. This is left open on purpose (D54 item 10).

## The Sunrise ladder
Sunrise was one fixed threshold (20B Glow) with a square-root formula for Rays. With the Lantern in the loop that breaks: in my simulator the casual player, two 15-minute sessions a day, has 8 Sunrises and 365 Rays by day 7, and the engaged player has the largest yard at tier 15 on day 5 after 150 minutes of play. There was no hour 5 and no hour 20.

Sunrise becomes a staged ladder (D30):
- The threshold rises with each Sunrise.
- Rays per Sunrise cannot snowball from an overnight overshoot. Either a cap or a flatter formula.
- The first run tops out around a 9x9 yard and tier 12.
- Each of the first five or six Sunrises unlocks **one named thing, shown in advance**: tunnels, the 10x10 yard, a trait family, the 11x11 yard, tiers 13-16.
- Yard traits are one of those later rungs. The first Sunrise offers three plain yards that differ in rock and geode layout only (D54 item 5).

Targets: run 2 takes at most 60-70% of the time run 1 took, and an engaged player does not reach full content before about day 14-21.

The ladder is built and fitted during Stage 2, using recorded playtests to recalibrate the bots first (D33). It is the one exception to the freeze on economy work (D29). The thresholds, the Rays formula and the order of the unlocks are not fitted yet.

The retention critique also asked for a ceiling on unbroken waits in one long sitting. That is simulator work, frozen by D29. It is looked at again after the ladder is fitted (D54 item 28).

## Goals in three layers
The plan was 40 milestones in a row. They would be used up inside the first run, which ends on the morning of day 2, and after that the chip could only repeat the Sunrise goal. Goals now come in three visible layers (D39):

| Layer | Where it shows | What it holds |
|---|---|---|
| Short | The chip | The next thing to do. Goals are checked as states ("have 5 crystals lit"), so one already met completes at once. The text names the unlock ("Grow to 7x7: unlocks Prisms"). |
| Mid | "This week" | The Sunrise ladder and the nearest Atlas page. |
| Long | Under the chip | The next Sunrise. |

- Each run after the first gets a short regenerated track from the chosen yard.
- Each new piece gets one use-it-once goal.
- Chip text has a length limit, checked by a unit test (D45).
- The Toy has 6-8 goals on the chip. The public build has about 20, in the three layers.
- The launch Atlas is 12-16 species on one page (D40). The page is part of the Stage 2 build and is revealed at the first lit geode, so the mid layer has a page to point at (D54 item 4).

The 28-day calendar is cut from launch. Its gifts were 5 to 60 minutes of base rate, about 1% of one night's Lantern.

## Days 2-7 and 8-28 at launch
I should be honest about how thin this is. At launch the reasons to come back are:
- **The Lantern**, every day.
- **The Sunrise ladder:** a new yard, chosen from three shown in advance, and one named unlock per step. An engaged player should not run out of it before about day 14-21.
- **The Atlas:** 12-16 species, a geode that is almost awake.
- **Content as data:** new pieces, yard traits, goals and species are table rows, so an update should rarely need new code.

The features that pose a fresh puzzle each day are not in the launch build. That is a known risk: the judges called Daily Beam the best day-2 hook. The answer is the order of updates below.

## Cut from launch, and what comes first
Deferred to updates after launch (D40). Each is listed in [[Idea Backlog]] with the window it would serve.

- Atlas beyond 12-16 species
- Daily Beam and Today's modifier
- "Lantern full" notification opt-in
- Invite button
- Hint, unless the Toy playtest shows stalls; then it moves into Stage 2
- Meteor Showers, constellations, Spark Posts, friend bonus, plaza boards, Longest Beam, the calendar
- Rewarded video hook. It is not in the launch build; it is built when monthly visitors approach 2,000 (D54 item 27).
- Added by D54: the plaza, bridges and walk mode (item 3); the dawn sweep and the Photo button (item 22); the cosmetics ladder beyond the Starter Kit's palette choice (item 29).

In Stage 3 - Data-chosen updates the weakest measured window picks the next build, one or two weeks each. **The default first update is Daily Beam and Today's modifier**, unless the data points elsewhere.

## Social, without chat
Chat is age-gated on Roblox now, so nothing here depends on it.
- Your route is the brag: every yard is a unique glowing pattern.
- The Beacon is shared: catches by active players fill the same bar and the Aurora pays everyone.
- Light the Beacon purchases are announced by display name and help everybody.
- Paid private servers let friends share one Beacon (D42).
- No custom messaging, no typed text, no links.

Spark Posts, the friend bonus, the Invite button and the plaza boards are the visible social layer, and all of them are deferred. They need a server population a new game does not have. The public build has eight plots per server with a minimal ring and no plaza features. The avatar spawns at its own yard, and nothing is built for walking around; the plaza, the bridges and walk mode come after launch (D54 item 3).

Two things from the earlier plan are now placed (D54 item 22):
- **The light column above each yard is in Stage 2.** It is the cheap ambient sign that other people are there.
- **The dawn sweep and the Photo button go to the backlog for updates after launch.** The dawn sweep gave everyone a short +10% when someone took a Sunrise.

## What is deliberately absent
Streak resets, expiring rewards, countdown offers, stealing, raiding, trading, any reward gated behind a timer, and anything that punishes being late.
