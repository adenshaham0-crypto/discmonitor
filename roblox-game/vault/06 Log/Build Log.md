---
tags: [glowyard, log]
status: living
updated: 2026-12-16
---
# Build Log

Dated record of what actually happened, including what went wrong.

## 2026-12-14 — session 1

**Setup**
- The repository was empty. No computer was connected to the session, so the project could not be placed on the Desktop; it went into `roblox-game/` on branch `claude/gifted-ride-i3jf6d`.
- Installed a Luau toolchain that works without Studio: Rojo 7.7.0, Lune 0.10.4, StyLua 2.7.0, luau-lsp 1.71.0. Selene could not fetch its Roblox definitions through the session's network proxy and was dropped; luau-lsp's own lints cover the same ground.
- Wrote `tools/verify.sh`, a small test kit, the engineering contract, the Blueprint format and a software renderer that draws a Blueprint to PNG.

**Design** (workflow: research → 4 concepts → 3 judges → synthesis)
- Both research briefs, all four concepts and all three judgments completed. They are filed under `01 Ideas` and `03 Research`.
- The final synthesis agent did not run (usage limit). I wrote the design myself from the concepts and verdicts: [[Game Design Document]].
- One research agent cloned Roblox's public documentation repository (commit of 2026-12-12) into the build machine, which made exact API and policy checks possible.

**Foundation** (workflow: build 5 units → review each → integrate)
- Completed: the six pure utility modules with 181 tests.
- Cut off by the usage limit: data layer, monetization, telemetry, UI kit, all five reviews and the integration pass. The networking and replicated-state modules were written before the cut-off but never reviewed.

**Headless runtime** (workflow: build → harden)
- Cut off by the usage limit. About 3,800 lines of core exist (scheduler, signals, instance layer, serializer, datatypes); no mocks, entry point or self-test. It does not run.

**What went wrong**
- I ran three agent workflows at the same time. Together they used the account's whole 5-hour allowance in under an hour, and 12 of 23 agents were stopped mid-task. Their partial output is on disk and marked as unreviewed in [[Systems Map]].

**After the interruption**
- Set up this vault at the owner's request, moved the architecture contract into it, and recorded the chosen design, rules, economy, monetization, risks and launch checklist.
- State of the tree at the end of this entry: formatting clean, strict type-check clean, 191 unit tests passing, place file builds. Nothing has run inside Roblox.

**Rules and layout solver** (solo, no agents)
- Wrote the beam simulation, layout format and yard generator, then a solver that searches for the best layout of a yard. It found an unbounded lens loop and a geode problem in the first rules; both were changed. [[Layout Solver Results]], D11-D13.

**Economy** (solo)
- Wrote the game as one reducer (`Game`) with prices, caps, time away, stars and Sunrise, and fuzz-tested it.
- Wrote scripted players that play it. The first run reached Sunrise in 4 minutes 34 seconds against a target of 60-90 minutes. Fixed in five steps: stars, costs, the geode rule again, 16 tiers instead of 10, and a bot that buys cheap things the way people do. Costs are now fitted automatically to target timings. [[Economy Simulation]], D14-D19.
- Outcome: a purchase every 6-13 seconds in the first ten minutes, first Sunrise after about 68 minutes of continuous play or on the morning of day 2 with breaks.

**First picture of the game**
- A yard is now plain Blueprint data and renders to PNG. ![[yard-9x9.png]]
- The first render showed a 5x5 yard lost on an 11x11 slab, so the island now grows with the yard (D20).

**State of the tree at the end of this entry**
- Formatting clean, strict type-check clean, 363 unit tests passing, place file builds. The place file contains the modules only; there are no boot scripts yet, so opening it in Studio shows nothing. Nothing has run inside Roblox.

**Next**
- See [[Roadmap]]. In short: the store data and goal chip (M1 leftovers), then the save-data and purchase services (M2), then the server and client code that puts the yard on screen (M3).
- *This plan was replaced on 2026-12-15. See the replan entry below.*

## 2026-12-14 to 2026-12-15 — the first-playable build run, cut short

**Before the run**
- Wrote [[First Playable Contract]]: what the first playable consists of and the exact interfaces between its modules (commit `7921037`). Recorded D21 and D22 (commit `bd74cca`).

**The build run** (workflow: skeletons → five builders → boot it all headlessly → three reviews → fixes)
- The skeleton pass finished. It turned the contract into typed module files and settled several points the prose had left open. Those are now written into the contract (commit `dd5a24a`).
- The five builders were: server data, server game, client world, client UI and the headless runtime.
- The container restarted in the middle of the run. I committed what was on disk as a checkpoint and labelled it WIP, "not a verified state" (commit `ed25a4f`). At that point the skeletons type-checked, the save-data and store modules were written but not reviewed or integrated, and the headless runtime was incomplete and failed its formatting check.
- All five builders were stopped by the account's 5-hour usage limit. The headless boot, the three reviews and the fixes never ran.

**What the run left behind**
- 16 modules that are typed skeletons and throw "not implemented". Most are the glue that would put a yard on screen and take a tap. Three (`Goals`, `Stars` and `WorldGen`) are pure modules. The list is in [[Systems Map]].
- Six pure modules with passing specs: `ShopRules`, `Entitlements`, `Catalog`, `ProfileEnvelope`, `Migrations` and `ReceiptLedger`. They are unreviewed and have never run in Roblox.
- Four services that type-check but have no spec and have never been executed anywhere: `DataService`, `MonetizationService`, `StoreService` and `Telemetry`. They are unreviewed too.
- A headless runtime of about 7,600 lines that never ran.

**What went wrong**
- The usage limit ended a build for the second time. This time it was a single workflow, as D10 requires, but it still held five builders.
- The larger mistake was the order of work. The run spent its budget on save data, the store and an imitation of Roblox before anything had been drawn or tapped in the real engine. The replan below is the answer to that.

## 2026-12-15 — research and replan

**The owner's request**
- The owner asked me to "find videos that can masterfully explain the process of building a profitable game", then for "videos directly tied to using AI to build the game", and then for any changes and replanning needed.

