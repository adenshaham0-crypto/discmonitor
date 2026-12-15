---
tags: [glowyard, research, critique, planning]
status: complete
date: 2026-12-15
updated: 2026-12-15
---
# Plan Critiques (Dec 2026)

After the research in [[Game-Building Research (Dec 2026)]] I had the old plan reviewed three times, each through one lens: revenue, first session and retention, scope and process. Each reviewer read the vault and the code and ranked the changes they wanted. This note condenses them and records what I did with each change. The decisions (D23-D53) are in [[Decisions]] and [[Replan (Dec 2026)]]. D54 in [[Decisions]] settles the points these left open, and the table rows below say where it applies.

Quoted verdicts are the reviewers' words, trimmed. "I" inside a quote is the reviewer. Everywhere else "I" is me.

## 1. Revenue

> As planned, Glowyard is honest and policy-clean but unlikely to make meaningful money. The likely outcome is the median-creator band (about $1,500 a year or less) [...]. The catalogue is a secondary problem. The main one is that nothing has run inside Roblox, every piece of game glue is unbuilt, and the roadmap puts about a dozen more systems before any real player or funnel event exists. Revenue is traffic x retention x conversion, and all three are currently simulated guesses. [...] The money is in getting a measured slice live sooner, doing the owner-only reach and verification steps now, and placing a few exact-value offers at the Lantern return screen.

The reviewer also named three shop weaknesses: the free 8-hour Lantern undercuts Time Skips, the Starter Kit was close to worthless, and nothing said when an offer appears.

| # | Change | Impact | What I decided |
|---|---|---|---|
| 1 | Reorder the roadmap around a public, instrumented slice; stop tooling that does not lead to it | critical | Adopted as D24, D25 and D40. The slice is Stage 2, after the Yard Toy (D26). |
| 2 | Analytics and kill switches before any item is sold | critical | Adopted as D32. |
| 3 | Do the owner-only account steps now | high | Adopted in part as D43. Name and account checks start now. The questionnaire and R15 come before public launch. The under-16 fee or Plus choice waits for 16+ retention data. |
| 4 | An offer-timing spec: three surfaces, one per session | high | Adopted as D35. |
| 5 | Make 10-minute returning sessions a headline number; add a "Lantern full" notification and a 4 x 5 minute bot | high | Adopted in part. The number is D41. The notification is deferred (D40). No new bot personas (D29). |
| 6 | Rework the Starter Kit | high | Adopted as D36. Proposed price 49 Robux, with no data behind it (D54 item 9). |
| 7 | Decide what a Time Skip buys; show its effect on Rays or exclude bought Glow | medium | Adopted in part as D37. Capping Rays in D30 removes the runaway. Until then only Daily Beam and Longest Beam are called purchase-proof. A Time Skip line says in plain words that its Glow counts toward the next Sunrise (D54 item 21). No max-spender run (D29). |
| 8 | Paid private servers at a low price | medium | Adopted as D42. Proposed price 50 Robux a month, with no data behind it (D54 item 9). |
| 9 | Extend the bot to Sunrises 2-6 with passes and skips on | medium | Deferred by D29. The Sunrise ladder (D30) is the one exception. |
| 10 | Make cosmetics visible from a distance; add a price ladder | medium | Deferred. D34 holds the Spectrum Pack until cosmetics can be seen from afar and players ask. The rest of the ladder (a free palette pick for everyone, tap-to-preview, the native pass trial, single palettes as products) waits with it in the backlog for updates after launch (D54 item 29). At launch the only cosmetic choice is the Starter Kit's palette (D54 item 19). |
| 11 | Build the rewarded-video hook into the launch candidate | medium | Deferred (D40). It is not in the launch build: it is a post-launch update, built when monthly visitors approach 2,000 (D54 item 27). |
| 12 | Defer the Blueprint Book; no bundle | low | Adopted as D34. One free slot for everyone covers the use. |

**Keep.** No paid randomness. The free Lantern at 100% for 8 hours. A small catalogue with no season pass. No countdowns, expiring rewards or streak resets. Live prices and live pass checks. Time Skips with the exact Glow shown, and their daily guard. Double Glow as the main pass. Light the Beacon as a named, server-wide gift. R15-only avatars, and keyboard and mouse play. Stars held to a third of income. The replan keeps all of these.

