---
tags: [glowyard, log, replan]
status: complete
date: 2026-12-15
---
# Replan (Dec 2026)

The owner asked for research into how profitable games are built, including videos about building Roblox games with AI, and then for any changes and replanning needed. This page is the result in plain words. The full records are D23 to D53 in [[Decisions]], with D54 for the points they left open, the checklists are in [[Roadmap]], and the evidence is in [[Game-Building Research (Dec 2026)]], [[Plan Critiques (Dec 2026)]] and [[Research Sources (Dec 2026)]].

## What was wrong with the old plan
The design holds up: its ethics, its first ten seconds and its tested rules. The plan around it was wrong.

- **Nothing has run inside Roblox and no person has played it.** Two days went into rules, simulation and tooling that run outside Roblox.
- **"It cannot be tested without a person in Studio" is out of date.** Roblox Studio now lets an agent start a playtest, read the console, take screenshots and simulate input. Open Cloud lets an agent publish a place and run code in it with an API key.
- **Roblox's own guidance teaches the opposite order:** plan, break the plan into chunks, test each chunk in the real engine before starting the next.
- **My own simulator shows two holes.** Minutes 2 to 10 have nothing new in them. And the long curve is broken: a five-minute session returns to 300 minutes of income, and a casual player has 8 Sunrises by day 7.
- **Revenue is traffic x retention x conversion, and all three are guesses** until real players arrive. The fastest honest route to revenue is a small measured build in public, not more features.

## What changes
- **Real engine first.** Work is "done" only when it has run in real Roblox, in chunks small enough to run the same day (D23, D46). The home-made imitation of Roblox is deleted (D24). See [[Real Engine Testing]] for how, and [[Verified in Engine]] for what has actually run. A private DEV experience now, a separate one at launch (D51).
- **Four stages with gates replace milestones M2 to M4** (D25). The first playable shrinks to a one-yard "Yard Toy" (D26).
- **The owner works in parallel**, in steps of 15 minutes or less (D43).
- **The first minutes are scripted and built first:** a ghost tile, a fixed first star, buttons revealed one at a time, a lesson on crossing beams (D27). Something new at least every 3 minutes or so in the first ten (D28). Fewer words and panels on screen (D45). Camera and touch follow Roblox's own samples (D50).
- **The long game is repaired where the formulas are clearly broken.** Sunrise becomes a ladder with a rising threshold and one named unlock per step (D30). The Beacon counts only active players (D38). Goals come in three layers instead of 40 in a row (D39). "Upgrade all" is added (D31). All other tuning waits for real play (D29), and playtests are recorded and replayed to replace my invented players (D33).
- **The shop opens at public launch, small.** Its gate is correctness, not retention: every item test-bought and granted exactly once (D34). Offers appear in three places, at most one per session (D35). The Starter Kit is reworked (D36). I stop claiming that no purchase can move any leaderboard (D37). Day-2 sessions are designed to reach 10 minutes, which is what Creator Rewards pay for (D41, D53). Paid private servers are added (D42).
- **Measurement ships with the first public build** (D32), in Roblox's own definitions (D47). The store page (D48) and a test on a real low-end Android phone (D49) are release gates.
- **Look is a gate item.** "Primitive parts only" becomes a default, and the owner approves reference images before any art pass (D44, D52).

## The four stages
| Stage | What is in it | Gate |
|---|---|---|
| **Stage 0 - Engine smoke** | One hard-coded starter yard in a real Roblox place. The existing tests also run inside Roblox where possible. | The place loads with no errors, the yard is visible, and the in-engine test run matches the run here. |
| **Stage 1 - Yard Toy** | Private. One yard: the scripted first minute, mirrors, crystals, upgrades, expanding to 7x7, the first prism, a star, 6-8 goals. No saving, no other players, no shop. Six chunks, each run in the engine. | Five people on phones, sound off, no help. At least 4 of 5 each time: place the first mirror within 20 s unaided; buy something within 60 s; can say what they are doing and why at 60 s. At least 3 of 5 each time: flip a mirror unprompted within 2 minutes; still playing at 5 minutes. The pass marks are my proposal; the owner may change them. |
| **Stage 2 - Thin public build** | Public and measured. The Toy plus saving, the Lantern and return screen, stars with Beacon and Aurora, about 20 goals, a one-page Atlas, one Sunrise, upgrade-all, telemetry, the small shop, eight plots per server with a light column above each, and the art pass (D54). With the owner's key I publish routine updates myself. | Judged after a few hundred new players and at least 72 hours of data. Lead number for week one: 5-minute survival. Day-1 retention at or above about 10% (the platform median) to keep investing; the target is 15-20%. Also watched: first-play bounce, first expansion, Lantern collection, Sunrise by day 3, returning sessions that reach 10 minutes. |
| **Stage 3 - Data-chosen updates** | The weakest measured number picks the next update. Default first update: Daily Beam and Today's modifier. One or two weeks each. | None; it repeats. |