**Network**
- I proposed, and the owner approved, a network environment that lets the build machine reach YouTube, GDC Vault and the Roblox developer forum.

**Research** (two rounds: readers rate each source and extract lessons, then critics review the plan)
- About 100 sources were read in full and rated 1 to 5: 30 YouTube videos from their captions, 20 official Roblox videos from the transcripts in Roblox's documentation, and 49 official Roblox guides. The list, with links and ratings, is [[Research Sources (Dec 2026)]].
- Round one covered free-to-play systems, incremental games, season passes, Roblox monetization, goals and quests, onboarding, discovery and post-mortems, and live operations. It produced 136 lessons, each with its evidence and a rating of the source.
- Three independent critiques of the old plan followed: revenue, first session and retention, scope and process. They are in [[Plan Critiques (Dec 2026)]].
- Round two covered building with AI on Roblox, discovery, growth and engine technique. It produced about 80 more lessons. The lessons from both rounds are in [[Game-Building Research (Dec 2026)]].
- A runbook for testing in the real engine was written from Roblox's documentation: [[Real Engine Testing]]. Nothing in it has been tried against Roblox yet.

**What went wrong**
- YouTube answered caption requests with a bot check after about 26 downloads. Slow retries recovered five more. About 20 videos on the list were not watched, including the best-known GDC talk on idle games and several "my AI game made X Robux" videos. Nothing was done to get around the check, and nothing in the plan rests on the videos that were not watched.
- The GDC Vault pages load, but their videos sit behind a media proxy, so those talks were only reachable through YouTube captions.
- Videos were read as caption transcripts. Anything shown only on screen was not seen.

**What the research said**
- The design is sound in its ethics and its first ten seconds, and the pure rules are well tested. The plan around it was wrong: nothing has run inside Roblox and no person has played the game.
- My premise that the game cannot be tested without a person in Studio is out of date. Roblox Studio now ships a built-in MCP server for agents, and Open Cloud lets an agent publish a place and run Luau in it with an API key.
- The project's own simulator shows that minutes 2 to 10 have nothing new in them and that the long curve is broken.
- Most AI-build videos by independent creators were setup tours or advertisements. Revenue claims by YouTubers are unverified and are not used in any forecast.

**Headless runtime removed**
- Removed `tools/harness/` (commit `a05f07d`, D24). It never ran. The last copy is in commit `ed25a4f`.
- `tools/verify.sh` passes again: formatting, strict type-check, 521 specs, place file builds.

**Replan**
- Recorded decisions D23 to D53 in [[Decisions]] and replaced milestones M2 to M4 in [[Roadmap]] with four stages, each with a gate: Stage 0 - Engine smoke, Stage 1 - Yard Toy, Stage 2 - Thin public build, Stage 3 - Data-chosen updates. The summary for the owner is [[Replan (Dec 2026)]].
- New notes: [[Owner Track]] for the owner's steps, and [[Verified in Engine]], which holds one line for each behaviour that has actually run in Roblox. Nothing has run yet, so it has no results to record.

**State of the tree at the end of this entry**
- Formatting clean, strict type-check clean, 521 specs passing, place file builds.
- 16 modules are still skeletons. The save and store modules are still unreviewed, and the four services among them have no spec.
- Nothing has run inside Roblox. No owner step has been done yet.

**Next**
- The owner's "Now" steps in [[Owner Track]]. Then Stage 0 - Engine smoke: one starter yard in a real Roblox place. See [[Roadmap]].

## 2026-12-15 - first attempt at Stage 0 (Route A): blocked at authentication

