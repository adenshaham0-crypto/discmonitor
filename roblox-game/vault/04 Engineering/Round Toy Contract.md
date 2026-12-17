---
tags: [glowyard, engineering, contract]
status: binding for the Round Toy (R0 to R3 and its gate); nothing in it is built; written against DEV place version 11 (Yard Toy chunks 1-3); revised after two reviews (section 9)
updated: 2026-12-16
---
# Round Toy Contract

The engineering contract for the Round Toy: chunks R0, R1, R2 and R3 of the build order in [[Competitive Rounds Proposal]] section 11, and the Round Toy gate after them. The owner accepted the proposal on 2026-12-16 ([[Decisions]] D56). This page sits next to [[Yard Toy Contract]] and keeps its names, state keys, remotes and house rules wherever they still fit. General conventions are in [[Architecture]]. How a build runs inside real Roblox is in [[Real Engine Testing]]. What has really run is in [[Verified in Engine]].

> [!warning] What is measured, what is a guess, what has run
> - **Nothing on this page is built.** Every signature below is a design, not a file.
> - **Measured (under Lune, on the build machine, 2026-12-16):** the board numbers in section 2. They come from a scratch script that used the real `YardGen`, `BeamSim`, `Layout`, `Game` and `tools/lab/Solver`. Each number names its seed, so it can be rebuilt.
> - **Guess:** every round length, medal clamp, unlock count, mix share, the Play button's timing and the pace line. Each is a `Balance.round` key (3.2), so the R3 recordings and the gate can change it without code.
> - **Ran in Roblox:** only what [[Verified in Engine]] lists for versions 5 to 11 (the yard of chunks 1-3). None of the round code has run anywhere.
> - The word **unconfirmed** marks a statement about Roblox that I could not find in Roblox's documentation or the API type definitions.

## 1. Rules for all chunks

- **Done means it ran in Roblox (D23).** A chunk is done when its Route A task passes and its phone check (C1) passes, on the same place version. Each behaviour that ran gets a line in [[Verified in Engine]].
- **One chunk per session (D46).** In this order: plan (what it builds, what it assumes about the Roblox API, the pass/fail check), code, `tools/verify.sh`, publish, the Route A task, the phone check, commit, a line in [[Verified in Engine]], and a short plain note for the owner: what it does, what to look for, what could not be verified. For Route B the code is pushed to the work branch before the run (D54 item 15).
- **Routes.** A is a Luau task on Roblox's servers (`tools/cloud/task.sh`). C1 is the owner's iPhone, read back through `tools/cloud/session.sh logs`. B is Studio through MCP on the owner's computer; it is optional in every chunk here. A build goes to the owner's phone only after its Route A task passed on that same version.
- **What a task can and cannot do.** A Luau Execution task runs on the server, with no players, and scripts in the place do not run (seen on versions 5 to 11). So every Route A task calls the services' core functions with fixed time values, the way CHUNK-1 to CHUNK-3 do. A task can run on a saved, unpublished version (version 8). Relative string requires work in Roblox (version 5).
- **Pass values are computed, not typed.** Each task's expected values come from `tools/cloud/make_golden.luau`, which runs the same script under Lune through the same modules and writes `build/cloud/golden.json`. The task compares with golden, and also with the few values this page names, so a rule change cannot pass by moving Lune and the engine together. The values named here were computed under Lune while writing this page (section 2 and the yard numbers in R1). **Every number is compared within `Kit.TOLERANCE` (1e-6 relative, as `Kit.diff` does today)**, named values too: Lune computes the yard Glow "218.5" as 218.49999999999997, so an exact compare would fail.
- **Log lines.** Every line a check reads is a `warn`, because Roblox keeps only Warning and Error lines in the server and client logs (version 7). Format: `[Glowyard] `, a word in capitals, then `key=value` pairs. A field that comes from a client goes through `YardService.logField` (printable ASCII, 24 bytes at most).
- **Staged boot (D54 item 14).** `Main.server.luau` and `Main.client.luau` start only what the current chunk has built and list it in a comment. `local CHUNK` becomes a string: `"R0"`, `"R1"`, `"R2"`, `"R3"`. `make_golden.luau` and `session.sh` accept a string chunk name (today they read a number).
- **Rules live in pure modules.** Glue never computes a rate, a score, a medal, a board choice or a hint. Every new pure module gets a Lune spec, and the in-engine spec run (`tools/cloud/specs.sh`) runs it too, except the Lune-only specs listed in 3.12.
- **A client module touches no player, camera or PlayerGui when it is required**, only in `init` or `start` (Yard Toy Contract chunk 1 note). Route A requires every boot module inside a server task.
- **The yard is frozen (D56).** The only yard changes allowed are the ones this page names: one optional field in `Game.Data` (3.3), `YardGen.board` (3.3), the park and unpark of the yard session (3.7), and the Play button. **D59 (pass 2)** adds: saving the yard (`profile.game` is `Game.Data` unchanged), Glow from rounds through the existing `Game.grantSeconds`, the board's colours and materials in `YardBlueprint`, and the cues of Yard Toy Contract rule 4 as amended. `Game`, `BeamSim` and `Accrual` are still not edited. All existing specs, including `Pacing` and the 54 `Game` cases, must pass unchanged. Yard Toy chunks 4 and 5 stay paused; chunk 6 (the recorder) is re-scoped into R3.
- **No secret in any file**, as in the Yard Toy Contract.

### 1.1 Rounds are purchase-proof: the require rule

Nothing bought may change a round ([[Competitive Rounds Proposal]] section 9). The proposal's wording ("`Round` must not require `Entitlements`, `Accrual`, `Catalog`, `Costs` or `ShopRules`") cannot hold as written, because `Round` wraps `Game`, and `Game` requires `Accrual` and `Costs`. So the rule is an exact allow-list plus a behaviour test.

A new Lune-only spec, `tests/specs/RoundPurity.spec.luau`:
1. **Require closure.** It reads the source of `src/shared/Logic/Round.luau`, follows every `require("./X")` and `require("../Dir/X")` string (with `@lune/fs`), and builds the set of modules `Round` reaches. That set must equal exactly: `Round`, `BoardPool`, `Game`, `Accrual`, `BeamSim`, `Costs`, `Layout`, `YardGen`, `Balance`, `Guard`, `Rng`. Anything more fails the build, so `Entitlements`, `Catalog`, `ShopRules`, `Net`, any `src/server` or `src/client` module, and any future module cannot sneak in. The same check runs for `Deal` (R2: `Deal`, `BoardPool`, `Balance`, `Rng`, `RoundHistory`, plus `Round`'s set if it requires `Round` for types) and `Recording` (R3: `Recording` plus `Round`'s set). **D59:** `RoundPay` and `RoundHistory` are never reachable from `Round`; the spec asserts it.
2. **Forbidden calls.** The source of `Round.luau` must not contain `Game.settle`, `Game.collectAway`, `Game.grant`, `Game.grantSeconds`, `Game.catchStar`, `Game.buy`, `Game.upgrade`, `Game.expand` or `Game.sunrise`.
3. **Behaviour.** A fixed 30-action script runs on two boards twice: once with `Balance` as it is, and once with every value in `Balance.multiplier` doubled and a synthetic `live` table passed where any API takes one. Points, medal, best rate and every outcome must be equal. After every accepted action `session.baseRate == session.yardRate`.
4. **No answers on the client side.** No file under `src/shared` or `src/client` contains the word `BoardAnswers`, with one named exception: `src/client/Main.client.luau` may contain it, only as the string the R0 `ANSWERS` smoke check searches for (3.12). The spec checks that file separately: the word appears there only inside a string literal, and the file has no `require` whose path contains `Data`.

This spec reads files, so the in-engine spec run lists it as skipped, like `Pacing` (`Kit.ALLOWED_SKIPS` gains `RoundPurity`).

## 2. What I measured before writing numbers

### 2.1 Method

A scratch Lune script (not committed) built 24 Tight 5 and 24 Classic 5 boards with the rule boards.luau will use (3.6), and a first, wider sample of 76 boards. Per board it ran:

