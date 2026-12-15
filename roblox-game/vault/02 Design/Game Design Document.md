---
tags: [glowyard, design, gdd]
status: v0.2 — replanned 2026-12-15, numbers untuned
updated: 2026-12-15
---
# Game Design Document — Glowyard

> [!note] Status
> This is the design I am building. The game itself is unchanged; the plan around it changed on 2026-12-15 ([[Replan (Dec 2026)]], D23 to D54 in [[Decisions]]). It is now built in four stages with a gate after each, and a thing counts as done only when it has run inside real Roblox. Nothing has yet ([[Verified in Engine]]), and no person has played it.
>
> The rules are final enough to implement. Every number is fitted by simulation against invented players, not by people. Two sets of numbers are being refitted and are marked where they appear: the first ten minutes (D28, before Stage 1) and Sunrise (D30, during Stage 2). All other tuning is frozen until people have played (D29). Detail lives in the linked notes.

## 1. Identity
- **Pitch:** You get one beam of light. Bend it through everything.
- **Genre:** puzzle-incremental (a simulation core with a spatial strategy layer). 8 players per server. Mobile-first, keyboard and mouse first-class.
- **Fiction:** the sky over the Glass Sea has gone dark. Each player is a Keeper with a small yard floating on the black water and one Sunseed, a caged spark that fires a single beam. Crystals glow only while the beam touches them, and glowing crystals make **Glow**, the only currency. In the middle of the sea stands the dead Beacon. Stars still fall; catch enough and the Beacon lights, and the Aurora returns for everyone.
- **Tone:** calm, bright, toy-like. No enemies, no combat, no loss. Target content rating: Minimal.
- **Mascot:** Glim, a small spark sprite that hovers by your Sunseed and gives one-line hints. Glim says nothing in the Toy: hints there are highlights and ghost pieces, not text. Whether Glim returns is decided in Stage 2, with the art pass (D54 item 23).

## 2. Who it is for
A new Roblox game is shown only to age-checked 16+ players until the owner completes the steps in [[Publishing Checklist]] and [[Owner Track]]. That launch audience suits an optimisation game, and US 18+ spend pays out at a better rate. The first minute still has to work for a 10-year-old on a phone: one tap, one visible effect, no reading. Whether to apply for the under-16 audience is decided only after retention among 16+ players has been measured.

## 3. The first ten minutes

### The first 60 seconds
This script is part of Stage 1 - Yard Toy, not a polish pass for later (D27).

| Time | What happens |
|---|---|
| 0-5 s | You start in Yard View (camera above your 5x5 yard). The Sunseed's gold beam crosses the yard and hits nothing. One dull crystal sits off the beam, with a "waiting" look. One tile on the beam pulses with a ghost mirror. No text box. The tray shows one button: Mirror. |
| 5-10 s | Tap the tile. A mirror drops in, the beam snaps 90° into the crystal, the crystal turns neon, numbers float up and the Glow counter starts. |
| 10-25 s | At 10 Glow the Crystal button appears. Place a second crystal on the beam. |
| 25-45 s | You hold three mirrors. Tap a placed mirror to flip it. Snake the beam and watch Glow/s climb. Every edit shows its exact change (+2.4/s) and can be undone. |
| near 45 s | The first star falls. It is scripted: a fixed time, a fixed tile, and it does not expire until you catch it. Tap it: a burst and a lump of Glow, exactly enough to expand to 6x6. The Expand button appears. |
| inside 2 min | The crossing lesson: a ghost piece shows a move that lights one crystal from two directions. The crystal pays twice and looks different from a singly lit one. |

- The first yard is a fixed, hand-authored seed, so this script is deterministic and testable.
- Tray buttons are revealed one at a time: Mirror, then Crystal at 10 Glow, then Expand. Prism and Lens stay hidden until they are unlocked.
- If a player stalls, a hint points at the next move. A hint is a highlight or a ghost piece, not text. The delays are new Balance keys, added in Toy chunk 5 (D54 item 26).
- The beam explains itself: its strength is drawn as brightness or width, its end has a marker, and an unlit crystal looks like it is waiting. See [[World and Visual Language]].
- The old line "Longer beam = more Glow" is dropped. It taught the weaker idea, and it was text.
- Written out second by second, this script is the first-minute beat table. It is the acceptance test for Toy chunk 5 and later gives the onboarding funnel its step timing (D54 item 31). The table is in [[Yard Toy Contract]].