## What I need from the owner
The steps are written out in [[Owner Track]]. Stage 0 needs two of them: the DEV experience (O3) and the API key (O4). The rest of the "Now" group is wanted at the same time but does not block it (D54 item 1).

- **Now:** check the name "Glowyard" in Roblox search, check the account, create a private "DEV - Glowyard" experience and an API key for it, and install the Roblox app on a phone. The key is never pasted into chat.
- **Soon:** turn on Studio's MCP server on a computer, so an agent can see the screen.
- **Before the Toy test:** pick or approve reference images, and find five people who will play for five minutes.
- **Before public launch:** the content questionnaire, the store page, a test purchase of each item, the prices, and a separate production experience with its own API key (D54 items 9 and 16).

## Cut or deferred
- **Not before launch (D40):** Atlas beyond 12-16 species, Daily Beam and Today's modifier, the "Lantern full" notification, the Invite button, Hint (unless Toy testers get stuck), Meteor Showers, constellations, Spark Posts, friend bonus, plaza boards, Longest Beam, the calendar, the rewarded video hook.
- **Also not before launch (D54):** the plaza, bridges and walk mode; the dawn sweep; the Photo button; the cosmetics ladder beyond the Starter Kit's palette choice. The rewarded video hook is built only when monthly visitors approach 2,000.
- **Not in the launch shop (D34):** Spectrum Pack and Blueprint Book.
- **Not in year one:** season pass, subscription, sales, A/B experiments, paid randomness.

## Open points settled afterwards (D54)
The replan left 31 smaller points open. I settled them the same day as D54 in [[Decisions]]. The ones an owner will notice:

- **Stage 0 needs two owner steps, O3 and O4,** not one.
- **The art pass happens inside Stage 2:** after the Yard Toy test has passed, and before the phone test and the store page. The Toy stays plain.
- **Stage 2 gains** a one-page Atlas with 12-16 species, a light column above each yard, and a glossary written at its start.
- **After launch, not before:** the plaza, bridges and walk mode, the dawn sweep, the Photo button, the wider cosmetics ladder, and the rewarded video hook.
- **The first Sunrise offers three plain yards.** Yard traits come on a later step of the ladder.
- **Prices I propose, with no data behind them:** Starter Kit 49 Robux, paid private server 50 Robux a month. The owner sets the real prices in Creator Hub.
- **"No shop in the first 10 minutes" means a player's first 10 minutes ever,** not of each session.
- **The public game gets its own API key.** The test key never reaches it. Extra permissions are asked for one at a time, when first needed.
- **Pass marks for the Stage 2 gate,** other than day-1 retention, are the benchmark lines on Roblox's own dashboard. They become numbers after the first 72 hours of data.
- **One point stays open on purpose:** how a new yard avoids an empty Lantern after a Sunrise. The simulator run in Stage 2 decides.

## What stays
- One set of pure rules shared by server and client, all tuning numbers in Balance, content as data rows.
- No paid randomness, countdowns, expiring rewards or streak resets. Live prices and live pass checks.
- The fixed starter yard with a one-tap first move, the top-down Yard View, and free, instant, undoable edits.
- The free Lantern at 100% for 8 hours, with "Sunrise ready" as the reason to return on day 2.
- Stars as a bonus held to about a third of income. Fitted costs and the pacing test.
- Double Glow as the main pass, Light the Beacon as a gift to the whole server, a daily guard on Time Skips.
- R15 avatars only. Keyboard and mouse play alongside touch.
- One agent workflow at a time (D10), typed skeletons before parallel builders (D22).
- Modest expectations. The likely outcome for a game like this is the median-creator band. The plan is to find out cheaply and quickly whether it can beat that.
