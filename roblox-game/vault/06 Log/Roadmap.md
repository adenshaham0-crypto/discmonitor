---
tags: [glowyard, log, roadmap]
status: living
updated: 2026-12-15
---
# Roadmap

The plan changed on 2026-12-15. Milestones M2 to M4 are replaced by four stages, each with a gate, and nothing from a later stage is built until the earlier gate is met (D25). The reasons are in [[Replan (Dec 2026)]] and the decisions are D23 to D53 in [[Decisions]]. D54 settles the points those decisions left open; where a line below rests on it, it says which item.

From now on a box is ticked only when the thing has run inside real Roblox (D23). What has actually run is listed in [[Verified in Engine]]. Per-module status is in [[Systems Map]].

**Where things stand today:** the pure modules and the Stage 0 starter yard have run in real Roblox, and the owner has seen the yard on a phone. Two Stage 0 gate items are still open (see Stage 0 below and [[Verified in Engine]]). Nothing of the game beyond that has run there. `tools/verify.sh` passes here with 537 specs and builds the place file. The files have changed since version 5, so the current build has not run.

## History

### M0 — Groundwork
- [x] Project skeleton, toolchain, `tools/verify.sh`
- [x] Engineering contract ([[Architecture]])
- [x] Pure utilities (Signal, Rng, Format, TableUtil, Guard, RateLimiter)
- [x] Blueprint format and PNG preview
- [x] Research, four concepts, judging, concept chosen
- [x] Design written down in this vault

### M1 — Rules proven off-platform
- [x] `Balance` config
- [x] `BeamSim` with tests for every piece and edge case
- [x] `Layout`, `YardGen`
- [x] `Costs`, `Accrual`
- [x] `Game` reducer covering every player action, fuzz-tested
- [x] Layout solver: confirm no dominant pattern, tune [[Beam Rules]] → [[Layout Solver Results]] (rule changes D11, D12, D14)
- [x] Economy bot: fit costs, measure pacing → [[Economy Simulation]] (D15-D19); pacing regression test
- [x] A yard as Blueprint data, rendered to PNG

These ticks mean "proven outside Roblox". The items M1 left open have moved:

| Open M1 item | Where it is now |
|---|---|
| `Catalog` entries, `Entitlements` | Written, with passing specs, but unreviewed and never run in Roblox. `Catalog` still lists the old shop (four passes, the old Starter Kit) and changes with D34 and D36. Review and engine test in Stage 2, with the shop. |
| Goal chip | 6-8 goals in Stage 1, then about 20 goals in three layers in Stage 2 (D39). |
| `Hint` | Not before launch, unless the Toy playtest shows stalls. Then it moves into Stage 2 (D40). |
| Calendar | Cut from launch (D39). |
| Daily Beam | Not before launch. It is the default first update in Stage 3 (D40). |
| Yard traits for Sunrise choices | A later rung of the Sunrise ladder (D30), not the first Sunrise. The first Sunrise offers three plain yards that differ in rock and geode layout only (D54 item 5). |
| "Upgrade all I can afford" | Stage 2 (D31). |
| Tune the economy past the second Sunrise | Frozen until people have played (D29). The one exception is the Sunrise ladder in Stage 2 (D30). |

### What replaced M2, M3 and M4
The old plan built saving, the shop, the whole server and the whole screen in one run, tested it in a home-made imitation of Roblox, and put the first run in real Roblox last. That run was cut short ([[Build Log]]). The imitation runtime was removed (D24). The save and store code that run produced is kept and waits for Stage 2. Everything else is re-sorted into the stages below.

## Owner track
The owner's steps run alongside the build, not at the end (D43). Each is meant to take 15 minutes or less and says exactly what to send back. They are written out in [[Owner Track]]. O6 is cut into parts of that size. The steps under O7 and O8 have no times yet.

- **Now:** O3 create the private "DEV - Glowyard" experience and O4 create the API key. These two are what Stage 0 needs (D54 item 1). O1 name check, O2 account check and O5 Roblox app on a phone are wanted at the same time but do not block it.
- **Soon:** O6 turn on Studio's MCP server, so an agent can see the screen (Route B in [[Real Engine Testing]]).
- **Before the Yard Toy test:** O7 reference images and five people.
- **Before public launch:** O8 questionnaire, R15, store page, test purchases, prices, and a production experience with its own API key (D54 items 9 and 16).

## Stage 0 - Engine smoke
The first thing. It only shows that the pipeline works and that a yard appears. It says nothing about touch, UI or networking. How each engine run is done is in [[Real Engine Testing]].

