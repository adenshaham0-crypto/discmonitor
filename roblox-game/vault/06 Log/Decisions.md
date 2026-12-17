---
tags: [glowyard, log, decision]
status: living
updated: 2026-12-15
---
# Decisions

Short records of choices that would be expensive to reverse, newest last.

### D1 — Build everything from code (2026-12-14)
No Studio art pass, no meshes, no uploaded assets. **Why:** the build environment has no Studio, and a procedural world plus code-built UI can be version-controlled, tested and previewed here. **Cost:** the look is limited to primitives, and there is no custom audio.
*Superseded in part by D44 (2026-12-15): primitives are now the default, not a rule. Building the world from code stays.*

### D2 — Rules in pure modules, thin glue (2026-12-14)
Every rule is a pure Luau module that loads both in Roblox and under Lune. **Why:** it is the only way to prove correctness without Studio, and it lets the server and client share one beam function. See [[Architecture]].

### D3 — Project lives in `roblox-game/` of the `discmonitor` repository (2026-12-14)
**Why:** no computer was connected to the build session, so nothing could be written to the Desktop; this repository was the only place available. **To move it:** copy the `roblox-game/` folder anywhere; it is self-contained.

### D4 — Concept: Glowyard (2026-12-14)
Chosen over Tiny Suns, Glowswarm and Chainbloom. **Why:** highest judged score, cleanest policy position, the only concept verifiable without Studio, and it suits the 16+ launch audience. **Accepted weakness:** lowest revenue ceiling of the four. Reasoning in [[Ideas Overview]].

### D5 — No randomness of any kind in rewards a purchase can reach (2026-12-14)
Atlas species are fixed per geode and shown before a yard is chosen; Sunrise yard offers are fixed per player and shown in advance. **Why:** Roblox's paid-random-items policy covers currencies that Robux can buy, and Time Skips buy Glow. Removing randomness removes the whole compliance surface.

### D6 — Stars are caught by touch, not by re-routing (2026-12-14)
**Why:** judges called re-routing every minute a chore, and the original mastery state removed the game's only active beat. A star on a lit tile is worth triple, so coverage still matters.

### D7 — Editing in a top-down Yard View (2026-12-14)
A tap is mapped to a tile by intersecting the camera ray with the yard plane. **Why:** reliable on small phones, and the mapping is pure math that can be unit-tested.

### D8 — Leaderboards use base rate (2026-12-14)
**Why:** so no purchase can move a board.
*Superseded by D37 (2026-12-15): as built, a Time Skip can move the Brightest Yard board.*

### D9 — Planning lives in an Obsidian vault (2026-12-14)
Requested by the owner. The vault is `roblox-game/vault/`; the engineering contract moved into it from `docs/`.

### D10 — One agent workflow at a time (2026-12-14)
**Why:** three concurrent workflows exhausted the 5-hour usage limit and 12 of 23 agents were cut off mid-task.

### D11 — A lens focuses the next 6 tiles instead of boosting everything downstream (2026-12-14)
**Why:** the layout solver found that a beam looped through one lens from several directions stacked the old x1.5 boost without limit (best income 858 at 9x9 against 161 for a tinkering player). The new rule cannot stack, is easy to see on screen (the beam is thick for six tiles), and makes lens placement a real choice. Evidence: [[Layout Solver Results]].

### D12 — A geode is your best tier x3, not one tier above (2026-12-14)
**Why:** one tier above is about x6, which made geodes half of a yard's income and made upgrading a single crystal the only purchase worth making. At x3 geodes supply 19-35% of income and filling in the other crystals is better value than rushing one.

### D13 — Rule changes are decided by the solver, not by taste (2026-12-14)
Any change to [[Beam Rules]] or piece caps is run through `tools/lab/report.luau` first and the table is recorded. **Why:** D11 and D12 were both invisible on paper and obvious in the numbers.

### D14 — A geode pays 10% of all lit crystals (2026-12-14, replaces D12)
**Why:** under D12 the economy bot still rushed a single crystal, because one upgrade lifted every geode. Tying a geode to the sum of lit crystals makes every upgrade lift it equally, so broad upgrading wins on cost. Side effect: on a small yard the geode is not worth lighting for Glow alone, which leaves the Atlas as the reason to light it.

### D15 — 16 crystal tiers at about x3, not 10 at x6.5 (2026-12-14)
**Why:** with x6.5 steps the first upgrade of each tier cost about 13 times the previous purchase and left 2-4 minute dead waits. Smaller steps give a purchase every 6-13 seconds early on and about one a minute near the first Sunrise. **Cost:** more taps per run, so the interface needs "upgrade all I can afford".

### D16 — Costs come from the fit, never from hand edits (2026-12-14)
The upgrade cost curve is produced by `tools/lab/fit.luau` against target timings, and expansion and piece prices are derived from it. **Why:** the hand-written first draft was wrong by a factor of ten. To change the pace, change the targets and refit. Evidence: [[Economy Simulation]].

### D17 — Stars are a bonus, not the income (2026-12-14)
20 s of base rate per catch, x2 charged, streak to +50%. **Why:** at the first-draft values stars supplied 73% of all Glow, which made the yard itself almost irrelevant.

### D18 — Sunrise at 20B run Glow, worth 5 Rays (2026-12-14)
**Why:** 20B is about 68 minutes of continuous engaged play, or the morning of day 2 with normal breaks. One Ray (+10%) for resetting an hour of progress was a trap; five (+50%) plus tunnels and a chosen yard is a real trade.
*Superseded by D30 (2026-12-15): the fixed 20B threshold becomes a ladder that rises with each Sunrise, and Rays per Sunrise are limited.*

### D19 — The Aurora needs 10 charges per player, not 6 (2026-12-14)
**Why:** at 6 it was up 57-78% of the time for one active player, so it was not an event and the bought Aurora was nearly worthless.
*Superseded by D38 (2026-12-15): still 10 charges, but per player who recently caught a star, not per player present.*

### D20 — The island grows with the yard (2026-12-14)
The slab is drawn at the current yard size plus a porch for the Sunseed. **Why:** a 5x5 start on a full 11x11 slab looked lost in the first render, and a growing island is a visible reward for expanding.