### Minutes 2 to 10
The costs here were refitted on 2026-12-15 (D28). Before the refit the casual bot reached 7x7 at 7:26 and its first prism at 19:12. After it (seed 1): 6x6 at 0:57, 7x7 at 3:18 with the free prism, prism placed at 3:26, 8x8 at 6:25. Figures and what is still missed are in [[Economy and Balance]]. The targets:

- 7x7 by about minute 3-4 for the casual player;
- a first prism placed by about minute 5-6, given free as a goal reward ("Grow to 7x7: unlocks Prisms");
- in the first 10 minutes, no stretch longer than about 3 minutes without a new thing. A new thing is a yard expansion, the first placement of a new kind of piece, the first star caught, or a goal reward that unlocks something. A new crystal tier does not count (D54 item 24).

The refit was done before the Toy is built. Whether the three-minute rule is met depends on how it is read (one seed or the middle of five), which the lead has not ruled on yet; see [[Economy and Balance]] and [[Yard Toy Contract]] chunk 4.

## 4. Loops
**Core (10-40 s):** route → light → earn → buy → re-route. Every purchase changes which route is best.

**First session:** the scripted first minute, then the first ten minutes above: grow the yard, place the first prism, catch stars, and from Stage 2 see a first Aurora around minute 5-6.

**Return session, the main one:**
1. Collect the Lantern: what the yard earned while you were away. The return screen leads with what the pile buys.
2. Spend it with "upgrade all I can afford": more crystals, higher tiers, mirrors, a prism, a bigger yard.
3. Take the Sunrise when it is ready, and rebuild in a new yard.
4. Catch stars while you tinker. Catches charge the Beacon; a full Beacon starts a 3-minute Aurora (x2 Glow for everyone).
5. Leave with the next goal on screen and the Lantern filling.

In the simulator, time away earns far more than time played, so the return visit is where most of the game happens. It is designed to reach 10 minutes without asking anyone to wait (D41). More in [[Retention and Social]].

**Long term:**
- **Sunrise** (prestige): once a run has earned enough, trade the yard for a new one. You keep **Rays** (a permanent Glow multiplier) and choose the next yard from three shown in advance. At the first Sunrise the three are plain yards that differ in rock and geode layout only; yard traits come on a later rung (D54 item 5). Sunrise is becoming a ladder; see section 7.
- **Atlas:** every geode holds one named crystal species. Keep a geode lit long enough and the species joins your Atlas. Which species a yard holds is shown before you choose it. Nothing is rolled. The launch Atlas has 12-16 species on one page (D40). The page is part of the Stage 2 build and appears at the first lit geode (D45, D54 item 4).
- **Goals:** three visible layers (D39).
  - Short: the chip. Goals are checked as states, and the text names the unlock.
  - Mid: "this week", the Sunrise ladder and the nearest Atlas page.
  - Long: the next Sunrise.
  - Each run after the first gets a short regenerated track from the chosen yard, and each new piece gets one use-it-once goal. The Toy has 6-8 goals; the public build about 20. This replaces the 40 sequential milestones of the old plan.
- **Boards:** not in the launch build (D40). When they come, only Daily Beam and Longest Beam can be called purchase-proof for now (D37, [[Monetization]]).

## 5. Rules of light
The whole economy is one pure function shared by server and client. Full specification: [[Beam Rules]].
- The beam leaves the Sunseed and moves tile to tile in four directions.
- **Mirrors** turn it 90°. **Rocks** stop it. It passes through **crystals** and lights them.
- A lit crystal pays its tier value x the beam's strength there. Strength grows a little with every tile travelled.
- A crystal pays once **per axis**, so a crystal sitting where the beam crosses itself pays twice.
- **Prisms** split the beam in two. **Lenses** double the beam for the next six tiles. **Tunnels** (after the first Sunrise) carry it across the yard.
- **Geodes** are fixed crystals in awkward spots. Each one pays a tenth of everything your lit crystals are worth, and holds a species for the Atlas.
- Glow accrues on the server as rate x elapsed time. There is no per-tick loop; every layout change settles at the old rate first.