- **Terrain:** `YardGen.generate(seed, { rockDensity, entrySide = "W", entryIndex })`, options drawn from the seed (3.6, step 1).
- **Par:** 24 single restarts of `Solver.anneal(problem, { restarts = 1, seed = seed * 100 + k })`, k = 1..24, 40,000 iterations each (the Solver's default), on `problem = { n = 5, terrain, inventory = tray }`. Batch A is restarts 1-12, batch B is 13-24. Par is the best of all 24.
- **Par through Game:** the par layout placed piece by piece through `Game.dispatch` on a session whose terrain is the board's. The rate must equal par exactly.
- **Bots** (definitions in 3.6, step 4): greedy; "pops then pairs" (greedy, then the best pair of edits when stuck); the proposal's two-ply planner from an empty board; the tinkerer (median of 5 `Solver.climb` runs at 1,000 and at 3,000 edits); the straight line (`Solver.straightLine`).
- **Points** are `round(1000 x rate / par)` throughout.

Trays: Tight 5 is `{ m = 5, c1 = 4 }`, Classic 5 is `{ m = 8, c1 = 6 }`. Both fit `Balance.caps[5]` (8 mirrors, 6 crystals), so `Game.check` holds on every round session.

### 2.2 Results in short (W-entry boards, seeds 100001-100024 and 200001-200024)

| Measure | Tight 5 (24 boards) | Classic 5 (24 boards) |
|---|---|---|
| Par (rate) | 6.53 to 10.30, median 9.44 | 12.11 to 18.35, median 16.26 |
| Crystals lit both ways in the par layout | 1 to 3, median 3 | 3 to 6, median 5 |
| Solver time | 0.16-0.31 s a restart; 3.9-7.4 s for 24 restarts | 0.20-0.38 s a restart; 4.8-9.0 s for 24 restarts |
| Two batches of 12 restarts agree within 2% | 18 of 24 | 20 of 24 |
| At least 2 of 24 restarts within 2% of par | 22 of 24 | 20 of 24 |
| A 12-restart batch fell short of the best of 24 | 7 of 48 batches | 7 of 48 batches |
| Par re-traced through `Game.dispatch` equals par | 24 of 24 (to 1e-12) | 24 of 24 (to 1e-12) |
| Straight line, share of par | 0.38-0.63, median 0.44 | 0.18-0.45, median 0.32 |
| Greedy plateau (points, edits) | 384-628, median 444; 3-4 edits | 185-450, median 323; 3-5 edits |
| Greedy is exactly the straight line | 24 of 24 | 24 of 24 |
| Pops then pairs (points, edits, time) | 541-1000, median 745; 6-24 edits; under 1 s | 395-968, median 719; 5-28 edits; under 2 s |
| Two-ply planner from empty (points, time) | 274-953, median 720; 11-35 s | 121-956, median 370; 1.5-39 s |
| Tinkerer, 1,000 edits | 0.50-0.84, median 0.61 | 0.45-0.81, median 0.64 |
| Tinkerer, 3,000 edits | 0.59-1.00, median 0.71 | 0.45-0.86, median 0.77 |
| Fixed labels (easy 70%+, hard under 55%) | 5 easy, 10 medium, 9 hard | 5 easy, 13 medium, 6 hard |
| Bronze line = clamp(greedy, 200, 400) | 400 on 23 boards, 384 on one | 200-400, median 323 |
| Silver line = clamp(pops then pairs, 500, 700) | 700 on 16, 541-683 on 8 | 700 on 12, 500 on 3, 521-622 on 9 |
| Pops then pairs is under the 500 floor (no bot reaches Silver; rejected as `silver_unreached`, 3.6) | 0 of 24 | 3 of 24 (200006, 200011, 200016) |
| Greedy earns its Bronze | 24 of 24 | 23 of 24 |
| Pops then pairs reaches Gold (850) | 5 of 24 | 3 of 24 |
| `YardGen.generate` with options, once | 3.0-5.6 ms | 3.0-6.2 ms |

### 2.3 Where the measurement contradicts the proposal, and what I picked

| Proposal | Measured | Picked |
|---|---|---|
| Greedy stalls at 16-34% of par (about 31% on 5x5) | Greedy builds the straight line on every board: 38-63% on Tight 5, 18-45% on Classic 5 | Bronze stays clamp(greedy, 200, 400). On Tight 5 that is 400 on almost every board, reached with the 4th crystal on the line |
| Reject a board whose straight line scores 40% of par or more | That would reject 23 of 24 Tight 5 boards and 2 of 24 Classic 5 boards | Reject at **55%** (1 of 48 boards: seed 100019, which the mashing filter also rejects) |
| A two-step planner reaches about 63% of par | The two-ply planner from an empty board is erratic: median 72% on Tight 5 but 37% on Classic 5, often below greedy, and 11-39 s a board | The Silver bot is **pops then pairs** (3.6): never below greedy, under 2 s, median 75% and 72% |
| Keep a board if the two best runs (restarts) agree within 2% | Two restarts within 2% of each other can both miss the best: a 12-restart batch fell short of the best of 24 in 14 of 96 batches | Par needs **two batches of 12 restarts** whose bests agree within 2%, up to 4 batches (3.6, step 2) |
| Difficulty by tinkerer share: easy 70%+, medium 55-70%, hard under 55% | In the first sample only 2 of 38 Tight 5 boards were easy by that cut; in the W sample 5 of 24 | Labels by **rank thirds within each recipe** (3.6, step 7), so each recipe has as many easy boards as hard |
| Build time 2-10 s per board | Par search 4-9 s (more for a third or fourth batch), bots under 2 s | Agrees |
| Typical Bronze about 300, Silver about 630 on 5x5 | Tight 5: 400 and mostly 700. Classic 5: about 320 and 500-700 | The clamps stay as proposed; the R3 recordings set them |
| The solver line as the ghost before a record exists | Placing the par layout one piece at a time, best piece first, gives 125-467 points (median about 230) after half the pieces, below the greedy line, and reaches 1000 only with the last piece | The ghost is a **pace line** (3.4, `paceAt`) that climbs to the board's own Silver line, labelled "Pace", not a replay of the par layout |
| Entry side W or N | The fixed camera frames rows 1 to size only (`YardView`), so a north Sunseed at row 0 would sit off the top of the screen | **West entries only** in version 1, index 2-4 (3.6, step 1) |

### 2.4 Every board measured

"Batch A / B" is the best rate of restarts 1-12 and 13-24. "Greedy", "Pops+pairs" and "Two-ply" are points with edits in brackets. "More search" means the two batches disagree by more than 2%, so the builder runs a third batch (it is not a rejection). "reject: silver" is the `silver_unreached` filter added after review (3.6, step 4): the Silver bot stays under the 500 floor. Par-spread trimming (3.6, step 6) needs the whole pool and is not shown.

**Tight 5** (tray 5 mirrors, 4 crystals):

| Seed | Entry, rocks | Par | Batch A / B | Agree | Line | Greedy | Pops+pairs | Two-ply | Tinker 1k / 3k | Bronze / Silver | Verdict |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 100001 | W4, 0.11 | 8.272 | 8.272 / 8.242 | yes | 0.38 | 384 (3) | 808 (14) | 790 (12) | 0.59 / 0.59 | 384 / 700 | keep |
| 100002 | W4, 0.12 | 8.040 | 8.040 / 7.860 | **no** | 0.55 | 550 (4) | 594 (6) | 535 (4) | 0.75 / 0.75 | 400 / 594 | more search |
| 100003 | W4, 0.11 | 9.640 | 9.640 / 9.640 | yes | 0.46 | 459 (4) | 748 (17) | 726 (15) | 0.55 / 0.64 | 400 / 700 | keep |
| 100004 | W4, 0.13 | 10.292 | 10.292 / 10.292 | yes | 0.43 | 429 (4) | 744 (21) | 945 (11) | 0.58 / 0.72 | 400 / 700 | keep |
| 100005 | W3, 0.09 | 10.190 | 10.190 / 10.190 | yes | 0.43 | 434 (4) | 742 (20) | 947 (12) | 0.51 / 0.74 | 400 / 700 | keep |
| 100006 | W2, 0.11 | 10.148 | 9.878 / 10.148 | **no** | 0.44 | 436 (4) | 652 (17) | 456 (6) | 0.52 / 0.71 | 400 / 652 | more search |
| 100007 | W2, 0.15 | 8.770 | 8.770 / 8.770 | yes | 0.50 | 504 (4) | 645 (12) | 803 (14) | 0.53 / 0.71 | 400 / 645 | keep |
| 100008 | W4, 0.09 | 10.196 | 10.196 / 10.196 | yes | 0.43 | 434 (4) | 742 (21) | 910 (12) | 0.61 / 0.68 | 400 / 700 | keep |
| 100009 | W3, 0.11 | 10.070 | 9.776 / 10.070 | **no** | 0.44 | 439 (4) | 683 (13) | 514 (8) | 0.60 / 0.68 | 400 / 683 | more search |
| 100010 | W3, 0.15 | 7.624 | 7.624 / 7.410 | **no** | 0.42 | 417 (3) | 642 (8) | 274 (2) | 0.62 / 0.71 | 400 / 642 | more search |
| 100011 | W2, 0.09 | 10.046 | 10.046 / 10.046 | yes | 0.44 | 440 (4) | 744 (21) | 326 (3) | 0.64 / 0.65 | 400 / 700 | keep |
| 100012 | W2, 0.16 | 9.440 | 8.500 / 9.440 | **no** | 0.47 | 468 (4) | 771 (17) | 742 (11) | 0.53 / 0.76 | 400 / 700 | more search |
| 100013 | W4, 0.08 | 10.304 | 10.304 / 10.304 | yes | 0.43 | 429 (4) | 745 (21) | 945 (11) | 0.63 / 0.70 | 400 / 700 | keep |
| 100014 | W3, 0.13 | 8.500 | 8.500 / 8.500 | yes | 0.52 | 520 (4) | 541 (7) | 684 (10) | 0.54 / 0.70 | 400 / 541 | keep |
| 100015 | W2, 0.08 | 9.280 | 8.698 / 9.280 | **no** | 0.48 | 476 (4) | 819 (18) | 754 (11) | 0.55 / 0.70 | 400 / 700 | more search |
| 100016 | W4, 0.16 | 10.130 | 10.130 / 10.130 | yes | 0.44 | 436 (4) | 860 (21) | 652 (9) | 0.66 / 0.67 | 400 / 700 | keep |
| 100017 | W4, 0.15 | 9.944 | 9.944 / 9.944 | yes | 0.44 | 444 (4) | 866 (22) | 687 (9) | 0.71 / 0.76 | 400 / 700 | keep |
| 100018 | W2, 0.14 | 8.980 | 8.980 / 8.980 | yes | 0.49 | 492 (4) | 586 (13) | 835 (15) | 0.54 / 0.74 | 400 / 586 | keep |
| 100019 | W2, 0.14 | 7.038 | 7.038 / 7.038 | yes | 0.63 | 628 (4) | 843 (14) | 658 (6) | 0.84 / 1.00 | 400 / 700 | reject: line, mashing |
| 100020 | W4, 0.16 | 10.268 | 10.268 / 10.268 | yes | 0.43 | 430 (4) | 1000 (24) | 953 (13) | 0.63 / 0.63 | 400 / 700 | keep |
| 100021 | W4, 0.14 | 6.530 | 6.530 / 6.530 | yes | 0.49 | 487 (3) | 1000 (22) | 320 (2) | 0.50 / 0.72 | 400 / 700 | keep |
| 100022 | W4, 0.14 | 9.370 | 9.370 / 9.370 | yes | 0.47 | 472 (4) | 962 (22) | 478 (5) | 0.66 / 0.94 | 400 / 700 | reject: mashing |
| 100023 | W4, 0.09 | 7.590 | 7.590 / 7.590 | yes | 0.42 | 419 (3) | 594 (7) | 582 (5) | 0.72 / 0.72 | 400 / 594 | keep |
| 100024 | W2, 0.15 | 7.860 | 7.860 / 7.860 | yes | 0.55 | 547 (4) | 831 (17) | 720 (15) | 0.78 / 0.87 | 400 / 700 | keep |

**Classic 5** (tray 8 mirrors, 6 crystals):

| Seed | Entry, rocks | Par | Batch A / B | Agree | Line | Greedy | Pops+pairs | Two-ply | Tinker 1k / 3k | Bronze / Silver | Verdict |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 200001 | W3, 0.11 | 17.100 | 17.100 / 17.100 | yes | 0.32 | 319 (5) | 748 (28) | 357 (13) | 0.77 / 0.86 | 319 / 700 | keep |
| 200002 | W4, 0.11 | 16.260 | 16.260 / 14.290 | **no** | 0.26 | 264 (4) | 564 (14) | 196 (3) | 0.56 / 0.66 | 264 / 564 | more search |
| 200003 | W2, 0.10 | 17.202 | 17.202 / 17.202 | yes | 0.18 | 185 (3) | 730 (19) | 121 (2) | 0.57 / 0.76 | 200 / 700 | reject: greedy low |
| 200004 | W2, 0.08 | 17.082 | 17.082 / 17.082 | yes | 0.32 | 319 (5) | 867 (24) | 395 (7) | 0.68 / 0.76 | 319 / 700 | keep |
| 200005 | W3, 0.09 | 15.052 | 14.596 / 15.052 | **no** | 0.36 | 362 (5) | 609 (13) | 286 (4) | 0.64 / 0.77 | 362 / 609 | more search |
| 200006 | W2, 0.13 | 13.794 | 13.794 / 13.794 | yes | 0.40 | 395 (5) | 395 (5) | 312 (4) | 0.46 / 0.69 | 395 / 500 | reject: silver |
| 200007 | W2, 0.14 | 16.442 | 16.442 / 16.442 | yes | 0.33 | 331 (5) | 827 (26) | 908 (29) | 0.52 / 0.72 | 331 / 700 | keep |
| 200008 | W3, 0.11 | 17.604 | 17.532 / 17.604 | yes | 0.31 | 310 (5) | 775 (20) | 244 (4) | 0.77 / 0.80 | 310 / 700 | keep |
| 200009 | W3, 0.15 | 14.806 | 14.806 / 14.806 | yes | 0.37 | 368 (5) | 925 (19) | 452 (14) | 0.81 / 0.86 | 368 / 700 | keep |
| 200010 | W2, 0.09 | 17.280 | 17.280 / 17.220 | yes | 0.25 | 249 (4) | 719 (19) | 204 (11) | 0.53 / 0.68 | 249 / 700 | keep |
| 200011 | W2, 0.15 | 12.108 | 12.108 / 12.108 | yes | 0.45 | 450 (5) | 453 (7) | 355 (4) | 0.45 / 0.45 | 400 / 500 | reject: silver |
| 200012 | W2, 0.10 | 16.874 | 16.874 / 16.874 | yes | 0.32 | 323 (5) | 622 (20) | 400 (7) | 0.64 / 0.80 | 323 / 622 | keep |
| 200013 | W2, 0.09 | 14.020 | 14.020 / 14.020 | yes | 0.23 | 227 (3) | 809 (17) | 231 (11) | 0.54 / 0.78 | 227 / 700 | keep |
| 200014 | W4, 0.10 | 15.938 | 15.938 / 15.938 | yes | 0.34 | 342 (5) | 837 (27) | 270 (4) | 0.62 / 0.83 | 342 / 700 | keep |
| 200015 | W2, 0.11 | 18.234 | 18.234 / 17.838 | **no** | 0.30 | 299 (5) | 601 (23) | 370 (7) | 0.72 / 0.74 | 299 / 601 | more search |
| 200016 | W3, 0.16 | 12.670 | 12.670 / 12.670 | yes | 0.25 | 251 (3) | 442 (9) | 673 (17) | 0.56 / 0.79 | 251 / 500 | reject: silver |
| 200017 | W4, 0.08 | 13.770 | 13.770 / 13.770 | yes | 0.40 | 396 (5) | 792 (23) | 956 (24) | 0.73 / 0.84 | 396 / 700 | keep |
| 200018 | W4, 0.16 | 14.830 | 14.830 / 14.830 | yes | 0.37 | 367 (5) | 556 (13) | 884 (16) | 0.63 / 0.84 | 367 / 556 | keep |
| 200019 | W4, 0.16 | 13.236 | 13.236 / 13.236 | yes | 0.41 | 412 (5) | 521 (9) | 642 (16) | 0.64 / 0.76 | 400 / 521 | keep |
| 200020 | W3, 0.13 | 18.348 | 18.348 / 18.348 | yes | 0.30 | 297 (5) | 777 (23) | 365 (14) | 0.66 / 0.72 | 297 / 700 | keep |
| 200021 | W2, 0.09 | 17.274 | 16.658 / 17.274 | **no** | 0.25 | 249 (4) | 547 (14) | 184 (3) | 0.51 / 0.67 | 249 / 547 | more search |
| 200022 | W3, 0.10 | 14.664 | 14.664 / 14.572 | yes | 0.37 | 372 (5) | 968 (23) | 607 (14) | 0.63 / 0.76 | 372 / 700 | keep |
| 200023 | W2, 0.10 | 17.280 | 17.280 / 17.280 | yes | 0.32 | 315 (5) | 521 (17) | 391 (7) | 0.65 / 0.77 | 315 / 521 | keep |
| 200024 | W3, 0.16 | 16.004 | 16.004 / 16.004 | yes | 0.34 | 341 (5) | 553 (12) | 512 (15) | 0.65 / 0.79 | 341 / 553 | keep |

### 2.5 The first sample (west and north entries)

Before I saw the camera problem I measured 76 boards with a west or north entry chosen by the seed: Tight 5 seeds 102-139 (38 boards) and Classic 5 seeds 201-208 and 210-239 (38 boards). Same trays, same solver settings. The picture is the same: par 7.42-10.38 (Tight) and 9.59-17.99 (Classic); greedy equals the straight line on every board, 352-507 points on Tight and 187-538 on Classic; two batches agree within 2% on 36 of 38 and 31 of 38; the par layout re-traced through `Game.dispatch` equals par on all 76. The two-ply planner from empty, on 8 boards of each, gave 325-851 (Tight) and 178-988 (Classic) and sometimes ended below greedy. "Pops then pairs" (run on Tight 110-139 and Classic 210-239) stayed at the greedy line on only one of 60 boards (Tight seed 123); in the W sample it did so once in 48 (Classic seed 200006).

## 3. Shared parts of the Round Toy

One round per player, on demand, on the player's own plot. **Amended by D59:** the round history (played boards, medal counts, personal bests, the day's paid-round count) is saved in the profile, and a finished round pays Glow into the yard (build/pass2/spec.md 3.2). No records, no Daily Board, no league (R4 and later). The server owns every session, as in the yard.

### 3.1 Modules

| Module | Kind | New or changed | Chunk |
|---|---|---|---|
| `Shared/Config/Balance` | data | gains `Balance.round` (3.2) | R0 |
| `Shared/Logic/YardGen` | pure | gains `BoardSpec`, `boardSpec`, `board` (3.3) | R0 |
| `Shared/Logic/Game` | pure | gains the optional `Data.board` field (3.3) | R0 |
| `Shared/Logic/Round` | pure, new | the round: synthetic save, refusals, best rate, points, medals, pace line, the bot step, hint (3.4) | R0; `hint` in R2 |
| `Shared/Config/BoardPool` | data, new, generated | the public pool (3.5) | R0 |
| `Server/Data/BoardAnswers` | data, new, generated, server only | par layouts and bot results (3.5) | R0 |
| `tools/lab/boards.luau` | Lune tool, new | builds both files (3.6) | R0 |
| `Shared/Logic/HudModel` | pure | gains `round`, `playVisible`, `medalOf` (3.9) | R1 |
| `Server/Services/YardService` | glue | per-player mode, park and unpark, `now`, the Act route, Mode and BoardId on open and close (3.7) | R1 |
| `Server/Services/RoundService` | glue, new | start, clock, act, end, results, home (3.8) | R1; `next` and hints in R2 |
| `Client/Controllers/RoundController` | glue, new | the `Round` remote and the round state keys on the client (3.9) | R1 |
| `Client/Controllers/BuildController` | glue | round-mode tap rule (3.9) | R1 |
| `Client/UI/Hud` | glue | Play button; round HUD (3.9) | R1 |
| `Client/UI/ResultsPanel` | glue, new | the results panel (3.9) | R1; Next and reveal in R2 |
| `Client/Controllers/YardRenderer` | glue | `ghost` for the hint steps and the Keeper's line (3.9) | R2 |
| `Shared/Logic/Deal` | pure, new | which board comes next (R2) | R2 |
| `Shared/Logic/Recording`, `Server/Services/Recorder` | pure, glue, new | the round recorder (R3) | R3 |
| `Shared/Net/RemoteNames` | data | gains `Round` (3.10) | R1 |
| `Client/Main.client`, `Server/Main.server` | boot | 3.12 | R0 to R3 |
| `Client/UI/Theme` | glue | gains one colour per medal (D52: all UI colours go through Theme) | R1 |
| **Not touched:** `Accrual`, `Costs`, `BeamSim`, `Layout`, `Blueprint`, `YardBlueprint`, `BlueprintBuilder`, `YardView`, `PlotGrid`, `GlowClock`, `ToyWorld`, `StateService`, `StateController`, `SessionController`, `Net`, `Kit`, every Stage 2 module | | | |