### D21 — The client mirrors the server's session instead of receiving computed values (2026-12-14)
The server sends a player their whole save data after each action; the client runs `Game.open` on it and computes prices, caps, the beam and Sunrise offers with the same pure code the server enforces. Public yard facts are attributes on the plot, so every client draws every yard itself. **Why:** one source of rules, no drift between what the screen says and what the server allows, and almost no bespoke networking. **Cost:** a few hundred bytes per action. See [[First Playable Contract]].

### D22 — Skeletons before builders (2026-12-14)
Before parallel work starts, one pass turns the contract into typed module skeletons, so the type-checker, not prose, holds the interfaces between modules that are written at the same time. **Why:** in the first session, modules written in parallel against a prose contract were cut off before anyone checked that they fit together.

The decisions from D23 to D53 were made together on 2026-12-15, after the research the owner asked for and three critiques of the old plan. The plain-words summary is [[Replan (Dec 2026)]]. The evidence is in [[Game-Building Research (Dec 2026)]] and [[Plan Critiques (Dec 2026)]], and every source is listed in [[Research Sources (Dec 2026)]].

### D23 — Real engine first (2026-12-15)
A piece of work is "done" only when it has run inside real Roblox. Work is cut into chunks small enough to run in the engine the same day. The checks that run here (`tools/verify.sh`: format, strict types, 521 Lune specs, place build) stay as a fast guard before every engine run. They are not a definition of done. **Why:** Roblox's own video on building with an AI agent ([How to make a game using AI on Roblox (Roblox Creators, 2026-06-11)](https://www.youtube.com/watch?v=XsY8xhluuZM)) teaches the opposite order to the one I followed: ask for a plan, break it into chunks, and test each chunk in the engine before starting the next. Two days of work had produced nothing that ran in Roblox. And [[First Playable Contract]] itself records a require pattern that passes every check here and fails in Roblox.

### D24 — The home-made headless Roblox runtime is abandoned (2026-12-15)
`tools/harness/` (about 7,600 lines) was removed in commit `a05f07d`. The last copy is in commit `ed25a4f`. Real-engine routes replace it: see [[Real Engine Testing]]. **Why:** it never ran, and finishing it meant imitating data stores, the marketplace and the network by hand. A pass would still have said nothing about Roblox itself. Meanwhile Roblox Studio now ships a built-in MCP server that lets an agent start a playtest, read the console, take screenshots and simulate input, and Open Cloud lets an agent publish a place and run Luau in it with an API key. The old premise, "this cannot be tested without a person in Studio", is out of date.

### D25 — Four stages with gates replace milestones M2 to M4 (2026-12-15, replaces milestones M2-M4)
The stages are Stage 0 - Engine smoke, Stage 1 - Yard Toy, Stage 2 - Thin public build and Stage 3 - Data-chosen updates. Nothing from a later stage is built until the earlier gate is met. Contents and gates are in [[Roadmap]]. **Why:** the old roadmap was a list of things to build, with no point at which anyone decided whether to go on. It put the first run in Roblox on the last line of M3, and M4 committed to nine retention and social systems before a single retention number existed.

### D26 — The first playable is the "Yard Toy" (2026-12-15)
One yard, no saving, no other players, no shop. [[First Playable Contract]] stays as the reference for names, state keys and remotes. Its definition of done (ring of eight yards, plaza, Beacon, Lantern, shop panel, Sunrise panel, walk mode) is superseded and moves to Stage 2 or later. **Why:** the game rests on one bet: a person can tap a tile on a phone, read the beam and want to keep going. Nothing built so far tests that bet, and the full contract needed all 16 unwritten modules before anyone could find out.
*D54 item 3 says where "or later" lands: the plaza, the bridges and walk mode come after launch. Stage 2 has a minimal ring only.*

### D27 — The scripted first minute is part of the Toy (2026-12-15)
It is not a later polish pass. In the Toy:
- a ghost tile shows where the first mirror goes;
- the first star is scripted: a fixed time near 45 s, a fixed tile, and it does not expire until caught;
- tray buttons are revealed one at a time: Mirror, then Crystal at 10 Glow, then Expand. Prism and Lens stay hidden until unlocked;
- hints appear when a player stalls, with delays read from Balance;
- a crossing lesson lands inside the first two minutes: a ghost piece that lights one crystal from two directions;
- beam strength is drawn as brightness or width, the beam's end has a marker, and unlit crystals have a "waiting" look.

The text line "Longer beam = more Glow" is dropped. **Why:** the retention critique searched the contract and the code and found none of the first-minute script in either. Lighting a crystal from two directions is the rule that makes this a puzzle, and nothing taught it. The dropped line taught the weaker idea.

### D28 — New pacing targets for the first ten minutes (2026-12-15)
These change before the Toy is built. The casual persona reaches 7x7 by about minute 3-4 and places a first prism by about minute 5-6. The first prism is a free goal reward ("Grow to 7x7: unlocks Prisms"). The pacing spec asserts that in the first 10 minutes no stretch longer than about 3 minutes passes without a new thing. The method stays as D16 set it: change the targets and refit. **Why:** today the casual bot reaches 6x6 at 1:19, 7x7 at 7:26 and its first prism at 19:12 (checked 2026-12-15 with `tools/lab/log.luau`), so minutes 2 to 10 have almost nothing new in them. These targets follow from the cost formulas, not from how well the bots imitate people, so they do not need to wait for human play data.

### D29 — All other economy and simulation work is frozen until people have played (2026-12-15)
No new personas, wall tables or big-spender runs before human play data exists. There is one exception, scheduled inside Stage 2: the Sunrise ladder (D30). **Why:** the costs are fitted to three invented players that [[Economy Simulation]] itself calls stand-ins. More tuning against them is polishing a guess.

