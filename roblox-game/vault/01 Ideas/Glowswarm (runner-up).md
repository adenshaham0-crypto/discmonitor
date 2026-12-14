---
tags: [glowyard, idea, concept]
status: not-chosen
lens: "monetization first (ethical)"
---
# Glowswarm

> Build a drone swarm. Paint the night sky. Win the crowd.

Generated independently by a designer agent working from the **monetization first (ethical)** lens, then scored by three judges (see [[Judges' Verdicts]] and [[Ideas Overview]]).

**Genre:** Incremental show tycoon (Simulation) with a one-button timing skill layer and collect-and-display sky shapes

## Fiction
Lumen Bay retired its fireworks because the bangs scared the harbor seals. Now the city lights its nights with silent drone swarms, and every rooftop belongs to a Sky Conductor. You are the newest one: a cracked launch pad, 12 second-hand drones, and Pip, a lead drone with one bent rotor who gives you hints. Put on a better show than the next rooftop and the fans on the plaza literally walk over to watch yours. Fill the sky, win the bay, then take the swarm on a World Tour through eight cities (Lumen Bay, Dune Harbor, Frostline, Canopy City, Coral Terraces, Mesa Lights, Cloudport, Orbit Dock), each with its own skyline and a richer crowd. Nothing is destroyed, stolen or fought: the only contest is whose sky looks best.

## First 60 seconds
0-3 s: You spawn on your own rooftop pad at night. 12 glowing drones already hover overhead in a ring, other players' shapes are visible across the bay, and the camera auto-frames your patch of sky (no camera work needed). Bottom-right, in the right-thumb zone, are two big buttons: RING and TRIANGLE.
3-8 s: A ring around the buttons fills over 4 seconds and turns gold. Pip says "Tap when it's gold!". You tap TRIANGLE: all 12 lights glide into a triangle, the 10 block-fans below jump, and "+72 Glow PERFECT" pops.
8-20 s: You tap back and forth 3 more times; the combo reaches x4. A BUY DRONE button (first one costs 15 Glow) pulses above the shape buttons. Hold it: 8 new drones lift off the pad one by one with light trails and join the swarm.
20-35 s: At 20 drones a card slides in: "New shape: HEART (free)". You tap HEART and a pink heart fills your sky. A speech bubble rises from the crowd: "We want STAR!" with a note that STAR unlocks at 30 drones.
35-50 s: You buy up to 30 drones, unlock STAR, and tap it while the request is live: x3 burst. Six fans run across the bridge from the plaza to your pad: "Fans +6: +6% Glow".
50-60 s: The goal strip at the top reads "Next: 60 drones for ROCKET" and "Sky Jam in 4:10". You own about 30 drones and 4 shapes, have landed about 10 morphs, and know the whole game: tap on gold, buy drones, unlock shapes.
Left thumb is only needed for walking (optional in the first minute). There is no blocking tutorial; Pip's hints are one-line and dismiss themselves.

## Core loop
One verb: MORPH. Every tap reshapes your whole swarm into another shape from your setlist and pays out.
- Passive income: Glow per second = drones x Lumen level (x1.5 each) x (1 + Show Power of every shape you own) x city multiplier x fan bonus x pass/boost multiplier (hard cap x5).
- The hype ring refills 4.0 s after each morph. First 2.0 s: locked. Tap at 3.4-4.8 s: PERFECT, pays 6 s of income x (1 + 0.1 x combo). Any other time: GOOD, pays 2 s of income and combo drops by 2. There is no fail state.
- Combo cap is 2 x setlist slots (3 slots at start, 4 at 60 drones, 5 after the first World Tour).
- Requests: about every 20 s the crowd asks for one specific shape from your own setlist; morphing to it within 8 s triples that burst.
- Perfect active play earns roughly 5x idle income, so playing is always the best option.
- Spend Glow on drones (the n-th costs 15 x 1.07^(n-13); each adds 1 base Glow/s and one more light in the sky), Lumen levels (500 x 6^L) and new shapes (gated by drone count: Heart 20, Star 30, Rocket 60, Cat 80, Crown 100, Saturn 150, up to Dragon at 300).
- Hype (0-100) rises only from timing skill: +8 Perfect, +2 Good, +12 request hit. Every 15 s a pool of 25 fans per player on the server redistributes toward the pads with the most Hype; each fan at your pad is +1% Glow, up to +60%.
The server owns all timing, costs and payouts; the client only sends "morph to slot N" and draws the result.

## Session loop
A 10-20 minute session:
1. Join and collect Residency earnings: your swarm performed while you were away at 25% of idle income for up to 3 hours.
2. Claim today's step on the 7-step Opening Night ladder and look at the 3 daily Setlist Challenges (the same for everyone that day, so friends can compare).
3. Perform toward the goal strip's next unlock; a new shape or setlist slot lands every 2-4 minutes early on.
4. A Sky Jam starts on every wall-clock 10 minutes (:00, :10, :20...). For 60 seconds every swarm on the server flies to the Jam Spire and merges into one giant shape, and each Perfect morph fills a shared meter. Bronze, Silver and Gold pay everyone 2, 5 or 10 minutes of their own income; Silver and above also give a Spark Capsule. Goals scale with player count, so it works alone.
5. Spend, rearrange the setlist, walk to a neighbour's pad to Cheer, and check the plaza leaderboards.
6. Leave with a clear note: "Residency running: earns for up to 3 hours."
Because a Sky Jam is never more than 10 minutes away, a new player has a concrete reason to stay past the 5-minute and 10-minute marks.

## Long-term loop
- World Tour (prestige): at 150 drones you can move to the next city. Drones, Glow and Lumen reset; shapes, mastery and cosmetics stay. Each city doubles income, re-themes your pad and the skyline behind it (so the server shows who is where on tour), and pays Tour Stars. Each tour needs 20 more drones than the last (150 up to 270). First tour takes about 45-60 minutes; the 8-city arc is roughly 15-25 hours for a free player.
- Tour Star perks (permanent): Hangar +20 drones (7 levels, 160 up to 300), Head Start +10 drones, Wider Gold Window +0.1 s, Quick Refill -0.2 s, Residency rate +5%, Fan Pull +10%.
- Shape Book: 24 core shapes bought with Glow, 12 Rare shapes from Spark Capsules. Capsules are earned only through play (Sky Jams, dailies, challenges); neither Robux nor Glow can buy them and no purchase changes their odds. A new shape is guaranteed at least every 5th capsule and the odds are shown anyway.
- Mastery: perform a shape 50, 250 and 1,000 times for Bronze, Silver and Gold frames, each adding 10% of that shape's Show Power.
- Weekly: all-time Fame board plus a weekly Best Perfect Streak board that spending cannot move.
- Weekend Festival (Sat-Sun UTC): Sky Jams pay double and a festival Rare shape joins the capsule pool; it returns on later festivals, so nothing is ever a last chance.
- Content is data: a new shape is one 24x24 mask string or one parametric generator; a new city is one palette-and-skyline row. Weekly updates are new rows, not new assets.

## Originality note
Borrowed genre conventions only: exponential cost curves, prestige resets, offline earnings, a x2 pass, scheduled server events. The identity is its own: a drone light-show fiction (Lumen Bay, Sky Conductors, Pip), a core verb where every tap redraws a picture in the sky, a swarm drawn entirely on the client from a few replicated numbers, and rivalry through fans walking to the best-timed show instead of raiding or stealing anyone's things. It deliberately avoids the current collect-and-steal package (no bases to raid, no loot carrying, no hatching) and uses no names, characters, maps or art from any existing game. Shapes are generic pictorial icons generated from code. Caveat: roblox.com and create.roblox.com are not reachable from this session, so I could not search the catalog; search the name "Glowswarm" and scan for near-identical drone-show tycoons before publishing.

## World built from primitives
Style: neon low-poly night. All of it is generated at runtime from seeded part lists.
- Lighting: ClockTime 0, deep navy ambient, one Bloom and one ColorCorrection effect, light Atmosphere haze. Neon material does most of the work.
- Bay: one huge dark glassy Part as water, with thin neon buoy cylinders.
- Harbor Plaza: a 120-stud cylinder disc with concentric neon ring inlays. In the centre stands the Jam Spire, a stack of tapering cylinders with slowly rotating Beam rings. Two leaderboard slabs with SurfaceGui text. A few harbor seals made of two balls and a wedge sit on rocks.
- 12 pad towers in a ring 220 studs out: each a 40-stud block tower with seeded strips of lit neon windows, a round pad on top, a wedge console, racks of tiny cylinders where unlaunched drones sit, wedge-stepped bleachers, and a neon-railed bridge to the plaza. A HUD button also teleports between pad and plaza.
- Skyline sector behind each pad: 15-25 blocks of seeded heights with wedge roofs and blinking antenna lights, coloured by the owner's current city. Frostline is ice-blue glass with white wedges; Dune Harbor is sandstone with amber neon; Canopy City is cylinder trunks with green ball canopies; Orbit Dock is metal truss with a rotating ring. A full server reads as a patchwork of districts.
- Drones: 0.5-stud Neon balls, anchored, no collision, no shadows, created only on each client and moved with BulkMoveTo. Each shape is drawn on a 90x60 stud canvas 50 studs above the pad, tilted toward the plaza, so the plaza is an amphitheatre of sky pictures. 3D shapes (Saturn, Jellyfish, Helix) rotate slowly. Morphs ease each drone along a staggered path. PointLights sit on only 8 lead drones.
- Fans: two-part figures (cylinder body, ball head) with a thin neon glowstick, rendered client-side, bobbing and jumping, running along bridges when the pool redistributes.
- Pip: a ball, four small cylinder rotors, a neon eye.
- UI: built in code from Frames with UICorner, UIStroke and UIGradient, built-in fonts, abbreviated numbers, large buttons clustered in the right-thumb zone, scaled for small landscape phones.

## Monetization as proposed
| Item | Type | Robux | What the player gets |
|---|---|---|---|
| Quick Warp | developer product (repeatable) | 25 | Instantly pays 30 minutes of your current idle show income. The exact Glow amount is shown before the prompt and the server never grants less than was shown. Limit of 5 Warps of any size per day as a spending guard. Later this is also the rewarded-video reward (13+ only, behind a flag, once the game is ads-eligible). |
| Rookie Kit | game pass | 49 | Start every city with +15 drones (applies again after every World Tour), plus the Rookie Blue palette and a blue antenna for Pip. |
| Sunset Soda Palette | game pass (cosmetic) | 49 | A five-colour orange-pink-violet palette for every shape you fly. Visible to the whole server. No gameplay effect. |
| Crowd Surge | developer product (repeatable) | 79 | Everyone on the server earns x2 Glow for 15 minutes; the buyer's display name is credited in the feed. Extra purchases extend the time (up to 60 minutes queued). If the server closes or the buyer leaves, unused minutes are banked to the buyer and resume next session. |
| Long Warp | developer product (repeatable) | 99 | Instantly pays 3 hours of your current idle show income, shown as an exact Glow amount before purchase. Counts toward the 5-per-day Warp limit. |
| Aurora Palette | game pass (cosmetic) | 99 | An animated palette whose colours drift slowly through green, teal and magenta. No gameplay effect. |
| Comet Trails | game pass (cosmetic) | 129 | Your drones leave light trails during every morph. No gameplay effect. |
| Hangar Expansion | developer product (repeatable, max 5) | 129 | +20 permanent drone capacity, kept through every World Tour. Five purchases take the cap from the free maximum of 300 to 400. Every shape, including the 300-drone Dragon, is reachable without it. |
| Auto-Conductor | game pass | 149 | Performs a Good morph automatically every time the ring is ready while you are in the server, about 1.75x idle income. It never lands Perfects, builds little Hype and adds nothing to Sky Jams, so playing by hand still earns about 3x more. |
| Long Residency | game pass | 199 | Offline earnings rise from 25% of idle income for up to 3 hours to 50% for up to 12 hours. |
| Mythic Shapes Pack | game pass (cosmetic) | 199 | Five extra shapes for your setlist: Phoenix, Kraken, Unicorn, Thunder Wolf, Samurai Helm. They add no Show Power; they are looks only. |
| Encore Slots | game pass | 249 | +2 setlist slots (5 becomes 7), which raises the combo cap from 10 to 14 and the peak Perfect burst from x2.0 to x2.4. |
| Mega Warp | developer product (repeatable) | 299 | Instantly pays 12 hours of your current idle show income, shown as an exact Glow amount before purchase. Counts toward the 5-per-day Warp limit. |
| Double Glow | game pass | 399 | Permanent x2 on all Glow you earn: show income, morph bursts, Sky Jam payouts and offline earnings. |
| Headliner VIP | game pass | 799 | +25% Glow, a gold Headliner tag on you and your pad, the Gold Rush palette, twin spotlight beams on your pad, and double daily ladder rewards. |
| Showrunner Bundle | game pass | 1499 | Everything in Auto-Conductor, Long Residency, Encore Slots, Double Glow and Headliner VIP (1,795 Robux separately at default prices, so 296 less). Labelled as a bundle, never as a sale. The shop computes the saving from the player's live prices and hides the bundle if buying the passes they still lack would be cheaper. |
| Tour Crew (phase 2, not in MVP) | Robux subscription | 99 | Monthly: +15% Glow, one free Quick Warp per day, and one palette per month that is kept forever. Offered only where PolicyService allows subscriptions. |

## Retention hooks
- Day 1: a new shape, slot or upgrade every 2-4 minutes, with the goal strip always showing the next unlock and its exact requirement.
- Sky Jam on every wall-clock 10 minutes gives a reason to stay past the 5-minute qualified-session mark and the 10-minute Creator Rewards mark.
- Residency: offline earnings for up to 3 hours (12 with the pass), collected with one tap on return.
- Opening Night ladder: 7 daily steps (10 to 45 minutes of income, capsules on days 3 and 7). Missing a day moves you back one step instead of resetting.
- Three daily Setlist Challenges seeded by the date, identical for all players; finishing all three gives a Spark Capsule.
- Shape Book completion: 24 core plus 12 Rare shapes, each with Bronze, Silver and Gold mastery.
- World Tour across 8 cities with permanent Tour Star perks; the first tour lands inside the first hour.
- Weekend Festival with double Sky Jam rewards and a returning festival shape.
- Weekly Best Perfect Streak board that resets every Monday and cannot be bought.
- Weekly content drops are data rows (shapes, palettes, cities), so a solo developer can keep the cadence.

## Social hooks
- Every show is visible to the whole server: pads ring the plaza and each sky canvas faces it.
- Fans physically walk to the pad with the best Hype. Hype comes only from timing skill, so a new free player can out-pull a big spender; the bonus is extra income only and nobody loses anything.
- Sky Jam merges every swarm into one giant shape with a shared meter and shared rewards.
- Cheer: stand on another pad and tap Cheer to give them +10 Hype; both players get +5% Glow for 5 minutes.
- Crew bonus: +10% Glow while a Roblox friend is in the same server, which rewards co-play days.
- Crowd Surge benefits the whole server and credits the buyer by display name.
- Your skyline district shows your current tour city, so progress is readable from across the bay.
- Show Cam hides the HUD and frames your shape for a screenshot or clip; the built-in game invite prompt sits next to it.
- No reliance on text chat and no player-typed text anywhere, so it works under age-banded chat and stays eligible for younger audiences.

## MVP systems (as estimated by the concept author)
- Pure Logic/Economy: drone cost curve and bulk buy, Lumen costs, income formula, multiplier stacking with the x5 cap, burst and combo math, offline accrual, Warp amounts.
- Pure Config/Shapes + Logic/Formations: shape data (24x24 mask strings and parametric 3D generators) and a sampler that returns exactly N points for any N from 12 to 400, deterministically, with stable ordering for smooth morphs, normalised bounds and a colour-zone index per point.
- Pure Logic/Conductor: ring timing classification (locked, Good, Perfect) from server timestamps with a latency grace, combo rules, seeded request scheduling, Hype gain and decay.
- Pure Logic/Crowd: fan pool allocation across pads with largest-remainder rounding, floor and cap.
- Pure Logic/Tour: prestige eligibility, Tour Stars, perk tree costs and effects, city table.
- Pure Logic/SkyJam, Logic/Daily, Logic/Capsule: wall-clock schedule from a passed-in time, goal scaling by player count, reward tiers, streak ladder with step-back, date-seeded challenges, earn-only capsule roll with pity and an odds table.
- Pure Logic/Entitlements: turns live pass ownership plus profile counters into effective perks; bundle arithmetic from fetched prices.
- Pure Server/Logic/Migrations: profile schema v1, migration chain and sanitizer, with Lune specs for every pure module above.
- ShowService (server): authoritative per-player show state, morph remote validation and rate limiting, 1 Hz income tick, compact replicated state (shape id, start time, palette, visible drone count).
- UpgradeService (server): buy drones (x1, x10, max), Lumen, shapes, setlist editing, World Tour.
- CrowdService, SkyJamService, SurgeService (server): fan redistribution, 10-minute event, server-wide boost timer with banked minutes.
- Monetization wiring on the existing MonetizationService and ReceiptLedger: Warp, Crowd Surge and Hangar handlers that save before acknowledging, live pass checks on join and after prompts with nothing pass-related persisted, the daily Warp limit, a neutral Roblox Plus prompt in the shop footer, all prices fetched at runtime.
- WorldBuilder: bay, plaza, Jam Spire, 12 pad towers, bridges, seeded skyline sectors per city theme, lighting and post effects, leaderboard boards.
- LeaderboardService: OrderedDataStore for all-time Fame written on autosave, MemoryStore sorted map for the weekly streak board.
- Telemetry: onboarding funnel (first morph, first Perfect, first drone, first shape, 5 minutes, first Sky Jam, first tour), economy sources and sinks, shop funnel.
- Client SwarmRenderer: pooled neon parts, BulkMoveTo, staggered easing, palettes, trails, level-of-detail caps (own swarm 400, others 150, low quality 60) and automatic quality drop on slow frames.
- Client CrowdRenderer and FX: fans, Glow pops, spotlights, Pip.
- Client HUD: Glow counter, hype ring, setlist buttons, request bubble, goal strip, Sky Jam timer, fan meter.
- Client panels: Hangar, Shape Book, Tour map and perks, Shop, Daily, Settings (quality, Show Cam).
- Onboarding: Pip's non-blocking one-line hints and contextual button pulses.

## Risks
- Performance on low-end Android: a full server can mean about 2,000 moving neon parts per client. The level-of-detail caps and quality drop are designed for this but cannot be verified off-platform; test on a real phone early.
- Loop depth: one-button timing may go stale after 20 minutes. Requests, mastery, Sky Jams and tours are the answer; watch 5-minute survival and D1, and keep a duel mode in reserve.
- No custom audio: drone shows are quiet by nature, which hides the gap, but feedback has to come from motion, haptics and screen effects.
- Shape readability at 12-40 drones: low counts need hand-tuned masks; preview them as ASCII under Lune before shipping.
- Timing fairness under mobile latency: the 1.4 s Perfect window and server grace should cover it, but high-ping players may still see Goods they felt were Perfects.
- Warps are consumable and scale with income, so heavy buyers could skip through content; exponential costs and the 5-per-day limit bound this, at some cost to top-end revenue.
- Bundle and saving figures vary per player under regional pricing and Plus discounts; the shop must compute them from live prices or it risks a misleading claim.
- Platform details that moved in 2026 need re-checking in Studio: the pass ownership API signature, pass free trials, and the friend-check call used for the Crew bonus.
- Reach: a new game is shown only to age-checked 16+ users until the owner completes verification, 2FA, the content questionnaire and the 1,000 Robux fee or a Plus subscription. Those are human-only steps.
- Name and concept were not checked against the live Roblox catalog or trademarks from this session.
- Revenue expectations should stay modest: the third-party conversion and ARPDAU benchmarks are low confidence and the median paid-out creator earned about $1,500 in a year.
- Fan rivalry could feel discouraging to younger players in a server of experts; it is bonus-only, but watch first-session bounce in full servers.

**Estimated Luau lines:** 6500