**Where the reviewer disagreed with the research.**
- A "saves about 1 hour" label on Time Skips would overstate value about fivefold here, because income grows so fast (D37).
- Reserving an A/B experiment is not possible at the expected scale (D40).
- The course seller's figure of about $12.5K a month is unverified and built on streak recovery, stealing and paid hints. It informs no forecast.

## 2. First session and retention

> The first ten seconds are well designed and the anti-pressure retention stance is sound, but almost everything after that exists only on paper or does not hold up when I ran the project's own simulator. The scripted first minute is not in the First Playable Contract at all [...]. Minutes 2-10 have a hole: the casual bot expands to 6x6 at 1:19, then gets nothing new until 7x7 at 7:26, and its first prism arrives at 19:12 [...]. The Lantern swamps play: a 5-minute session returns to 300 minutes of income [...]. [...] the casual 2x15 persona has 8 Sunrises and 365 Rays by day 7 [...]. The middle goal layer for days 2-14 is missing [...]. Fix the long curve and the first ten minutes in the simulator before building any more v0.2 features; [...] these results follow from the formulas, not from bot quirks.

| # | Change | Impact | What I decided |
|---|---|---|---|
| 1 | Refit the economy against calendar days; make Sunrise a staged ladder | critical | Adopted as D30, with different timing: fitted in Stage 2 from playtest replays (D33), not now from invented personas (D29). |
| 2 | Fill the minute 2-10 hole: 7x7 by minute 3-4, first prism by minute 5-6 as a free goal reward | critical | Adopted as D28, before the Toy is built. |
| 3 | Build the scripted first minute; test it on five strangers with a phone | critical | Adopted as D27 and the Stage 1 test. Funnel events arrive with the public build (D32). The recorder (D33) covers the Toy. |
| 4 | Treat the return visit as the main session; "upgrade all"; no Sunrise-then-leave trap | high | Adopted as D31 and D30, in Stage 2. |
| 5 | Three visible goal layers in place of 40 sequential milestones | high | Adopted as D39. The 28-day calendar is cut from launch. |
| 6 | Teach the crossing rule inside two minutes; make the beam explain itself; move Hint forward | high | Adopted in part. D27 takes the crossing lesson and the beam drawing. Hint stays deferred (D40) unless the Toy test shows stalls. |
| 7 | The Beacon counts active players; a first Aurora in the first session | medium | Adopted as D38, built in Stage 2. |
| 8 | Reorder later work around days 2-7; cut the rest from launch | medium | Adopted in part. The ladder is D30. Daily Beam, Today's modifier, the notification and the Invite button are deferred (D40). |
| 9 | Cut HUD and vocabulary load in the first session | medium | Adopted as D45. |
| 10 | A ceiling on unbroken waits in one long sitting | low | Not taken up now. It is simulator work, which D29 freezes. It is looked at again after the Sunrise ladder (D30) is fitted (D54 item 28). |

**Keep.** The one-tap, no-text first move on a fixed starter yard. Top-down Yard View with free, instant, undoable edits. Time-based pacing targets and fitted costs. The 8-hour Lantern with "Sunrise ready" on the return screen. Nothing rolled. One always-visible goal chip. The replan departs from the reviewer's list in two places: the Beacon now counts active players (D38, the reviewer's own change 7), and Daily Beam is deferred (D40).

**Where the reviewer disagreed with the research.**
- The lessons called the 8-hour Lantern a strength that only needed a check. The check fails. The hook stays and the curve changes (D30).
- The first-minute script was called tight. It was tight on paper only (D27).
- A social step in the first five minutes fails on near-empty launch servers. Social stays ambient through the Beacon.

## 3. Scope and process