`SessionController` needs no change: its mirror is `Game.open` on a copy of `data`, and `Game.open` reads the board from `data` (3.3). The R1 dry run must show this.

### 3.2 `Balance.round` (config keys)

All guesses unless marked. The R3 recordings and the gate set them.

```lua
Balance.round = {
	countdown = 3,                  -- seconds of 3-2-1 before edits open
	recipes = {
		tight5 = { n = 5, tray = { m = 5, c1 = 4 }, length = 120 },     -- trays: proposal; lengths: guess
		classic5 = { n = 5, tray = { m = 8, c1 = 6 }, length = 150 },
	},
	order = { "tight5", "classic5" },   -- unlock order (R2)
	bronzeMin = 200, bronzeMax = 400,   -- Bronze = clamp(greedy points)
	silverMin = 500, silverMax = 700,   -- Silver = clamp(pops-then-pairs points)
	gold = 850, sun = 1000,
	scaleMax = 1100,                    -- top of the score bar
	goldTimer = 15,                     -- the timer turns gold in the last 15 s
	paceShare = 0.8,                    -- the pace line reaches the board's Silver line at 80% of the round
	playAfterGlow = 40,                 -- the Play button appears at this lifetime Glow (about 35 s after the first mirror)
	stallSeconds = 10,                  -- guided round: a hint shows after 10 s without a gain or a hint (R2)
	unlockClassic = 2,                  -- rounds with a medal needed for Classic 5 (R2)
	firstEasy = 2,                      -- the first rounds are easy Tight 5 boards (R2)
	mix = { easy = 0.4, medium = 0.4, hard = 0.2 },   -- (R2)
}
```

`tools/lab/boards.luau` reads its filter values from the same table, under `Balance.round.pool` (3.6, which also gives its keys), so the game and the builder cannot disagree. `Pacing` is not affected: no price or yard number changes.

### 3.3 The board's terrain: the smallest change to `Game`

Today `Game` gets terrain only from `data.yardSeed` (`terrainOf`: 0 is the starter yard, anything else `YardGen.generate(yardSeed)` with default options). A board needs its own options. The smallest change that keeps every existing path working, the client's mirror included, is to let the data carry the board:

```lua
-- Shared/Logic/YardGen (additions)
export type BoardSpec = { seed: number, rockDensity: number, entrySide: string, entryIndex: number }
YardGen.boardSpec(value: any): BoardSpec?
	-- a clean copy when value is a table with: seed an integer 1..2147483646; rockDensity finite, 0..0.3;
	-- entrySide "W" or "N"; entryIndex an integer 1..Balance.START_YARD. Otherwise nil.
YardGen.board(spec: BoardSpec): Terrain
	-- YardGen.generate(spec.seed, { rockDensity, entrySide, entryIndex }), cached by the key
	-- "<seed>|<rockDensity>|<entrySide>|<entryIndex>" (at most 64 entries, cleared when full; callers never change a Terrain)

-- Shared/Logic/Game (changes)
export type Data = { ...as today..., board: YardGen.BoardSpec? }   -- set only by Round.newData; never saved
-- terrainOf(data): if data.board ~= nil then YardGen.board(data.board), else as today
-- Game.open: data.board = YardGen.boardSpec(data.board); if it is not nil, data.yardSeed = data.board.seed. Then as today.
-- Game.sunrise: data.board = nil (one line; rounds refuse sunrise anyway)
```

Nothing else in `Game` changes. The cache matters: the client rebuilds its mirror on every `data`, and one generation takes 3-6 ms under Lune on the build machine (2.2); on a phone it is **unconfirmed**.

Why not `Game.open(data, terrain?)`: every caller that opens data (the client mirror, `HudModel` users, the R3 replay) would then have to learn which board is current. With the board inside `data`, they cannot get it wrong.

**Specs** (added to `Game.spec` and `YardGen.spec`; the 54 existing `Game` cases stay unchanged): `Game.open` with a valid `board` uses that terrain and sets `yardSeed` to its seed; a junk `board` (wrong types, NaN, side "E", index 9) becomes nil and the terrain falls back to `yardSeed`; `YardGen.board` returns the same table twice for the same spec and equals `YardGen.generate` with those options; a fuzz run of 200 random round actions on a board session keeps `Game.check` nil after each; `Game.sunrise` clears `board`.

### 3.4 `Shared/Logic/Round` (pure)

```lua
--!strict
local BoardPool = require("../Config/BoardPool")   -- for the Board type only
export type Board = BoardPool.Board
export type Medal = "none" | "bronze" | "silver" | "gold" | "sun"
export type Phase = "countdown" | "live" | "over"
export type Recipe = { id: string, n: number, tray: { [string]: number }, length: number }
export type Gain = { t: number, points: number }          -- t: seconds after startsAt
export type Edit = {                                      -- exactly a Game action, so it can be sent as one
	type: "place" | "flip" | "pickup" | "move", code: string?, x: number, y: number, o: number?, toX: number?, toY: number?,
}
export type Hint = { steps: { Edit } }                    -- R2: one step, or the two steps of a pair

export type Round = {
	board: Board, recipe: Recipe, session: Game.Session,
	openedAt: number, startsAt: number, endsAt: number,  -- server time in seconds (Workspace:GetServerTimeNow())
	endedAt: number?, endedBy: ("time" | "done")?,
	bestRate: number, bestAt: number?, bestLayout: string, -- bestAt: seconds after startsAt when bestRate was first reached
	climb: { Gain },                                       -- one entry per raise of the best (R3 recorder, R5 ghost)
	edits: number, refused: number,
	guided: boolean,                                       -- R2
	hint: Hint?, stallFrom: number, hints: number,         -- R2: the shown hint; when the stall clock started; hints shown
}
export type Result = {
	board: number, recipe: string, points: number, medal: Medal,
	bestRate: number, bestAt: number?, bestLayout: string, layout: string,
	edits: number, refused: number, endedBy: "time" | "done",
	startsAt: number, endedAt: number, guided: boolean,
}
export type View = {         -- the `round` state key
	board: number, recipe: string, startsAt: number, endsAt: number,
	best: number, bestAt: number?, guided: boolean, hint: Hint?,
}
export type ResultView = {   -- the `result` state key
	board: number, recipe: string, points: number, medal: Medal, bestAt: number?,
	edits: number, endedBy: "time" | "done",
	answer: string?,          -- R2: the par layout, only after the round is over
	nextRecipe: string?, unlocked: { string }?,   -- R2
}

Round.Reason = { notStarted = "round_not_started", over = "round_over", locked = "round_locked" }
Round.ALLOWED = { place = true, move = true, flip = true, pickup = true }   -- place only with `code`

Round.recipe(id: string): Recipe?                  -- from Balance.round.recipes
Round.terrain(board: Board): YardGen.Terrain       -- YardGen.board of the board's spec
Round.newData(board: Board, now: number): Game.Data
	-- Game.newData(0, now), then: layout = "", bag = a copy of the recipe's tray, yardSize = recipe.n,
	-- yardSeed = board.seed, board = { seed, rockDensity, entrySide, entryIndex } of the board. glow stays 0.
Round.open(board: Board, now: number, guided: boolean?): Round
	-- session = Game.open(Round.newData(board, now)); startsAt = now + Balance.round.countdown;
	-- endsAt = startsAt + recipe.length; bestRate 0; bestLayout ""; stallFrom = startsAt; hints 0
Round.phase(round: Round, now: number): Phase      -- "over" if endedAt or now >= endsAt; "countdown" if now < startsAt
Round.act(round: Round, action: any, now: number): Game.Outcome
Round.finish(round: Round, now: number, by: "time" | "done")   -- once: endedAt = math.min(now, endsAt)
Round.pointsOf(board: Board, rate: number): number             -- math.floor(1000 * rate / board.par + 0.5); 0 if par <= 0
Round.points(round: Round): number                              -- pointsOf(board, bestRate)
Round.lines(board: Board): { bronze: number, silver: number, gold: number, sun: number }
Round.medalOf(board: Board, points: number): Medal             -- sun if >= sun, gold, silver, bronze, else none
Round.paceAt(round: Round, now: number): number
	-- the pace line: math.floor(board.silver * clamp((now - startsAt) / (paceShare * length), 0, 1) + 0.5)
Round.result(round: Round): Result                              -- valid after finish
Round.view(round: Round): View                                  -- never holds a layout (hint aside, R2)
Round.edits(terrain: YardGen.Terrain, n: number, pieces: Layout.Pieces, bag: { [string]: number }): { Edit }
	-- every legal round edit, in the fixed order of 3.6 step 4. R0: boards.luau uses it.
Round.step(terrain, n, pieces, bag, best: number, pairs: boolean, pause: (() -> ())?): ({ Edit }?, number)
	-- one step of the bots (3.6 step 4): the first single edit with the highest rate above best + 1e-9;
	-- if none and `pairs`, the first highest pair. Returns the edits (nil if none) and the new rate.
	-- Calls `pause` (when given) after every 1,000 traces. R0: boards.luau builds greedy and the Silver bot on it.
Round.hint(round: Round, pause: (() -> ())?): Hint?             -- R2, below
Round.afterEdit(round: Round, action: any, now: number)         -- R2: the hint clearing rule, below; called by Round.act on ok
```

**`Round.act`, first match wins:**

| Condition | Result |
|---|---|
| `now` is not a finite number | `bad_request` |
| `endedAt` is set, or `now >= endsAt` | `round_over` |
| `now < startsAt` | `round_not_started` |
| `action` is not a table | `bad_request` |
| `action.type` not in `Round.ALLOWED`, or `type == "place"` without `code` | `round_locked` (so a buy, buy-and-place, upgrade, expand, sunrise or clear never reaches `Game`) |
| otherwise | `Game.dispatch(session, action, now)`. No `Game.settle`: the synthetic save never earns |

On `ok`: `edits += 1`; if `session.yardRate > bestRate + 1e-9` then `bestRate`, `bestAt = now - startsAt`, `bestLayout = data.layout`, `stallFrom = now`, and a `climb` entry; then `Round.afterEdit` (R2; in R0 and R1 it does nothing). On a refusal: `refused += 1`. The rate only changes on an accepted edit, so tracking it there is exact: this is "the highest rate the board reached at any moment". A later worse edit never lowers the score.

**`Round.hint` (R2): the next step of the Silver bot from where the player is.** `Round.step(terrain, 5, session pieces, session bag, bestRate, true, pause)`. If it returns edits, the hint is `{ steps = edits }`: one edit that raises the best, or the two edits of the first highest pair. Otherwise nil. It uses no answer, so it needs no `BoardAnswers`, and by construction following it raises the score. **D59 (pass 2):** `Round.hint` searches single edits only, of type `place`, `flip` or `pickup` (moves have no gesture yet), from `Round.edits` in its order, and returns the first with the highest rate above `bestRate + 1e-9`. Pairs come back in pass 3. `Round.step` is unchanged.

Why not the par layout: a review ran the first rule (place the answer piece that gives the highest rate) on all 48 measured boards, starting from the straight line, which is where a player stalls. The hinted piece added 0 points and lit no crossing on 48 of 48. I then followed the bot step from the straight line on the same boards (scratch script, the edit order of 3.6): it raised the score at every step, lit a first crossing on 18 of 24 Tight 5 boards (16 within 8 steps; steps 4 to 11) and ended at the Silver bot's points (2.4). One step takes 48-184 ms on Tight 5 and up to 252 ms on Classic 5 under Lune on the build machine (8,000-25,000 traces for a pair search); on a Roblox server it is **unconfirmed**, hence `pause`.

**The hint clearing rule (`Round.afterEdit`, R2), for a guided round with a hint shown:** if the accepted edit equals the hint's first step (same `type`, `code`, `x`, `y`, `o`, `toX`, `toY`) and a second step exists, the hint becomes that second step. Otherwise the hint is cleared and `stallFrom = now`. So a hint never stays on screen after the player has done something else, and a followed hint always ends with a gain (which restarts the stall clock too).

**Specs (`Round.spec`):** tray limits (a 6th mirror on Tight 5 is `none_in_bag`); every refusal row above; the countdown and end edges (`startsAt - 0.001` refused, `startsAt` accepted, `endsAt - 0.001` accepted, `endsAt` refused); best-reached (place par, flip a mirror: points stay 1000); `bestAt` is the first time; `finish` twice changes nothing; `Done` during the countdown gives 0 points and `endedBy = "done"`; medals at each line and one point under it; points above 1000 give `sun`; the pace line at 0, half and full (full equals `board.silver`); `Round.step` on the six self-test boards from an empty board equals the greedy path of the self-test (R0); `view` holds no string that matches `[mcpl]%d?@%d+,%d+`; a fuzz run of 300 random actions per board on 5 boards with `Game.check` nil after each and `points` never falling.

### 3.5 `BoardPool` and `BoardAnswers`

The project maps `src/shared` to `ReplicatedStorage.Shared`, which every client can read, and `src/server` to `ServerScriptService.Server`, which Roblox does not send to clients. So the pool is split:

| File | In the place | Holds |
|---|---|---|
| `src/shared/Config/BoardPool.luau` | `ReplicatedStorage.Shared.Config.BoardPool` (clients can read it) | id, recipe, seed, the three generator options, par (a number), Bronze and Silver lines in points, difficulty, `guide` |
| `src/server/Data/BoardAnswers.luau` | `ServerScriptService.Server.Data.BoardAnswers` (a new Folder `Data`; nothing in `default.project.json` changes, Rojo maps the folder) | par layout, search facts, bot results |

Par is public on purpose: the client needs it to turn its own rate into points for the score bar. Par is a number; the layout that reaches it stays on the server.

```lua
-- src/shared/Config/BoardPool.luau, GENERATED by tools/lab/boards.luau. Never edited by hand.
export type Difficulty = "easy" | "medium" | "hard"
export type Board = {
	id: number,             -- tight5: 1001.., classic5: 2001.. (display "#1023")
	recipe: string,         -- "tight5" | "classic5"
	seed: number,           -- 100000 + candidate (tight5), 200000 + candidate (classic5)
	rockDensity: number, entrySide: string, entryIndex: number,
	par: number,            -- written with %.17g, so it reads back bit for bit
	bronze: number, silver: number,
	difficulty: Difficulty,
	guide: boolean,         -- the Silver bot, from greedy's end, lights a crossing within pool.guideSteps steps (3.6); R2 deals the guided round from these
}
local BoardPool = {}
BoardPool.VERSION = 1
BoardPool.BUILT = { tool = "boards.luau v1", candidates = { tight5 = 0, classic5 = 0 } }   -- filled by the tool
BoardPool.boards = { --[[ one line per board, in id order ]] } :: { Board }
function BoardPool.byId(id: number): Board?
function BoardPool.byRecipe(recipe: string): { Board }        -- id order
return BoardPool

-- src/server/Data/BoardAnswers.luau, GENERATED. Required only by RoundService and the Route A tasks.
export type Answer = {
	id: number, par: number, layout: string,       -- layout as Layout text
	batches: number, near: number,                 -- restart batches run; restarts within 2% of par
	greedy: number, greedyEdits: number,           -- points
	planner: number, plannerEdits: number,         -- pops then pairs, points
	line: number, tinker1k: number, tinker3k: number, crossLit: number,
	crossStep: number?,                            -- Silver bot steps from greedy's end to its first crossing; nil if none
}
BoardAnswers.byId: { [number]: Answer }
```

Size at 60 + 60 boards: about 20 KB public and 25 KB secret (about 170 and 200 bytes a line). Rules the R0 specs enforce: ids and seeds are unique; no seed is 0; every option is in range; `bronze < silver < gold`; every board has an answer and every answer a board; `BoardPool` holds no string that matches a layout; nothing under `src/shared` or `src/client` names `BoardAnswers`, except the search string in `Main.client` (1.1).

**Spec placement.** `tests/specs/BoardAnswers.spec.luau` requires `../../src/server/Data/BoardAnswers`. For the in-engine spec run, `specs.project.json` gains `src/server/Data` next to `src/server/Logic`, so the same relative require resolves there.

**The spec place carries the answers.** `specs.project.json` puts everything under `ReplicatedStorage.Repo`, which clients can read. So from R0 on, the spec place must never be where a player can join. R0 changes `tools/cloud/specs.sh` to refuse `--publish-over-dev` (exit with a usage error that says why) when `src/server/Data` exists. The default mode (a saved, unpublished version) and the second-place mode stay; the second place must not be open to the public.

### 3.6 `tools/lab/boards.luau` (offline pool builder)

```
lune run tools/lab/boards.luau [--recipe tight5|classic5|all] [--count 60] [--candidates 100]
                               [--from <i> --to <j> --part <file.json>] [--merge <part> ...] [--selftest] [--check]
```
- Default: build both recipes and write `src/shared/Config/BoardPool.luau` and `src/server/Data/BoardAnswers.luau`.
- `--from/--to/--part`: build only candidates i..j of one recipe into a JSON part, so several Lune processes can share the work. `--merge` writes the two files from parts. The output does not depend on how the work was split.
- `--check`: re-trace every stored layout and compare with par; exit 1 on any difference. `tools/verify.sh` does not run it (the spec does the same check).
- `--selftest`: builds the six candidates of the table below and compares (section 4, R0).
- **Determinism:** the same arguments give byte-identical files. No clock, no `math.random`, no table iteration order in any output or decision (keys are sorted first).

**Per candidate i of a recipe, in this order:**

1. **Terrain.** `seed = 100000 + i` (tight5) or `200000 + i` (classic5). `rng = Rng.new(seed):fork("board")`. Draw, in this order: `rng:chance(0.5)` (reserved for the entry side, fixed to `"W"` in version 1, so allowing north later does not reshuffle the other options), `entryIndex = rng:nextInt(2, 4)`, `rockDensity = 0.08 + 0.01 * rng:nextInt(0, 8)`. Terrain: `YardGen.board({ seed, rockDensity, entrySide = "W", entryIndex })`.
2. **Par.** Restart k is `Solver.anneal(problem, { restarts = 1, seed = seed * 100 + k })` with the default 40,000 iterations, `problem = { n = 5, terrain, inventory = tray }`. Run batches of 12 restarts (k = 1-12, 13-24, 25-36, 37-48). After the second batch and each one after it: par is the best rate of all restarts; accept when the two highest batch bests differ by at most `pool.agree` (2%). After 4 batches without agreement: reject `par_unsure`. (Measured: 2 batches agree on 18 of 24 Tight 5 and 20 of 24 Classic 5 boards; how many more pass with 3 or 4 batches is not measured.)
3. **Cheap filters.** Line share = `Solver.straightLine(problem).rate / par`; reject `line` if at least `pool.lineMax` (0.55). Tinker shares: the median of 5 runs `Solver.climb(problem, tries, seed * 10 + j)`, j = 1-5, at 1,000 and at 3,000 tries; reject `mashing` if the 3,000 median is at least `pool.mashMax` (0.90).
4. **Bots.** Both bots are built on `Round.step` (3.4), so the guided hint in the game and the Silver line come from the same code. A state is the placed pieces and the bag. Its edits (`Round.edits`) are listed in this order: for code `"c1"`, then `"m"`, for each empty free tile in key order, place it (mirrors with `o = 0`, then `o = 1`); then for each placed piece in key order: flip (mirrors only), pick up, then move to each empty free tile in key order. Rates come from `BeamSim.trace(Layout.toGrid(5, terrain, pieces))`.
   - **Greedy:** take the first edit with the highest rate, if it beats the current rate by more than 1e-9. Stop when none does. Plateau = the final rate.
   - **Pops then pairs (the Silver bot):** start from greedy's final state. Each step: if a single edit beats the best rate reached by more than 1e-9, take the first highest one. Otherwise take the first pair (e1 from this state, e2 from the state after e1) whose result beats the best by more than 1e-9 and is highest. Stop when neither exists or after 200 edits. Plateau = the best rate reached.
   - Reject `greedy_low` if greedy points are under `bronzeMin` (200): following the pops must earn Bronze.
   - Reject `silver_unreached` if pops-then-pairs points are under `silverMin` (500): the Silver line must be reachable by the planned route, not only by a teardown. Measured: 0 of 24 Tight 5 and 3 of 24 Classic 5 boards (2.2).
   - **Guide.** `crossStep` = the first step of the Silver bot (counting a pair as one step) after which `crossLit >= 1`; nil if none. `guide = crossStep ~= nil and crossStep <= pool.guideSteps` (8). Measured on Tight 5: 16 of 24 boards (2.4 data; crossings at steps 4-11).
5. **Lines.** `bronze = clamp(greedy points, bronzeMin, bronzeMax)`, `silver = clamp(pops-then-pairs points, silverMin, silverMax)`.
6. **Par spread.** After all candidates of the recipe: drop those whose par is below the 10th or above the 90th percentile of the surviving pars (reason `par_spread`).
7. **Difficulty.** Among the survivors, sort by the 1,000-try tinker median (ties: lower id first). The top third is `easy`, the middle third `medium`, the bottom third `hard` (third = floor(count / 3); the remainder joins `medium`).
8. **Keep** the first `--count` survivors in candidate order; ids are 1000 + rank (tight5) and 2000 + rank (classic5). The tool prints one line per candidate (seed, verdict, par, batches, line, greedy, planner, tinker) and the reject counts per reason.

**Expected yield and time.** From section 2: about 1 in 15 boards rejected by the cheap filters and the greedy rule (Classic 5 about 1 in 6 with `silver_unreached`), 20% by the par spread, a few by `par_unsure`. So about 90 candidates give 60 Tight 5 boards and about 100-110 give 60 Classic 5 boards; the default is 120 per recipe. If a recipe still ends under `--count`, the tool exits 1 and says how many it got; the builder reruns with more `--candidates` (the first candidates do not change). About 5-11 s per candidate on one core, so both recipes take about 20-45 minutes on one core, less with `--part`.

**`Balance.round.pool`** (guesses where not measured): `{ candidates = 120, count = 60, agree = 0.02, batch = 12, maxBatches = 4, iterations = 40000, lineMax = 0.55, mashMax = 0.90, spread = 0.10, guideSteps = 8 }`.

Note on the par spread: it uses the percentiles of the pars that survive steps 2-4, so adding the `silver_unreached` filter can move which boards the spread drops. The self-test (R0) stops before the spread, so its pinned values do not depend on it.

### 3.7 `YardService` changes

The core stays Player-free. A slot keeps its yard session for life; a round is parked beside it.

```lua
export type Slot = { ...as today..., round: Round.Round?, parkedAt: number?, results: { Round.Result } }

YardService.slot(player: Player): Slot?                         -- new accessor, for RoundService
YardService.synced(slot: Slot): Game.Session                    -- the round's session while a round is parked, else the yard's
YardService.park(slot: Slot, round: Round.Round, nowUnix: number)
	-- Game.settle(slot.session, nowUnix); slot.round = round; slot.parkedAt = nowUnix; refreshPlot(slot)
YardService.swap(slot: Slot, round: Round.Round)               -- R2 Next: replaces slot.round, keeps parkedAt; refreshPlot
YardService.unpark(slot: Slot, nowUnix: number): Game.Away
	-- Game.collectAway(slot.session, nowUnix) (rate x time away, capped by the Lantern's 8 hours as today);
	-- slot.round = nil; slot.parkedAt = nil; refreshPlot(slot)
YardService.refreshPlot(slot: Slot)
	-- matchBase(slot) and the attributes from the synced session, plus Mode and BoardId (3.10)
YardService.now(): number
	-- runs catchUp and returns the whole second it settles at (os.time() before start). The ONLY source of
	-- nowUnix for park and unpark in the live game (3.8). See below.
YardService.setRoundRoute(route: ((player: Player, slot: Slot, action: any, now: number) -> Game.Outcome)?)
YardService.logField(value: any): string                        -- made public, unchanged
```

| Change | |
|---|---|
| `matchBase(slot)` | takes the slot, not the session; rebuilds the Base when `YardSize`, `YardSeed` or `BoardId` differs from the synced session's size and seed and from `slot.round and slot.round.board.id or 0` (`Game.Data` has no board id) |
| The `Act` handler | after the shape check: if `slot.round ~= nil` and a route is set, returns `route(player, slot, action, Workspace:GetServerTimeNow())`. No yard `ACT` line then; the route writes the `ROUND` line and publishes |
| `tick(slot, now)` | does nothing and returns false while a round is parked (the yard is paid at unpark) |
| `second(now)` | skips slots with a parked round: no settle, no `glow` |
| `publish(player)` | `data` is `synced(slot).data`; `glow` is sent only when no round is parked |
| `open` | `results = {}`; ends with `refreshPlot(slot)`, so `Mode` is `"home"` and `BoardId` 0 from the first moment |
| `close` | drops a parked round with the slot. **D59:** before `close`, the player layer's `YardService.finalize` lets RoundService end a touched live round as Done (recorded and paid) and bring an ended round home; an untouched live round is still dropped. The core `close` is unchanged, so ROUND-1 step 10 holds. After `ToyWorld.free` it writes `Mode = "home"` and `BoardId = 0`, so a player who leaves mid-round leaves no round attributes on the plot. `ToyWorld` itself is not touched |

"One synced session at a time": the client's `data` key always holds exactly one session's data, the round's or the yard's.

**Why `YardService.now`.** Every live settle of the yard happens at the whole second the loop last ran for (`catchUp`), because `publishGlow` stamps each sample with that second (`secondAt`). A settle at a later `os.time()` stamped with the older `secondAt` makes the client's Glow counter jump, then step back at the next second: the chunk 3 review bug. `catchUp` is local, so park and unpark cannot call it. `now()` exposes it. The Route A tasks still pass fixed `nowUnix` values (there is no loop in a task).

### 3.8 `RoundService` (server, new: `src/server/Services/RoundService.luau`)