**What ran**
- Merged the other session's branch. Installed Rojo 7.7.0, Lune 0.10.4, StyLua 2.1.0 and luau-lsp 1.59.0 on the build machine (none were installed).
- `rojo build default.project.json -o build/game.rbxl` works (118,054 bytes).
- `tools/verify.sh` does not pass on the merged tree: strict type-check reports 7 errors (`Net.luau:95`, `Game.luau:159`, `DataService.luau:218`, `StoreService.luau:440`, `Telemetry.luau:38`; some may come from a newer luau-lsp than the project was written against, since I could not tell which version it used), and Lune reports 520 passed, 1 failed (`Costs.piece > prices prisms, lenses and tunnels`: expected 5280000, got 660000; probably the other session's mid-edit pacing refit).
- Access check against the DEV experience: HTTP 403 "Invalid authentication data provided" for the universe, the place, and the publish call. Details and likely causes are in [[Verified in Engine]].

**What did not run**
- No publish, no Luau Execution task, no SMOKE-1 or SMOKE-2. The relative-require question is still open.

**Next**
- The owner checks the key (see the report to the lead), then the access check is repeated and the publish follows.

### 2026-12-15, second attempt (after the owner changed the key)
- Deleting the old network secret also removed the allowance for `apis.roblox.com`; I added the host to the environment and the new key then authenticated (200, PRIVATE).
- Luau Execution permission works (trivial task completed on version 4).
- Publish refused: the key has no `universe:publish`. Saving without publishing failed because the place is in a Team Create session (`PlaceOngoingTeamCreateSession`).
- SMOKE-1 and SMOKE-2 not sent: they would run on the baseplate, not on our build. The relative-require question is still open.
- Needed from the owner: add `universe:publish` for this experience to the key, and close Studio on the place (and any Team Create session).

### 2026-12-15, third attempt: first real engine pass
- Key had `universe:publish` added and Studio was closed. Publish succeeded: **place version 5**.
- SMOKE-1 passed: 25 of 25 modules load, values equal Lune. Relative string requires work in the real engine.
- SMOKE-2 passed: the starter yard builds 45 parts under `Workspace.Glowyard.Plots.Plot1`, idempotent.
- `tools/cloud/task.sh` worked unchanged on its first run. It needs `ROBLOX_UNIVERSE_ID` and `ROBLOX_PLACE_ID` (set from `dev.env`, which I did not use; I exported them). The key came from `ROBLOX_API_KEY`.
- Not done: SMOKE-3 (DataStore), SMOKE-4 (owner's phone), any client check.

## 2026-12-15 - Yard Toy contract, Stage 0 code and tools, D28 refit, D54, and a review

**What was written today, by several agents at once**
- [[Yard Toy Contract]]: the engineering contract for Stage 0 and Stage 1, with the six Toy chunks, the first-minute beat table and each gate.
- Stage 0 code: `ToyWorld` builds the one starter yard; `Main.server` and `Main.client` boot only that (D54 item 14). This is what ran as place version 5 above.
- Route A tools in `tools/cloud/`: publish, run a task, the spec run, an access check, and a stand-in for Roblox to test them against. Publish and task are the ones that ran for version 5.
- The D28 refit of the first ten minutes. Casual bot, seed 1, before and after: first star 3:09 to 0:49, 7x7 7:26 to 3:18, first prism placed 25:46 to 3:26 (it is now free at 7x7), 8x8 22:48 to 6:25, first lens 25:46 to 11:19, longest stretch with nothing new 4:17 to 3:35. On the middle of five seeds the longest stretch is 3:19. Details in [[Economy and Balance]] and [[Economy Simulation]].
- D54 in [[Decisions]]: 31 open points settled by the lead, and the notes that said "not decided yet" about them.

**Review, and what I changed because of it**
- `task.sh` now warns when it has no record that the version under test was published from the files on disk. The record is `tools/cloud/live.json`, which `publish.sh` writes and which is committed so every session sees it. For version 5 I rebuilt it from commit 71da360: the same 118,054 bytes as the upload.
- New `tools/cloud/session.sh`: `restart` restarts the servers; `logs N` reads the `[Glowyard]` lines and errors from the live server and client logs of version N and passes only with both `BOOT-OK` lines and no error. It needs two key permissions the key does not have (`universe:read`, `universe:write`).
- `publish.sh` uploads a private copy of the place file, so another session's build cannot change what is sent. It exits with a new code 5 when Roblox refuses or does not accept the upload, and says to close Studio when the cause is an open Team Create session. `specs.sh` then knows nothing needs putting back, and no longer prints a false alarm.
- The spec run fails if any spec other than `Pacing` and `Signal` is skipped, or if no spec ran.
- `dev.env` lines other than the three ids now stop the scripts (a key under another name was accepted before).
- `tools/verify.sh` writes its type-check output to private files, so two agents running it at once cannot read each other's result.
- The client boot line now also prints the plot pivot the client sees. The engine reference says `Model.WorldPivot` does not replicate; chunk 2 depends on it.
- The tunnel price is back to 360K: tunnels come only after a Sunrise, which D29 leaves untuned. The pacing spec now also guards the five upgrade prices D29 froze.
- Vault: the notes that still said nothing had run, or that no owner step was done, now point to [[Verified in Engine]]; the contract's file names match the files; stale "today" pacing figures are dated.

**Left for the lead** (all three ruled in D55 the same day: keep 8x8 and the lens in chunk 4; the spec's middle-of-five reading counts; the lens prices stay until the Sunrise fit)
- Whether the 8x8 yard and the first lens join Toy chunk 4, or the 8x8 rule is reverted (the refit leans on both).
- Which reading of the three-minute rule counts: one seed at 200 s (the contract) or the middle of five seeds at 210 s (the spec). Casual seed 1 is 215 s.
- The second and third lens became about 20 times cheaper in the refit (750K and 7.5M). That is post-Sunrise territory for most players and D29 freezes it; I did not change it, because undoing it means changing how lens prices are worked out.

**State of the tree at the end of this entry**
- `tools/verify.sh` passes: formatting, strict type-check, 537 specs, both place files build, the cloud tools' stand-in selftest.
- Nothing built from today's later changes has run in Roblox. The current build is not what version 5 holds.

**Next**
- Publish the current tree, run SMOKE-1 and SMOKE-2 on the new version, then the spec run. Ask the owner for `universe:read` and `universe:write` on the key, restart the servers, and read a real boot's logs after the owner opens the game on the phone.

## 2026-12-15 - Yard Toy chunk 1: draw the yard and beam from state (not yet run in Roblox)

**What chunk 1 built** ([[Yard Toy Contract]] section 5, chunk 1)
- The server now builds plots, not one fixed yard. `ToyWorld` makes `Workspace.Glowyard.Plots.Plot1` at boot (Base and Spawn) and more plots on demand, 120 studs apart, up to 8. `buildStage0` is deleted.
- `YardService` gives each joining player the lowest free plot and a starter session, sets their spawn to the plot's pad, and sends the `ready`, `plot`, `data` and `glow` keys in one update. When they leave, the plot is reset and reused. A ninth player gets `ready = false` and a warning.
- On the client, `SessionController` keeps a mirror of the session (`Game.open` on a copy of the newest `data`), and `YardRenderer` draws the pieces and the beam on the player's own device under `Plot1.Client`. It redraws only when the plot, size, seed or layout changed.
- `YardBlueprint` adds marker parts: `Waiting_<x>_<y>` on each unlit crystal, `BeamEnd_<n>` where the beam ends. Their look is decided on screen in the engine run.
- New pure modules `PlotGrid` and `GlowClock`. The builders' other differences from the contract are listed in the contract's chunk 1 section.

**Fixes after two reviews** (no blocker or major was found)
- `session.sh logs` now also counts and shows caught handler failures as failures: `[Signal] handler error`, `[Net] handler ...`, `[Glowyard] BOOT-FAIL` and `[Glowyard] MIRROR-FAIL`. Before, a crash inside a handler (for example the one that reads `glow`) was logged only as a warning, and the run still ended with "no errors". The local mock test has a new case for this.
- `SessionController` now reads the newest `glow` sample before it rebuilds the mirror from `data`. The two keys usually arrive in one update, and their handlers run in no fixed order. Before, code listening to `changed` could compute Glow from the old sample. Nothing in chunk 1 does that, but chunk 2 and 3 will.
- The dry run now checks the redraw rule: the same `data` sent again redraws nothing and keeps the same `Pieces` folder; a new layout (`m1@3,3;c1@3,5`) redraws once, with the piece, beam, `Waiting_` and `BeamEnd_` counts Lune computes (7, 3, 0, 1). I broke the rule on purpose once to see the check fail; it did.
- A rule for chunk 2 is written into the contract: client modules must not touch the local player or the camera when they are required, because CHUNK-1 requires them inside a server task.

**Checked on the build machine (Lune and stand-ins only)**
- `tools/verify.sh` passes: formatting, sourcemap, strict type-check, 554 specs in 24 files, the place build, and the cloud selftest.
- CHUNK-1 against the task stand-in: OK, 10 opens (plots 1, 2, 1 again, 3 to 8, then nil), base 39 parts.
- Dry run of both boot scripts: server `BOOT-OK ... base=39 parts=40 pieces=0 beam=0`, client `BOOT-OK ... pieces=5 beam=2 pivot=0,0,0`, the PIVOT line says `match=true`, and the plot is free again after the player leaves.
- `tools/cloud/mocktest.sh` passes. It talks only to a stand-in on 127.0.0.1.

**Not yet run in Roblox**
- Nothing from chunk 1. Place version 5 holds the Stage 0 code.
- Still **unconfirmed**: the client path on a real device; whether `WorldPivot` replicates (the PIVOT line will tell); whether `RespawnLocation` set at join applies to the first spawn; that client logs can be read with `session.sh`. The stand-in shares one DataModel between server and client, so it cannot show that `Plot1.Client` stays off the server.

**What the lead runs** (from `/home/user/discmonitor/roblox-game`; close Studio on the DEV place first)
```
tools/cloud/check_access.sh
N=$(tools/cloud/publish.sh)
tools/cloud/task.sh tools/cloud/tasks/smoke1.luau "$N"
tools/cloud/task.sh tools/cloud/tasks/chunk1.luau "$N"
tools/cloud/session.sh restart
```
Then the owner's phone check: open the DEV game on the phone, look at the yard, walk onto the tiles, take a screenshot. It should look like SMOKE-4 plus a marker where the beam ends. Then:
```
tools/cloud/session.sh logs "$N"
```
It passes with the server `BOOT-OK ... chunk=1` line, the client `BOOT-OK ... chunk=1 ... pieces=5 beam=2` line, and no failure entry. Note what the PIVOT line says. `session.sh` needs `universe:read` and `universe:write` on the key.


## 2026-12-15 - Yard Toy chunk 2: camera, tap a tile, place and flip through the server (not yet run in Roblox)

**What chunk 2 built** ([[Yard Toy Contract]] section 5, chunk 2)
- The game now opens looking straight down at the player's yard, from a fixed camera that cannot turn or move. The new pure module `YardView` works out where the camera sits and which tile is under a tap.
- A tap on an empty tile places a mirror from the bag, turned whichever way gives more Glow (`Game.bestOrientation`). A tap on a mirror flips it. A press held for 0.45 s selects a piece; nothing shows that yet.
- The tap goes to the server through the new `Act` remote. The client draws the change first, so the beam moves at once. If the server says no, the client puts the yard back the way the server has it and flashes the tile red (rules S1 to S5 in the contract, section 4.5).
- The server writes one `[Glowyard] ACT` line per tap to its log, so the phone test can be read from the log. Every line a check reads is now a `warn`: Roblox's logs keep only warnings and errors.
- The project file turns the on-screen joystick and jump button off and keeps the screen in landscape.
- After the owner's note on the chunk 1 screenshot, the beam's end marker is a small cap instead of a big ball.
- What the builders did differently from the contract is listed in the contract's chunk 2 note.

**Fixes after two reviews** (no blocker or major was found; four minor points)
- Fixed: the `ACT` line kept control characters a client could send (an escape code, a backspace). Such a line could look different in the lead's terminal, for example hide `ok=false`. Each field now keeps only printable letters, digits and punctuation.
- Fixed: nothing tested the cases where the server says no, or where an older `data` arrives while a tap waits. The dry run now does both, plus the `Act` handler's limit of fewer than 8 keys and the field cleaning. I broke each rule on purpose once; the dry run failed each time.
- Found while doing that: the stand-in for Roblox did not copy tables sent from the server to the client, so the client's copy of `data` was the server's own table. Roblox copies them. The stand-in now copies on every remote, both ways.
- Fixed in the vault: the contract's tile-size estimate (section 4.5) now gives the numbers the code computes: 61.3, 51.5, 44.5 and 39.1 px for 5x5 to 8x8 on a 667 x 375 screen. 7x7 now meets 44 px there.
- Not changed, added to the phone checklist instead: the camera fills the whole screen height, and Roblox's top bar sits over part of the top row of tiles. Making room for it would make every tile about 15 % smaller. The phone run decides (see the contract's chunk 2 note).

**Checked on the build machine (Lune and stand-ins only)**
- `tools/verify.sh` passes: formatting, sourcemap, strict type-check, 574 specs in 25 files, both place builds, the cloud selftest.
- CHUNK-2 against the task stand-in: OK, 12 actions, Layout `m1@3,3;c1@3,5`, then `m0@3,3;c1@3,5`, then back; Rate 1.15, 0, 1.15; the fourth mirror gets `none_in_bag`; no junk action throws.
- Dry run of both boot scripts: both `BOOT-OK ... chunk=2` lines; a touch on tile (3,3) through the stand-in camera places a mirror that the client draws before the server has it, then a second touch flips it; the four corner touches reach the server as exactly (1,1), (5,1), (1,5), (5,5); then the refusal, waiting, key-limit and field-cleaning cases above.
- `tools/cloud/mocktest.sh` passes. It talks only to a stand-in on 127.0.0.1.

**Not yet run in Roblox**
- Nothing from chunk 2.
- Still **unconfirmed**: that the joystick and jump button are hidden; that the `Act` remote and its rate limit behave as written; the order in which the `Act` answer and the new `data` arrive; whether Roblox's top bar covers or catches taps on the top row; whether one tap on a phone is also reported as a mouse click; how long a tap takes to answer on a phone; `no_reply` (only checked by hand under Lune).

**What the lead runs** (from `/home/user/discmonitor/roblox-game`; close Studio on the DEV place first. Versions 6 and 7 needed `--legacy` to publish, because the key lacks `universe:publish` for the newer route.)
```
tools/cloud/check_access.sh
N=$(tools/cloud/publish.sh --legacy)
tools/cloud/task.sh tools/cloud/tasks/smoke1.luau "$N"
tools/cloud/task.sh tools/cloud/tasks/chunk1.luau "$N"
tools/cloud/task.sh tools/cloud/tasks/chunk2.luau "$N"
tools/cloud/session.sh restart
```
Only after the CHUNK-2 task passes, the owner does the phone check below. Then:
```
tools/cloud/session.sh logs "$N"
```
It passes with the server `BOOT-OK ... chunk=2` line, the client `BOOT-OK ... chunk=2 ... pieces=5 beam=2` line, and no failure entry. It also lists the `ACT` lines: expect a place at x=3 y=3, two flips at x=3 y=3, then one line each for x=1 y=1, x=5 y=1, x=1 y=5, x=5 y=5. Note what the `PIVOT` line says.

**The owner's phone check** (the chunk 2 C1 row, in plain steps; hold the phone sideways)
1. Open DEV - Glowyard. You should look straight down at your yard. Is the whole yard on screen, with nothing cut off by the notch, the rounded corners, or the Roblox buttons along the top edge? Look closely at the top row of tiles.
2. Tap the middle tile of the yard, where the light beam crosses. A mirror should appear on that tile, and the beam should change at once.
3. Tap that same mirror two more times. Each tap should turn it. After the first of these taps the crystal below it (on the beam's path) should go dull; after the second it should light up again.
4. Tap each of the four corner tiles of the yard once: top left, top right, bottom left, bottom right. Something should happen on exactly the tile you tapped: a mirror appears, or the tile flashes red. Say if a corner did nothing, especially the two top ones.
5. Is there a joystick or a jump button anywhere on screen? Try to make the character walk or jump. It should not move.
6. Write one sentence about how fast a tap feels (instant, a short pause, slow). Take one screenshot with the mirror on the middle tile.
Then tell the lead you are done, so the logs can be read.

## 2026-12-15 — Chunk 2 passes on the owner's iPhone
- Version 10: Route A tasks (SMOKE-1, CHUNK-1, CHUNK-2) equal Lune; the phone check and the logs pass. See [[Verified in Engine]].
- Owner feedback: taps feel "not instant but not slow". To look at in chunk 3: the tap acts on release (InputEnded), and the redraw rebuilds every piece. Options: act on press for flips and keep release only for holds, and redraw only the pieces that changed.
- The owner's chunk 1 "big ball" was the Sunseed and its cage, not the beam-end marker; the marker was shrunk anyway.

## 2026-12-16 - Yard Toy chunk 3: Glow ticking, buy a crystal, upgrade (not yet run in Roblox)

**What chunk 3 built** ([[Yard Toy Contract]] section 5, chunk 3)
- Glow now counts up. Once a mirror sends the beam into a crystal, the server adds Glow every second and sends the new amount to the phone. The phone counts smoothly between those updates.
- A HUD (the buttons and numbers on screen), built in code from the new `Kit` and `Hud` modules. Left column: Glow, the rate per second, and a "+1.15" pop when the rate changes. Right column, the tray: Mirror and Crystal, each with the price of the next one and how many you own out of the most allowed. Bottom left, shown only when a piece is selected: Upgrade (with its price) and Pick up.
- Buttons you cannot use yet are greyed. Tapping one flashes it red and does nothing else. Every number and every greyed button comes from the new pure module `HudModel`, which has its own tests.
- Tap Crystal, then an empty tile: a crystal is bought and placed. Tap a crystal to select it. Upgrade raises it one level; Pick up puts it in the bag, and the next tap on an empty tile puts it back for free. After a purchase the tool goes back to Mirror.
- The fourth mirror: in chunk 2 the bag held three mirrors and there was no Glow, so a fourth was refused. That is why only three could be placed. Now a fourth can be bought once Glow reaches its price (25).
- The tile under your finger lights up the moment you touch it.
- What the builders did differently from the contract is in the contract's chunk 3 note.

**Fixes after two reviews** (no blocker or major was found)
- Fixed: the tile that lit on touch and the tile acted on at lift could differ if the finger slid over a tile edge. Now the lit tile is the one acted on.
- Fixed: Crystal and Upgrade could light up up to one second before the server would accept the purchase. The server adds Glow only at whole seconds, and the buttons were judged on the smooth counter. Buttons are now judged on the Glow the server has actually paid. A button can light up to one second after the counter passes its price.
- Fixed: the Glow counter stepped back a little after every flip or placement, then jumped forward. Each Glow update now carries the time of the whole second it belongs to.
- Fixed: a quick double tap could buy twice, because a purchase shows nothing until the server answers. Now a second purchase is not sent while one is on its way, and Upgrade is greyed meanwhile.
- Said plainly now: the code path from lift to redraw is the same as in chunk 2, which already redrew at once. The only new thing a player sees is the lit tile. To find where the pause the owner felt comes from, each tap now logs four numbers (see below).
- Reworded: the Route A loop check only proves the loop runs without an error in the engine.
- Recorded, not changed: on a 4:3 tablet the tray would cover the top-right tiles. Phones are clear.

**Checked on the build machine (Lune and stand-ins only)**
- `tools/verify.sh` passes: formatting, sourcemap, strict type-check, 592 specs, both place builds, the cloud selftest.
- CHUNK-3 against the task stand-in: OK. Glow 12.65 after 11 s; the crystal costs 12; the early upgrade gets `cant_afford`; the upgrade costs 250; `Layout` then shows `c2@3,4`; the 1000 s tick pays 1353 Glow, which is 300 s at 4.51 a second. All equal to Lune and to the contract.
- Chunk 3 dry run: the HUD has every name the contract lists, and every button has a 44 px minimum. A place and two flips are drawn before the server answers, with 0 frames, 0 Heartbeats and 0 waits in between. Measured on this machine (not a phone): about 1 ms from lift to the end of the redraw. A touch from (3,3) that lifts over (4,3) acts on (3,3). The Glow label stays within 0.36 of the server at 1.15 a second. A crystal is bought, upgraded, picked up and put back. Two quick taps on the crystal tile, or on Upgrade, send one purchase. I broke the lit-tile rule and the double-tap guard on purpose once; the dry run failed both times.
- `tools/cloud/mocktest.sh` passes. It talks only to a stand-in on 127.0.0.1.

**Not yet run in Roblox**
- Nothing from chunk 3: the CHUNK-3 task, the HUD on a real screen, Glow ticking, buying, the `TAPMS` lines.
- Still **unconfirmed**: that `CoreUISafeInsets` keeps the HUD clear of the notch and the Roblox buttons; that every button measures at least 44 px on a real phone; that a tap on a HUD button does not also act on the tile under it; that a tap on a tile still reaches the game now that the HUD covers the screen; the real tap times.

**What the lead runs** (from `/home/user/discmonitor/roblox-game`; close Studio on the DEV place first)
```
tools/cloud/check_access.sh
N=$(tools/cloud/publish.sh)          # add --legacy if the Assets route is refused
tools/cloud/task.sh tools/cloud/tasks/smoke1.luau "$N"
tools/cloud/task.sh tools/cloud/tasks/chunk1.luau "$N"
tools/cloud/task.sh tools/cloud/tasks/chunk2.luau "$N"
tools/cloud/task.sh tools/cloud/tasks/chunk3.luau "$N"
tools/cloud/session.sh restart
```
Only after the CHUNK-3 task passes, the owner does the phone check below. Then:
```
tools/cloud/session.sh logs "$N"
```
It passes with the server `BOOT-OK ... chunk=3` line, the client `BOOT-OK ... chunk=3 ... pieces=5 beam=2` line, and no failure entry. In the `ACT` lines expect: a `type=place` that is ok=true on an empty tile (the bag mirror), a `type=place` whose `layout` gains a new `c1@...` (the bought crystal; the line has no `kind=` field), a `type=upgrade ... ok=true` whose `layout` shows `c2@...`, a `type=pickup`, and a `type=place` that puts it back. Every tile the owner tapped must have an `ACT` line: that shows the HUD does not swallow taps on the yard. The `TAPMS` medians say where a tap's time goes: `release` and `frame` are the game's part, `down` is how long the finger was held.

**The owner's phone check** (the chunk 3 C1 row, in plain steps; hold the phone sideways)
1. Open DEV - Glowyard. The Glow number at the top left should sit at 0. Tap the middle tile of the yard, where the light beam crosses, to place a mirror. The crystal below should light up, and the Glow number should start counting up. Does it?
2. Watch the Crystal button on the right. When the Glow number passes the price shown on it (12), the button stops being grey (it may take up to one second longer). Tap Crystal, then tap an empty tile on the beam's path. A crystal should appear there, and the Glow number should drop by about the price.
3. Tap that crystal. Two buttons should appear at the bottom left: Upgrade, with a price on it, and Pick up. Upgrade stays grey until you have enough Glow (250, about a minute). When it lights up, tap it once. The crystal should change to its next level.
4. Tap the crystal again, then tap Pick up. The crystal should leave the yard. Then tap an empty tile on the beam: it should come back, without costing Glow.
5. Can you read every number and every button, and reach each one with your thumb? Is anything cut off by the notch, the rounded corners, or the Roblox buttons at the top left? Take one screenshot with the buttons showing.
Then tell the lead you are done, so the logs can be read. If you like, also say again how fast a tap on a mirror feels.

## 2026-12-16 - Round Toy R0: pure round, the first board pool, ROUND-0 passes in Roblox (PC session)

**What R0 built** ([[Round Toy Contract]] section 4, R0). Nothing a player sees has changed except one log line.
- `Round` (`src/shared/Logic/Round.luau`): the round rules as a pure module. A round is a synthetic save on a fixed board with the recipe's tray in the bag and no Glow; only place-from-bag, move, flip and pick up reach `Game`. The score is the highest rate the board ever reached, as points of par. `Round.edits` and `Round.step` are the two bots' building blocks. No `hint` yet; `afterEdit` is an empty stub (R2).
- `Balance.round` (contract 3.2, with `pool`), `YardGen.boardSpec` and `YardGen.board`, and the `Game` `Data.board` field (a board's terrain; Sunrise clears it).
- `tools/lab/boards.luau` built the pool from 120 candidates per recipe (8 parallel parts, about 25 minutes). Tight 5 kept 60 (rejected: line 8, mashing 6, par spread 18, par unsure 1, Silver unreached 10). Classic 5 kept 60, exactly enough (rejected: greedy low 1, line 1, mashing 7, par spread 16, par unsure 6, Silver unreached 23). 39 of the 120 boards are easy, 98 can be guided. `--check` re-traces all 120 stored layouts with 0 differences; the builder's `--selftest` matches the contract's six candidates.
- `src/shared/Config/BoardPool.luau` (public: seeds, options, par as a number, lines) and `src/server/Data/BoardAnswers.luau` (server only: par layouts and the builder's facts), both generated.
- The client prints `[Glowyard] ANSWERS side=client visible=<bool>` after loading; both boot lines now say `stage=round chunk=R0`.
- Specs: `Round` (refusal order, time edges, tray limit, scoring, medals, pace, view, edit order, the self-test's greedy path on its six boards, a 300-action fuzz on 5 boards), `RoundPurity` (Lune only: the exact require closure, no forbidden `Game` calls, the same round with every `Balance.multiplier` doubled, nothing under `src/shared` or `src/client` names the answers module except the ANSWERS search string), `BoardPool`, `BoardAnswers`, and the new `Game` and `YardGen` board cases. 634 specs under Lune.
- Cloud tools: the ROUND-0 task (`tasks/round0.luau`) with `Kit.round0` run on both sides, so Lune's expected values and the engine's come from the same code; `make_golden`, `session.sh`, the dry runs and the mock cloud read the stage and a string chunk; `session.sh logs` needs the ANSWERS line from stage `round` on and fails on `visible=true` or `unknown`; `specs.sh --publish-over-dev` is refused while `src/server/Data` exists (contract 3.5).

**Where this differs from the contract, in small ways**
- `Balance.round.pool.maxBotEdits = 200` names the Silver bot's 200-edit cap (3.6 step 4) instead of a bare number.
- `Round.apply(pieces, bag, edit)` is public: the bots and the specs apply an edit without a session.
- The generated `BoardPool` header first named the answers module in a comment, which RoundPurity forbids; the generator now says "the answers module under src/server/Data".
- The self-test's planner edit counts differ from the contract's measuring script; the contract does not pin them, and every pinned value matches.

**Checked**
- `tools/verify.sh` passes (634 specs; the cloud self-test runs ROUND-0 against the engine stand-in and requires a FAIL from a spoiled copy). `tools/cloud/mocktest.sh` passes (67 checks).
- In Roblox, version 14: ROUND-0, SMOKE-1, CHUNK-1, CHUNK-2 and CHUNK-3 all equal to Lune. In-engine spec run on saved version 15: 27 specs, 583 cases, as Lune. Details in [[Verified in Engine]].

**The owner's phone check for R0** (one minute, phone sideways)
1. Open DEV - Glowyard. It should still be the chunk 3 yard: place a mirror on the middle tile, watch Glow count up. Nothing new to see.
2. Leave after a minute and tell the lead. Then `tools/cloud/session.sh logs 14` must show `BOOT-OK ... stage=round chunk=R0` on both sides, `[Glowyard] ANSWERS side=client visible=false`, and no failure entry.
The chunk 3 phone check (Build Log, chunk 3 entry) can be done in the same visit: version 14 holds chunk 3 unchanged.

## 2026-12-16 - Round Toy R1: one solo round on your plot, ROUND-1 passes in Roblox (PC session)

**What R1 built** ([[Round Toy Contract]] section 4, R1).
- Server: `RoundService` (3.8 without `next` and hints). `pick` takes the Tight 5 board after the last one this visit played, in id order. A round is parked on the player's own plot: `YardService.park` settles the yard and stops its clock, the plot is rebuilt as the board (`Mode`, `BoardId` attributes), and `unpark` pays the time away through `Game.collectAway` and puts the yard back. While parked, the `Act` remote goes to the round and yard actions get `busy`. The `Round` remote (`play`, `done`, `home`; 2 per second, burst 4) and a Heartbeat that ends a round when its time is up. Log lines `[Glowyard] ROUND event=start|act|end|home` (contract 3.11), all `warn`.
- Client: `RoundController` (the `mode`, `round` and `result` keys); `BuildController` taps only while a round is live and only from the bag; the HUD gets the Play button (shown from 40 lifetime Glow or after one round, pulsing until the first), the 3-2-1, the timer (gold in the last 15 s), the score bar with Bronze/Silver/Gold ticks, a best marker and the pace ghost, the points label and Done; `ResultsPanel` shows the medal and points with a Home button. In a round the Glow, Rate and Upgrade are hidden and the tray shows bag counts.
- `HudModel.round`, `playVisible`, `medalOf`, `pointsPopText` with specs; `Round.pace` (the pace line from times, for the HUD). 640 specs under Lune.
- Cloud tools: the ROUND-1 task (`tasks/round1.luau`, `Kit.round1` on both sides), `dryrun_round1.luau` (Play after 40 s idle with no other action, a whole round through taps, Done, results, Home sent at x.5 of a server second and the Glow label watched for 3 s), `session.sh logs` sums up each round (board, points, medal, how it ended, **seconds to Bronze**) and checks each HOME line's pay, with mock cloud cases for both.

**Where this differs from the contract, in small ways**
- The HOME line carries one extra field, `rate=<yard rate>`, so `session.sh` can check `paid` = rate x `away` from the line alone.
- `View.best` is points (as the score bar shows), not a rate.
- The engine stand-in gained `world.skip(seconds)`, which moves server time and `os.time()` together, so the 40 s idle in the dry run does not wait 40 real seconds.

**Checked**
- `tools/verify.sh` passes (640 specs; the cloud self-test runs ROUND-1 against the engine stand-in, requires a FAIL from a spoiled copy and from five spoiled contract values, and runs the three dry runs). `tools/cloud/mocktest.sh` passes.
- In Roblox, version 17: ROUND-1, SMOKE-1, CHUNK-1, CHUNK-2, CHUNK-3 and ROUND-0 all equal to Lune. In-engine spec run on saved version 18: 27 specs, 589 cases, as Lune. Details in [[Verified in Engine]].

**The owner's phone check for R1** (about ten minutes, phone sideways)
1. Open DEV - Glowyard. Place a mirror on the middle tile so the crystal lights, then wait. When the yard has earned 40 Glow (about 35 seconds) a pulsing **Round** button appears bottom right.
2. Play **three rounds**: one ended early with **Done**, one left to run out (two minutes), one played as well as you can. After each, the results show a medal and points; press **Home**.
3. Answer: (1) Did Play appear on the yard, and when? (2) Was the whole board, its rocks and the Sunseed in view during the 3-2-1? (3) Could you read the timer, the score bar with its ticks, and the tray counts? Did the pace line move, and did it feel like you were losing to it? (4) Did Done end the round at once? (5) Did the medal and points appear? (6) Back home, had the Glow grown? (7) One screenshot during play, one of the results.
4. Leave and tell the lead. Then `tools/cloud/session.sh logs 17` must show `BOOT-OK ... stage=round chunk=R1` on both sides, `ANSWERS visible=false`, three rounds with their points, medal and seconds to Bronze, a HOME line per return with no MISMATCH, and no failure entry.

## 2026-12-17 - Polish pass 1: look, feel, sound and the first minute (chunk P1), Route A passes (PC session)

**Why.** The owner played R1 on an iPhone: "way too barren ... nowhere near publish ready" (D57). Pass 1 is a client-only layer over the R1 game; no rule, price, round logic, save field or server Base part changed.

**What pass 1 built** (build/polish/spec.md; six packages P0 to P5, then tuning, an integrated review and fixes, each step reviewed by independent agents).
- Scene: Future lighting with bloom, grade and atmosphere; client-only scenery around the local plot (a glass sea, an underglow pool, islets with lamps and shards, glints); quality tiers (low / medium / high: 36 / 64 / 84 scenery parts) with a frame-rate governor that only steps down; the `[Glowyard] SCENE` log line.
- Dress and effects: dressed crystals (core light, halo, cap), mirrors (glint sweep), the brass-caged Sunseed with a breathing corona, a sleeved beam with a bead; on each newly lit crystal a burst, a ring, a light pulse, a chime rising along a chain, and sun-dots that fly to the Glow counter.
- HUD skin: Theme and Kit (Fredoka One and Builder Sans, glass-chip panels, buttons with a face and a lip, press and pop motion), five text roles, the round Timer at the top of the left column, the score track with B/S/G/SUN ticks and the pace ghost, a results ceremony (medal punch, count-up, tick row, tap to skip), the homecoming "+N".
- Input and onboarding: the hold ring under the finger; Yard View framing that clears the HUD columns on phones and 4:3 tablets; the ghost-mirror cue on (3,3), and (D58) recovery cues so any first tap still leads to a lit crystal, with a looping hold hint when the way out is to pick a mirror up.
- Shell: a loading screen in ReplicatedFirst, fades over mode changes, a sound system with 21 Creator Store sounds and two music loops (an engine probe on DEV v17 loaded every id), CoreGui trims.
- Tools: seven polish checks run by `dryrun_polish.luau` against the engine stand-in (now with `ColorSequence` and a `BasePart.Position` mirror); `session.sh` checks the SCENE lines per play session; 38 specs and 785 cases under Lune.

**Where this differs from the spec.** All lead decisions are in spec sections 12 to 12.3 and D58. The visible ones: lamps on islets 5 and 6; underglow 2.0 x the yard side; the Timer in the left column; the HUD re-lay (score bar 0.28 of the safe height); the hold ring and sun dots placed in the overlay's GUI space; `OutdoorAmbient` and `Palette.nightFill` dropped; `LightingStyle` Realistic and `PrioritizeLightingQuality` true set in the place.

**Checked**
- `tools/verify.sh` passes at c896b2f (785 specs; selftest runs the chunk 2 and 3, R1 and seven polish dry runs). `tools/cloud/mocktest.sh` passes (87 ok, 0 FAIL). The golden changed only in spec case counts (710 to 734 runnable in Roblox).
- In Roblox, version 20: SMOKE-1 (39 of 39 modules), CHUNK-1, CHUNK-2, CHUNK-3, ROUND-0 and ROUND-1 all equal to Lune. In-engine spec run on saved version 21: 38 specs, 734 cases, as Lune (game saved back as 22). Servers restarted. Details in [[Verified in Engine]].
- Studio playtest of the same build as a local file (Route B, driven through screen control): `BOOT-OK side=client ... chunk=P1`, `SCENE tier=high why=initial fps=0 scenery=84 lighting=Realistic/true`, no Error line from the game; the first tap took 2.7 ms to its action; place, ignite, sun dots, Glow 1.15/s, the Round button at 40 Glow, a round with the countdown, Done, results and Home (the yard paid 19.55 Glow for 17 s away). Screenshots: ![[2026-12-17 P1 Studio playtest, first frame (v20 build).jpg]] ![[2026-12-17 P1 Studio playtest, after the first tap (v20 build).jpg]] ![[2026-12-17 P1 Studio playtest, round (v20 build).jpg]]

**What the Studio look showed (the lead's own eyes, not yet the owner's).** The HUD, the beam and the ignition read well. Still weak, and the next pass's first job: the board itself is near-black navy tiles, so the middle of the screen is still the barren part; in a round the rocks and geodes are barely visible against it; a geode is a plain dark ball with nothing saying what it is; the dull crystal reads as a pile of brown crates; the ghost mirror reads as a white glowing ball rather than a mirror; before the first crystal lights the sea and islets are almost invisible.

**The owner's phone check for pass 1** (about ten minutes, iPhone 16 sideways; then, if you have them, a small phone, an iPad and a 2-3 GB Android)
1. Open DEV - Glowyard with the sound off. During loading you should see the GLOWYARD wordmark, not Roblox's default screen. Then the yard on a dark sea, with islets at the sides.
2. Tap the pulsing ghost on the middle tile. The crystal should ignite (burst, ring, chime), and a few gold dots should fly to the Glow counter.
3. Hold a placed mirror: a ring should fill under your finger, and turn white when the hold counts. It must be centred on your finger, not beside it.
4. Wait for **Round** (about 35 s), play one round, press Done, then Home.
5. Turn the sound on and play one more round. Note any sound you would change.
6. Answer: (1) Does it look like a finished game? If not, what looks cheapest? (2) Was the ring under your finger? (3) Did the dots leave the crystal itself, even on the outer columns? (4) Could you read every number and button in a round? (5) Which sounds would you keep? (6) One screenshot of the yard and one of a round.
7. Leave the game and tell the lead. Then `tools/cloud/session.sh logs 20` must show `BOOT-OK ... chunk=P1` on both sides, a `SCENE ... why=initial ... lighting=...` line for the phone, and no failure entry.

**Still between this build and a public release:** saving (the DataService exists but is not wired), content ratings and the store page (owner), the owner's approval of sounds and look, and the next pass: the board surface, teaching the hold and later moves, round rewards and a Next button, a music and sound toggle.