## 6. Stars, Beacon, Aurora
- A **star** lands on an open tile of your yard every 50-80 s and waits 30 s. The very first star is the exception: it is scripted (section 3). Catch a star and you get 20 s of your base Glow rate. If the tile is lit by your beam at that moment the catch is **charged**: double the Glow and double Beacon charge. Consecutive catches build a streak (+5% each, up to +50%).
- Every catch charges the shared **Beacon**. When it is full the **Aurora** starts: x2 Glow for everyone for 3 minutes, and the sky lights up.
- **The Beacon counts active players (D38).** The charge needed is 10 x the number of players who caught a star in the last few minutes, with a minimum of 1. It was 10 x the players present, which let idle players raise the bar without filling it. A new player's catches count double until their first Aurora, aiming at a first Aurora around minute 5-6. "The last few minutes" starts at 3 minutes, the length of an Aurora, and is tuned in Stage 2 (D54 item 9). This is built in Stage 2; the Toy has a star but no Beacon.
- Meteor Showers and the constellation creatures are deferred to updates after launch (D40).

## 7. Coming back
- **Lantern:** the yard earns 100% of its rate for up to 8 hours while you are away, free. The return screen leads with what the pile buys, itemises it, and can say "Sunrise ready". It is also the main place an offer may appear, at most one per session ([[Monetization]], D35).
- **Sunrise ladder (D30):** being refitted in Stage 2. Today Sunrise is one fixed threshold of 20B Glow, and the simulator shows that breaks once the Lantern is in the loop (a casual player has 8 Sunrises by day 7). The targets:
  - the threshold rises with each Sunrise;
  - Rays per Sunrise cannot snowball from an overnight overshoot;
  - the first run tops out around a 9x9 yard and tier 12;
  - each of the first five or six Sunrises unlocks one named thing, shown in advance: tunnels, 10x10, a trait family, 11x11, tiers 13-16;
  - run 2 takes at most 60-70% of the time of run 1, and an engaged player does not reach full content before about day 14-21;
  - a new yard after a Sunrise must not come back to an empty Lantern. Either an "afterglow" floor, or Sunrise is only offered at the start of a session. Not decided yet, on purpose: the simulator run in Stage 2 decides (D54 item 10).
- **Calendar:** cut from launch (D39). Its gifts were about 1% of one night's Lantern.
- **Daily Beam** (one seeded yard a day, the same fixed pieces for every player, no purchase touches it) and **Today's modifier** (one date-seeded rule change a day) are deferred. They are the default first update after launch (D40).

More in [[Retention and Social]].

## 8. Other people
Nothing a player does can reduce another player's progress.
- The public build has eight plots per server in a minimal ring around the Beacon, with no plaza features. The avatar spawns at its own yard, and nothing is built for walking around (D54 item 3). The Toy has one yard and no other players.
- Above each yard a light column shows its rate. It is in Stage 2, as the cheap ambient sign that other people are there (D54 item 22).
- The Beacon is the shared thing: catches by active players fill one bar and the Aurora pays everyone.
- Launch servers will be nearly empty, so nothing in the first session needs another player.
- Default Roblox chat only. No player-typed text anywhere, no links.
- Deferred to updates after launch (D40): Spark Posts, the friend bonus, the Invite button, the plaza boards.
- Also after launch (D54 items 3 and 22): the plaza itself, the bridges and walk mode; the dawn sweep that gives everyone a short +10% when someone takes a Sunrise; and the Photo button.

## 9. Money
At public launch: two passes (Double Glow, Long Night Lantern), a reworked one-time Starter Kit, a server-wide gift (Light the Beacon) and three Time Skips. No randomness, no purchase a free player cannot eventually match, exact amounts shown before every prompt, prices always fetched live.

The shop is never shown in a player's first 10 minutes of play ever, or before the first expansion (D54 item 18), and a player sees at most one offer surface per session. It opens only after every item has been test-bought and granted exactly once. Full catalogue, offer timing and the ethics rules: [[Monetization]].

## 10. Look
Neon on midnight: dark surfaces, Neon parts and Bloom do the work, which is what primitive parts are best at. Primitives are the default, not a rule (D44). The Toy is plain greybox on purpose, and the look is a gate item before any art pass (D52). The art pass happens inside Stage 2: after the Stage 1 gate passes, and before the device gate and the store page (D54 item 6). Detail in [[World and Visual Language]].