### D30 — Sunrise becomes a staged ladder (2026-12-15, corrects D18)
Built and fitted during Stage 2, using playtest replays (D33) to recalibrate the bots.
- The threshold rises with each Sunrise instead of staying at 20B.
- Rays per Sunrise cannot snowball from an overnight overshoot (a cap or a flatter formula).
- The first run tops out around 9x9 and tier 12.
- Each of the first five or six Sunrises unlocks one named thing, shown in advance: tunnels, 10x10, a trait family, 11x11, tiers 13-16.
- Targets: run 2 takes at most 60-70% of the time of run 1, and an engaged player does not reach full content before about day 14-21.
- A new yard after a Sunrise must not come back to an empty Lantern. Either an "afterglow" floor is added, or Sunrise is only offered at the start of a session. Which one is not decided yet; the simulator will decide. (D54 item 10 leaves this open on purpose.)
- *D54 item 5:* the trait family is a later rung. The first Sunrise offers three plain yards that differ in rock and geode layout only.

**Why:** the project's own simulator shows the long curve is broken. A five-minute session returns to 300 minutes of income, and a casual player has 8 Sunrises by day 7.

### D31 — "Upgrade all I can afford" becomes a reducer action in Stage 2 (2026-12-15)
One action in the game rules that buys every upgrade the player can pay for. **Why:** it has been needed since D15. A Lantern return funds over a hundred single upgrades.

### D32 — Telemetry ships with the first public build, not after it (2026-12-15)
What is recorded: the onboarding funnel with step timing; one event per goal completed; progression markers (yard size, best tier, Sunrise count); Glow sources and sinks by category; and a shop funnel (surface shown, opened, item tapped, prompt shown, purchased), tagged by surface, with the session number and the minutes into the session. Every product, pass perk and tunable hint delay reads a remote config flag, with a safe (`pcall`) fallback to the Balance defaults. **Why:** the design promised analytics from day one, but the old roadmap built the shop in M3 and the funnel in M4. With a flag, a broken purchase can be switched off without a publish.

### D33 — Playtest sessions are recorded and replayed (2026-12-15)
Each session is recorded as an action stream: a timestamp plus the action table already passed to `Game.dispatch`. The stream is replayed offline through the same reducer and solver. That gives, per tester, the time to each milestone, the wait between purchases and the layout efficiency. The bots are recalibrated from these, replacing the invented personas. **Why:** the game is one deterministic reducer (D2, D21), so a list of actions reproduces a session exactly. A handful of playtests then yields real pacing tables.