**Blockers:** two owner steps, O3 (the DEV experience) and O4 (the API key). Nothing in Stage 0 can run without them (D54 item 1). Both were in place for the runs of 2026-12-15 in [[Verified in Engine]]. O1, O2 and O5 are wanted at the same time but do not block the stage; O5 (the phone) is what the "yard is visible" gate item was checked with.

- [x] A place holding one hard-coded starter yard, drawn by the existing `YardBlueprint` and `BlueprintBuilder` from a boot script of about 50 lines. No saving, networking or UI. (Published as place version 5 on 2026-12-15, see [[Verified in Engine]].)
  - The cloud check for this is SMOKE-2: it builds this one yard and returns part counts and bounds. It does not call `WorldService`, which is still a skeleton (D54 item 13).
  - The boot scripts are staged: `Main.server` and `Main.client` start only what the current stage has implemented, and list it in the file. The full boot order stays in [[First Playable Contract]] for Stage 2 (D54 item 14).
- [x] The in-engine spec run, as designed in D54 item 12: (Ran on 2026-12-15 on saved version 8: 22 specs, 508 cases, same as Lune; Pacing and Signal skipped as planned.)
  - a second Rojo project file builds a test-only place that mirrors the repository layout, `src` and `tests` side by side, so the spec files' relative requires resolve unchanged;
  - a runner task executes every spec that does not depend on Lune-only libraries and returns pass and fail counts per spec;
  - specs that need Lune (the pacing spec, which drives the bot) are listed as skipped, not failed.

  The project file (`specs.project.json`) and the runner (`tools/cloud/specs.sh`) are written. The run has not been made against Roblox yet.

