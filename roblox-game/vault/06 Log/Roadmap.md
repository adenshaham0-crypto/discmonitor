---
tags: [glowyard, log, roadmap]
status: living
updated: 2026-12-15
---
# Roadmap

The plan changed on 2026-12-15. Milestones M2 to M4 are replaced by four stages, each with a gate, and nothing from a later stage is built until the earlier gate is met (D25). The reasons are in [[Replan (Dec 2026)]] and the decisions are D23 to D53 in [[Decisions]].

From now on a box is ticked only when the thing has run inside real Roblox (D23). What has actually run is listed in [[Verified in Engine]]. Per-module status is in [[Systems Map]].

**Where things stand today:** nothing has run inside Roblox yet, and no owner step has been done yet. `tools/verify.sh` passes here with 521 specs and builds the place file.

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
| Yard traits for Sunrise choices | Part of the Sunrise ladder (D30), which names "a trait family" as one of its unlocks. |
| "Upgrade all I can afford" | Stage 2 (D31). |
| Tune the economy past the second Sunrise | Frozen until people have played (D29). The one exception is the Sunrise ladder in Stage 2 (D30). |

### What replaced M2, M3 and M4
The old plan built saving, the shop, the whole server and the whole screen in one run, tested it in a home-made imitation of Roblox, and put the first run in real Roblox last. That run was cut short ([[Build Log]]). The imitation runtime was removed (D24). The save and store code that run produced is kept and waits for Stage 2. Everything else is re-sorted into the stages below.

## Owner track
The owner's steps run alongside the build, not at the end (D43). Each is meant to take 15 minutes or less and says exactly what to send back. They are written out in [[Owner Track]]. O6 is cut into parts of that size. The steps under O7 and O8 have no times yet.

- **Now (unblocks Stage 0):** O1 name check, O2 account check, O3 create the private "DEV - Glowyard" experience, O4 create the API key, O5 Roblox app on a phone.
- **Soon:** O6 turn on Studio's MCP server, so an agent can see the screen (Route B in [[Real Engine Testing]]).
- **Before the Yard Toy test:** O7 reference images and five people.
- **Before public launch:** O8 questionnaire, R15, store page, test purchases, production experience.

## Stage 0 - Engine smoke
The first thing. It only shows that the pipeline works and that a yard appears. It says nothing about touch, UI or networking. How each engine run is done is in [[Real Engine Testing]].

Needs the owner: the "Now" steps above. The first engine run uses the DEV experience (O3) and the API key (O4).

- [x] A place holding one hard-coded starter yard, drawn by the existing `YardBlueprint` and `BlueprintBuilder` from a boot script of about 50 lines. No saving, networking or UI. (Published as place version 5 on 2026-12-15, see [[Verified in Engine]].)
- [ ] The existing Lune spec suite also run inside the real Luau VM in Roblox, where the engine route allows it.