### D34 — The shop is on at public launch: small, flag-gated, and late in the session (2026-12-15)
It is never shown in the first 10 minutes or before the first expansion. ("The first 10 minutes" means the player's first 10 minutes of play ever, not of each session: D54 item 18.) It is not held back behind a retention gate. It is held back behind a correctness gate: every item has been bought once on a test account and granted exactly once, including after rejoining, and the first-session funnel is instrumented.
- Launch catalogue: the passes Double Glow and Long Night Lantern; the products Light the Beacon, Time Skip 15 min, 1 h and 8 h, and a reworked Starter Kit (D36).
- Deferred until their features exist and players ask: Spectrum Pack (cosmetics need to be visible from a distance first) and Blueprint Book (a Sunrise invalidates saved layouts, and one free slot for everyone covers the use).

**Why:** the owner's goal is revenue, and spend is a ranking signal. The scope critique argued for keeping the shop dark until retention is proven. I did not follow it, for those two reasons.

### D35 — Offer timing (2026-12-15)
New: until now nothing said when an offer appears. At most one offer surface per session, no stacked pop-ups, and an offer dismissed that day is never shown again that day. There are three surfaces only:
1. The Lantern return screen is the primary one. If the 8-hour cap was hit, it shows the exact Glow lost and a neutral link to Long Night Lantern. Otherwise it shows one line with the exact extra Glow from Double Glow or the matching Time Skip, rotating one per return.
2. The Beacon bar carries Light the Beacon, disabled when it would be wasted.
3. The starter offer appears once, after the first Sunrise choice or on the day-2 return.

**Why:** [[Monetization]] listed items and rules but no moment at which any item is offered. The Lantern is the largest source of Glow ([[Economy Simulation]]), which makes the return screen the natural place for an exact-value offer.

### D36 — The Starter Kit is reworked (2026-12-15)
It becomes the cheapest durable purchase in the shop. Its contents are things a new player can read at that moment: one permanent beam palette of their choice, an immediate 1-hour Time Skip with the exact Glow shown, and three mirrors per run. The lens and the 5,000 Glow are dropped. The proposed price is 49 Robux (D54 item 9), and the palette is a choice of one from three (D54 item 19). **Why:** 5,000 Glow is about two minutes of play before minute 5 and nothing after minute 10, and the lens cannot be placed until the yard is 8x8.

### D37 — Time Skips and Rays: only two boards are purchase-proof for now (2026-12-15, corrects D8)
As built, Glow from a Time Skip counts toward run Glow and therefore toward Rays. So "no purchase can move a leaderboard" (rule 7 in [[Monetization]], D8) is false for the Brightest Yard board. The fix is tied to D30: with Rays capped per Sunrise the runaway disappears. Until D30 is fitted, the vault says plainly that only Daily Beam and Longest Beam are purchase-proof. Boards are not in the launch build anyway (D40). A Time Skip is never labelled "saves N minutes of play". It shows the Glow and what that Glow buys. **Why:** the revenue critique checked the code. At the engaged bot's minute 60, an 8-hour skip is about 215B Glow, roughly 10.8 times the Sunrise threshold, which gives 16 Rays where a free player gets 5.

### D38 — The Beacon counts active players (2026-12-15, replaces D19)
Charge needed = 10 x the number of players who caught a star in the last few minutes (minimum 1), not 10 x the players present. A new player's catches count double until their first Aurora, aiming at a first Aurora around minute 5-6. The D19 uptime check is re-run when this is built (Stage 2). "The last few minutes" starts at 3 minutes and is tuned in Stage 2 (D54 item 9). **Why:** players who are idle raise the bar without filling it, and the simulator put a casual player's first Aurora at about 14 minutes when alone, which is after a median session has ended.

### D39 — Goals become three visible layers (2026-12-15)
Instead of 40 milestones in a row:
- **Short:** the chip. Goals are checked as states, and the text names the unlock.
- **Mid:** "this week": the Sunrise ladder and the nearest Atlas page.
- **Long:** the next Sunrise.

Each run after the first gets a short regenerated track from the chosen yard. Each new piece gets one use-it-once goal. The 28-day calendar is cut from launch. **Why:** forty goals in a row are used up inside the first run, which ends on the morning of day 2, and then the chip can only repeat the Sunrise goal. The calendar's gifts are about 1% of a night's Lantern.

### D40 — Launch scope is cut (2026-12-15)
Deferred to data-chosen updates after launch:
- Atlas beyond 12-16 species
- Daily Beam and Today's modifier (the default first update unless the data points elsewhere)
- "Lantern full" notification opt-in
- Invite button
- Hint (unless the Toy playtest shows stalls, in which case it moves into Stage 2)
- Meteor Showers, constellations, Spark Posts, friend bonus, plaza boards, Longest Beam, calendar
- rewarded video hook (ready to switch on at 2,000 monthly visitors)

*D54 adds to this list: the plaza, bridges and walk mode (item 3), the dawn sweep and the Photo button (item 22), and the cosmetics ladder (item 29). D54 item 27 also corrects the last line: the rewarded video hook is not in the launch build, and is built when monthly visitors approach 2,000.*

No season pass, subscription, sales, A/B experiments or paid randomness in year one. **Why:** the old M4 chose its systems before any retention window had been measured, and several of them need a server population a new game will not have. The weakest measured window should choose what gets built next (Stage 3).

### D41 — Returning-day sessions that reach 10 minutes become a headline number (2026-12-15)
The day-2 session is designed to get there naturally: collect, spend with upgrade-all, Sunrise and rebuild, catch stars to an Aurora. No reward is ever gated behind a 10-minute timer. **Why:** Creator Rewards pay per Active Spender only for sessions of 10 minutes or more, and a natural idle check-in is 2-3 minutes.

### D42 — Paid private servers go on the launch checklist (2026-12-15)
At a low price, after confirming the Beacon maths at 1-8 players. The proposed price is 50 Robux a month (D54 item 9); the owner sets it. **Why:** it is a Creator Hub setting that needs no code, and it is recurring income that promises no new content.

### D43 — The owner is a parallel track, not the last step (2026-12-15)
Owner tasks are written as steps of 15 minutes or less that say exactly what to send back. The long-lead ones start now. The steps are in [[Owner Track]]. **Why:** the old plan used the owner once, at the very end. Some steps have waiting time that no amount of code shortens, and Stage 0 cannot start without the owner.

### D44 — "Primitive parts only" is a default, not a rule (2026-12-15, corrects D1)
The world stays generated from code. That is what makes the whole game buildable from Git. But once Studio is connected, Studio's generation tools and Creator Store audio may be used where primitives look poor. Sound effects come from the Creator Store audio library, not from generation. Creative direction (references, style) is decided by the owner and me, never left to a generator. **Why:** D1 assumed there would be no Studio. That is no longer true, and how the game looks is now a gate item (D52).

### D45 — First-session vocabulary and HUD are cut down (2026-12-15)
Panels appear when they become relevant: the Sunrise button near the threshold, the Atlas at the first geode, the shop after the first return. One income number with at most two or three named bonuses. An icon-first tray. A glossary with one word per concept, and a unit test for chip text length. **Why:** the retention critique counted what a first-day player meets now: about fourteen proper nouns, a multiplier with seven terms, and a HUD contract with ten things on screen at once.

### D46 — How I work on engine-facing code (2026-12-15)
One chunk per session, in this order: plan (what it builds, what it assumes about the Roblox API, a pass/fail check), code, `tools/verify.sh`, engine run, commit. Each engine-facing batch is small, about one system. All world content comes from code in Git. Studio and MCP are used to run, observe and screenshot, never to hand-edit the place. Every chunk ends with a short plain-language note for the owner: what it does, what to look for, and what could not be verified. A new note, [[Verified in Engine]], records one line per behaviour that has actually run in Roblox (date, route, result). It is kept separate from the design notes so plans are never mistaken for facts. **Why:** this is the loop Roblox's own AI-build guidance describes (D23), and it keeps the vault honest about what is proven.

### D47 — Metrics use Roblox's own definitions (2026-12-15)
The Recommended-for-You signals as of June 2026 are: play-through rate; first-play bounce (left within 60 s, and within 61-180 s); and play days and playtime in three windows (day 1, days 2-7, days 8-28). Playtime is capped at 60 minutes per user per day in the signal, and play days rank above playtime.
- North star: distinct days played within 28 days.
- Only players who arrive from Home recommendations count toward ranking. Friends, testers, direct links and ad-acquired players do not. So tester retention is never read as "the number", and telemetry tags the acquisition source.
- There is no quarantine or penalty for a weak start, so the thin public build ships early.
- No paid ads before day-1 retention and first-session length are measured. Ads buy volume to learn on; they do not train the algorithm.

**Why:** these are Roblox's own statements, mainly the [Recommended for you algorithm Q&A (Jun 2026)](https://www.youtube.com/watch?v=B3R1ybI3yzs), the strongest source in the research. Details are in [[Game-Building Research (Dec 2026)]].

### D48 — The store page is a release gate (2026-12-15)
An icon and at least three thumbnails from real in-game screenshots of a lit yard. An honest title and description that say "calm mirror-and-beam puzzle with idle earnings", with no borrowed keywords. A 15-30 second authentic gameplay video preview (up to three uploads a month, human-reviewed, no overlays). **Why:** a custom thumbnail is required to receive any Home impressions.

### D49 — Device gate before the public build (2026-12-15)
A 10-minute session on a real low-end Android phone (2-4 GB RAM), with the frame rate noted at minute 1 and minute 10. Studio's Device Simulator is for layout and tap-target checks only. **Why:** Roblox's rough figures for games with 1,000+ concurrent players are about 65% of players on Android, and about 60% of those on 2-4 GB ([Hardware Testing Guide](https://www.youtube.com/watch?v=m6zSJpk6neU)).

### D50 — Client technique settled from the official samples (2026-12-15)
- Yard View is a Scriptable camera with a per-frame bound function. It is fixed (no rotate or pan in the Toy), and it disables the default character controls while active so a tap never walks the avatar.
- Tap-to-tile stays a pure function (ray through the tap, plot-local plane, `tileAt`) with two lines of Roblox glue.
- Cheap reversible actions (flip, place from bag, move) are applied to the client's mirror session immediately and then replaced by the server's reply. Purchases wait for the server.
- UI is sized by Scale, with size constraints and a shared safe margin.
- `Workspace.AuthorityMode` stays at its default. Server Authority is for physics and movement games and forces streaming on.
- The Input Action System is a decision for after the Toy.

**Why:** these follow Roblox's own samples, for example [How to make a top down camera system (MOBAs, RTS) on Roblox](https://www.youtube.com/watch?v=qx7T7EDPqPA) and [How to start using Server Authority on Roblox](https://www.youtube.com/watch?v=-DJy_CfK2Vk).

### D51 — Two experiences (2026-12-15)
A private "DEV - Glowyard" now, and a separate production experience at launch. **Why:** data stores are per game, and "Enable Studio Access to API Services" must never be on for the live game.
*D54 item 16: the production experience also gets its own API key. The DEV key never gains access to it.*

### D52 — Look is a gate item, not an afterthought (2026-12-15)
The Toy stays greybox (plain shapes, no art) on purpose. But before any art pass: the owner supplies or approves reference images, I write a one-page art spec (palette, materials, lighting), all UI goes through one Theme module, and Toy testers are asked whether it looks like a finished game. **Why:** an honest post-mortem of a Claude-built game, [6 Mistakes That Killed My Roblox Game (I Built It With Claude)](https://www.youtube.com/watch?v=ccZnA-t0JDc), reports that the first player comment was "just AI slop" because the menus looked undesigned, and that the phone layout was broken.
*D54 item 6 names the stage: the art pass happens inside Stage 2, after the Stage 1 gate passes and before the device gate and the store page.*

### D53 — Creator Rewards facts to plan around (2026-12-15)
- Daily Engagement pays 5 Robux per Active Spender per day, only if the game is among the first three they launch that day and they spend 10+ minutes in it. Time is summed across visits that day.
- Audience Expansion needs the game to average 100+ daily users, so it is left out of early projections.
- Cash-out needs 30,000 earned Robux.
- Roblox's own staged playtest ladder (small group, then a limited-time public test, then open beta) is the model for Stages 1 and 2.

**Why:** these are the platform's published terms: [Creator Rewards](https://create.roblox.com/docs/creator-rewards) and [Recommended strategies](https://create.roblox.com/docs/get-started/strategies).

### D54 — Open points settled (2026-12-15)
While the vault was being rewritten for the replan, 31 points turned out to be left open by D23 to D53. This entry settles them. It extends those decisions and carries the same weight. Item 10 is left open on purpose, and it is the only one.

1. **Stage 0 needs owner steps O3 and O4:** the DEV experience and the API key. O1, O2 and O5 are wanted at the same time but do not block it. *Why:* the replan said "one owner step", which was loose wording. Publishing a build and running code in it needs an experience and a key, nothing else.
2. **The research covered 99 rated sources:** 30 YouTube videos, 20 official Roblox videos and 49 guide pages. *Why:* "about 60" in the replan brief was wrong. 99 is the count in [[Game-Building Research (Dec 2026)]].
3. **Plaza features, bridges and the designed "walk mode" come after launch** (the Stage 3 backlog). In Stage 2 the avatar spawns at its own yard on a minimal ring, and nothing is built for walking around. *Why:* D26 said "Stage 2 or later" and Stage 2 only has a minimal ring. Everything that needed the plaza (boards, Spark Posts) is already deferred by D40.
4. **Stage 2 includes a one-page Atlas** with 12-16 species, revealed at the first lit geode (D45). *Why:* the mid goal layer (D39) points at "the nearest Atlas page", so it needs a page to point at.
5. **Yard traits arrive as a later rung of the Sunrise ladder (D30), not with the first Sunrise.** The first Sunrise offers three plain yards that differ in rock and geode layout only. *Why:* D30 already names "a trait family" as one of the ladder's unlocks, and no trait is built yet.
6. **The art pass happens inside Stage 2:** after the Stage 1 gate passes, before the device gate and the store page. The Toy itself is greybox. *Why:* D52 made the look a gate item without naming a stage. The phone test and the store screenshots should be made on the build that has the art.
7. **D45 (vocabulary and HUD cut) is Stage 2 work.** *Why:* the Toy already follows it by revealing tray buttons one at a time. The panels D45 hides do not exist before Stage 2.
8. **Stage 2 gate pass marks, other than day-1 retention:** the benchmark line Roblox shows on each chart of the Home Recommendations dashboard, where one exists. They are written into [[Roadmap]] as numbers once the first 72 hours of data show what the dashboard offers. Until then only day-1 retention is fixed (about 10% to continue, target 15-20%). *Why:* I have no numbers of my own for the other charts, and I have not seen that dashboard yet.
9. **Suggested prices:** the reworked Starter Kit at 49 Robux, a paid private server at 50 Robux a month. Prices are always fetched live and never hard-coded, and the owner sets them in Creator Hub. **The Beacon's "last few minutes" (D38) starts at 3 minutes** and is tuned in Stage 2. *Why:* both prices are my proposals with no data behind them. Three minutes is the length of an Aurora.
10. **Left open on purpose: the "afterglow" floor versus offering Sunrise only at the start of a session (D30).** *Why:* the simulator run in Stage 2 decides.
11. **`tests/lib/ServerSandbox.luau` stays parked and untouched** until the Stage 2 review of the save and store services. That review either uses it for unit tests of the locking and retry logic or deletes it. It is not extended before then. *Why:* it holds stand-ins for Roblox services and no spec uses it. Whether it is worth keeping depends on a review that has not happened.
12. **The in-engine spec run (Stage 0 gate) is done with a second Rojo project file** that builds a test-only place mirroring the repository layout, `src` and `tests` side by side. A runner task executes every spec that does not depend on Lune-only libraries and returns pass and fail counts per spec. Specs that need Lune (the pacing spec, which drives the bot) are listed as skipped, not failed. *Why:* with the same layout, the spec files' relative requires resolve unchanged, so the specs that run in Roblox are the same files that run here.
13. **SMOKE-2 builds the one Stage 0 starter yard** with `YardBlueprint` and `BlueprintBuilder` and returns part counts and bounds. It does not call `WorldService`. *Why:* `WorldService` is still a skeleton.
14. **Boot scripts are staged.** `Main.server` and `Main.client` start only what the current stage has implemented, listed explicitly in the file. The full boot order stays documented in [[First Playable Contract]] for Stage 2. *Why:* a boot script written for the full contract calls skeletons and stops with an error.
15. **For Route B the code is pushed to the work branch before the engine run.** A chunk counts as done only after the run passes; the commit is then tagged or noted in [[Verified in Engine]]. *Why:* the code reaches the owner's computer by Git, so it has to be pushed before it can be run there.
16. **The production experience gets its own API key,** with the least access it needs. The DEV key never gains access to it. `Catalog` ids are held per environment and chosen by the running experience's id; the shape is fixed in Stage 2. *Why:* a mistake made with the test key must not be able to reach the live game, and passes and products have different ids in each experience.
17. **Extra key permissions are added when first needed, one owner request each:** session logs, analytics, creating passes and products. *Why:* a key should not carry access that nothing uses yet.
18. **"Never shown in the first 10 minutes" (D34) means the player's first 10 minutes of play ever,** not of each session. The first expansion must also have happened. *Why:* D34 did not say which. Read per session, it would hide the shop from every returning player, and the Lantern return screen is the main offer surface (D35).
19. **The Starter Kit's palette is a choice of one from the three non-default palettes that ship at launch.** A small picker is part of Stage 2. The kit's 1-hour skip does not count against the daily Time Skip guard. The guard stays a flat count per day for now and is revisited with D30. *Why:* D36 promised a palette "of their choice" while the Spectrum Pack is deferred, so the choice has to be small.
20. **The Roblox Plus perk is kept:** +10% Glow and a neutral "Get Roblox Plus" link. Its only surface is the rotating line on the Lantern return screen (D35 surface 1). *Why:* the perk is already in the rules code, the replan did not mention it, and D35 allows three surfaces and no others.
21. **A Time Skip line shows three things:** the Glow amount, the most valuable thing that Glow affords right now, and, in plain words, that it counts toward the next Sunrise. The exact wording is settled when the shop is built. *Why:* D37 admits that bought Glow counts toward Rays, so the line says so.
22. **The light column above each yard is Stage 2. The dawn sweep (+10% for everyone when someone takes a Sunrise) and the Photo button go to the Stage 3 backlog.** *Why:* the column is the cheap ambient sign that other people are there. The other two were in the older design and in no stage.
23. **The glossary (D45) is written at the start of Stage 2. Glim, the mascot, says nothing in the Toy:** hints are highlights and ghost pieces, not text. Whether Glim returns is a Stage 2 decision made with the art pass. *Why:* the Toy is tested with no help and no reading (D27).
24. **For the D28 assertion, "a new thing" means one of four:** a yard expansion; the first placement of a new kind of piece; the first star caught; or a goal reward that unlocks something. A new crystal tier does not count. *Why:* the pacing spec needs a definition it can check.
25. **The simulator's first star is made to match the script** (fixed near 45 s) in the D28 refit. *Why:* the simulator used an ordinary random star, while D27 scripts the first one.
26. **Stall-hint delays (D27) are new Balance keys, added in Toy chunk 5.** *Why:* D27 says the delays are read from Balance, and the keys did not exist.
27. **The rewarded-video hook is a post-launch update,** built when monthly visitors approach 2,000. It is not in the launch build. *Why:* it cannot be switched on below 2,000 monthly visitors, so building it earlier buys nothing.
28. **The retention critique's ceiling on unbroken waits in a long sitting is revisited after the Sunrise ladder (D30) is fitted.** *Why:* it is simulator work, which D29 freezes.
29. **The cosmetics ladder beyond the kit's palette choice goes to the Stage 3 backlog with the Spectrum Pack:** a free palette pick for everyone, tap-to-preview, the native pass trial, single palettes as products. *Why:* D34 holds the Spectrum Pack until cosmetics can be seen from a distance and players ask. The rest of the ladder waits with it.
30. **Live config values reach the client through the existing `live` key of the state sync.** The server reads the config snapshot and sends overrides in `live`. The client applies them to its copy of Balance before it computes prices. Details are fixed when D32 is built. *Why:* the client computes prices from its own copy of the rules (D21), so a changed value has to reach that copy.
31. **The first-minute beat table (second to event) is the acceptance test for Toy chunk 5** and for the step timing of the onboarding funnel (D32). *Why:* the script in D27 is already a list of timed events, so one table can serve both.

### D55 — The three items the Stage 0 review left open (2026-12-15)
1. **Keep the D28 refit; 8x8 and the first lens join Toy chunk 4** (option a in the Yard Toy Contract). Chunk 4 gains a tap and corner check at 8x8 on a small phone (each tile at least 40 px on its short side, or a zoom), a goal row `grow8 | Grow to 8x8: unlocks Lenses | yardSize >= 8` before `rate`, and the Roadmap's Stage 1 list reads "7x7 and 8x8, first prism, first lens". *Why:* without them the casual player has a quiet stretch well over three minutes before minute ten, which is the hole the research named as the main early-exit risk. Reverting would knowingly ship that hole.
2. **The three-minute rule is checked the way the pacing spec does it:** under Lune, the longest quiet stretch in the first ten minutes is at most 210 s on the middle of seeds 1 to 5 and at most 270 s on the worst, for the casual and engaged bots; the expert bot is not checked. The contract's one-seed 200 s reading is dropped. *Why:* one seed is noise. The real gate is the five phone testers in chunk 6 and the onboarding funnel (D32), not the bot.
3. **The second and third lens keep the refit's prices (750K and 7.5M) for now.** They are past the first Sunrise for most players, so they do not touch the first ten minutes. They are re-examined with the Sunrise ladder fit (D30, D54 item 28), and changing them later is a live config change (D32), not a code change. *Why:* undoing them means changing how `Costs` works out lens prices, which D29 freezes; no player has seen either price.

### D56 — Glowyard becomes a game of competitive Rounds, with the yard as home (2026-12-16)
The owner, after playing chunks 1-3 on an iPhone: "Make it a competitive game to drive motivation. I think having rounds and randomized boards would be a better game." The design is in [[Competitive Rounds Proposal]]; the owner chose:
1. **Rounds plus the yard as home.** Short timed Rounds (2-3 minutes) on seeded random boards with a fixed tray are the main button and the competition: points against the solver's par, medals set per board from bots, board records with ghosts and the Sun Club, a Daily Board, and a league. The yard stays as the home base: rounds pay Glow into it, and it holds the repeatable paid items (Double Glow, Lantern, Time Skips) in Stage 2. Nothing bought can change a round; a spec enforces it.
2. **The Round Toy is built next.** Yard Toy chunks 4 and 5 are paused; the recorder (chunk 6) moves into R3. The build order is R0 (pure round module and the first 120 boards), R1 (one solo round on the owner's iPhone), R2 (endless boards), R3 (recorder and phone pass), then the Round Toy gate with five people on phones. The yard is frozen at what chunks 1-3 built until that gate.
3. **The paid private server ("Race Room") is priced at 50 Robux a month** (the owner's choice over the recommended 100). It replaces the 50 R$ proposal of D54 item 9 with the same number. Changing it later cancels every subscription.
*Why:* the owner wants competition as the motivation; the judges ranked the hybrid highest on revenue and motivation, because the yard keeps the purchases players repeat while rounds supply the reason to play.

### D57 — Polish pass 1: a client-only look-and-feel layer before R2 (2026-12-16)
The owner, after R1 on an iPhone: "it's way too barren, it does everything you said it would, but it's nowhere near publish ready." Polish pass 1 (build/polish/spec.md, designed by three independent proposals, two judges and a synthesis) adds Future lighting with a bloom, grade and atmosphere stack; client-only scenery around the local plot (a glass sea, islets, glints); dressed crystals, mirrors, Sunseed and beam; crystal-lit ignition effects; a Theme and Kit skin (Fredoka One and Builder Sans, glass-chip panels, buttons with a face and a lip, press and pop motion); a results ceremony; a loading screen in ReplicatedFirst; the ghost-mirror onboarding cue; a sound system; quality tiers; and the 4:3 tablet framing fix. It changes no rule, price, round logic, save field or server Base part, and the yard stays frozen as D56 says. The server never draws pieces, beam, dress or scenery. U1 is amended: a UIScale may exist only as an animation driver resting at 1, and text sizes come from five roles. U6 stands: no words of instruction. Sound: the effects and two music loops in build/polish/sounds.md are Creator Store audio (D44), and an engine probe on DEV v17 loaded every one of the 21 ids. They ship on DEV so the owner can hear them on the phone; the owner approves or swaps each before any public release, and an empty id means silence. R2 resumes after the pass-1 phone check (iPhone 16, an iPad, a 2-3 GB Android with MicroProfiler). Why: D52 makes the look a gate item, the Round Toy gate's testers would judge a greybox as unfinished, and every pass-1 piece is on the client, so the round rules work is untouched.

### D58 — Polish pass 1, lead decisions before the DEV publish (2026-12-17)
Made by the PC session after the integrated review of pass 1 (build/polish/spec.md sections 12 to 12.3). None changes a rule, price, round logic or save field.
1. **First-minute recovery cues extend cue rule 1** of the [[Yard Toy Contract]]. While no crystal has ever been lit, the cue is the first of: (a) the ghost mirror on (3,3), if a tap there lights a crystal; (b) a ghost on the nearest free tile where one tap lights a crystal; (c) `flipPiece` on a placed mirror whose flip lights a crystal; (d) `holdPiece` on a placed mirror whose pick-up opens (a) or (b), drawn as the ring plus a looping hold hint (the HoldRing replays a hold over that mirror every 2 s); (e) nothing. Rule (c) is the one exception to "no cue asks for a flip before `flipNotBefore`": it only appears when the player's own first mirror is the wrong way round. *Why:* the review found that a first tap on (1,3), (2,3) or (3,4) left the ghost pointing at a tile that lit nothing, with the hold never taught: a dead end at Glow 0. An exhaustive search over 382,793 reachable Glow-0 states now finds no dead end with the crystal on the board, at most 4 follows to a lit crystal.
2. **The round Timer sits at the top of the left HUD column**, as the Round Toy Contract's HUD table and U4 already say, not top centre (it covered 7-35% of the round board's far row there).
3. **Lighting:** the place sets `LightingStyle` Realistic and `PrioritizeLightingQuality` true beside `Technology` Future, and the client never writes `OutdoorAmbient` (it is ignored with GlobalShadows off); `Palette.nightFill` is gone. Every `[Glowyard] SCENE` line ends with `lighting=<style>/<hq>`, and `session.sh` requires a `why=initial` line in each play session that booted a P chunk and fails on `scenery=0`.
4. **The hold ring and the sun dots are placed in the overlay's own GUI space** (its AbsolutePosition and AbsoluteSize), not scaled by `Camera.ViewportSize`, which is only the device safe area: on a notched phone the old formula put the ring up to 30 px off the finger.
5. **Open for the owner and pass 2:** the cap colours (tier 2 and 3 both read lime), the night look, the geode's look, and a cue for the starter crystal when it has been picked up (the cue is nothing then; the tray shows it).
*Why:* each item is a defect or a missing piece the review proved, and each is fixed on the client or in the tools.

### D59 — Pass 2: saving, round rewards, Next and the guided hint, the board look, teaching past the first mirror, the away moment, a sound toggle (2026-12-17)
The owner, after polish pass 1: "Start pass 2." Pass 2 is built from build/pass2/spec.md (the synthesis of the pass-2 proposals) by the PC session, which keeps the publish-ready claim. A snapshot of the spec is vault/04 Engineering/Pass 2 Spec.md.
1. **Saving and round rewards come before the Round Toy gate.** D25's stage order, D56 item 2 ("The yard is frozen at what chunks 1-3 built until that gate") and D29's freeze are relaxed for exactly the items in this entry. The R4 items "the DataService review and SMOKE-3 in the game; the save gains played boards, personal bests, medal counts; Glow from rounds into the yard with the daily cap and the first-round grant" move into pass 2. The league window stays in R4. D57's "R2 resumes after the pass-1 phone check" is waived: the pass-1 phone check runs inside the pass-2 phone script. The Round Toy gate is run on the pass-2 build: its marks are read with rewards, Next and saving on, and "points rising from round 1 to round 3" is compared within one recipe (a Classic 5 round is never compared with a Tight 5 one).
2. **Saving is live on DEV only.** Store `GlowyardProfiles_v1` in the DEV experience (D51), schema version 0, with the template in build/pass2/spec.md. In Studio the in-memory mock is used, unless the Workspace attribute `GlowyardStudioSaves` is true, and then the store `GlowyardProfiles_v1_studio`; Studio never writes the phone store. A server whose code is older than a stored profile refuses it and kicks with a rejoin message instead of writing it. A profile with a wrongly typed field is repaired, not refused. Every DEV publish is followed by restarting the servers. DataStore use stays as before: UpdateAsync only, the session lock with its 600 s expiry, BindToClose with 30 s, and the per-server budget of 60 + 40n per minute.
3. **A finished round pays Glow into the yard:** Bronze 120 s, Silver 180 s, Gold 240 s, Sun 300 s of the yard's base rate, never scaled by anything bought; no medal pays nothing. The first round that scores (no earlier recorded round scored any points) pays at least 180 s. The first 15 paid rounds each UTC day pay in full; later ones pay 25%. The reward lands in the same step that records the round, so a save holds both or neither. A round still in progress when the player leaves or the server closes is ended as Done if the player made at least one edit, and is then recorded and paid like any finished round; an untouched round is dropped, unpaid and unrecorded. A board counts as played when its round begins. Round rules, par and the medal thresholds do not change.
4. **Next and Deal ship** (Round Toy Contract R2 rules 1-4, on the saved history). The guided round's hint is one place, flip or pick-up step that raises the best, shown at GO and after each 10 s stall, at most 8 per round, computed by `Round.hint` from the round's own session and never from BoardAnswers. Pair hints, move hints, the Recipe row and the Keeper's line are pass 3. With no Recipe row, Next follows Deal rule 1 with no `want`: Classic 5 after the 2nd medal, and with no chip a player cannot go back to Tight 5 until pass 3. Single-step hints raise the best and reach Bronze but do not light a crossing (a probe: 0 of the 13 easy Tight 5 guide boards), so D27's crossing lesson moves out of the guided round: it is the yard walk of item 6, at home, inside the first two minutes, and Play's pulse waits while that walk is in progress (at most 120 s).
5. **The board look changes server Base colours and materials** through `Palette` and `BoardSkin` in `YardBlueprint`. Part counts, names, sizes and positions stay (base 39, pieces 5, beam 2, classesWhenFull). Rock shadows, geode tips and the crossed marker are client-only parts in `Client.Board`.
6. **Teaching past the first mirror is derived from the yard's state and the saved round history.** No onboarding flags are saved. The yard walk (a crystal, two mirrors, one pick-up, one mirror) lights the first crossing; it ends itself once a crossing is lit or a walk tile holds some other piece. The idle buy cue stops once any crystal has been upgraded. A tap on a cued tile places the cued piece at the cued orientation.
7. **One sound toggle** that cycles all sounds on, music off, all off; saved in the profile as two booleans (music; all other sounds). The D57 sound approval still applies.
8. **The away moment.** When the time away is 60 s or more, an AwayPanel shows the Lantern's pay once per visit: the time and "+Glow", with no words. The Lantern stays 8 hours; its pay is measured on DEV (VISIT and FUNNEL lines, the phone script) before any change.
9. **Release blockers in pass 2:** the 9th player is kicked before any load, and serverSize is 8; a 7-step onboarding funnel (AnalyticsService, each step once per profile, in order) and two yard milestones (the second crystal, the first crossing) reported as custom events, once per profile; Loading waits up to 75 s while the save loads.
10. **Not authorised:** the shop or monetization going live (MonetizationService and StoreService stay unstarted), a production experience, invite (D40), badges, any change to round rules, par or medal thresholds, and any change to the Lantern's 8 hours. Owner-only: the store page, the ratings questionnaire, sound approval, the production experience, the approval of the board look (D52; the pass-2 board look is a DEV candidate until the owner approves it on the phone), and every deletion of a DEV profile (`data.sh delete` marks the entry deleted, the next join starts fresh, and Roblox purges it after 30 days; it runs only after the owner's yes in chat for that profile).
11. **Pinned values that change:** Kit.ROUND1 `glowAfter1` 218.5 becomes 563.5 and `glowAfter2` 230 becomes 575.0, because round 1's Sun now pays 300 s x 1.15/s = 345 Glow and round 2's 211 points earn no medal. The ROUND-1 driver begins boards 1001, 1002 and 1003 by id (`Kit.ROUND1.boards`), because `RoundService.pick` deals through Deal. SMOKE-1's module count goes from 39 to 46. Golden `boot.chunk` goes from P1 to P2. Golden's five `bootModules` lists gain the modules the Main files now require (DataService, ProfileSchema, SettingsService, FunnelService; AwayPanel), and `Kit.ROUND1.hud` gains `SoundToggle` and `Next`, because pass 2 boots them. No other pinned value moves.
*Why:* the owner wants a publishable game, and a game that forgets the player cannot be published. Saving is the one change that can lose a player's progress, so it comes first, behind an adversarial review, a harness, a Route A task on a throwaway store and a read-back of a real phone save. Rewards, Next and the guided hint are what make a saved round history worth having. The board look answers the lead's v20 review (near-black tiles, invisible rocks and geodes, brown dull crystals, a ghost that reads as a glowing ball, islets invisible before first light).