## 11. Controls and screen
- **Yard View** (default in your yard): a fixed top-down camera, with no rotate or pan in the Toy. While it is active the normal character controls are off, so a tap never walks the avatar. Tap a tile to place the selected piece; tap a placed piece to flip or pick it up. A tap is mapped to a tile by intersecting the camera ray with the yard plane, so it needs no physics query.
- **Edits feel instant.** Cheap, reversible actions (flip, place from the bag, move) are applied on the player's device at once and then replaced by the server's answer. Purchases wait for the server.
- **Walk mode** (normal Roblox movement, for visiting other yards) is not in the Toy and not in the launch build. It comes after launch, with the plaza and the bridges (D54 item 3). Toy testers are asked whether they missed seeing their avatar.
- **Tray:** icon-first. It starts with Mirror alone; Crystal, then Expand, then Prism and Lens appear as they become usable.
- **Top of the screen:** Glow, one income number with at most two or three named bonuses, and the goal chip.
- **Panels appear when they become relevant (D45):** the Sunrise button near the threshold, the Atlas at the first geode, the shop after the first return. This is Stage 2 work; the Toy already reveals its tray buttons one at a time (D54 item 7).
- Every target is at least 44 px. UI is sized in proportion to the screen, with size limits and one shared safe margin (D50).
- **Words:** one word per concept, kept in a glossary, and a unit test for the length of chip text. A first-day player used to meet about fourteen proper nouns. The glossary is written at the start of Stage 2 (D54 item 23). It is not written yet.
- **Hint** (a button that highlights one move that would improve the layout) is deferred. If the Toy playtest shows people stalling, it moves into Stage 2 (D40).

The engineering side of these choices is D50 in [[Decisions]].

## 12. Analytics
Measurement ships with the first public build, not after it (D32).
- **Onboarding funnel with step timing:** first mirror → first crystal → first star → first expand → 5 minutes → first Aurora → 10 minutes → first Sunrise. The first-minute beat table gives the early steps their expected times (D54 item 31).
- **One event per goal completed**, and progression markers: yard size, best tier, Sunrise count.
- **Glow sources and sinks** by category.
- **Shop funnel:** surface shown → opened → item tapped → prompt shown → purchased. Each is tagged with the surface, the session number and the minutes into the session.
- **Where each player came from.** Only players from Home recommendations count toward ranking, so testers and friends are kept apart (D47).
- **Switches:** every product, pass perk and tunable hint delay reads a remote config flag and falls back to the Balance defaults, so a broken purchase can be switched off without a publish. A changed value reaches the player's device through the `live` key of the state sync: the server reads the config and sends the overrides, and the device applies them to its copy of Balance before it computes prices (D54 item 30). The details are fixed when this is built.

The Toy has no telemetry. It records each session as a stream of actions that I replay through the same rules afterwards, which gives each tester's time to every milestone (D33). Metrics are defined the way Roblox defines them; see [[Retention and Social]].

## 13. Release plan
The old plan had a "v0.1 first playable" (most of the game, including saving, the Lantern and the shop) and a "v0.2 launch candidate" (everything else). Both are replaced by four stages, each with a gate. Nothing from a later stage is built until the earlier gate is met (D25).

| Stage | What is in it | Gate |
|---|---|---|
| **Stage 0 - Engine smoke** | One hard-coded starter yard drawn in a real Roblox place. No saving, networking or UI. | The place loads with no errors, the yard is visible, and the tests run inside Roblox match the run here. |
| **Stage 1 - Yard Toy** | Private. One yard: the scripted first minute, mirrors, crystals, flip, upgrade, expand to 7x7, the first prism, the Glow counter and rate, one star, 6-8 goals, Yard View, the action recorder. No saving, no other players, no shop (D26). | Five people on phones, sound off, no help. Pass marks are in [[Roadmap]]. |
| **Stage 2 - Thin public build** | Public and measured. The Toy plus saving, the Lantern and return screen, stars with Beacon and Aurora, about 20 goals in three layers, a one-page Atlas, one Sunrise with the ladder fitted, upgrade-all, telemetry and flags, the launch shop, eight plots per server with a light column above each, and the art pass (D54 items 4, 6 and 22). | Judged after a few hundred new players and at least 72 hours of data. Lead number for week one: 5-minute survival. |
| **Stage 3 - Data-chosen updates** | The weakest measured window picks the next update from [[Idea Backlog]]. Default first update: Daily Beam and Today's modifier. | None; it repeats. |

Progress is tracked in [[Roadmap]]. How each piece is run in the real engine is in [[Real Engine Testing]].