**Gate** (two of three met on 2026-12-15):
- [ ] The place loads with no errors in the Output or log. (Server side: the real boot ran and the owner saw no error on screen; the log lines of that phone session have not been read back yet.)
- [x] The yard is visible (a screenshot or the owner's eyes). The owner saw the yard and its beam on an iPhone 16 on 2026-12-15.
- [ ] The in-engine spec run matches the Lune run.

## Stage 1 - Yard Toy
Private. Five people on phones. One yard, no saving, no other players, no shop (D26).

**In:** one yard, the scripted first 60 seconds (D27), mirrors, crystals, flip, upgrade, expand to 7x7, first prism, Glow counter and rate, a locally spawned star, 6-8 goals on the chip, Yard View camera and tap-a-tile input, the action recorder (D33).

**Out until the gate passes:** the ring of eight plots, plaza and bridges, Beacon and Aurora, saving, Lantern, shop, Sunrise, walk mode.

Before building:
- [ ] Pacing targets for the first ten minutes changed and costs refitted (D28)
- [ ] A short Yard Toy contract: which names, state keys and remotes of [[First Playable Contract]] the Toy uses, and in what reduced form (D26)

Built in chunks, each one run in the engine before the next starts (D46):
- [ ] 1. Render the yard and beam from state
- [ ] 2. Camera, tap-to-tile, and place or flip a mirror through the server
- [ ] 3. Glow ticking, buy a crystal, upgrade
- [ ] 4. Expand, prism, progressive tray
- [ ] 5. First-minute script, star, goals chip
- [ ] 6. Recorder and phone pass

The Toy stays greybox on purpose. Camera, input and UI follow D50.

Needs the owner: O7. The reference images are for the art pass that comes later (D52), the five people are for the test.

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

- [ ] Saving: `DataService` and the save modules already written, after review and an engine test
- [ ] The Lantern and a return screen that leads with what the pile buys
- [ ] Stars with Beacon and Aurora; the Beacon counts active players (D38)
- [ ] About 20 goals in three layers (D39)
- [ ] One Sunrise, with the ladder fitted (D30)
- [ ] "Upgrade all I can afford" (D31)
- [ ] Telemetry and config flags (D32), with metrics in Roblox's own definitions and the acquisition source tagged (D47)
- [ ] The launch shop (D34-D36) with offer timing (D35): Double Glow, Long Night Lantern, Light the Beacon, Time Skip 15 min, 1 h and 8 h, the reworked Starter Kit
- [ ] Eight plots per server with a minimal ring (no plaza features)
- [ ] First-session vocabulary and HUD cut down (D45)
- [ ] A day-2 session that reaches 10 minutes naturally (D41)
- [ ] Publishing from the build environment through Open Cloud, once the owner has issued a key, so routine updates do not need the owner

Before release:
- [ ] Every shop item bought once on a test account and granted exactly once, including after rejoining (D34)
- [ ] Device gate: a 10-minute session on a real low-end Android phone (2-4 GB RAM), frame rate noted at minute 1 and minute 10 (D49)
- [ ] Store page: icon, at least three thumbnails from real screenshots, honest title and description, a 15-30 s gameplay video (D48)
- [ ] Look (D52): reference images approved by the owner, a one-page art spec, and all UI through one Theme module, before any art pass
- [ ] A separate production experience (D51)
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

Only day-1 retention has a pass mark so far. Pass marks for the other numbers are not decided yet. Only players who arrive from Home recommendations count toward ranking, so numbers from testers, friends and direct links are never read as "the number" (D47).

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
- Rewarded video hook (ready to switch on at 2,000 monthly visitors)
- Spectrum Pack and Blueprint Book, until their features exist and players ask (D34)

Not in year one at all: season pass, subscription, sales, A/B experiments, paid randomness.

Frozen until people have played: all economy and simulation work except the Sunrise ladder (D29).

Further ideas are in [[Idea Backlog]].

## Not decided yet
- Where plaza features and walk mode land. D26 moves them to "Stage 2 or later", and Stage 2 has only a minimal ring.
- Whether an Atlas screen is in Stage 2. D40 limits the launch Atlas to 12-16 species, but the Stage 2 list does not name it.
- Whether yard traits ship with the first Sunrise or arrive later on the ladder (D30).
- "Afterglow" floor or Sunrise only at session start (D30). The simulator decides.
- The Starter Kit price (D36) and the private server price (D42).
- Pass marks for the Stage 2 gate, other than day-1 retention.
- When the art pass happens. D52 makes the look a gate item but does not name the stage.
- How the Lune specs are carried into Roblox for the Stage 0 gate, and which of them can run there ([[Real Engine Testing]]).
- How the Stage 0 boot script sits beside the existing `Main.server` ([[Systems Map]]).
- How many minutes "the last few minutes" means for the Beacon (D38).
- How live config values reach the client's copy of the rules (D32, D21).
- Whether the production experience gets a second API key or the first key widened, and how `Catalog` holds two sets of ids, one per experience (D51, [[Publishing Checklist]]).
- Where the Roblox Plus perk, the Photo button, the light column and the dawn sweep land. They are in the older design and in no stage ([[Monetization]], [[Retention and Social]], [[Game Design Document]]).
