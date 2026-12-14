---
tags: [glowyard, idea, concept]
status: chosen
lens: "craft / feasibility first"
---
# Glowyard

> You get one beam of light. Bend it through everything.

> [!warning] This is the original pitch, kept as written
> Its numbers (10 tiers, 60 s stars, a 25M Sunrise, 6 Beacon charges, the lens and geode rules) were replaced after simulation. The current game is in [[Game Design Document]], [[Beam Rules]] and [[Economy and Balance]]; the reasons are in [[Decisions]].

Generated independently by a designer agent working from the **craft / feasibility first** lens, then scored by three judges (see [[Judges' Verdicts]] and [[Ideas Overview]]).

**Genre:** Puzzle-incremental: a light-routing yard tycoon (simulation core with a spatial strategy layer), 8-player servers, mobile-first.

## Fiction
The sky over the Glass Sea has gone dark. Every player is a Keeper with a small yard floating on the black water and one Sunseed: a caged spark that fires a single beam of light. Crystals only glow while the beam touches them, and glowing crystals produce Glow, the only currency. In the middle of the sea stands the dead Beacon. Stars still fall; catch them with your beam and the Beacon charges, and when it lights, the Aurora returns for everyone on the server. Tone is calm, bright and toy-like: no enemies, no combat, no horror, aimed at a Minimal/Mild content rating.

## First 60 seconds
0-5s: You spawn on the edge of your 5x5 yard with the camera already angled over it. The Sunseed is firing a gold beam straight across the yard into the dark, hitting nothing. One dull crystal sits two tiles off the beam. One tile on the beam pulses with a ghost mirror and the word "Tap". No text box, no blocking tutorial.
5-10s: Right thumb taps the tile. A mirror drops in with a bounce, the beam snaps 90 degrees into the crystal, the crystal turns neon, "+1" numbers float up and the Glow counter at the top starts ticking.
10-25s: At 10 Glow the Crystal button in the bottom tray (three big thumb-zone buttons: Mirror, Crystal, Expand) pulses. Tap it, tap any tile on the beam: second crystal lit. A one-line hint appears: "Longer beam = more Glow (+3% per tile)". The beam-length badge shows "8 tiles x1.24".
25-45s: You start with 3 mirrors. Tap a placed mirror to flip it (/ to \), hold and drag to move it. You snake the beam so it runs farther before reaching the crystals and watch Glow/s jump from 2 to about 5.
45-60s: The first Starfall: a streak with a trail drops from the sky onto an unlit tile and a 30-second ring appears. "Catch it with your beam". You flip one mirror, the beam sweeps onto the tile, particles burst, and you get a lump of Glow (90 seconds of income, minimum 250 on the first one), exactly enough to press Expand and grow the yard to 6x6. The goal chip then reads "Next: light 5 crystals at once".
PC is identical with mouse clicks; R rotates, right-click picks up. A Yard View button gives a top-down camera for easy thumb editing.

## Core loop
Route, light, earn, buy, re-route (10-40 second cycles).
The whole economy is one deterministic rule set, evaluated by a pure module:
- The beam enters the grid from the Sunseed and travels tile to tile in 4 directions. Mirrors turn it 90 degrees. Rocks stop it. It passes through crystals and lights them.
- Each lit crystal pays its tier value per second x (1 + 0.03 x tiles the beam has travelled so far). A crystal lit on both axes (the beam crosses itself there) pays x1.5.
- Prisms (unlock at 7x7, max 4) split the beam into two branches at 70% power each. Lenses (8x8, max 3) multiply everything downstream by 1.5. Tunnel pairs (after first Sunrise, max 2) teleport the beam.
- 10 crystal tiers paying 1 / 6 / 40 / 250 / 1.6K / 10K / 65K / 420K / 2.7M / 18M Glow per second. New crystal costs 10 x 1.18^owned; tier upgrades cost 120, 1.5K, 20K, 250K, 3.2M, 40M, 520M, 6.8B, 90B. Crystal cap is N^2/4, mirror cap is 2N for an NxN yard.
- Yard expansions: 6x6 250, 7x7 6K, 8x8 150K, 9x9 4M, 10x10 120M, 11x11 4B.
- Each yard is generated from a seed: about 8% rock tiles and 3 fixed geodes (always one tier above your best crystal) in awkward spots, so every yard is a different puzzle.
Glow accrues server-side from rate x elapsed time (no per-tick loop); every layout change settles at the old rate first.
Active skill beat: every 50-80 seconds a Starfall lands on an empty unlit tile for 30 seconds. Sweep the beam through it to bank 90 seconds of your peak Glow/s; consecutive catches build a streak worth +10% each up to +100%. If your beam already lights every open tile, stars are caught automatically (the mastery goal).

## Session loop
A 10-20 minute session:
1. Join and collect the Lantern: Glow stored while away (50% rate, up to 4 hours for free players), plus the daily gift.
2. Spend it: upgrade crystal tiers, buy a mirror or prism, expand the yard. Each purchase changes what the best route is, so you re-route.
3. Catch 6-10 Starfalls while you tinker. Every catch on the server adds 1 charge to the Beacon. At 6 charges per player present, the Aurora starts: x2 Glow for everyone for 3 minutes, with the sky lighting up. Solo that is roughly every 7 minutes; a full server of 8 reaches it at the same pace together.
4. Walk a glass bridge to a neighbour's yard, look at their route, tap their Spark Post (both of you get +5% Glow for 10 minutes, stacking to +25%).
5. Tick off 2-4 goals from the always-visible goal chip (40 sequential milestones such as "beam length 30", "cross-light a crystal", "catch 3 stars in a row"), each paying Glow or a free beam colour.
6. Leave with a clear next target on screen ("7x7 in 2.1K Glow") and the Lantern filling.
Pacing targets to validate with a headless bot run on the pure modules: about 3 Glow/s at minute 1, 80/s at minute 5, 4K/s at minute 15.

## Long-term loop
Sunrise (prestige): once a run has earned 25M Glow (target 60-90 minutes of total play, so session 2 or 3) you can trigger Sunrise. Yard, crystals and Glow reset; you gain Rays = floor(sqrt(runGlow / 25M)), each worth +10% Glow forever. You are shown 3 freshly generated yard seeds (rock and geode layouts previewed in miniature) and pick one for free, so every run is a new puzzle you chose. Sunrise 1 unlocks Tunnels; later Sunrises raise the geode count and add harder yard templates.
Long collections: 40 goals at launch, 8 free beam colours, two all-time boards (Brightest Yard and Longest Beam, a pure skill stat).
Day 8-28 content is data, not art: new piece rows, new yard templates, new goal rows. Planned week-2 update on the same simulation module: the Daily Beam, one seeded yard per day with the same fixed pieces for everyone and a daily leaderboard (no purchases affect it). Scheduled weekend Meteor Showers (real fixed times from config, triple Starfall rate) give a server-wide reason to return.

## Originality note
Mirror-and-beam routing and incremental income are both genre conventions; the package here is its own: one persistent beam is the entire economy, with a +3% run-up bonus per tile travelled, cross-lit crystals, a "catch the falling star with your beam" re-routing beat, a co-operative Beacon that turns individual catches into a server-wide Aurora, and seeded yards you choose between at Sunrise. No raiding, stealing, pets, eggs or hatching, so it does not borrow the signature loop of any current chart leader. Name, fiction (Keepers, Sunseed, Glass Sea, Beacon), terms and look are new.
Check performed: two quick web searches on 2026-12-14 (search snippets only, not the Roblox catalogue). No game named Glowyard surfaced. The nearest Roblox titles found were a level-based mirror/laser puzzle game (Mirror Muse, roblox.com/games/295733863) and a beam-themed "+1" incremental; neither combines beam routing with a persistent yard economy, and this design copies neither one's levels, characters or structure. The name must still be searched inside Roblox itself before publishing.

## World built from primitives
Style: neon on midnight. Dark surfaces make Neon parts, lights and Beams do all the work, which is exactly what primitives are best at. Everything is created at runtime; particle emitters and beams use the engine defaults with no uploaded textures.
- Lighting: ClockTime 0, deep indigo Ambient, an Atmosphere instance for purple haze, one Bloom effect (all code-created, no assets). R15-only avatars.
- Glass Sea: one 2048x2048 near-black part, Glass material with Reflectance 0.3, so every beam and crystal reflects. About 300 tiny neon balls on a far dome as stars, placed from a fixed seed on the client.
- Yards: 8 slabs in an octagonal ring (radius about 170 studs) around the Beacon. Each slab is a 72x4x72 dark block with thin neon trim strips and wedge keels underneath so it reads as a floating island. Tiles are 6x6 studs with a subtle two-tone checker; locked tiles are dimmer.
- Sunseed: a 2.5-stud neon ball inside a slowly rotating cage of four thin gold Metal cylinders and two discs, with a warm PointLight and a spark emitter.
- Beam: 0.35-stud neon cylinder segments along the traced path plus a wider Beam object for the halo; a bright bead with a Trail runs the path every 2 seconds and each crystal pops a number as it passes.
- Mirror: a thin glass slab at 45 degrees with neon edge strips on a cylinder pedestal; flips with a 0.15s tween.
- Crystal: a cluster of 3-5 stretched blocks capped with wedges, shape seeded per crystal so no two match; dull Glass when unlit, Neon plus PointLight plus a Highlight pulse when lit; colour by tier.
- Prism: two wedges forming a triangular glass prism, child beams tinted cyan and magenta. Lens: an upright glass disc with a neon rim. Tunnel: two octagonal gates of 8 small blocks with a swirl emitter. Rocks: dark wedge clusters. Geodes: rocks with neon crack lines.
- Beacon: stacked tapering cylinders 120 studs tall with a glass lantern room and a giant neon ball; a ring of 24 neon segments is the charge bar. During Aurora, wide curved Beams in green-to-violet sweep the sky, the lantern throws rotating light beams and Ambient tweens brighter.
- Glass bridges link every yard to a central plaza with two leaderboard obelisks (SurfaceGui built in code). Each yard gate has a BillboardGui with the owner's display name, Glow/s and beam length.
- UI: rounded Frames with UICorner, UIStroke and UIGradient, built-in fonts, abbreviated numbers, three large bottom-tray buttons in the thumb zone.
Replication is tiny: the server owns each yard as a compact layout string in an attribute; every client renders pieces and beams from it using the same pure tracer, with pooled parts and no pulse effects on yards farther than about 150 studs. A full yard is roughly 400 parts; the static world about 1,500.

## Monetization as proposed
| Item | Type | Robux | What the player gets |
|---|---|---|---|
| Double Glow | Game pass (permanent, checked live, never saved) | 249 | All Glow you earn is doubled, online and in the Lantern while away. Stated as exactly x2 on the button. Benefit applies only while ownership is live, so trials and refunds are handled correctly. |
| Long Night Lantern | Game pass (permanent, checked live at join) | 149 | The away Lantern stores 16 hours instead of 4 and fills at 100% of your rate instead of 50%. The shop shows both numbers side by side. |
| Spectrum Pack | Game pass (cosmetic only) | 129 | 12 two-tone and rainbow beam palettes, 6 crystal glow styles and a yard trim colour. No effect on income. Free players earn 8 solid beam colours through goals. |
| Blueprint Book | Game pass (convenience) | 99 | Save up to 6 yard layouts and swap between them in one tap (everyone gets 1 slot free). Anything it does can also be done by hand, so it adds no exclusive gameplay. |
| Starter Kit | Developer product, one per account (recorded in the purchase ledger) | 79 | 3 mirrors and 1 lens that stay with you through every Sunrise, plus 5,000 Glow. They count toward the normal piece caps, so it is a head start, not extra power beyond what free players reach. |
| Light the Beacon | Developer product (repeatable, benefits the whole server) | 59 | Starts a 10-minute Aurora (x2 Glow) for every player in the server immediately, or adds 10 minutes if one is running (queue capped at 60 minutes). The buyer's name is announced. It can only help other players. |
| Time Skip: 1 hour | Developer product (repeatable) | 39 | Instantly grants 60 minutes of your own current Glow/s. The exact Glow amount is shown on the button before the prompt and the server grants at least that amount. The shop stops offering Time Skips after 6 in one day. |
| Time Skip: 8 hours | Developer product (repeatable) | 149 | Instantly grants 8 hours of your current Glow/s, exact amount shown first. A real bulk price: about 19 Robux per hour versus 39. |
| Time Skip: 15 minutes | Developer product (repeatable; also the fixed reward for opt-in rewarded video in phase 2, 13+ only, behind a feature flag) | 10 | Instantly grants 15 minutes of your current Glow/s, exact amount shown first. Deterministic, sold in the shop, so it qualifies as an ad reward once the game passes 2,000 monthly visitors. |

## Retention hooks
- Day 1: a reward inside 10 seconds, the first Starfall inside 60, a yard expansion inside 2 minutes, and a goal chip that always shows the next target with a progress bar.
- Away Lantern: the yard keeps glowing at 50% for up to 4 hours while you are offline, computed from saved timestamps. A reason to come back that never punishes being late; a full Lantern simply stops filling.
- Daily gift on a 7-day track paying 5 / 10 / 15 / 20 / 30 / 45 / 60 minutes of Glow, with a free beam colour on day 7. A missed day pauses the track instead of resetting it.
- Starfall streaks: a skill loop every 50-80 seconds that keeps hands busy during an otherwise idle economy and pushes first sessions past the 10-minute mark.
- Beacon and Aurora: a visible shared bar that fills about every 7 minutes, giving a reason to stay for one more.
- Sunrise prestige with a free choice of 3 new seeded yards, so each run is a fresh puzzle (Day 8-28).
- Mastery targets with no ceiling: Full Coverage (light every open tile), Longest Beam and Brightest Yard boards.
- Scheduled weekend Meteor Showers at fixed, published real times, plus the week-2 Daily Beam challenge on the same simulation code.

## Social hooks
- Your route is the brag: every yard is a unique glowing pattern visible from across the map, and Yard View hides the UI for a clean top-down screenshot to send to a friend.
- Co-operative Beacon: every star anyone catches charges the same bar, and the Aurora doubles income for all 8 players. Nothing a player does can reduce another player's progress.
- Spark Posts: visit a yard and tap its post so both players get +5% Glow for 10 minutes (stacks to +25%, once per pair per 20 hours). Works with no chat at all.
- Friend bonus: +10% Glow per friend in the same server, up to +30%, rewarding the co-play days the Home algorithm measures.
- Light the Beacon purchases announce the buyer by display name and benefit everyone, so spending reads as generosity.
- Two plaza leaderboards (Brightest Yard, Longest Beam) and a gate sign on every yard with the owner's Glow/s and beam length.
- No custom chat, no player-typed text, no external links: only default TextChatService, so there is nothing to filter or moderate.

## MVP systems (as estimated by the concept author)
- BeamSim (pure, about 380 lines): grid trace and payout for mirrors, crystals, rocks, geodes, prisms, lenses and tunnels, with a visited-state loop guard and a 256-segment cap. Shared by server (authority) and client (rendering).
- Catalog and Costs (pure, about 300): piece and tier tables, price curves, caps per yard size, expansion costs.
- Accrual (pure, about 180): settle Glow from rate x elapsed time, offline Lantern cap, multiplier stack (Rays, Double Glow, Aurora, Sparks, friends).
- YardGen (pure, about 220): own xorshift PRNG (no engine Random) placing rocks and geodes from a seed, with a flood-fill check that the entry tiles are clear and every geode is reachable.
- Profile (pure, about 320): schema defaults, validation, versioned migrations, compact layout string codec.
- Progress (pure, about 300): 40 goals, Sunrise and Rays math, daily gift track, Starfall schedule, reward and streak rules.
- ReceiptLedger (pure, about 120): idempotent reducer mapping a receipt to a grant keyed by PurchaseId.
- DataService (server, about 420): one key per player, session-locked UpdateAsync, backoff retries, jittered 3-minute autosave, PlayerRemoving and BindToClose flush, errored-load flag that blocks saving and purchases.
- YardService (server, about 430): plot assignment, intent remotes (place, rotate, move, remove, upgrade, buy, expand, Sunrise), validation through the pure modules, per-player rate limits, layout replicated as an attribute string.
- EventsService (server, about 300): per-yard Starfall, Beacon charge and Aurora timer, Spark Posts, friend bonus.
- StoreService (server, about 330): single receipt handler writing to the ledger and saving before acknowledging, live pass ownership checks at join and on use, Time Skip grants, policy checks, feature flags for phase-2 ads.
- LeaderboardService (server, about 150): two OrderedDataStores written on autosave, refreshed on a slow timer.
- WorldBuilder (client, about 340): lighting, sea, stars, ring of yards, bridges, Beacon.
- YardRenderer (client, about 560): piece factories from primitives, beam segments and pulses, part pooling, reduced detail for distant yards.
- BuildController (client, about 400): tap or click to tile, ghost preview, flip, drag-move, remove, Yard View camera.
- HUD and panels (client, about 650) on a small code-built UI kit: Glow and rate, piece tray, crystal upgrade popover, goal chip, Sunrise seed picker, daily gift, leaderboards, settings.
- ShopUI (client, about 260): prices fetched at runtime with GetProductInfoAsync (never hard-coded), exact Glow amounts on Time Skip buttons, neutral labels.
- FX (client, about 220): Starfall streak and burst, Aurora sky, number pops, tween helpers.
- Off-platform specs (about 800 lines, not counted in the estimate) run with a Luau CLI: BeamSim cases, cost curves, accrual edge cases, migrations, ledger idempotency, plus a greedy bot that plays the pure economy to check pacing.
- Deliberately left out of MVP: trading, subscriptions, rewarded video (flagged stub only), Daily Beam, tint filters.

## Risks
- Appeal: this is a thinking game in a market led by avatar-action and collect-and-display loops. It may bounce younger or more impatient players. Mitigations are the ghost-mirror hints in the first minutes and the Starfall beat; first-play bounce and 5-minute survival need watching from day one.
- Solved-layout stagnation: once a good serpentine route is found there is less to do. Rocks, geodes, Starfall re-routing and a new seeded yard at each Sunrise are the answer, but this is unproven until playtested.
- Mobile precision: tapping 6-stud tiles from a third-person camera can misfire. Yard View and snap-to-nearest-tile reduce it; needs testing on small phones.
- Economy balance: the exponential curves and the 25M Sunrise threshold are first guesses. They must be tuned with the headless bot before launch and with live config after.
- Content-rating question: placing fixed pieces on an 11x11 grid is not drawing or text, but a determined player could arrange crystals into crude shapes. The questionnaire must be answered accurately; if it is judged free-form creation the audience would be capped at 16+.
- Reach and revenue: a new game is visible only to age-checked 16+ users until the owner completes human-only steps (ID or age verification, 2FA, content questionnaire, 1,000 Robux refundable fee or a Plus subscription) and the game passes the engaged-player evaluation. The median paid-out creator earns about $1,500 a year; expectations should be modest and staged.
- Purchase correctness: receipts can arrive out of order, on join, or on two servers at once, and pass ownership can end (trials, refunds). The ledger and live checks are designed for this but need real Studio and live-server testing; the GetPassOwnershipAsync signature was not in the class reference as of 12 Dec 2026 and must be verified.
- Performance: 8 full yards means roughly 3,000 pieces' worth of parts plus beam segments on low-end Android. Pooling and distance-based detail are planned but unmeasured.
- Name: Glowyard was only checked with two web searches. It must be searched in Roblox itself, and changed if taken, before any branding work.
- Solo live-ops: the genre expects weekly updates and weekend events. Content is data-driven to make that feasible, but it is still a standing weekly commitment for one person.

**Estimated Luau lines:** 6000