```lua
-- the core: what a task calls. `now` is server time (RoundService.clock() in the live game), `nowUnix` whole seconds (YardService.now())
RoundService.pick(slot: YardService.Slot): (BoardPool.Board, boolean)    -- board and guided
	-- R1: the Tight 5 board after the last one this slot played, in id order (the first one at first), guided false.
	-- R2: Deal.next(slot.results, Deal.key(slot.session.data.playerSeed, slot.openedAt), wanted recipe)
RoundService.begin(slot, board: BoardPool.Board, now: number, nowUnix: number, guided: boolean?): Round.Round
	-- refuses (error) if a round is parked; Round.open, then YardService.park; fires onStarted
RoundService.next(slot, board: BoardPool.Board, now: number, guided: boolean?): Round.Round
	-- R2; needs an ended round; YardService.swap; fires onStarted (so a recording gets a "play" entry for it)
RoundService.act(slot, action: any, now: number): Game.Outcome
	-- "not_in_round" when nothing is parked; else Round.act, then YardService.refreshPlot on ok; fires onActed (refusals too)
RoundService.tick(slot, now: number): boolean          -- ends a live round at endsAt ("time"); true when this call ended it; fires onEnded
RoundService.done(slot, now: number): Game.Outcome     -- ok, or "not_in_round" / "round_over"; fires onEnded on ok
RoundService.home(slot, now: number, nowUnix: number): Game.Away?
	-- finishes a live round as "done" first (onEnded); YardService.unpark; fires onHome; nil when nothing is parked
RoundService.hintDue(slot, now: number): boolean        -- R2: a guided live round, no hint shown, now - stallFrom >= stallSeconds
RoundService.showHint(slot, hint: Round.Hint?, now: number)
	-- R2: hint given: round.hint = hint, hints += 1, `hint` line, fires onHinted. nil: stallFrom = now (try again later)
RoundService.clock(): number
	-- the round's `now` in the live game: t = Workspace:GetServerTimeNow(); s = math.floor(t);
	-- ms = math.floor((t - s) * 1000); returns s + ms / 1000. Whole milliseconds, so a recording can store s and ms
	-- as integers and a replay rebuilds the same number bit for bit (R3). Tasks pass fixed values instead.
RoundService.view(slot, now: number): Round.View?
RoundService.resultView(slot): Round.ResultView?        -- nil until the parked round is over
RoundService.startLine, actLine, endLine, homeLine     -- the log lines of 3.11, as strings

-- the player layer
RoundService.init()
RoundService.start()   -- the Round remote, YardService.setRoundRoute, a Heartbeat that calls tick for every player's live round
-- signals, fired by the CORE functions above (so a task that calls the core sees them too), all keyed by slot:
RoundService.onStarted: Signal<Slot, Round.Round, number>                 -- (slot, round, now)
RoundService.onActed:   Signal<Slot, any, Game.Outcome, number>           -- (slot, action, outcome, now)
RoundService.onEnded:   Signal<Slot, Round.Result>
RoundService.onHome:    Signal<Slot, Game.Away, number>                   -- (slot, away, now)
RoundService.onHinted:  Signal<Slot, Round.Hint, number>                  -- R2: (slot, hint, now) when a hint is shown
```

**The `Round` remote** (function, client to server, `(command: any) -> Game.Outcome`, 2 a second, bursts of 4):

| Command | When | Server does | State written |
|---|---|---|---|
| `"play"` | no round parked | `pick`, `begin` with `now = RoundService.clock()` and `nowUnix = YardService.now()`; `START` line | `mode = "round"`, `round`, `data`; `result` removed |
| `"done"` | a live round | `done`; `END` line | `round`, `result` |
| `"home"` | a round parked (live or over) | `home` with `RoundService.clock()` and `YardService.now()`; `END` line if it was live; `HOME` line | `mode = "home"`, `round` and `result` removed, `data`, `glow` |
| `"next"` (R2) | an ended round | `pick` (with an optional recipe, see R2), `next`; `START` line | as `"play"` |

Anything else is `bad_request`. A command in the wrong state is refused with `busy`, `not_in_round` or `not_over`.

**The route for `Act` in round mode:** `RoundService.act` with `RoundService.clock()` (the route ignores the `now` YardService passes), then one `ROUND event=act` line, then `data` (and `round` when the best rose or the hint changed). The `Act` limit stays 10 a second, bursts of 20.

**The clock.** On every Heartbeat, for each player with a live round: `tick(slot, RoundService.clock())`. When it ends the round: `END` line, then `round` and `result`. Edits are refused from `endsAt` on by `Round.act` itself, so the end is exact even if the Heartbeat comes one frame late.

**Hints (R2).** In the same Heartbeat, for each slot where `hintDue(slot, now)` is true and no hint search is running for it: `task.spawn` a search that calls `Round.hint(round, pause)` with `pause = function() task.wait() end`, so a long pair search is spread over frames. When it returns: if the round is still live and `round.edits` has not changed since the search began, `showHint(slot, hint, RoundService.clock())`, and `round` is sent when a hint was given; if the round changed, `showHint(slot, nil, ...)` (the next try is `stallSeconds` later). The clearing rule is `Round.afterEdit` (3.4). The view's `hint` is `round.hint`. **D59:** the first hint is due at GO (`hints == 0` and `stallFrom == startsAt`), and later hints after `stallSeconds` without a gain or a hint, at most `Balance.round.hintMax` (8) per round. The search is synchronous; it costs at most 0.6 ms in Lune on the 44 guide boards.

### 3.9 Client

**`RoundController`** (new, `Client/Controllers/RoundController.luau`):

```lua
RoundController.init(); RoundController.start()          -- observes mode, round, result
RoundController.mode(): "home" | "round"
RoundController.view(): Round.View?
RoundController.result(): Round.ResultView?
RoundController.roundsPlayed(): number                    -- rounds whose `result` this client has seen in this visit
RoundController.board(): BoardPool.Board?                 -- BoardPool.byId(view.board)
RoundController.command(name: string, recipe: string?): Game.Outcome   -- yields; no answer in 10 s gives no_reply
RoundController.modeChanged, viewChanged, resultChanged   -- Signals
```

**`BuildController`, round mode.** Same taps as the yard, with one rule: a tap on an empty free tile with tool T places from the bag if the bag holds T, otherwise it flashes `Tray_<T>` and sends nothing. It never sends a buy. `Upgrade` is never offered. Pick up and flip work as in the yard and stay optimistic (S1).

**`HudModel` additions (pure, with specs):**

```lua
export type RoundHud = {
	phase: Round.Phase, count: number?,          -- 3, 2, 1 during the countdown
	seconds: number, timerText: string, gold: boolean,
	points: number, best: number, ghost: number, -- live points from the mirror; the server's best; the pace line (Round.paceAt)
	ticks: { bronze: number, silver: number, gold: number, sun: number },   -- 0..1 up the bar (points / scaleMax)
	mirrors: number, crystals: number,           -- bag counts
}
HudModel.round(board: BoardPool.Board, view: Round.View, mirror: Game.Session, now: number): RoundHud
HudModel.playVisible(lifetimeGlow: number, roundsPlayed: number): boolean   -- lifetimeGlow >= playAfterGlow, or roundsPlayed >= 1
HudModel.medalOf(board: BoardPool.Board, points: number): Round.Medal       -- Round.medalOf, so the panel never decides
```

**`Hud`, yard mode:** adds `Play` (a large button at the bottom of the right column, text "Round", pulsing until the first round). Visible when `HudModel.playVisible(SessionController.lifetimeGlow(), RoundController.roundsPlayed())`, checked on every Heartbeat render like the Glow label. It must take `SessionController.lifetimeGlow()`, which moves forward with the Glow clock: the server sends `data` only after an action or an Atlas completion, so `data.lifetimeGlow` alone stays near 0 for a player who places one mirror and waits.

**`Hud`, round mode** (U1 to U6 of the Yard Toy Contract still hold; the yard keeps the full height):

| Name | Where | Shows | Attributes a check reads |
|---|---|---|---|
| `Timer` | top of the left column | `m:ss`, gold in the last `goldTimer` s | `Seconds`, `Gold` |
| `Score` (`ScoreFill`, `ScoreBest`, `Ghost`, `Tick_bronze`, `Tick_silver`, `Tick_gold`, `Tick_sun`) | a vertical bar filling the left column | live points (fill), server best (line), pace line (ghost line, labelled "Pace", never "Keeper" and never a name), medal ticks | `Points`, `Best`, `Ghost` |
| `Points` | under the bar | live points as a number | `Points` |
| `RatePop` | as in the yard | the change in points of each edit ("+120") | |
| `Done` | bottom of the left column | ends the round | |
| `Countdown` | over the yard, centre | "3", "2", "1" | `Count` |
| `Tray_mirror`, `Tray_crystal` | right column | bag counts, no prices; dimmed at 0 | `InBag` |
| `Bar` | bottom left | `PickUp` only | |

Hidden in round mode: `Glow`, `Rate`, `Upgrade`, `Play`, every price.

**`ResultsPanel`** (new, `Client/UI/ResultsPanel.luau`, ScreenGui `Results`, built by `ResultsPanel.init(parent: Instance?)`). The board stays visible in the middle.

| Name | Chunk | Shows or does | Attributes |
|---|---|---|---|
| `Medal` | R1 | a medal-coloured plate (Theme colour per medal), with the medal name | `Medal` |
| `ResultPoints` | R1 | points | `Points` |
| `Home` | R1 | command `"home"` | |
| `Next` | R2 | command `"next"`; carries the recipe it will deal | `Recipe` |
| `Recipe` | R2 | a chip that cycles through the unlocked recipes for Next; hidden while only one is unlocked | `Recipe` |
| `Reveal` | R2 | toggles the Keeper's line (on by default, 3 s after the panel opens) | `On` |

No offer, price or shop link ever appears on this panel (proposal section 3).

**`YardRenderer.ghost(layout: string?, kind: "keeper")`** and **`YardRenderer.hintGhost(hint: Round.Hint?)`** (R2): translucent pieces under `Plot.Client.Ghost`; nil clears. The Keeper's line is the whole answer, from Layout text. A hint is one or two steps, numbered "1" and "2": a `place` is a ghost piece; a `flip` is a ghost mirror in the new direction; a `move` is a ring on the piece and a ghost at its destination; a `pickup` is a ring on the piece.

### 3.10 World tree, plot attributes, state keys, remotes

The world tree is the Yard Toy Contract's (4.2). Two plot attributes are added, written by `YardService.refreshPlot`:

| Attribute | Home | Round |
|---|---|---|
| `Mode` | `"home"` | `"round"` |
| `BoardId` | 0 | the board's id |
| `YardSeed`, `YardSize`, `Layout`, `Rate` | the yard's | the round session's (`YardSeed` = board seed, `Rate` = its yard rate) |

| State key | Value | Written | Chunk |
|---|---|---|---|
| `ready`, `plot`, `data`, `glow` | as in the Yard Toy Contract; `data` is the synced session; no `glow` while a round is parked | as today | 1 |
| `mode` | `"home"` or `"round"` | at join, at play, at home | R1 |
| `round` | `Round.View` | at play and next; when the best rises; when a hint appears or clears; at the end | R1 (hint R2) |
| `result` | `Round.ResultView` | at the end; removed at play, next and home | R1 (answer R2) |

| Remote | Kind | Direction | Arguments | Limit | Chunk |
|---|---|---|---|---|---|
| `Act` | function | client to server | as today; in round mode it goes to `RoundService` | 10/s, burst 20 | as today |
| `Round` (new) | function | client to server | `(command: string) -> Game.Outcome`; R2 also `(command, recipe)` | 2/s, burst 4 | R1 |

### 3.11 Log lines (all `warn`)

```
[Glowyard] ROUND event=start plot=<i> board=<id> recipe=<r> guided=<bool> startsAt=<s> endsAt=<s>
[Glowyard] ROUND event=act plot=<i> board=<id> t=<seconds after startsAt, 1 decimal> type=<t> code=<c> x=<x> y=<y> o=<o> ok=<bool> reason=<r> points=<p> best=<b>
[Glowyard] ROUND event=end plot=<i> board=<id> points=<p> medal=<m> bestAt=<s> edits=<n> refused=<n> by=<time|done> layout=<bestLayout>
[Glowyard] ROUND event=home plot=<i> away=<seconds> paid=<glow> glow=<value>
[Glowyard] ROUND event=hint plot=<i> board=<id> t=<s> steps=<1|2> first=<type>@<x>,<y>     (R2)
[Glowyard] ANSWERS side=client visible=<bool>          (R0 on; a smoke check, not a proof)
[Glowyard] BOOT-OK side=<server|client> stage=round chunk=<R0..R3> ...    (fields as today)
```

