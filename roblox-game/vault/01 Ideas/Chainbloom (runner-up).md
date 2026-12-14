---
tags: [glowyard, idea, concept]
status: not-chosen
lens: "social / viral first"
---
# Chainbloom

> Tap the sky. Chain your blooms with everyone. Wake the constellation.

Generated independently by a designer agent working from the **social / viral first** lens, then scored by three judges (see [[Judges' Verdicts]] and [[Ideas Overview]]).

**Genre:** Co-op chain-reaction incremental: a simulation/collection core (upgrade, collect, display) with a one-tap timing-and-aim skill layer and a shared server-wide goal. Cozy, non-violent, built for a Minimal maturity rating.

## Fiction
Lumen Hollow is a floating night-market town under a sky whose stars have gone out. The townsfolk grow glowseeds. Fired from a brass Sprouter, a glowseed opens into a huge flower of light called a bloom. A bloom that opens touching another live bloom catches its glow and burns brighter, so the town chains blooms across the sky to reach the dark stars. Each star belongs to a Sleeper, a sky-creature drawn in starlight (the Lantern Fox, the Tide Whale, the Paper Kite, the Moth, nine more). When every star of a Sleeper is lit, it wakes, swims a lap around the sky and showers the whole town in stardust. Then the next Sleeper rises. You are a new Bloomer with your own launch deck on the lakeside ring. Nothing is fought or destroyed; the whole game is about lighting things up together.

## First 60 seconds
No menu, no tutorial popups, no loading-screen choices.

0-3 s: You spawn standing on your own launch deck, facing the lake. The camera tilts itself up to frame the sky (Launch View). A town apprentice's bloom opens overhead so the sky is never empty. One soft pulsing ring with the words TAP THE SKY.

3-6 s: Right thumb taps anywhere on the sky. Your Sprouter recoils, a glowseed streaks up for 0.8 s, and a 16-petal bloom opens exactly where you tapped. "+10" flies to the Sparks counter and the phone gives one haptic tick.

6-15 s: Your bloom has a shrinking ring around it (its 2-second link window). Hint: "Tap NEXT to a glowing bloom to CHAIN". You tap beside it: "CHAIN x2, +15". An apprentice links onto yours: "ASSIST +5". You now know the whole game.

15-30 s: A dark star marked "3" sits two blooms away with an arrow. You walk the chain to it with two more taps. The star ignites, a beam of light joins it to the next star, and the top bar reads "Sky 1/10". +1 Stardust.

30-45 s: The bottom-right button lights up: "3rd Sprouter - 200". One tap. A third brass tube pops onto your deck rack with a bounce and you can now fire fast enough to hold a chain on your own.

45-60 s: You hit chain x5: the screen edge glows and a banner reads "x5 CHAIN". A drift lantern floats across the sky; you bloom on it and get +1 Pigment. The Workshop button shows a dot: a new colour is affordable.

About minute 4: the last star lights, the Sleeper wakes and swims around the sky, and every player's signature bloom fires in a wave around the lake. That is the first moment worth recording.

Controls: on a phone the top 75% of the screen is one giant tap target. Four large buttons sit in the bottom thumb zone (Workshop, Upgrades, Almanac, Shop). Moving the left thumbstick walks you off the deck and returns the normal camera; stepping back on re-enters Launch View. PC is mouse click on the sky; gamepad is a stick-driven reticle plus trigger.

## Core loop
The 5-second loop: tap the sky, bloom, link, earn.

- Launch: each Sprouter holds one glowseed and reloads in 3.0 s. You start with 2 Sprouters; a tap fires the next ready one. Flight time is 0.8 s.
- Bloom: a bloom has a 12-stud radius and stays linkable for 2.0 s. A tier I bloom pays 10 Sparks.
- Link: if your bloom opens touching a live bloom (centre within the older bloom's radius + 6 studs, and at least 6 studs from its centre, so you must spread, not stack), it becomes chain level parent + 1.
- Payout: power x (1 + 0.25 x chain level), capped at level 40 (x11). The owner of the bloom you linked to gets an Assist worth 50% of your base power. Linking to other people always pays both sides.
- Pressure: the link window shrinks 3% per chain level (floor 40%), so high chains need faster links. Past about level 15 you have to pre-aim beside a teammate's incoming seed, whose landing spot is shown as a faint reticle.
- Stars: every dark star shows a number. A bloom of at least that chain level that covers the star lights it. Lighting a star pays Stardust to everyone who had a bloom in that chain.
- Server goal: light every star of the current Sleeper. Star count is 8 + 2 per player (10 solo, 40 with 16 players) and the hardest star needs level 5 solo up to 24 on a full server, tuned so one Sleeper takes 4-5 minutes at any player count.
- Solo support: empty decks are worked by town apprentices (3 bots when you are alone, 0 once 4 players are present). They fire a plain bloom every 4 s near the live chain, so a solo player always has something to link to.

All of it is resolved on the server at burst time by a pure ChainRules module; clients only send a sky direction.

## Session loop
A 10-20 minute session:

1. Collect the Ember Jar: offline earnings at 10% of your normal rate, capped at 8 hours.
2. Wake 3-4 Sleepers with the server. Each Awakening pays Stardust (20 + 2 per participant) and re-darkens the same Sleeper one grade harder (Bronze, Silver, Gold) until its 20-minute window on the Sky Calendar ends.
3. Spend Sparks on visible deck upgrades: Sprouters 3 to 6 (200 / 2,500 / 30,000 / 400,000), reload speed (3.0 s down to 1.5 s over 5 levels), fuse speed (0.8 s down to 0.5 s).
4. Pop drift lanterns (one crosses every 25 s; each player who blooms on it gets 1 Pigment, nobody competes for it) and unlock a new colour (5 to 60 Pigment).
5. Visit the Press: pick any unlocked Colour x Shape x Effect and press it into a new glowseed recipe (250 Sparks, rising 15% per recipe owned). The result is fully shown before you pay. Load a different recipe into each Sprouter.
6. Tick off the Night Card: 3 fixed daily goals such as "Light 30 stars", "Reach chain x8", "Assist 20 blooms", each paying a stated Stardust amount.

Effects change how you play, not just numbers: Wide (+35% radius, -15% power), Echo (re-pulses once after 1.2 s, reopening its link window), Twin (two blooms 8 studs apart at 60% power each), Glitter (anyone who links to it earns +50% Assist). There are no random rewards anywhere: every reward is shown before you earn it.

## Long-term loop
- Almanac: 12 colours x 8 shapes x 5 effects = 480 recipes at launch, each with an auto-generated two-word name (no typed text). Each recipe levels tier I to V (power x2.5 per tier; 2,000 / 20,000 / 200,000 / 2,000,000 Sparks). Completion % shows on your deck sign.
- Sky Calendar: 12 Sleepers plus one Wild Sky slot rotate in 20-minute windows on a 260-minute UTC cycle, so the schedule drifts 140 minutes a day and every Sleeper eventually lands in your play time. Six Sleepers grant a Shape on first Awakening, six grant deck decorations. Bronze/Silver/Gold badges for all 12 fill a Sleeper album.
- New Moon (prestige): at 2,000,000 Sparks earned in a run, reset Sparks and deck upgrades for a Moon Mark (+25% Sparks each, permanent). Recipes, colours, shapes, the Almanac and cosmetics are kept.
- Stardust (earn-only, never sold): buys the 4 Effects (150 / 400 / 900 / 2,000) and deck cosmetics other players see.
- Leaderboards: all-time Sleepers Woken, Highest Chain Joined, Almanac %, plus a per-server "longest chain tonight".
- Live calendar for a solo developer: new Sleepers, colours and shapes are data rows and small vector functions. Real-world firework holidays give honest dated events, starting with New Year's Eve 2026 (a "2027" constellation at the top of each UTC hour) and Lunar New Year on 6 Feb 2027.
- Revenue fit: sessions are built to pass 10 minutes and to be the first thing opened each day (Ember Jar, Night Card), which is what Creator Rewards pay for; exact-name search and share links feed the Audience Expansion share once the game holds 100+ daily users.

## Originality note
What is ordinary genre convention here: tap-to-launch, incremental upgrades, prestige, offline earnings, collection books, and the old arcade idea of chain reactions.

What is this game's own: one shared sky dome where chains only grow by linking to other players' blooms; a chain that has to be walked across the sky to reach numbered stars; constellations as sleeping creatures that the whole server wakes; recipes that are fully deterministic and shown before you pay; a public UTC Sky Calendar; and zero random rewards. The fiction (glowseeds, Sprouters, Sleepers, Lumen Hollow) and all names are invented for this concept and do not borrow characters, maps or art from any game.

Checked by web search on 14 Dec 2026: fireworks-themed Roblox games exist (a fireworks sandbox with thousands of unlockable fireworks, a firework simulator with pets and bosses, a fireworks factory tycoon). None of the results showed a shared-sky linking mechanic, constellations or a co-op server goal, and this concept deliberately avoids their packages: no sandbox of real pyrotechnics, no pets, no bosses, no factory. Framing the bursts as light-flowers rather than realistic fireworks also keeps the tone distinct and child-safe.

Limit of the check: the search found no Roblox game named "Chainbloom", but I could not query Roblox's own search (it is outside this session's network allowlist). Search the exact name on Roblox before publishing.

Sources: https://www.destructoid.com/fireworks-playground-codes/ , https://www.roblox.com/games/5960391372/Firework-Simulator , https://www.roblox.com/tr/games/108907565924821/Firework-Testground

## World built from primitives
Style: bold night neon. A dark toy-like town, and all the colour comes from light. The primitives-only limit suits this because blooms are particles, trails and beams by nature.

- Lighting, all created in code: ClockTime 0, deep indigo Atmosphere haze, a Bloom post effect and a ColorCorrection pass. No sun, no skybox art.
- Island: a low-poly disc about 320 studs wide made of roughly 40 Slate wedge-and-block segments in two terraces, edged with thin Neon trim strips. About 700 anchored parts in total.
- Lake: one flat dark-teal Glass cylinder in the centre. Each bloom gets a fake reflection: a flattened transparent Neon disc that flashes on the water under it, plus one short PointLight pulse.
- Launch ring: 16 decks around the lake rim, about 25 parts each. Each deck is a block-and-wedge platform holding a rack of brass Metal cylinders (your Sprouters, with Neon rims in your colour, recoiling by tween when fired) and a sign built from a SurfaceGui: name, signature recipe, Crew multiplier, Almanac %. Deck upgrades and cosmetics are physically visible to everyone.
- Night market behind the decks: block stalls with striped awnings (alternating coloured parts), crate stacks, strings of paper lanterns (Neon balls on sagging Beams, a few with PointLights), the Press (a bench with spinning cylinder gears), the Almanac obelisk, and the Sky Calendar tower (a ring of 13 Neon tiles showing the current and next Sleeper with real times).
- Sky: an invisible dome of radius 150 studs over the lake. Stars are small balls, dim Glass when dark and Neon when lit, each with a BillboardGui ring showing its number. Lit stars are joined by Beams, so the Sleeper appears as line art in light. Maximum 56 star nodes.
- Glowseeds and blooms, rendered on each client from a roughly 12-byte server event: a small Neon ball with a Trail rises; the bloom is a pooled set of tiny Neon parts with Trails flying along vectors from a pure PatternGen module (peony, ring, willow, palm, star, heart, spiral, saturn), plus one ParticleEmitter burst using the engine's default sparkle. Petal count scales by device: 12 per bloom on phones, 32 on PC; the pool is capped at 160 parts on mobile.
- Awakening: the constellation's stars and beams sit on one anchored root that is moved by CFrame around the dome for 20 s, trailing ribbons and a stardust ParticleEmitter shower, while every deck fires its signature bloom in a wave around the ring. An expanding transparent cylinder gives the shockwave.
- UI: built in code from Frames with UICorner, UIStroke and UIGradient, built-in rounded fonts, abbreviated numbers, buttons at least 64 px.
- Sound: no uploaded audio. The game is designed to feel complete muted (flash, recoil, haptics via HapticService). The handful of sounds bundled with the Roblox client could be tried with pitch variation, but their availability must be verified in Studio first.

## Monetization as proposed
| Item | Type | Robux | What the player gets |
|---|---|---|---|
| Double Sparks | Game pass (permanent) | 249 | Your own blooms and assists pay 2x Sparks forever. Shown in a multiplier breakdown next to the Sparks counter. Checked live on join and on use, never written to saved data, so trials and refunds behave correctly. Free players reach the same content, only slower. |
| Bonus Sprouter | Game pass (permanent) | 149 | One extra gold-rimmed Sprouter on your deck at all times, on top of the six every player can earn with Sparks. More launches per second, so chains are easier to hold. Visible on your deck. |
| Smart Igniter | Game pass (permanent) | 149 | Everyone gets the free Idle Igniter (fires one Sprouter every 6 s at the nearest unlit star for 50% Sparks while you are idle or walking). This pass upgrades it: fires every Sprouter as it reloads, aims at live chains, pays 100%. Idle players' blooms are still linkable by others, so it helps the server rather than hurting it. |
| Long Night | Game pass (permanent) | 99 | Ember Jar (offline earnings) cap rises from 8 hours to 24 hours and its rate from 10% to 20% of your normal earning rate. The jar shows the exact amount waiting before you collect. |
| Signature Studio | Game pass (permanent, cosmetic only) | 199 | Two-tone bloom palettes (pick any 2 of 24 preset colours), 6 glowseed trail styles, 8 deck neon themes, and a 5-bloom signature flourish in every Awakening. No gameplay effect. Preset choices only, no typed or drawn content. |
| Starter Crate | Developer product (one per account, enforced on the server) | 59 | Exactly 10,000 Sparks, 20 Pigment and the First Light trail. Always available, never time-limited, contents listed on the button. |
| Spark Pouch | Developer product (repeatable) | 29 | Sparks equal to 20 minutes of your own normal earning rate (minimum 3,000). The exact number is shown on the button before the Roblox prompt. Sparks only buy deterministic upgrades and recipes. In phase 2 this same product is the reward for an opt-in rewarded video (13+ only, capped at 3 a day). |
| Spark Chest | Developer product (repeatable) | 99 | Sparks equal to 90 minutes of your normal earning rate (minimum 15,000), exact number shown first. A genuine bulk rate: about 32% more Sparks per Robux than the Pouch, always, not a sale. |
| Spark Vault | Developer product (repeatable) | 349 | Sparks equal to 8 hours of your normal earning rate (minimum 90,000), exact number shown first. About twice the Sparks per Robux of the Pouch. |
| Sky Party | Developer product (repeatable, benefits the whole server) | 79 | Everyone on the server earns 2x Sparks for 15 minutes. Extra purchases add time, never a bigger multiplier. The host's name shows on the Sky Calendar tower. If you leave or the server closes early, unused minutes are saved to your profile and you can restart the party in your next server. |
| Encore Show | Developer product (repeatable, benefits the whole server) | 49 | Stages a 30-second Awakening-style show led by your signature bloom. Every player present receives Sparks worth 5 minutes of their own earning rate; the buyer receives 15 minutes. Up to 3 shows can queue; the button is disabled when the queue is full so nobody pays for a show that cannot run. |

## Retention hooks
- First session: a visible next goal at all times (next star number, next Sprouter price, Sky meter), first Awakening at about minute 4 and a second by minute 9, which carries a new player past the 5-minute qualified-session mark and into the 10-20 minute band.
- Ember Jar: offline earnings at 10% of your normal rate for up to 8 hours, collected with one tap on return. It is a timestamp in the save, computed by a pure module.
- Night Card: 3 fixed daily goals with stated Stardust rewards, chosen deterministically from the date so every player has the same card and friends can do it together.
- Lantern Streak: a 7-day reward calendar shown in full in advance; day 7 unlocks the Comet shape. Missing a day pauses the streak and never resets it.
- Sky Calendar appointments: each Sleeper is up for a real 20-minute window and the schedule drifts 140 minutes a day, so a specific Sleeper's Shape reward gives a reason to come back at a known time. The appointment is tied to free play, never to a purchase.
- Almanac of 480 deterministic recipes with completion % on your deck sign, plus Bronze/Silver/Gold badges for all 12 Sleepers.
- New Moon prestige: +25% Sparks per Moon Mark with collections kept, giving the day 8-28 window a long climb.
- Dated real-world sky festivals (New Year's Eve 2026, Lunar New Year 6 Feb 2027, later holidays) and a weekend Featured Sleeper paying double Stardust, all delivered as data rows.
- Stardust is earn-only and buys Effects that change how you play (Wide, Echo, Twin, Glitter), so progress unlocks new tactics, not only bigger numbers.

## Social hooks
- Linking pays both sides: the bloom you link to earns its owner an Assist, so every other player on the server is an asset and never a rival.
- Crew Glow: +10% Sparks for each friend on your server, up to +50%, shown as a CREW badge on your deck and glowing beams between friends' decks. Server Warmth adds +2% per player present (up to +30%), so a full server is better for everyone.
- Duet: link directly onto a friend's bloom and the two palettes merge into a two-tone bloom that pays a double Assist.
- Server-wide goal and spectacle every 4-5 minutes: the Sleeper wakes, swims around the sky, and every player's signature bloom fires in a wave. Rewards grow with the number of participants.
- Chain milestones at x10, x25, x50 and x100 fire a sky-wide shockwave and a bonus to every contributor; the server's longest chain tonight is displayed on the tower.
- One-tap invite using Roblox's game invite prompt. The first time an invited friend joins, both receive 500 Sparks and the Duet Sparkler trail (uses the official referred-by join data).
- Social play without chat: visible decks, signs and cosmetics, and an Applaud tap on another player's deck sign (limited to once a minute per pair) that feeds a cosmetic Applause count. Nothing depends on text chat, which is age-gated.
- Purchases that are gifts to the room: Sky Party and Encore Show benefit every player present and name the host.
- Shared context across servers: the Sky Calendar is the same everywhere, so "the Whale is up for 12 more minutes, join me" works.
- Capture moment: a Photo button hides the UI for 5 seconds during an Awakening so the finale can be recorded cleanly.
- Recipes are deterministic, so players can tell each other exactly which Colour + Shape + Effect makes a bloom they liked.

## MVP systems (as estimated by the concept author)
- Shared pure module - Balance and content tables: colours, shapes, effects, upgrade costs, Sleeper definitions, product catalogue keys (about 400 lines). Unit-tested off-platform.
- Shared pure module - ChainRules: link geometry, chain level, link-window decay, payout and assist multipliers (about 250 lines). Unit-tested.
- Shared pure module - Economy: bloom payout stacking (pass, Crew, Warmth, Sky Party, Moon Marks), cost curves, normal-rate tracker that ignores temporary boosts, Spark pack amounts (about 300 lines). Unit-tested.
- Shared pure module - SkyCalendar and ConstellationGen: UTC time to Sleeper and grade; seeded star layout on the dome, edges, star requirements scaled by player count (about 350 lines). Unit-tested.
- Shared pure module - Recipes and PatternGen: recipe id packing, generated names, stats; shape to petal vectors (about 300 lines). Unit-tested.
- Shared pure module - Progression: New Moon prestige, Night Card selection, Lantern Streak with pause rule, Ember Jar offline maths (about 300 lines). Unit-tested.
- Shared pure module - SaveSchema: defaults, validation, versioned migrations, purchase-id ledger with trimming (about 250 lines). Unit-tested.
- Shared pure module - Util: seeded RNG, ray-to-dome maths, number abbreviation, compact event packing (about 200 lines). Unit-tested.
- Server - Player data layer: one DataStore key per player, UpdateAsync with a session lock, jittered 3-minute autosave, PlayerRemoving and BindToClose flush, errored-load flag that blocks saving and purchasing (about 400 lines).
- Server - SkyService: launch validation against server-side reload timers, burst queue, chain resolution, star lighting, Sleeper lifecycle and Awakening payouts, apprentice bots, drift lanterns, compact burst broadcast (about 600 lines).
- Server - Player and deck services: deck assignment, upgrades, Press and Almanac, Crew and Warmth bonuses, Applaud, invite reward, rate-limited remotes (about 350 lines).
- Server - MonetizationService: single receipt handler with the idempotent apply-record-save recipe, live pass checks that are never persisted, Sky Party minute bank, Encore Show queue, once-per-account Starter Crate, PolicyService checks (about 350 lines).
- Server - Leaderboards, analytics and flags: OrderedDataStore writes on autosave with slow refresh, onboarding and shop funnel events, config flags for tuning and for the phase-2 rewarded video (about 200 lines).
- Client - WorldBuilder: island, lake, 16 decks, market, tower, lighting and post effects, all from primitives (about 450 lines).
- Client - SkyRenderer: pooled glowseeds, petals and reflections, star nodes and beams, link rings, Awakening show, device quality tiers (about 500 lines).
- Client - Input and Launch View: touch, mouse and gamepad sky targeting, scripted camera, local launch prediction, haptics (about 200 lines).
- Client - UI kit and screens: HUD, Upgrades, Press, Almanac, Sky Calendar, Night Card, Shop with prices fetched at runtime (never hard-coded), toasts (about 600 lines).
- Project setup: Rojo project file, R15-only avatar setting, off-platform test runner with roughly 800 further lines of unit tests (not counted in the estimate).

## Risks
- Core verb depth: tap-and-link could feel repetitive after a few sessions. Mitigations are star requirements that force the chain to travel, Effects that change tactics, harder Silver and Gold grades, and pre-aim play at high chain levels. This needs a playtest before more content is built.
- Mobile performance: a full server of blooms on a low-end Android phone. Mitigations are client-side pooled effects, 12 petals per bloom on mobile, a hard pool cap and tiny network events; must be measured on a real device.
- Touch input: sky taps can conflict with camera drag and the jump button. The scripted Launch View is the planned fix but has not been tested on phones.
- Latency: chain timing is decided on the server. The 0.8 s flight time and 2 s link window act as a buffer, but players on poor connections may see links they expected fail.
- No custom audio: light-flowers without sound lose impact. The design leans on flash, recoil and haptics; client-bundled sounds are an unverified option.
- Reach at launch: a new game is visible only to age-checked 16+ users until it qualifies for the under-16 catalogues. That needs steps only the account owner can do (ID or age verification, 2FA, content questionnaire, and either a 1,000 Robux refundable fee or a held Roblox Plus subscription) plus 100 highly engaged plays within 60 days. The 10-16 audience this is designed for is not reachable on day one.
- Empty servers: a new game has few concurrent players. Apprentice bots and solo scaling cover this, but the social hooks only show their value once servers fill.
- Economy inflation: 2x pass, Sky Party, Crew, Warmth and Moon Marks multiply together, and Spark packs scale with earning rate. Pack amounts are based on a rate that excludes temporary boosts; the stacking needs unit-tested caps.
- Idle play: the Idle and Smart Igniters could fill servers with players who are away. Their blooms still help others, but if active play feels pointless next to the pass, the pass payout or aim delay must be tuned down.
- Pass handling: game pass free trials and refunds mean ownership can end. Any code that saves a pass benefit to the profile would be a bug; this needs a test.
- Name and overlap: the name was checked by web search only, not on Roblox itself, and fireworks-themed games already exist. Confirm the name is free and keep the store page focused on the chain-and-constellation hook.
- Schedule: a New Year's Eve 2026 launch event is 17 days away, which is tight for about 6,000 lines. The event is optional; Lunar New Year (6 Feb 2027) is the fallback.
- Revenue expectations: the median paid-out Roblox creator earned about $1,500 in a year, and the price points here are untested defaults. Leave Managed Pricing on and tune with experiments once there is traffic.
- Live operations: weekly content and weekend events are the norm for games that hold players, which is a sustained load for one developer even with data-driven content.

**Estimated Luau lines:** 6000
