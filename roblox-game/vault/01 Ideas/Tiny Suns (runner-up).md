---
tags: [glowyard, idea, concept]
status: not-chosen
lens: "retention first"
---
# Tiny Suns

> Light a tiny sun, fill its sky with one-of-a-kind planets, and come back to find them still spinning.

Generated independently by a designer agent working from the **retention first** lens, then scored by three judges (see [[Judges' Verdicts]] and [[Ideas Overview]]).

**Genre:** Incremental collect-and-display with a light strategy layer: you build a personal clockwork solar system (an orrery), arrange planets for resonance bonuses, and prestige by going Supernova. Cozy, non-violent, Minimal maturity target.

## Fiction
The Big Dark is a toy-shelf universe whose lights went out. Every player is a Sunkeeper with a brass Spindle, a clockwork turntable floating in the dark. In the middle of every server swirls the Nebula Well, the last place where unborn worlds still drift. You strike a spark into a tiny sun, fire little dart-shaped Seekers into the Well to fetch worldlets, and set them spinning in lanes around your sun. Every completed orbit shakes loose Stardust. When a sun has burned bright enough it goes Supernova and is reborn as a bigger class of star, and your planets wait safely in your Vault for the next sky. No enemies, no loss: the fantasy is "this little solar system is mine, nobody else has these exact planets, and it keeps running while I sleep."

## First 60 seconds
No tutorial screens, only one pulsing control at a time. Left thumb is the default movement stick; right thumb rests on one 120 px round LAUNCH button bottom-right.

0-5 s: You spawn standing on your own Spindle facing a dim grey ball on a brass pedestal. One big button says LIGHT YOUR SUN. Tap: the ball turns neon orange, a light blooms, the lane rings on the floor light up one after another. +10 Stardust.

5-20 s: LAUNCH pulses with "Hold, release in the green". Hold with the right thumb: a ring sweeps back and forth every 1.2 s. Release in the green band (widened to 40% for your first 3 launches, 18% afterwards). A Seeker dart arcs from your launcher into the Nebula Well with a neon trail, returns in 2.5 s towing a glowing orb, and it unwraps above you: your first planet, with a generated name (for example "Pebblet Oru-7"). A bottom sheet shows Lane 1 / 2 / 3 as three fat buttons; tap Lane 1. The planet starts orbiting overhead and every pass through the gate arch pops "+3".

20-40 s: You start with 5 Seeker charges, so launch twice more. The first three finds are scripted, not random: a Tempo 2 common, a Tempo 4 common, then a ringed Tempo 3 uncommon. Placing the second next to the first lights a Beam between them: RESONANCE +25%. The Stardust counter visibly speeds up. Atlas chip shows 3/72.

40-60 s: At 25 Stardust the Upgrades button pulses: tap Spin Up (25) and every planet orbits 4% faster. The goal ribbon at the top now reads "Next: Lane 4 - 150 Stardust" with a progress bar, and under it "Supernova at 1M".

At 90 s a private mini comet shower drops 5 glowing shards on your own Spindle: run through them with the left thumb for bonus Stardust and +1 Seeker charge. By the 5-minute mark a player has 6-8 planets, 4 lanes, at least two resonance beams and has seen another player's Seeker trails or Supernova.

## Core loop
Every 30-60 seconds: (1) Hold LAUNCH and release in the green band. A Perfect release rolls the discovery table twice and keeps the rarer result; a miss still gives a normal roll. (2) Reveal a procedurally generated planet: one of 72 species (6 Nebula Depths x 12), a type (Rock, Gas, Ice, Lava, Crystal, Void), a Tempo (2, 3, 4, 6 or 8 beats per orbit; one beat = 1.5 s), 0-2 visible quirks (+15% yield each) and a generated name. Odds per Depth are fixed and shown behind a labelled Odds button: Common 60%, Uncommon 27%, Rare 10%, Epic 2.5%, Mythic 0.5%. (3) Place it in a lane or release it for Essence. Lane n pays x n per orbit, so outer lanes are better. Adjacent lanes whose Tempos are in a 1:2, 2:3 or 3:4 ratio resonate: a Beam links them and both get +25%. If every adjacent pair resonates (4+ planets) the system hits Grand Harmony: x1.5 and a visible pulse wave. The placement sheet previews ghost beams and the exact +/s change before you commit. (4) Stardust accrues continuously (server computes rate x time; the "+N" pops are cosmetic). Spend it on planet levels (+100% base yield per level, cost x1.15), Spin (-4% beat length per level, 25 levels) and the next lane (150 Stardust x 12 per lane after lane 3). (5) Seeker charges refill 1 per 40 s up to 5, online and offline.

Design rule that shapes everything: discovery is a sealed loop. Charges come only from time and play, odds only from timing skill, deeper Depths only from Atlas progress (8/9/10/10/11 of the previous page's 12 species). Stardust and Nova Cores never buy launches, charges or odds, so no purchase can touch a random outcome.

## Session loop
A 12-20 minute session: collect the "while you were away" summary (100% of your income for up to 8 hours, plus refilled charges), spend it, burn 5 stored launches, then keep launching as charges return (about 25-30 launches per 15 minutes). Rearrange lanes whenever a new planet breaks or improves resonance. Every 10 minutes on the wall clock (:00, :10, :20...) a 60-second Comet Shower hits the whole server: each player has 8 personal shards on their own Spindle (each worth 20 s of income; collect 5 for +1 Seeker charge), and if the server averages 8 shards per player everyone gets a 3-minute x1.5 Afterglow. The threshold scales with player count so it works solo. Check Today's Comet (a date-seeded modifier shared by all players that UTC day, for example "Ice planets x1.5" or "Tempo 3 resonates with everything"; tomorrow's is shown too) and re-tune your lanes for it. Push toward the next Supernova (first one lands at roughly 25-35 minutes of play, later runs 20-30 minutes each). Before leaving, send one Vault planet on a Wanderer orbit of 4, 8 or 20 real hours; it returns with a fixed reward (+2 / +5 / +14 Essence for that species and 30 / 60 / 150 minutes of income) and simply waits if you are late. Natural stopping point: "your sky keeps spinning for 8 hours".

## Long-term loop
Layer 1, Supernova: at 1M run Stardust the sun explodes (the whole server sees it and gets a 60 s +10% Starlight buff). Stardust, lanes, levels and Spin reset; every planet returns to the Vault and is never lost. You gain Nova Cores = floor(10 x sqrt(runStardust / 1M)) and spend them in a permanent 24-node Constellation tree (Stardust +25% per rank, start with lanes 4-6 open, cheaper levels, resonance bonus 25% up to 50%, offline cap 8h up to 12h, extra Wanderer slots, auto-place). None of the nodes touch Seekers.

Star classes: 7 suns (Ember, Red Dwarf, Amber, Gold, White, Blue Giant, Pulsar) unlock at 1 / 3 / 6 / 10 / 15 / 21 total Supernovas, with thresholds from 1M up to 100Qa. Each raises the lane cap (6 up to 12) and favours two planet types (+50%), so a different slice of your Vault is best each run and the resonance puzzle is re-solved every time.

Collection: the Atlas has 72 species across 6 Depth pages. Finishing a page gives +5% Stardust forever, a free corona style and 10 charges. Star Chart: every 40 launches at a Depth guarantees the next launch finds a species you are missing there, so completion is bounded, never hostage to luck. Mastery: duplicates and Wanderers give Essence; each species has 10 mastery levels at +10% yield, permanent. Atlas milestones are also the only source of Seeker upgrades (charge cap 5 up to 8, refill 40 s down to 25 s).

After 20 hours a typical player is on White or Blue Giant suns, has 4-5 Atlas pages, is chasing Mythic mastery and a 12-lane Grand Harmony. Designed but post-MVP (data rows plus small pure-module additions): Galaxy tiers after the first Pulsar Supernova (x3 Core gains and a Legacy lane whose planet keeps its level), a 4-week rotating Visiting Nebula with 6 extra species each and a published calendar, and a variant Atlas (species x quirk).

## Originality note
Uses genre conventions only (personal plot, incremental economy, offline earnings, prestige, collection book). The identity is its own: an orrery you stand inside, a hold-and-release launch into a shared Nebula Well, a Tempo resonance placement puzzle with visible beams, and a discovery system that is sealed off from everything money can touch. No characters, names, maps or mechanic bundle are taken from an existing game; there is no stealing, no eggs or pets, no dropper-and-conveyor layout.

Check performed: one web search on 2026-12-14 found no Roblox experience named "Tiny Suns" or "Sunkeepers". The nearest results were conventional space base-building tycoons (build a base on a real planet), which share the space theme but not this loop. That search is not exhaustive and I could not query Roblox's own search from this session, so do a manual exact-name check before publishing. Fallback names: "Sunkeepers", "Little Orbits". Search results consulted: https://www.roblox.com/games/16053146143 , https://www.roblox.com/games/83054433454287 , https://www.roblox.com/games/17754707982

## World built from primitives
Style: neon toy orrery in a dark sky. Everything static is emitted as pure Blueprint data (the project's existing Blueprint module), so layouts are unit-tested and previewable with tools/preview.luau before Studio is ever opened.

Lighting (all created in code): ClockTime 0, deep indigo ambient, Atmosphere, Bloom and ColorCorrection instances, engine night sky with stars and no sun or moon.

Map: 8 Spindles on a 200-stud ring around the Nebula Well, each joined by a translucent Glass bridge to a hub ring walkway that carries the leaderboards, the Today's Comet board and the calendar.

Spindle (about 60 static parts): a 96-stud dark Glass disc (flattened Cylinder) with a brass rim of 24 Metal blocks. Each lane ring is 2 parts: a flat Neon cylinder with a slightly smaller dark cylinder stacked on it, leaving a 0.4-stud glowing line. Sun pedestal: stacked Metal cylinders with 4 Wedge buttresses. Launcher: tilted Cylinder barrel on a block base at the rim, aimed at the Well. Gate: two cylinders, a block lintel and a Neon strip.

Sun: Neon Ball from 6 studs (Ember) to 16 studs (Pulsar), PointLight, corona ParticleEmitter, two counter-rotating translucent shells; colour by class (orange, red, amber, gold, white, blue, violet with two Beam jets).

Planets (4-10 parts each): Ball core 2-5 studs with material by type (Slate rock, banded SmoothPlastic gas using thin Cylinder discs, Ice, dark ball with Neon hot-spots for lava, Glass with Wedge spikes for crystal, black ball with Neon halo ring for void). Quirks add a visible part: flat translucent ring, 1-2 moon balls, frost cap, spikes, tilt, giant or tiny scale. A Trail coloured by rarity (grey, green, blue, purple, gold); Mythics also get a Highlight and sparkle emitter.

Effects: Seekers are a Wedge nose, Cylinder body and Neon tail with a Trail, flown along a client-side Bezier arc. The Nebula Well is 9 overlapping translucent Neon and Glass balls (8-30 studs, magenta, teal, violet) with drifting particle motes and spiral Beams; it flashes in rarity colour on Rare+ finds. Resonance is a pulsing Beam between two planets. Supernova: the sun swells x3, a white ColorCorrection flash, and a flat Neon cylinder shockwave expands across the map. Comet shards are small Neon wedge clusters with Trails and a landing ring.

UI (code only): dark navy panels with UICorner, UIStroke and rarity UIGradients, built-in fonts, abbreviated numbers, 44 px+ touch targets, goal ribbon top-centre, round LAUNCH button with a radial meter bottom-right, bottom sheets instead of tapping 3D objects.

Performance: the server stores only data (about 300 bytes of orbit descriptors per player). Clients animate every orbit from server time with the same pure function that computes income and offline earnings. Plots farther than 250 studs render core balls only; target under 1,500 parts in view on mobile.

## Monetization as proposed
| Item | Type | Robux | What the player gets |
|---|---|---|---|
| Starter Spark | game pass (permanent) | 49 | Stardust x1.25 forever, online and offline, plus the Spark trail style on all your planets. The shop shows your exact income before and after. |
| Bright Sun | game pass (permanent) | 199 | Stardust x2 forever, online and offline. Multiplies with Starter Spark for x2.5 total. Does not affect Seeker charges or discovery odds. |
| Long Night | game pass (permanent) | 149 | Away earnings cap raised from 8 hours to 24 hours at the same 100% rate. Free players can reach 12 hours through the Constellation tree. |
| Double Nova | game pass (permanent) | 299 | x2 Nova Cores from every Supernova, forever. Speeds up the permanent upgrade tree; every node is still reachable for free. |
| Aurora Pack | game pass (cosmetic only) | 129 | 6 sun corona styles, 6 orbit trail styles and 3 Spindle themes, visible to everyone. No gameplay effect. Free players earn other cosmetics from Atlas pages and the Daily Alignment calendar. |
| Time Warp 2h | developer product (repeatable, max 3 Time Warps per UTC day) | 39 | Instantly adds exactly 2 hours of your current Stardust income. The exact amount is printed on the button before the prompt opens. Stardust cannot buy launches, charges or odds. |
| Time Warp 8h | developer product (repeatable, shares the 3-per-day limit) | 119 | Instantly adds exactly 8 hours of your current Stardust income, amount shown before purchase. |
| Server Afterglow | developer product (repeatable, benefits the whole server) | 79 | x2 Stardust for every player in the server for 10 minutes, with a banner naming the buyer. If one is already running, yours queues after it, so it is never wasted. |
| Comet Board (v1.1, not in MVP) | game pass (permanent, convenience and cosmetic) | 99 | Rideable hoverboard built from primitives: +50% move speed and a trail colour picker. Labelled as not increasing any reward; every shower shard is reachable on foot. |
| Time Warp 20m (phase 2, behind a feature flag) | developer product, also the rewarded-video reward once the game has 2,000 monthly visitors | 15 | Exactly 20 minutes of current income. Sold in the shop at this price and offered as an opt-in rewarded video (13+ only, max 3 per day, never gates progress). |

## Retention hooks
- Away progression that fits the fiction: planets keep orbiting at 100% rate for 8 hours (12 with free upgrades). The return screen itemises orbits completed and Stardust earned, and often reads SUPERNOVA READY, which is the main pressure-free D1 hook.
- Seeker charges refill while away, so every return starts with 5-8 launches waiting.
- First Supernova tuned to 25-35 minutes of play, so day-one players either reach it or log off with the ribbon showing how close they are.
- Wanderer orbits of 4, 8 or 20 real hours with a fixed, pre-shown reward that never expires or decays if you come back late.
- Daily Alignment: a 28-day calendar claimed once per UTC day. It is cumulative, not a streak: a missed day pauses it and nothing resets. Days 7, 14, 21 and 28 give free cosmetics.
- Today's Comet: one of 14 date-seeded global modifiers per UTC day, with tomorrow's shown in advance, so there is a small new optimisation puzzle every day without new content.
- Comet Showers every 10 minutes on a real fixed clock, which carries a session past the 10-minute mark honestly.
- Always-visible goal ribbon with the next two goals (next lane, next Depth, Supernova percentage).
- Atlas with 72 species, page-completion bonuses and a Star Chart guarantee every 40 launches, so collection progress is certain.
- Per-species mastery (10 levels) and seven star classes that each favour different planet types, giving the whole Vault a reason to exist after 20 hours.
- Post-MVP, data-driven: 4-week rotating Visiting Nebula with a published calendar, Galaxy tiers, variant Atlas.
- Targets, not predictions: D1 15-20% and D7 4-5% on organic players (2026 benchmark medians are about 10% and 1.5%), median session 12-15 minutes.

## Social hooks
- Every launch from every player arcs into the one shared Nebula Well, so a full server is a sky full of trails; a solo server still looks alive from your own.
- Rare, Epic and Mythic finds flash the Well in the rarity colour and post a server toast with the planet's generated name. No chat needed.
- Supernovas are visible across the map and give everyone a 60 s +10% Starlight buff, so other players are glad when you prestige.
- Walk onto anyone's Spindle and tap a planet to see its card (name, species, rarity, quirks). A Star button gives both players +1 Seeker charge, once per pair per day, 5 per day.
- Server comet goal: shared shard target that triggers Afterglow for all, scaled so one player can hit it alone.
- Server Afterglow purchase is positive-sum: one buyer, everyone benefits, buyer named.
- Hub leaderboards that money does not directly buy: Atlas completion and Best Harmony (all-time, OrderedDataStore, refreshed slowly), plus a live in-server Brightest Sky board.
- Show-a-friend factor: every planet is generated from a seed with its own name and look, and your sun's size and colour are readable from across the map.
- Free private servers at launch so friend groups can share a sky. Post-MVP: Link Suns, a mutual-consent Beam between two suns giving both +10% while both are in the server (rewards co-play days).
- No player-typed text anywhere; names are generated. No trading or gifting at MVP, which avoids scams, alt farming and paid-item trading rules.

## MVP systems (as estimated by the concept author)
- Foundation already specified in docs/ARCHITECTURE.md (Signal, Rng, Format, Guard, RateLimiter, Net, ProfileEnvelope, Migrations, ReceiptLedger, DataService with session lock, MonetizationService with idempotent ProcessReceipt and live pass checks, StateService, Telemetry, UI Kit, Blueprint builder): about 2,100 lines, concept-independent.
- PURE Config tables: 72 species, quirks, 7 star classes, lane and upgrade curves, 24 Constellation nodes, 14 daily comets, 28-day calendar, cosmetics, pass and product rows (about 400 lines).
- PURE PlanetGen: seed to species roll, quirks, generated name, palette (about 220 lines).
- PURE world generators returning Blueprints: Spindle, sun by class, planet recipe, Nebula Well, hub and bridges (about 420 lines).
- PURE Discovery: charge refill from timestamps, launch-meter validation against server time, odds and Perfect double-roll, Star Chart guarantee, Depth unlock, scripted first three launches (about 230 lines).
- PURE Economy: orbit period, yield, lane multiplier, levels, Spin, resonance links, Grand Harmony, multiplier stack, system rate, all costs (about 340 lines).
- PURE Away: offline earnings with cap, Wanderer resolution, Time Warp amount (about 110 lines).
- PURE Prestige: Supernova eligibility, Core formula, reset rules, tree purchases, star class unlocks (about 220 lines).
- PURE Calendar: UTC day index, Today's Comet, Daily Alignment claim, shower schedule (about 140 lines).
- PURE Profile template, migrations and sanitiser (about 180 lines).
- PURE Actions reducer: (profile, action, now) to (new profile, events) or a typed error for launch, place, swap, release, level, lane, Spin, Supernova, tree node, daily claim, Wanderer start and claim, product grant (about 420 lines).
- PURE EconomySim spec (test only): greedy-play simulation asserting first Supernova at 25-35 minutes and later runs at 20-30 minutes, so tuning is a test, not a guess.
- SERVER GameService: join flow, plot assignment, accrual tick, action remotes into the reducer, state patches, orbit descriptor replication (about 380 lines).
- SERVER EventService: shower schedule, per-player shard claims, server goal, Afterglow queue, Supernova shockwave buff, rare-find toasts (about 200 lines).
- SERVER shop handlers: product grants, live pass multipliers, 3-per-day Time Warp limit, policy flags (about 120 lines).
- SERVER Leaderboards and Star visits (about 180 lines).
- CLIENT world and lighting setup, plot streaming and distance LOD (about 200 lines).
- CLIENT PlanetRenderer and OrbitAnimator driven by server time, resonance Beams, gate pops (about 330 lines).
- CLIENT LaunchController (hold-release meter, Seeker flight, reveal) plus comet shard and Supernova effects (about 380 lines).
- CLIENT screens: HUD and goal ribbon, placement sheet with ghost beams, Atlas, Vault, Upgrades, Constellation tree, Supernova flow, Shop with runtime prices, away and daily summaries, Odds panel, settings (about 760 lines).
- CLIENT cosmetics application (about 80 lines).
- Cut list if the budget slips, in order: Star visits, leaderboards, Wanderer. Explicitly post-MVP: Galaxy tiers, Visiting Nebula, Link Suns, Comet Board, rewarded video, variant Atlas.

## Risks
- Passive-core risk: an orrery can feel like watching numbers. The active verbs (timed launch, lane puzzle, shower runs) must carry the first five minutes; watch first-play bounce and 5-minute survival and shorten charge refill before adding content.
- Resonance may be too abstract for a 10-year-old. Mitigations: ghost-beam preview with a plain +/s delta, scripted first resonance, and an earnable Auto-Arrange that finds a good but not optimal layout.
- All economy numbers here are first-pass. Exponential curves can stall or explode; the EconomySim spec must pass before launch and values should sit in config for live tuning.
- Revenue ceiling: keeping discovery unbuyable gives up the most lucrative lever in the genre (selling rolls and luck), and the 3-per-day Time Warp limit caps heavy spenders. This is deliberate; expect modest ARPDAU and treat the low-confidence third-party benchmarks as rough priors only.
- Compliance interpretation: I read the paid-random-items policy as satisfied because no Robux purchase or purchasable currency reaches launches, charges or odds, and odds are displayed anyway. That reading is mine, not confirmed by Roblox. Keep a config switch that hides Stardust products for players flagged ArePaidRandomItemsRestricted, and re-read the policy page before release.
- Reach: a new game is visible only to age-checked 16+ users until the owner completes ID verification, 2FA, the content questionnaire, the 1,000 Robux fee or Plus tenure, and the 100 engaged-plays evaluation. None of that can be done in code, and the 10-16 audience is unreachable until it is.
- Name and theme: the name check was a single web search. Space tycoons already exist on the platform, so thumbnails and the first minute must show the orrery, beams and launch arc immediately to avoid reading as a reskin.
- Exploits: the launch timing can be automated and remotes can be spammed. The Perfect bonus is bounded (best of two rolls), the server validates timing on its own clock, charges are server-side, and every remote is rate-limited; leaderboards still need sanity caps.
- No uploaded audio: only built-in engine sounds are available, so feedback leans on visuals. Which built-in sounds are usable needs checking in Studio; the game must still feel good muted.
- Low-end mobile: Neon, Bloom, Trails and particles across 8 plots can hurt frame rate. Needs quality tiers and the distance LOD from day one; untested until run on a real device.
- Pass free trials and refunds: every pass benefit, including the offline cap and multipliers, must be computed live at claim time and never saved. A one-session trial will legitimately pay out one boosted away claim; accept that.
- Solo live-ops: weekly cadence is the platform norm. Content is rows in tables, but balance, bug fixes and events are still a recurring load for one person.
- Line estimate is roughly plus or minus 15%; the UI screens are the most likely overrun.

**Estimated Luau lines:** 6900