**Gate** (two of three met on 2026-12-15):
- [ ] The place loads with no errors in the Output or log. (Server side: the real boot ran and the owner saw no error on screen; the log lines of that phone session have not been read back yet.)
- [x] The yard is visible (a screenshot or the owner's eyes). The owner saw the yard and its beam on an iPhone 16 on 2026-12-15.
- [x] The in-engine spec run matches the Lune run: the same pass count for every spec that runs in both, with the Lune-only specs listed as skipped (D54 item 12). Passed on 2026-12-15 (version 8, 508 cases).

## Stage 1 - Round Toy (replaces the rest of the Yard Toy, D56)

The owner asked for competitive rounds on random boards. Yard Toy chunks 1-3 are built and verified (DEV version 11) and stay. Chunks 4 and 5 are paused; the recorder moves into R3. Design: [[Competitive Rounds Proposal]].

- [ ] R0 Pure round module and the first pool (60 Tight 5 and 60 Classic 5 boards, par from the solver, medal lines from bots, answers server-only)
- [ ] R1 One solo round on the owner's plot (Play, 3-2-1, timer, score bar with medal ticks and the solver's ghost line, Done, results, back to the yard)
- [ ] R2 Endless random boards (no repeats, easy first, recipe unlocks, Keeper's line reveal, guided round 1)
- [ ] R3 Recorder and phone pass
- [ ] **Gate:** five people on phones, no help, recorded: 4 of 5 get Bronze in round 1; 3 of 5 start a 3rd round unprompted; 3 of 5 still playing at 8 minutes; points rise from round 1 to round 3.

## Stage 1 - Yard Toy (chunks 1-3 done; 4-6 paused or moved by D56)
Private. Five people on phones. One yard, no saving, no other players, no shop (D26).

**In:** one yard, the scripted first 60 seconds (D27), mirrors, crystals, flip, upgrade, expand to 7x7 and 8x8, first prism, first lens (D55), Glow counter and rate, a locally spawned star, 6-8 goals on the chip, Yard View camera and tap-a-tile input, the action recorder (D33).

**Out until the gate passes:** the ring of eight plots, Beacon and Aurora, saving, Lantern, shop, Sunrise. The plaza, the bridges and walk mode are out for longer: they come after launch (D54 item 3).

Before building:
- [x] Pacing targets for the first ten minutes changed and costs refitted (D28). "A new thing" in the pacing assertion is one of four: a yard expansion, the first placement of a new kind of piece, the first star caught, or a goal reward that unlocks something. A new crystal tier does not count (D54 item 24). The simulator's first star is made to match the script, fixed near 45 s (D54 item 25). Done 2026-12-15, settled in D55.
- [ ] A short Yard Toy contract: which names, state keys and remotes of [[First Playable Contract]] the Toy uses, and in what reduced form (D26). It is [[Yard Toy Contract]].

Built in chunks, each one run in the engine before the next starts (D46):
- [ ] 1. Render the yard and beam from state
- [ ] 2. Camera, tap-to-tile, and place or flip a mirror through the server
- [ ] 3. Glow ticking, buy a crystal, upgrade
- [ ] 4. Expand, prism, progressive tray
- [ ] 5. First-minute script, star, goals chip. The acceptance test is the first-minute beat table, a list of seconds and the event due at each (D54 item 31). The stall-hint delays are new Balance keys added in this chunk (D54 item 26).
- [ ] 6. Recorder and phone pass (includes SMOKE-3, the DataStore round trip the recorder needs; [[Yard Toy Contract]] 3.5)

The Toy stays greybox on purpose. Camera, input and UI follow D50. Glim, the mascot, says nothing in the Toy: hints are highlights and ghost pieces, not text (D54 item 23).

Needs the owner: O7. The reference images are for the art pass, which happens in Stage 2 (D52, D54 item 6). The five people are for the test.

**Test:** the owner hands a phone to five people, sound off, no help, and watches silently.

**Gate** (the thresholds are my proposal; the owner may change them):
- [ ] 4 of 5 place the first mirror within 20 s unaided
- [ ] 4 of 5 buy something within 60 s
- [ ] 4 of 5 can say what they are doing and why at 60 s
- [ ] 3 of 5 flip a mirror unprompted within 2 minutes
- [ ] 3 of 5 are still playing at 5 minutes

Each tester is also asked: "was there a point you wanted to stop?", whether they missed seeing their avatar, and whether it looks like a finished game (D52). If the test shows stalls, Hint moves into Stage 2 (D40).

## Stage 2 - Thin public build
Public and instrumented. The Toy plus:

- [ ] The glossary, one word per concept, written at the start of this stage (D45, D54 item 23)
- [ ] Saving: `DataService` and the save modules already written, after review and an engine test. `tests/lib/ServerSandbox.luau` stays parked until that review, which either uses it for unit tests of the locking and retry logic or deletes it (D54 item 11).
- [ ] The Lantern and a return screen that leads with what the pile buys
- [ ] Stars with Beacon and Aurora; the Beacon counts active players (D38). "The last few minutes" starts at 3 minutes and is tuned here (D54 item 9).
- [ ] About 20 goals in three layers (D39)
- [ ] A one-page Atlas with 12-16 species, revealed at the first lit geode. The mid goal layer uses it (D40, D45, D54 item 4).
- [ ] One Sunrise, with the ladder fitted (D30). The first Sunrise offers three plain yards; yard traits are a later rung (D54 item 5).
- [ ] "Upgrade all I can afford" (D31)
- [ ] Telemetry and config flags (D32), with metrics in Roblox's own definitions and the acquisition source tagged (D47). Live config values reach the client through the `live` key of the state sync (D54 item 30). The first-minute beat table gives the onboarding funnel its step timing (D54 item 31).
- [ ] The launch shop (D34-D36) with offer timing (D35): Double Glow, Long Night Lantern, Light the Beacon, Time Skip 15 min, 1 h and 8 h, the reworked Starter Kit. With it:
  - a small palette picker for the kit: one of the three non-default palettes that ship at launch (D54 item 19);
  - the Roblox Plus perk, kept, with the rotating line on the Lantern return screen as its only surface (D54 item 20);
  - "never in the first 10 minutes" read as the player's first 10 minutes of play ever (D54 item 18).
- [ ] Eight plots per server with a minimal ring (no plaza features). The avatar spawns at its own yard, and nothing is built for walking around (D54 item 3).
- [ ] The light column above each yard: the cheap ambient sign that other people are there (D54 item 22)
- [ ] First-session vocabulary and HUD cut down (D45). This is Stage 2 work; the Toy already reveals its tray buttons one at a time (D54 item 7).
- [ ] A day-2 session that reaches 10 minutes naturally (D41)
- [ ] Publishing from the build environment through Open Cloud, once the owner has issued a key, so routine updates do not need the owner

**Art pass** (D52, D54 item 6). It happens inside this stage: after the Stage 1 gate passes, and before the device gate and the store page.
- [ ] Reference images approved by the owner, a one-page art spec, and all UI through one Theme module, before any art pass
- [ ] The art pass itself. Whether Glim returns is decided with it (D54 item 23).

**Before release.** The device gate and the store page come after the art pass, so they test and show the game as it ships:
- [ ] Every shop item bought once on a test account and granted exactly once, including after rejoining (D34)
- [ ] Device gate: a 10-minute session on a real low-end Android phone (2-4 GB RAM), frame rate noted at minute 1 and minute 10 (D49)
- [ ] Store page: icon, at least three thumbnails from real screenshots, honest title and description, a 15-30 s gameplay video (D48)
- [ ] A separate production experience (D51) with its own API key. The DEV key never gains access to it. `Catalog` ids are held per environment and chosen by the running experience's id; the shape is fixed in this stage (D54 item 16).
- [ ] Prices entered in Creator Hub by the owner. My proposals for the two that had none: Starter Kit 49 Robux, paid private server 50 Robux a month. Neither has data behind it (D54 item 9).
- [ ] Paid private servers at a low price, after confirming the Beacon maths at 1-8 players (D42)
- [ ] Owner step O8 done ([[Owner Track]], [[Publishing Checklist]])

**Gate**, judged after a few hundred new players and not before 72 hours of data:
- [ ] First-play bounce
- [ ] 5-minute survival (the one lead metric for week one)
- [ ] Day-1 retention at or above the platform median of about 10% to continue investing (the project target is 15-20%)
- [ ] Share reaching the first expansion
- [ ] Share of returners who collect a Lantern
- [ ] Share reaching Sunrise by day 3
- [ ] Share of returning-day sessions reaching 10 minutes

Only day-1 retention has a fixed pass mark today. For each of the other numbers the pass mark is the benchmark line Roblox shows on that chart of the Home Recommendations dashboard, where one exists (D54 item 8). I write them here as numbers once the first 72 hours of data show what the dashboard offers. I have not seen that dashboard, so I do not know yet which charts carry a benchmark line. Only players who arrive from Home recommendations count toward ranking, so numbers from testers, friends and direct links are never read as "the number" (D47).

## Stage 3 - Data-chosen updates
- [ ] The weakest measured window picks the next build from the "Not before launch" list below
- [ ] Default first update: Daily Beam and Today's modifier
- [ ] One or two weeks per update

## Not before launch
Deferred to data-chosen updates after launch (D40):
- Atlas beyond 12-16 species
- Daily Beam and Today's modifier (the default first update unless the data points elsewhere)
- "Lantern full" notification opt-in
- Invite button
- Hint (unless the Toy playtest shows stalls)
- Meteor Showers
- Constellations
- Spark Posts
- Friend bonus
- Plaza boards
- Longest Beam
- Calendar
- Rewarded video hook. It is not in the launch build. It is a post-launch update, built when monthly visitors approach 2,000 (D54 item 27).
- Spectrum Pack and Blueprint Book, until their features exist and players ask (D34)

Added to this list by D54:
- Plaza features, bridges and walk mode (item 3)
- The dawn sweep: +10% for everyone when someone takes a Sunrise (item 22)
- The Photo button (item 22)
- The cosmetics ladder beyond the Starter Kit's palette choice: a free palette pick for everyone, tap-to-preview, the native pass trial, single palettes as products. It waits with the Spectrum Pack (item 29).

Not in year one at all: season pass, subscription, sales, A/B experiments, paid randomness.

Frozen until people have played: all economy and simulation work except the Sunrise ladder (D29). That includes the retention critique's ceiling on unbroken waits in one long sitting, which is revisited after the ladder is fitted (D54 item 28).

Further ideas are in [[Idea Backlog]].

## Not decided yet
D54 settled the open points that used to be listed here. One is left, on purpose:

- **"Afterglow" floor, or Sunrise offered only at the start of a session (D30).** The simulator run in Stage 2 decides (D54 item 10).

Decided in outline by D54, with a detail that is fixed later. Each line says when:
- The Stage 2 gate pass marks as numbers, other than day-1 retention: after the first 72 hours of data (item 8).
- The Starter Kit and private server prices: 49 Robux and 50 Robux a month are proposals. The owner sets the real ones in Creator Hub (item 9).
- How long "the last few minutes" is for the Beacon: it starts at 3 minutes and is tuned in Stage 2 (item 9).
- `tests/lib/ServerSandbox.luau`, used or deleted: at the Stage 2 review of the save and store services (item 11).
- The shape in which `Catalog` holds one set of ids per experience: Stage 2 (item 16).
- The daily Time Skip guard: a flat count per day for now, revisited with the Sunrise ladder (item 19).
- Which three palettes the Starter Kit's picker offers: not chosen yet. D54 item 19 fixes the number, not the palettes.
- The exact wording of a Time Skip line: when the shop is built (item 21).
- Whether Glim returns: in Stage 2, with the art pass (item 23).
- How the overrides in `live` are applied on the client: when D32 is built (item 30).

One smaller point that D54 does not cover is still marked open in its own note (tap-to-tile, the other one, is settled by the [[Yard Toy Contract]]: a pure module `YardView`):
- Whether beam strength is drawn as brightness, width or both. It gets settled in the engine while Toy chunk 1 is built ([[World and Visual Language]]).