`session.sh logs` gains: the `ROUND` lines, and for each round its points, medal and **seconds to Bronze** (the `t` of the first `act` line whose `best` is at least the board's Bronze line, read from `BoardPool`).

### 3.12 Boot per chunk, and the Route A pattern

| Chunk | `Main.server` adds | `Main.client` adds | Other |
|---|---|---|---|
| R0 | nothing (CHUNK `"R0"`) | the `ANSWERS` line after `BOOT-OK`, in a `task.spawn` that first waits for `game:IsLoaded()` (else `game.Loaded:Wait()`) (CHUNK `"R0"`) | `specs.project.json` maps `src/server/Data`; `specs.sh` refuses `--publish-over-dev` (3.5) |
| R1 | `RoundService.init/start` after `YardService` | `RoundController` with the controllers; `ResultsPanel.init()` after `Hud.init()` | `RemoteNames` gains `Round` |
| R2 | nothing new to start | nothing new to start | |
| R3 | `Recorder.init/start` | | |

Every round task lives in `tools/cloud/tasks/` with `--@check roundN` and `--@timeout 120s`, takes its plan and pass rules from `tools/cloud/tasks/kit.luau` (`Kit.ROUND0` to `Kit.ROUND3`, `Kit.checkRound0` to `Kit.checkRound3`), and its expected values from `golden.json` (`round0` to `round3`, written by `make_golden.luau` under Lune from the same files). CHUNK-1 to CHUNK-3 stay as regression checks and run on every round version too. Lune-only specs, skipped by the in-engine spec run: `Pacing`, `Signal`, `RoundPurity` and, from D59, `DataService` (it runs `tests/lib/ServerSandbox`, which reads files).

## 4. The four chunks

### R0. Pure round and the first pool

**After it:** the round rules exist as a pure module with specs, 60 Tight 5 and 60 Classic 5 boards exist in two files, and Roblox has re-traced every par layout to the same number Lune got. Nothing a player sees has changed except one log line.

| Builds | |
|---|---|
| `Balance.round` | 3.2, with `pool` |
| `YardGen`, `Game` | 3.3, with their spec cases |
| `Round` | 3.4 without `hint` and `afterEdit` (an empty stub), but with `edits` and `step`, which `boards.luau` uses; with `Round.spec` |
| `tools/lab/boards.luau` | 3.6, run once for both recipes |
| `BoardPool`, `BoardAnswers` | 3.5, generated, committed. `Round` requires `BoardPool` (for its type, and a require runs), so commit a stub `BoardPool` (`boards = {}`) before the first `boards.luau` run |
| `tools/cloud/specs.sh` | refuses `--publish-over-dev` once `src/server/Data` exists (3.5) |
| Specs | `Round.spec`, `RoundPurity.spec` (Lune only, 1.1), `BoardPool.spec` (the rules in 3.5), `BoardAnswers.spec` ("every par layout traces to its par": for each board, `BeamSim.trace(Layout.toGrid(5, Round.terrain(board), decode(layout))).rate` equals `answer.par` and `board.par` within 1e-9 relative, and placing it through `Round.act` gives exactly 1000 points) |
| `Main.client` | the `ANSWERS` smoke line, run after `game:IsLoaded()` (3.12): `visible` is true if `ServerScriptService` has any child, or if `FindFirstChild("BoardAnswers", true)` finds one under `ReplicatedStorage`, `ReplicatedFirst`, `Workspace`, `Lighting`, `StarterPlayer`, `StarterGui`, `ServerStorage` or the local player. Each search is in `pcall`; a search that throws prints `visible=unknown` with the container's name. (Searching all of `game` from a LocalScript might touch locked instances, which is **unconfirmed**, so it is not used.) |
| `make_golden`, `kit`, `tasks/round0.luau` | below |

**The builder's self-test** (`--selftest`, under Lune, before the pool is built). It must reproduce these values, measured while writing this page with exactly the steps of 3.6:

| Candidate | Seed | Par (to 1e-9) | Greedy | Pops then pairs | Line | Tinker 1k / 3k | Verdict before the par spread |
|---|---|---|---|---|---|---|---|
| tight5 #1 | 100001 | 8.272 | 384 | 808 | 0.384 | 0.59 / 0.59 | keep (Bronze 384, Silver 700) |
| tight5 #3 | 100003 | 9.64 | 459 | 748 | 0.459 | 0.55 / 0.64 | keep (400, 700) |
| tight5 #19 | 100019 | 7.038 | 628 | 843 | 0.628 | 0.84 / 1.00 | reject `line` |
| classic5 #1 | 200001 | 17.1 | 319 | 748 | 0.319 | 0.77 / 0.86 | keep (319, 700) |
| classic5 #3 | 200003 | 17.202 | 185 | 730 | 0.185 | 0.57 / 0.76 | reject `greedy_low` |
| classic5 #6 | 200006 | 13.794 | 395 | 395 | 0.395 | 0.46 / 0.69 | reject `silver_unreached` |

Tinker values are to 0.01. All six agree within 2% after two batches, so the self-test never needs a third batch. The self-test also checks `crossStep` for 100001 (6) and 100003 (8), measured after review by following `Round.step` with pairs from greedy's end (scratch script, the same edit order).

**State and remotes:** none new.

**Route A: ROUND-0** (`tools/cloud/tasks/round0.luau`):
1. Require, in `pcall`: `ReplicatedStorage.Shared.Config.BoardPool`, `ReplicatedStorage.Shared.Logic.Round`, `BeamSim`, `Layout`, `ServerScriptService.Server.Data.BoardAnswers`, and every module the R0 boot files require.
2. **Re-trace every stored par layout.** For each board in `BoardPool.boards`: the terrain by `Round.terrain`; the answer layout decoded; `BeamSim.trace(...).rate`; then a `Round.open(board, 0)` with every answer piece placed through `Round.act` in key order at `now = startsAt + 0.5`, and `Round.points`. Also the terrain's rock keys, geode key and entry, as a string.
3. **The scripted round** on the lowest-id Tight 5 board, B, with answer pieces P1..Pk in key order. `Round.open(B, 100)`, so `startsAt = 103`, `endsAt = 223`:
   1. at 101: place P1 (countdown);
   2. at 103 + j for j = 1..k: place Pj;
   3. at 120: flip the first answer mirror; at 121: flip it back;
   4. at 122: pick up the first answer crystal; at 123: place it back;
   5. at 124: move the last answer mirror to the lowest-key empty free tile; at 125: move it back;
   6. at 126: `{ type = "buy", kind = "crystal" }`; at 127: `{ type = "place", kind = "mirror", x, y }` on an empty free tile; at 128: `{ type = "upgrade", x, y }` on the first answer crystal; at 129: `{ type = "expand" }`; at 130: `{ type = "clear" }`;
   7. at 131: the string `"flip"`; at 132: `{ type = "place", code = "c1", x = 0, y = 0 }`;
   8. `Round.finish(round, 140, "done")`; at 141: place on an empty tile.
   After each step: the outcome, `yardRate`, `bestRate`, `Round.points`, `data.layout`. Then `Round.result`.
4. **Answers are not visible to a client.** A task has no client, so it checks what decides visibility: `BoardAnswers:GetFullName()` is `ServerScriptService.Server.Data.BoardAnswers`; no instance named `BoardAnswers` exists under `ReplicatedStorage`, `ReplicatedFirst`, `StarterPlayer`, `StarterGui`, `StarterPack`, `Workspace` or `Lighting`; walking the table every `ReplicatedStorage.Shared.Config` module returns finds no string matching `[mcpl]%d?@%d+,%d+` and no answer's layout string. Roblox documents that `ServerScriptService` contents are not replicated to clients. The client side is proved by the `ANSWERS` line on the phone (C1 below).

| Pass |
|---|
| 120 boards (60 `tight5`, 60 `classic5`), every module loaded |
| For every board: the re-traced rate equals golden (Lune), `answer.par` and `board.par`, each within 1e-9 relative; the terrain string equals golden; points 1000 |
| Script: step 1 `round_not_started`; every placement ok and points equal golden after each, 1000 after the last; step 3 ok twice with `bestRate` unchanged; steps 4 and 5 ok; all five of step 6 `round_locked`; step 7 `bad_request` twice; step 8 `round_over`; result `endedBy = "done"`, `points = 1000`, `medal = "sun"`, `bestAt` equal to golden; every value equal to golden |
| Visibility: the full name as above; no `BoardAnswers` outside `ServerScriptService`; no layout string in any replicated config module |

**Phone check (C1).** The owner opens the game for one minute on the iPhone: still the chunk 3 yard, nothing broken. `session.sh logs` then finds `BOOT-OK chunk=R0` on both sides and `[Glowyard] ANSWERS side=client visible=false`, and no failure. This line is a smoke check by name only. It adds little to Roblox's documented rule that `ServerScriptService` is not replicated; it catches a wrong project mapping, not an exploit. Route B (optional): in a Studio play test, the client command bar `game.ServerScriptService:FindFirstChild("Server")` prints nil.

**Acceptance:** the specs pass under Lune and in the in-engine spec run (with `RoundPurity` skipped there); ROUND-0 passes on the published version; the phone's log shows `visible=false`.
**What R0 assumes about Roblox:** a task can require a ModuleScript under `ServerScriptService` (it requires `YardService` today); `ServerScriptService` contents do not reach clients (documented); `FindFirstChild(name, true)` searches all descendants (documented).
**Leaves out:** everything a player can see of a round; `Round.hint`; `Deal`; the recorder.

### R1. One solo round on your plot

**After it:** the owner sees a Play button on the yard, plays a timed round on a fresh board, ends it with Done or by time, sees a medal and points, and goes back to the yard, which has earned for the time away.

| Builds | |
|---|---|
| `YardService` | 3.7 |
| `RoundService` | 3.8 without `next` and hints; `pick` by the R1 rule |
| `RemoteNames`, `Net` | `Round` |
| `HudModel` | `round`, `playVisible`, `medalOf`, with specs (`playVisible(39.9, 0)` false, `(40, 0)` true, `(0, 1)` true) |
| `RoundController`, `BuildController`, `Hud`, `ResultsPanel` | 3.9, R1 rows |
| Boot | 3.12 |
| `tools/cloud/dryrun_round1.luau` | under the stand-in, as `dryrun_chunk3`: a player joins, places one mirror, then **does nothing for 40 s: `Play` must appear without another action**; Play, the countdown, taps on the board through the camera and `Act`, the mirror draws the board terrain (rocks where `Round.terrain` puts them), Done, results; **Home sent in the middle of a second (server time x.5)**, then the Glow label sampled every frame for 3 s never goes down and equals the server at each whole second |

**State and remotes:** `mode`, `round`, `result`; `Round`.

**Route A: ROUND-1** (`tools/cloud/tasks/round1.luau`). Fixed times; the yard uses `nowUnix`, the round `now`.
1. Require every R1 boot module (server and client) in `pcall`.
2. `ToyWorld.init()`; `slot = YardService.open(1, "Round1", 1000)`.
3. `YardService.act(slot, { type = "place", code = "m", x = 3, y = 3, o = 1 }, 1000)`; `YardService.tick(slot, 1010)`.
4. `B1 = RoundService.pick(slot)`; `RoundService.begin(slot, B1, 5000, 1010)`. Read the plot attributes, `ToyWorld.describe(plot).baseParts`, `YardService.synced(slot).data.board`, the yard's Glow, and `RoundService.view(slot, 5001)`.
5. `RoundService.act` at 5001 (any placement). Then from 5004, one per second: each answer crystal of B1 in key order, then each answer mirror in key order. Then at 5020 `{ type = "buy", kind = "mirror" }`; at 5021 flip the first answer mirror.
6. `RoundService.tick(slot, 5122.9)`; `RoundService.act` at 5123; `RoundService.tick(slot, 5123.2)`; `RoundService.resultView(slot)`.
7. `RoundService.home(slot, 5130, 1190)`; attributes and base parts again; the yard's Glow.
8. Second round: `B2 = RoundService.pick(slot)`; `begin(slot, B2, 6000, 1190)`; from 6004 one per second, the answer crystals of B2 only; `RoundService.done(slot, 6010)`; `resultView`; `RoundService.home(slot, 6011, 1200)`; the yard's Glow.
9. `RoundService.done(slot, 6012)` and `RoundService.act(slot, ..., 6012)` with nothing parked.
10. **Leave mid-round.** `begin(slot, B3, 7000, 1210)` (B3 = `pick`), one answer piece at 7004, then `YardService.close(slot, 1211)`. Read the plot attributes and base parts. Then `slot2 = YardService.open(2, "Round1b", 1220)`: read its plot index, attributes and base parts.
11. Build `Hud.init(folder)` and `ResultsPanel.init(folder)` into a Folder; read back every name of 3.9 (R1 rows) and each button's 44 px minimum; look for `Pieces`, `Beam` or `Client` under the plot on the server.

| Pass (Lune values computed while writing this page are named; the rest is golden; all within 1e-6 relative) |
|---|
| Yard before the round: `Rate` 1.15, `Layout` `m1@3,3;c1@3,5`, Glow 11.5 at 1010 |
| `B1` is the lowest-id Tight 5 board; after `begin`: `Mode` "round", `BoardId` = B1's id, `YardSeed` = B1's seed, `YardSize` 5, `Layout` "", `Rate` 0, base parts equal golden; the synced data's `board.seed` = B1's seed; the yard's Glow still 11.5; view: `startsAt` 5003, `endsAt` 5123, `best` 0, no layout-like string |
| 5001: `round_not_started`. Every placement ok, `Layout`, `Rate`, `best` equal golden after each, `best` 1000 after the last; 5020: `round_locked`; 5021: ok, `best` still 1000 |
| 5122.9: tick false; 5123: `round_over`; 5123.2: tick true; result `endedBy` "time", points 1000, medal "sun" |
| After `home` at 1190: away 180 s, paid 207, **yard Glow 218.5**; `Mode` "home", `BoardId` 0, `YardSeed` 0, `Layout` `m1@3,3;c1@3,5`, `Rate` 1.15, base parts 39 |
| Round 2: `B2` is the second-lowest-id Tight 5 board; result `endedBy` "done", points and medal equal golden; after `home` at 1200: **yard Glow 230.0** |
| Step 9: `not_in_round` twice. Step 10: after close, `Mode` "home", `BoardId` 0, `YardSeed` 0, `OwnerUserId` 0; `slot2` gets plot 1 with `Mode` "home", `BoardId` 0, base parts 39. Step 11: every name present, every button at least 44 px, nothing drawn on the server |

**Phone check (C1).** After `session.sh restart`, the owner plays **three rounds** on the iPhone: one ended with Done, one left to run out, one played as well as they can. Then Home.
- They answer: (1) Did Play appear on the yard, and when? (2) Was the whole board, its rocks and the Sunseed in view during the 3-2-1? (3) Could you read the timer, the score bar with its ticks, and the tray counts? Did the pace line move, and did it feel like you were losing to it? (4) Did Done end the round at once? (5) Did the medal and points appear? (6) Back home, had the Glow grown? (7) One screenshot during play, one of the results.
- From the logs: `BOOT-OK chunk=R1` on both sides, `ANSWERS visible=false`, three `START` and three `END` lines, one `HOME` line per return with `paid` equal to the yard rate times `away` (to 0.01), and for each round its points, medal and **seconds to Bronze** (the first measure the proposal asks for). The `END` line's points must equal the highest `best` of that round's `act` lines.

**Acceptance:** ROUND-1 passes on the version the owner plays; on the phone three rounds start, end and return home without an error line, the yard's Glow after each return equals before plus rate times time away, and seconds to Bronze is recorded for each round.
**What R1 assumes about Roblox:** `Workspace:GetServerTimeNow()` is available on server and client and agrees between them to well under a second (documented as synchronised; the error on a phone is **unconfirmed**); a `RemoteFunction` reply arrives before or after the `StateSync` of the same change (the order is **unconfirmed**; `RoundController` treats either order as in S4); rebuilding the Base on a running server takes well under a frame budget (**unconfirmed**, about 40 parts).
**Leaves out:** Next round, board choice, unlocks, the guided round, the Keeper's line reveal, any reward, any saving.

### R2. Endless random boards

**After it:** from the results the player presses Next and gets a board they have not had in this visit. The first two are easy Tight 5 boards, the first one guided. After two medals, Classic 5 unlocks. After every round the Keeper's line (the par layout) appears over the board.

| Builds | |
|---|---|
| `Deal` (pure, with spec) | below |
| `Round.hint`, `Round.afterEdit` | 3.4, with `Round.spec` cases: on an empty guided board the hint is one `place` that raises the best; from greedy's end on 100001 and 100003, following hints (each step sent through `Round.act`) raises the best after every hint and lights a crossing after `crossStep` hints; an edit that is not the hint's first step clears it and sets `stallFrom`; doing step 1 of a pair leaves step 2 **D59 (pass 2):** single-step hints (A7) raise the best and reach Bronze, but they do not light a crossing (a probe: 0 of the 13 easy Tight 5 guide boards). D27's crossing lesson is the yard walk at home (Yard Toy Contract rule 4 as amended by A13), and Play's pulse waits for it (at most 120 s). The guided round's `Round.spec` and ROUND-2 marks are build/pass2/spec.md 5.2's: each hint raises the best and the round ends at Bronze or better. Pair hints, which can cross, come back in pass 3. |
| `RoundService` | `next`, `pick` through `Deal`, `hintDue` and the hint search in the Heartbeat, `onHinted` and the `hint` log line, `answer` in the result view (from `BoardAnswers`, only after the end), `nextRecipe` and `unlocked` |
| `ResultsPanel` | `Next`, `Recipe`, `Reveal` (labelled "Keeper's line") |
| `YardRenderer` | `ghost`, `hintGhost` |
| `tools/cloud/dryrun_round2.luau` | Next twice; the reveal draws k ghost pieces; in round 1 the player builds the straight line and waits: a hint appears 10 s after the last gain, draws one or two numbered steps, and following them raises the score bar |

```lua
-- Shared/Logic/Deal (pure)
export type Pick = { board: BoardPool.Board, guided: boolean }
Deal.unlocked(history: RoundHistory.History): { string }   -- "tight5", then "classic5" once RoundHistory.medalCount(history) >= unlockClassic (D59)
Deal.next(history: RoundHistory.History, key: number, want: string?): Pick   -- D59: the saved history
Deal.key(playerSeed: number, openedAt: number): number
	-- the visit's deal key: Rng.new(playerSeed):fork("visit"):fork(openedAt):nextInt(1, 2147483646).
	-- A new visit gets new boards; the recording stores the key (R3), so a replay deals the same.
```

`Deal.next` rules, in order:
1. Recipe: `want` if it is unlocked, else the last unlocked in `Balance.round.order`.
2. The first `firstEasy` rounds (`history.n`, rounds finished over all visits) are Tight 5 and easy; the very first is `guided`, and is drawn among the easy Tight 5 boards with `guide = true` (any easy one if none is left).
3. Otherwise a difficulty is drawn with `Rng.new(key):fork("deal"):fork(history.n + 1)` and the `mix` weights. If that difficulty has no unplayed board in the recipe, try medium, then easy, then hard.
4. Board: drawn with the same Rng among the unplayed boards of that recipe and difficulty (unplayed = not in `history.played[recipe]`). If every board of the recipe has been played, the least recently played one, `history.played[recipe][1]`. A board counts as played when its round begins (`RoundHistory.saw`).

Spec cases: on one recipe, the first 60 picks are 60 different boards, and pick 61 is the least recently played one; the first two picks are easy Tight 5, only the first is guided, and it has `guide = true`; Classic 5 unlocks exactly at the 2nd medal; `want` of a locked recipe is ignored; the same inputs give the same pick; `Deal.key` differs for two `openedAt` values and is the same for the same inputs; over 10,000 draws, each from **fresh results** (`firstEasy` fabricated results and a different key per draw, so no difficulty runs out), the shares are within 2% of `mix`.

**State and remotes:** `round.hint` (a `Round.Hint`, one or two steps), `result.answer`, `result.nextRecipe`, `result.unlocked`; the `Round` command `"next"` with an optional recipe.

**Route A: ROUND-2** (`tools/cloud/tasks/round2.luau`):
1. `Deal` alone: key 7; feed `Deal.next` six times, appending a fabricated result after each with medals `bronze, none, silver, gold, none, bronze`; the fifth call passes `want = "tight5"`.
2. Through `RoundService`, a slot opened with key 7 at a fixed `openedAt`: play. Round 1 (guided). The task calls `hintDue`, `Round.hint` and `showHint` itself, without `task.spawn` and with no `pause` (a task has no Heartbeat), timing each `Round.hint` call with `os.clock()`:
   1. No edit; `hintDue` at `startsAt + 9.9` and at `startsAt + 10.0`; the hint; carry out its steps; read the view.
   2. Build greedy's layout: repeat `Round.step(..., pairs = false)` from the current state and send each edit through `RoundService.act`, 0.1 s apart, until it returns nil.
   3. Hint chain, at most 8 hints (`pool.guideSteps`, so it fits in the 120 s round: about 15 + 8 x 10.2 s): `hintDue` at the last gain + 10.0 s; the hint; send its steps 0.1 s apart through `RoundService.act`; read the view and `crossLit`. Stop after the first hint whose result lights a crossing.
   4. One extra hint, then an edit that is not its first step: the view has no hint.
   5. `done` before `endsAt` (whatever the score); read the result view; also read every view taken during play.
3. `next` at once: round 2, the whole answer, `done`; then `next`: round 3; then `home`.

| Pass (all golden) |
|---|
| Step 1: the six boards equal golden; no repeat; picks 1-2 easy `tight5`, only pick 1 guided; `classic5` first offered right after the 2nd medal; the fifth pick is `tight5` |
| Step 2: round 1's board has `guide = true`; no hint due at 9.9 s, due at 10.0 s; the first hint equals golden, is one `place`, and raises the best; every hint of the chain equals golden and raises the best after its steps; the chain lights a crossing after exactly the golden number of hints (the board's `crossStep` when greedy's layout was built exactly); an edit that is not the hint's first step clears it; no view holds a layout string; the result's `answer` equals `BoardAnswers` for that board; each `Round.hint` call's time is reported (no pass mark; the slowest is written to [[Verified in Engine]]) **D59 (pass 2):** single-step hints (A7) raise the best and reach Bronze, but they do not light a crossing (a probe: 0 of the 13 easy Tight 5 guide boards). D27's crossing lesson is the yard walk at home (Yard Toy Contract rule 4 as amended by A13), and Play's pulse waits for it (at most 120 s). The guided round's `Round.spec` and ROUND-2 marks are build/pass2/spec.md 5.2's: each hint raises the best and the round ends at Bronze or better. Pair hints, which can cross, come back in pass 3. |
| Step 3: round 1's medal is at least `bronze` (greedy's layout earns the board's Bronze by construction); round 2's board differs from round 1's; after these two medals, round 3 is `classic5`; the yard's Glow is unchanged by `next` and paid once at `home` for the whole time away |

**Phone check (C1).** The owner plays **four rounds in a row** with Next. In round 1 they wait 15 s before touching anything; later in round 1 they build the straight line, stop, and follow each hint that appears. They answer: did a ghost step appear when you waited, and again when you were stuck after the straight line? Did following it make the score go up, and did it ever show you a crossing? Was a two-step hint (numbered 1 and 2) clear? After each round, did the Keeper's line appear, and could you switch it off and on? Did round 3 or 4 offer Classic 5? Logs: four `START` lines with four different boards, the first two `tight5`, `guided=true` only on the first; `hint` lines in round 1 only.

**Acceptance:** ROUND-2 passes; on the phone four rounds in a row, no board twice, the reveal and the hint seen by the owner.
**Leaves out:** records, record ghosts, the Daily Board, the league. **D59:** the played list is saved, so a rejoin continues it. Pair hints, move hints, the `Recipe` row and the Keeper's line (`Reveal`) move to pass 3.

### R3. Recorder and the phone pass

**After it:** every visit leaves a record that replays through the same rules under Lune to the same points, and the gate is measured from records as well as watched. This is Yard Toy chunk 6 re-scoped to rounds.

| Builds | |
|---|---|
| `Recording` (pure, with spec) | below |
| `Recorder` (server) | Two layers, like `YardService`. **Core (Player-free, a task drives it):** `attach(slot, placeVersion, openedNow, dealKey)` starts a stream with its `open` entry; `listen()` connects `RoundService.onStarted`, `onActed`, `onHinted`, `onEnded` and `onHome` (all slot-keyed, fired by the core, 3.8) to `note`; `note(slot, entry)`; `streamOf(slot): Stream?`; `close(slot, now): Stream?` adds the `close` entry and prints the `REC` line; `key(slot): string`; `saveAsync(slot): boolean`. **Player layer:** `init()`, `start()`: `listen()`, then `YardService.onOpened` attaches (slot from `YardService.slot(player)`, `openedNow = RoundService.clock()`, `dealKey = Deal.key(...)`), `onClosing` closes and saves, a save every 60 s when changed, and `game:BindToClose`. Every DataStore call in `pcall`; a failure prints `[Glowyard] REC-SKIP reason=<text>` and the game carries on |
| `tools/cloud/tasks/smoke3.luau` | as written; it runs first (it never ran) |
| `tools/cloud/recordings.sh` and two task templates | **Two kinds of task**, because a task may return at most 4 MB of JSON and keeps at most 450 KB of logs (Roblox's Open Cloud reference, `LuauExecutionSessionTask`), and a full stream can be about 750 KB (5,000 entries of about 150 bytes). First a **list** task returns the keys only. Then the driver runs one **read** task per key (it writes the key into a copy of the template and sends it with `task.sh --raw`); each returns one record. The driver writes one JSON file per record to `tools/lab/recordings/` |
| `tools/lab/replay.luau` | replays every file and prints one row per round and one per visit (below) |

```lua
-- Shared/Logic/Recording (pure)
export type Entry = {
	t: number,                 -- seconds since the "open" entry, 1 decimal, for reading only
	s: number, ms: number,     -- integers: the `now` passed to Round is exactly s + ms / 1000 (RoundService.clock, 3.8)
	kind: "open" | "play" | "act" | "hint" | "done" | "end" | "home" | "close",
	dealKey: number?,                                           -- open
	board: number?, recipe: string?, guided: boolean?,          -- play
	action: { [string]: any }?, ok: boolean?, reason: string?,  -- act
	hint: Round.Hint?,                                          -- hint (R2 rounds)
	points: number?, medal: string?, by: string?,               -- end
	away: number?, paid: number?,                               -- home
}
export type Stream = { v: number, placeVersion: number, openedAt: number, entries: { Entry }, truncated: boolean? }
export type RoundRow = {
	index: number, board: number, recipe: string, guided: boolean, startT: number,
	points: number, medal: string, level: number, secondsToBronze: number?, edits: number, endedBy: string,
	hints: number, replayPoints: number,
}
export type Summary = { rounds: { RoundRow }, lastT: number, lastPlayT: number, mismatches: number }
Recording.MAX_ENTRIES = 5000
Recording.new(placeVersion: number, openedAt: number): Stream
Recording.split(now: number): (number, number)       -- s, ms of a RoundService.clock() value
Recording.add(stream: Stream, entry: Entry)          -- sets truncated instead of growing past MAX_ENTRIES
Recording.replay(stream: Stream): Summary
	-- re-runs each round with Round.open(BoardPool.byId(board), now), Round.act at each act's now, the recorded
	-- hint put into the round at each hint entry (never recomputed: its timing depended on the server), and
	-- Round.finish at the end's now, where now = s + ms / 1000. A mismatch is an act whose `ok` differs, or an
	-- end whose points differ. `level` = (points - bronze) / (silver - bronze) with the board's own lines.
	-- `lastPlayT` = the t of the last "play" or "act" entry (yard time does not count).
```

Times are stored as two integers on purpose. DataStore values travel as JSON, and Roblox does not document how many digits a number keeps; a server time like 1765900000.123 needs about 17. Small integers are exact in any JSON.

**Where it is stored (D33).** In memory while the player is in the game; then in the DEV game's DataStore `GlowyardRoundRec_v1`, one key per visit: `<floor(openedAt)>_<first 8 characters of game.JobId, or "nojob" when it is empty>_<plot index>`. No user id and no name. At close the server also prints `[Glowyard] REC key=<key> entries=<n> saved=<bool> rounds=<n> points=<p1,p2,...> medals=<m1,...> bronzeAt=<s1,...> lastPlayT=<s>`, which carries the gate numbers through the log if the DataStore fails.

**Owner step before ROUND-3.** Add DataStore access to the Open Cloud key the tasks use, for the DEV universe only: the standard data store entry scopes for read, list, create, update and delete (`universe-datastores.objects:*`; check the exact names on the key's page). Scope gaps already cost runs on versions 6 and 7 ([[Verified in Engine]]). Whether the game setting "Enable Studio Access to API Services" also matters for a task is **unconfirmed**; if SMOKE-3 fails with an access error, check it next.

**Route A: ROUND-3** (`tools/cloud/tasks/round3.luau`): SMOKE-3 first (set, get, remove one throwaway key). Then a scripted visit through the core only, the way CHUNK-3 calls `YardService.act`: `Recorder.listen()`; `slot = YardService.open(...)`; `Recorder.attach(slot, game.PlaceVersion, 1000.0, Deal.key(...))`; a mirror on the yard; round 1 (guided) by time, with one hint through `hintDue`, `Round.hint` and `showHint`; round 2 by Done through `next`; `home`; `Recorder.close(slot, ...)`. All `now` values are whole milliseconds. Then `Recording.replay`; `Recorder.saveAsync`; read the key back; list; remove.

| Pass |
|---|
| The DataStore round trip works; the stream has one `play` entry per round (two, the second from `next`) and one `hint` entry; zero mismatches; the summary equals golden (Lune); the stored record equals the one in memory (`Kit.diff`, numbers within 1e-6 relative; `s` and `ms` exactly); the key is listed, then gone. `game.JobId` in a task is reported (empty or not), and the key uses `nojob` when it is empty |

**Phone check (C1), in this order:**
1. The owner plays five minutes alone (at least three rounds) and leaves. I pull the record, replay it and send back one table: round, board, points, medal, seconds to Bronze. The owner confirms it matches what they did.
2. The device is written down (model, lowest frame rate, memory from the play-session data). Not the D49 gate unless it is a low-end Android.
3. Once: a second account or device joins while the owner plays a round. Both get a yard; the second can start its own round; neither sees an error.
4. The five testers: the gate (section 5).

**Acceptance:** a five-minute session on the owner's phone comes back as a record that replays with zero mismatches, and its points equal the `END` lines in the log.
**What R3 assumes about Roblox:** a task may call DataStore APIs. That is documented: "The script can also invoke engine APIs that read and/or modify data stored in the cloud, such as those for DataStores" (Open Cloud reference, `LuauExecutionSessionTask`). Not yet seen: that the current key has the scopes (owner step above), and that a task reads the same store the live servers write (**unconfirmed** until SMOKE-3 and ROUND-3 run). `game.JobId` inside a task: **unconfirmed**, so the key falls back to `nojob`. `BindToClose` gets time to save (documented, about 30 s).
**Leaves out:** anything only the client knows (taps that hit nothing, what was on screen), telemetry, any player identity.

## 5. The Round Toy gate

Five people on phones, sound off, no help. The owner watches silently and notes each start time. With saving (D59), leaving no longer resets a player. Each tester plays on their own account (early testers can be invited to DEV, Owner Track.md:114), or, between testers on a shared account, the lead runs `tools/cloud/data.sh delete <userId> --yes` on DEV after the owner says yes in chat. Either way each tester starts from a fresh yard and an empty round history. Every line is measured by `tools/lab/replay.luau` from the R3 records, with the `REC` log line and the owner's stopwatch as fallbacks.

| Gate line (proposal section 11) | Measured by |
|---|---|
| 4 of 5 get Bronze in round 1 | round 1's `medal` is not `"none"` in the replay (replay points, not logged points) |
| 3 of 5 start a 3rd round unprompted | the record has at least three `play` entries (`next` writes one, 3.8); "unprompted" is the owner's note that nobody spoke |
| 3 of 5 still playing at 8 minutes | the visit's `lastPlayT >= 480`: the last `play` or `act` entry, not the `close` entry, so a phone left on the results panel does not count (seconds from join, which includes loading: see section 8) |
| Skill rises from round 1 to round 3 | among testers who played 3 rounds, the median `level` of round 3 is above the median `level` of round 1. `level = (points - bronze) / (silver - bronze)` with each board's own lines, because round 3 is usually Classic 5, where the same play scores about 110 points less (2.2: greedy median 444 on Tight 5, 323 on Classic 5). Each tester's three points and levels are listed too. Round 1 is guided, which can lift it, so this line is hard to pass, not easy |
| "Did the timer feel stressful?" and "Did the pace line feel like losing?" | the owner asks; no record can show it |
| Also recorded, not pass marks | seconds to Bronze per round; Done versus time-out; how many reached Silver, Gold, Sun; rounds per visit; in round 1 the hints shown, whether the next edit was the hint's first step, and whether a crossing was lit |

The recordings then set the `Balance.round` guesses: round lengths (from seconds to the last gain), the medal clamps, `playAfterGlow` and `stallSeconds`.

## 6. Out of scope until later chunks

From the proposal's build order, none of this is built before the Round Toy gate passes:

- **R4 Saving and rewards:** moved into pass 2 by D59, except the league window, which stays here.
- **Ranked boards must not be revealed boards.** From R2 every round shows its par layout afterwards, and the deal history resets each visit, so over a few visits a player can collect the answers to all 120 public boards. That is harmless while nothing is ranked. R5 and R6 must rank only boards whose layout was never revealed (a separate pool, or no reveal on ranked boards). Decided there, not here.
- **R5 Records and ghosts:** one DataStore key per board, `UpdateAsync` only on a strictly higher score, the Sun Club, the record holder's ghost (which replaces the pace line), the record layout in the holder's colours, "first on this board", "record taken".
- **R6 Daily Board and league:** an OrderedDataStore per UTC day, the 60 s cache, neighbours by score range, the league bar and its rewards.
- **R7 Stage 2 public slice:** yard expansion to 7x7 and 8x8, the Lantern, Double Glow, the Starter Kit, Time Skips, the cosmetics shop, Race Room settings, telemetry, the art pass, the device gate, the store page, about 300 boards per recipe and 366 Daily Boards.
- **R8 Live race:** the Join banner, live score bars, placement.
- Also not here: Prism 6 (its tray holds a prism, which `Balance.caps[6]` does not allow, so it needs its own cap rule first); north-entry boards; rotated or mirrored boards; ranked versus unranked rounds; the fast-par cheating flag; round goals in `Goals`; Yard Toy chunks 4 and 5.

## 7. Choices I made that the proposal did not fix

The lead or the owner can overrule any of these; each is cheap to change before its chunk is built.

1. **West entries only, index 2-4.** `YardView` frames rows 1 to size, so a north Sunseed would be off screen, and the spawn pad sits at (0, 1). The first option draw is kept for the side, so north can return without reshuffling boards.
2. **The board's options come from its seed** by a fixed rule (3.6, step 1), and are stored explicitly in `BoardPool` as well.
3. **`Game.Data` carries the board** (an optional `board` field) instead of `Game.open` taking a terrain, so the client mirror needs no change.
4. **Par is public** (a number in `BoardPool`), so the client can show live points; only the layout is secret.
5. **Points round half up**; Sun is 1000 or more.
6. **The Silver bot is "pops then pairs"**, not the two-ply planner, and the edit lists and tie rules are fixed (3.6, step 4) so the self-test can pin the numbers.
7. **Par needs two agreeing batches of 12 restarts**, up to four, instead of two agreeing restarts.
8. **The line filter is 0.55, not 0.40**; boards are also rejected when greedy is under 200 points, so following the pops always earns Bronze.
9. **Difficulty is a rank third within each recipe**, not a fixed share.
10. **The ghost before records is a pace line** that climbs to the board's own Silver line at 80% of the round, labelled "Pace", never as a person and never as the Keeper's line (that name is only for the after-round reveal). The first version climbed to 1000 and would pass almost every player (review).
11. **An allow-list of round actions** (place from the bag, move, flip, pick up). `clear` is refused too, because the HUD has no button for it.
12. **Rounds use server time cut to whole milliseconds** (`RoundService.clock`); the yard keeps whole `os.time()` seconds. `begin` and `home` take both, and in the live game the yard's comes only from `YardService.now()`.
13. **Time away is paid with `Game.collectAway`** at return: exactly rate times time, under the existing 8-hour Lantern cap.
14. **R1 deals Tight 5 boards in id order**; R2 draws within a difficulty with an Rng seeded by `Deal.key(UserId, openedAt)`, so each visit (and each gate tester, even on a shared account) gets its own boards. The key is in the recording.
15. **The guided hint is the Silver bot's next step from the player's own board** (one edit, or a pair shown as two numbered steps), computed on the server, spread over frames, and only on boards where that bot reaches a crossing within 8 steps. It does not use the par layout: from the straight line, the par-layout hint added nothing on 48 of 48 boards (3.4).
16. **One new remote `Round`** with string commands, rather than one remote per button.
17. **The `Act` remote stays one remote**; `YardService` routes it to `RoundService` in round mode.
18. **The Play button appears at 40 lifetime Glow** (about 35 s after the first mirror) instead of the first-minute script, which is paused with chunk 5.
19. **The results panel keeps the board visible** (left and right columns), so the Keeper's line can be drawn on it. One-word button labels ("Round", "Done", "Home", "Next") are allowed, like the tray's names.
20. **Recorder time starts at join**, not at a `Ready` remote (which chunk 5 would have added and is paused).
21. **Board ids** 1000 + rank and 2000 + rank, so a pool can grow to 999 per recipe.
22. **`CHUNK` becomes a string** ("R0" to "R3").
23. **Boards where the Silver bot stays under 500 are rejected** (`silver_unreached`), so Silver is always reachable by the planned route.
24. **All round signals are keyed by slot and fired by the core**, and the recorder has a Player-free core, so a task can record a scripted visit.

## 8. What I could not verify

- **Anything in Roblox.** None of this has run there. Everything engine-side rests on what [[Verified in Engine]] lists for versions 5 to 11.
- **That BoardAnswers is invisible to a client** beyond Roblox's documentation and the structural checks of ROUND-0. The `ANSWERS` line from the owner's phone is a smoke check by name, not a proof. An exploiter's view of a client was not tested and cannot be from here.
- **The hint search time on a Roblox server.** 48-184 ms a step on Tight 5 under Lune on the build machine; ROUND-2 reports the engine's number. `pause` spreads it over frames either way.
- **Phone cost of board terrain.** `YardGen` with options takes 3-6 ms under Lune on the build machine; on an iPhone, and on a low-end Android, it is unknown. The cache makes it once per board.
- **Server and client clock agreement** (`GetServerTimeNow`) on a phone, which the timer and the countdown rely on.
- **Whether a third or fourth batch rescues the boards that disagree after two.** I ran 24 restarts per board, not 48. The yield of about 60 boards from 90 candidates is an estimate from 48 boards.
- **Whether the bots stand for people.** Greedy, pops then pairs and the tinkerer are models. Bronze and Silver are set from them; whether a child who follows the "+X" pops really earns Bronze on a phone in two minutes is what R1's seconds to Bronze and the gate measure.
- **Where the proposal's bot numbers came from.** The repository has no greedy or planner bot and no record of the runs behind "16-34%", "31%" and "63%". My numbers replace them; the difference may be in how "greedy" and "planner" were defined.
- **The par as truth.** Par is the best of a search, not a proof; 14 of 96 batches of 12 restarts fell short of the best of 24. A player may beat par; the Sun medal allows it.
- **Every guess in 3.2:** round lengths, medal clamps, the pace line, the Play timing, the stall delay, the unlock count, the mix, `guideSteps`.
- **The DataStore parts of R3**, because SMOKE-3 has never run; and whether a task reads the store live servers write.
- **How it looks:** the vertical score bar, the medal plates, the ghost pieces and the countdown are layouts on paper until a screenshot or the owner's eyes say otherwise.
- **Gate timing from join:** "8 minutes" counts from the server's join, which includes loading the place; a `Ready` signal would be more exact, but it is part of the paused chunk 5.

## 9. Review outcomes (2026-12-16)

Two reviews checked this page against the code, the engine docs and re-runs of my measurements. What changed:

| Finding | Outcome |
|---|---|
| R0's `ANSWERS` line breaks the purity rule | Fixed: `Main.client` is a named exception, checked separately (1.1) |
| Play reads a lifetime Glow the client does not refresh | Fixed: `playVisible(lifetimeGlow, roundsPlayed)` with `SessionController.lifetimeGlow()`; dry run waits 40 s idle (3.9, R1) |
| The recorder cannot hear round actions and has no Player-free entry | Fixed: slot-keyed signals fired by the core, `onActed`, `onHinted`; Recorder core `attach`, `listen`, `note`, `close` (3.8, R3) |
| Park and unpark settle off the loop's whole second | Fixed: `YardService.now()`; dry run sends Home mid-second (3.7, R1) |
| `Mode` and `BoardId` stay after a mid-round leave; `matchBase` cannot see a board id | Fixed: `open` and `close` write them; `matchBase(slot)`; ROUND-1 step 10 (3.7) |
| `--publish-over-dev` would publish the answers | Fixed: `specs.sh` refuses it once `src/server/Data` exists (3.5) |
| One recordings task can exceed 4 MB | Fixed: a list task, then one task per key (R3) |
| DataStore scopes on the key; `JobId` in a task | Fixed: owner step, the doc quote, a `nojob` fallback (R3) |
| Server-time precision in DataStore JSON | Fixed: whole-millisecond clock, stored as two integers (3.8, R3) |
| `ANSWERS` runs before loading ends; it is not proof | Fixed: waits for `IsLoaded`; called a smoke check (3.12, R0, 8) |
| The reveal lets players collect all answers | Fixed as a rule for R5/R6 (section 6); nothing ranked before then |
| Stale hint after a non-gaining placement | Fixed by the new clearing rule (`Round.afterEdit`) |
| The hint is useless once the player has built the line | Fixed: the hint is the Silver bot's next step; guided boards need a crossing within 8 steps; ROUND-2 follows a hint chain (3.4, 3.6, R2). I re-measured it: 16 of 24 Tight 5 boards reach a crossing within 8 steps |
| "Points rise from round 1 to round 3" is confounded by the recipe | Fixed: compare `level` against each board's own lines (5) |
| "Still playing at 8 minutes" counts idle time; does `next` write `play`? | Fixed: `lastPlayT`; `next` fires `onStarted` (3.8, 5) |
| Deal spec "no repeat within 100 picks" cannot pass; mix test drifts | Fixed: 60 distinct, then least recently played; fresh results per draw (R2) |
| The same boards every visit | Fixed: `Deal.key(UserId, openedAt)`, stored in the recording (R2) |
| Named pass values fail an exact compare | Fixed: everything within 1e-6 relative (1) |
| Silver unreachable on 3 Classic 5 boards | Fixed: reject `silver_unreached`; more candidates (3.6) |
| The pace line ends at 1000 and shares the Keeper's name | Fixed: ends at Silver, labelled "Pace", one gate question (3.4, 5, 7) |

Parts of suggested fixes I did not take, and why:

| Suggestion | Why not |
|---|---|
| Build the name `"Board".."Answers"` at run time, or search a marker attribute | A named exception is plainer and the spec still checks that the file only searches, never requires |
| Store, in `BoardAnswers`, the first pair after greedy as a fixed "line hint" | It only helps when the player's board is exactly greedy's; the server-side bot step works from any board |
| Make Next keep the current recipe until the player picks Classic 5 | It changes the game to fix a measure; `level` fixes the measure instead |
| Say the gate uses one shared account on purpose so every tester gets the same boards | Different boards per tester test the pool better; the same-board comparison is what the R6 Daily Board is for |
| Make the pace line follow the Silver bot's real climb | No per-second bot climb exists (bots count edits, not seconds); a line to Silver is honest and simple. The R5 record ghost replaces it anyway |
| Set Silver = min(clamp, planner points) on the three boards | It would put Silver at or under Bronze on 200006 (395 = 395) |

Related: [[Competitive Rounds Proposal]], [[Yard Toy Contract]], [[Decisions]], [[Verified in Engine]], [[Systems Map]], [[Real Engine Testing]], [[Layout Solver Results]], [[Beam Rules]], [[Architecture]], [[Roadmap]].