> The plan is ordered to learn the cheapest things first and the most important thing last. In two days the project has produced 521 passing unit tests, a solver, an economy bot, a cost fitter, about 2,400 lines of save, receipt and shop code, and a 7,655-line home-made Roblox emulator that does not run. It has produced nothing that draws a yard or takes a tap inside Roblox [...]. The design can stay; the order must change: a one-yard toy in the real engine this week, five strangers on phones next, then a thin public build with funnel telemetry, with the weakest measured window choosing what gets built after that.

| # | Change | Impact | What I decided |
|---|---|---|---|
| 1 | Add an engine smoke step before any more glue | critical | Adopted as "Stage 0 - Engine smoke" (D23, D25). |
| 2 | Redefine the first playable as a Yard Toy for five people on phones | critical | Adopted as D26, "Stage 1 - Yard Toy". |
| 3 | Stop the home-made runtime; use the real engine as the test loop | critical | Adopted as D24. The routes are in [[Real Engine Testing]]. |
| 4 | Pass/fail gates before each stage | high | Adopted as D25. The thresholds are my proposal and the owner may change them. |
| 5 | Replace M4 with a thin public build, then let data choose | high | Adopted as D25 and D40: "Stage 2 - Thin public build", then "Stage 3 - Data-chosen updates". |
| 6 | Telemetry in the first public build, with step timing | high | Adopted as D32. |
| 7 | Record each test session's actions and replay them offline | high | Adopted as D33. |
| 8 | Start the owner's long-lead tasks today, in steps of 15 minutes or less | high | Adopted as D43. See [[Owner Track]]. |
| 9 | Freeze economy and simulation work until human numbers exist | medium | Adopted as D29, with one exception: the Sunrise ladder (D30) in Stage 2. |
| 10 | Keep the shop dark in the first public build | medium | Declined. D34 turns the shop on at launch: small, flag-gated, behind a correctness gate. It opens only with passes that already work, which was the reviewer's fallback. |
| 11 | Publish from the build environment; read flags from Roblox configs | medium | Adopted: Open Cloud publishing in Stage 2, flags in D32. Live values reach the client's copy of the rules through the existing `live` key of the state sync (D54 item 30). |
| 12 | Fix contradictions in the planning notes; add missing risks | low | Done in the vault update of 2026-12-15. No decision number. The three risks the reviewer named (a person cannot read the puzzle, the owner feedback loop, near-empty servers at launch) are now in [[Risks]]. |

**Keep.** One pure reducer shared by server and client. The fixed starter yard and the timed first-60-seconds script, used as the Toy's acceptance test. Pacing targets and the pacing spec as guards. All numbers in Balance. The monetization rules. D10 and D22. Modest revenue expectations. The replan keeps these. The launch catalogue shrinks to two passes and five products (D34).

**Where the reviewer disagreed with the research.**
- "The first-time experience is the last content you finish" is wrong here. The first minute is the product test and is built first. Only its polish comes last (D27).
- Advice to run A/B tests is contradicted by the same sources' floor of about 1,000 daily users. I plan none (D40).
- The many suggested simulator extensions are sensible and mistimed (D29).

## Where the reviews pulled against each other

- **Simulator work.** The scope review wanted all economy work frozen. The retention review wanted the long curve refitted first. The revenue review wanted runs with passes and a max spender. The replan freezes it (D29) with two carve-outs. The first-ten-minute targets change now, because they follow from the cost formulas and not from bot calibration (D28). The Sunrise ladder is fitted in Stage 2 from recorded playtests (D30, D33).
- **Shop on or off.** The scope review wanted the shop dark until a retention gate. The revenue review built it into the first slice. The replan sides with revenue: the owner's goal is revenue and spend is a ranking signal. The shop waits only for a correctness gate: every item bought and granted exactly once on a test account, and the funnel instrumented (D34).
- **Daily Beam.** The retention review kept it in the launch candidate. The other two deferred it. The replan defers it and makes it the default first update unless data points elsewhere (D40).
- **Hint and "upgrade all".** The retention review wanted both in the first playable. The replan puts "upgrade all" in Stage 2 (D31) and defers Hint unless the Toy test shows stalls (D40).
- **What comes first.** The revenue review led with a public slice, the scope review with a toy for five people. The replan does both in order: Stage 0, Stage 1, then Stage 2 (D25).
