---
tags: [glowyard, engineering, contract, pass2]
status: snapshot of build/pass2/spec.md as of the pass 2 scaffold (step 0); build/pass2/spec.md is the working copy
updated: 2026-12-17
---
> [!note] Snapshot
> This note is a snapshot of `build/pass2/spec.md` (the pass 2 build spec, D59 in [[Decisions]]) as of the pass 2 scaffold, step 0, on 2026-12-17. `build/pass2/spec.md` is the working copy: where the two differ, it wins.

# Glowyard pass 2: build spec

Date: 2026-12-17. Decision: D59 (section 2.1). Repo: `discmonitor/roblox-game`, branch `claude/gifted-ride-i3jf6d`,
built on aef5c39 (v20).

How this spec was made:
- It synthesises three proposals ("safe", "keep" and "feel") and two judges.
- Judge 1 picked "safe" (38) and judge 2 picked "keep" (34). Because the judges disagree, the higher summed total
  wins:

  | Proposal | Total |
  |---|---|
  | safe | 38 + 33 = 71 |
  | keep | 34 + 34 = 68 |
  | feel | 31 + 31 = 62 |

  The base is therefore **safe**, which is also the only proposal whose saving design is backed by Lune probes of
  `DataService`.
- Ideas the judges asked for were grafted in from "keep" and "feel" (section 11).
- Every factual error the judges found is fixed, and each fix was checked against the repo (section 11).
- Every "must decide" item is a **LEAD DECISION** with a recommended answer (section 2.3).
- A review pass (48 findings in four lenses) was then applied; each fix is listed in 11.3.

Checked in the repo for this spec (read-only), plus Lune 0.10.4 probes from the scratch folder:
- `Kit.SWEEP_FOLDERS` and `Kit.SWEEP_MODULES` (kit.luau:31-43).
- `Kit.ROUND1.contract` (kit.luau:703-716), with `Kit.round1` calling `d.pick` at kit.luau:829, 873 and 893.
- `Kit.ALLOWED_SKIPS` (kit.luau:1774).
- `make_golden` round1Driver (make_golden.luau:604-800) and the round1 task driver (round1.luau:127-206).
- `build/r1.err:11` ("round 2 211 (none)").
- Round's hint fields (Round.luau:180-183) and the `Round.afterEdit` stub (Round.luau:237).
- `RoundService` (the whole file) and `YardService` open, close, join, leave and start (YardService.luau:155-460).
- `Game.grantSeconds` (Game.luau:353-357).
- The stand-in whitelist (engine_standin.luau:762-771) and `session.sh` `IS_CAUGHT` (session.sh:231-234).
- The `RemoteNames` list, `Main.server` and `Main.client`.
- The contract lines quoted in 2.2.
- Probes:
  - The teaching walk: 1.15 > 2.21 > 2.21 > 2.21 > 2.50 > 3.80, `crossLit` 1.
  - Single-step hints on all 44 `guide` boards: 3-4 hints from an empty board, each raising the best and ending
    at Bronze (352-530 points); the worst search is 0.59 ms.
  - The WCAG contrasts in 3.3.

---

## 1. Ground rules (every package)

### 1.1 Must not change
- **Rounds and economy.** Round rules, par, medal thresholds, recipes, the countdown, `BoardPool`, the content
  of `BoardAnswers`, `Round.points` and `Round.medalOf`, prices, and every `Balance` value that exists today.
  - The Lantern stays 8 hours (`Balance.lantern.hours`).
  - Pass 2 adds exactly three `Balance` keys: `round.reward`, `round.hintMax` and `firstMinute.teach`.
- **Frozen modules.** `Game.luau`, `Game.Data`, `BeamSim.luau`, `Accrual.luau` and `ToyWorld.luau` are not
  edited. The yard freeze (Round Toy Contract line 28) still binds them: saving stores `Game.Data` as it is, and
  rewards use the existing `Game.grantSeconds`. All existing specs pass unchanged, including `Pacing` and the 54
  `Game` cases. The only exceptions are the specs a package owns and amends for a reason this spec states.
- **Server Base.**
  - Part counts, names, classes, sizes and positions stay. Golden keeps `boot.pieces = 5`, `boot.beam = 2`,
    `chunk1.facts.*.baseParts = 39`, `chunk1.classesWhenFull` (Folder 2, Model 16, Part 312, PointLight 8,
    SpawnLocation 8), the bounds and the lighting triad. `GoldenGuard.spec` is untouched and must pass.
  - Only the Base's **Color and Material** change, on the server, through `Palette` and `BoardSkin` in
    `YardBlueprint` (D59 item 5).
- **Lighting.** `ClockTime 0`, `Ambient [0.6, 0.6, 0.75]` and `GlobalShadows false` stay. Nobody writes them.
- **Boot.** Both Main files keep `STAGE = "round"`. `CHUNK` goes from `"P1"` to `"P2"`, and only the lead
  changes it.
- **Plots.** `ToyWorld.MAX_PLOTS = 8`, which keeps the 8-plot ring.
- **Input.** The tap verb is unchanged: act on release, with a hold decided at `HOLD_SECONDS = 0.45`.
- **Wire protocol.** It is unchanged except for one new RemoteEvent, `SetSettings`, and one new `Round` command,
  `"next"`. `Net` and `StateService` are not edited.
- **Unstarted services.** `MonetizationService`, `StoreService`, `WorldService` and `EventsService` stay
  unstarted. `Telemetry` is not edited; `FunnelService` calls its existing `Telemetry.funnel` and
  `Telemetry.custom`. The stand-in stubs `AnalyticsService` (4.3), so `Telemetry`'s own `[Telemetry] ... failed`
  warn never fires in a dry run; that warn is not whitelisted and stays a failure.
- **Pins.** Every pinned Route A value stays, except the ones D59 item 11 lists.
- **Experiences.** No production experience, ever, in this pass (D51).

### 1.2 Invariants the checks rely on
Every pass-1 invariant (build/polish/spec.md 1.2) still binds. In particular:
- Nothing is ever parented into `Client.Pieces` or `Client.Beam`.
- On server Base parts, a client may set only `LocalTransparencyModifier` on the 4 `SunseedCage` parts and
  `Color` on the 4 `Trim` parts.
- The reserved names keep their classes and semantics.
- No `Tween.Completed` and no `RenderStepped`.
- Every client module is safe to require in a server Luau Execution.
- Files use LF endings, start with `--!strict` and use literal requires. Parts are made only through
  `BlueprintBuilder`.

Pass 2 adds these invariants:
- **Server authority.**
  - The client never decides an outcome.
  - Rewards, the deal, hints, the funnel and settings are computed or validated on the server.
  - `SetSettings` accepts exactly two booleans.
- **BoardAnswers stay on the server.**
  - No module under `src/shared` or `src/client` requires `src/server/Data/BoardAnswers`. `Round.spec`'s
    existing require of it is a spec, not a module.
  - Hints come from `Round.hint` on the round's own session.
  - The `round` and `result` views never hold a layout string; the hint's single edit is not a layout.
- **RoundPurity.** `Round`'s require closure stays exactly the contract's 11 modules.
  - `Deal`'s closure is `{ Deal, BoardPool, Balance, Rng, RoundHistory }`.
  - `RoundPay`, `RoundHistory`, `ProfileSchema`, `Storable` and every `src/server` module are unreachable from
    `Round`.
- **Nothing bought can change a round.** A reward is `Game.grantSeconds(slot.session, seconds, nil)`: the
  yard's base rate (yard rate times the earned permanent multipliers, from rays and atlas pages) times seconds.
  It never uses a pass, a product or a live boost.
- **Log lines.**
  - Every log line a check reads is a `warn` that starts with `[Glowyard] `.
  - The new prefixes `DATA `, `VISIT `, `FUNNEL `, `SETTINGS `, `BOOT-WAIT ` and `CUE ` are whitelisted in
    `engine_standin.luau`. `ROUND event=reward` and `ROUND event=hint` are covered by the existing `"ROUND "`
    entry.
  - `FULL` is **not** whitelisted. Only `dryrun_save` scenario f expects it.
- **Signal handlers.** Every Signal handler is guarded (Signal's xpcall). Handlers of
  `DataService.onReleasing`, `YardService.onFinalizing`, `RoundService.onEnded` and `RoundService.onHome` never
  yield.
- **U6, no words of instruction.**
  - Cues are ghosts, rings, pulses and icons.
  - Numbers are allowed: "+N", H:MM:SS and the points count.
  - `Next` is an icon. The existing `Home` label stays.
- **UI sizing.** Text sizes come from `TextRoles`. Every button is a `Kit.button` with `MinSize >= 44 x 44`.
- **Client parts.** New client-only parts live in `Client.Board` (new), `Client.Ghost` or `Client.Dress`. The
  board recolour is server-side, so the 1.2 client exception is not widened.
- **The profile.**
  - `profile.game` is always `slot.session.data`, never `YardService.synced(slot).data`.
  - It never holds a `board` field; `ProfileSchema.repair` removes one.
  - `profile.rounds` is always `slot.history`.
- **Away pay before settle.** `Game.collectAway` runs inside `YardService.open`, before the slot enters
  `slots`, so it runs before the first settle (MAX_ONLINE_GAP 300).
- **Reward landing.** One non-yielding block in `RoundService`'s core `finish` does all of: `Round.finish`,
  `RoundPay.quote`, `RoundHistory.record`, `RoundPay.commit`, `Game.grantSeconds`, and `slot.lastPay`.
- **DataStore.**
  - UpdateAsync is the only write.
  - The session lock lives in the envelope, with a 600 s expiry.
  - BindToClose has 30 s; `CLOSE_BUDGET_SECONDS` is 25.
  - The per-server budget is `60 + 40n` per minute.
  - Transforms never yield and do no arithmetic.
  - `Storable.check` runs inside both transforms.
- **Stores.**
  - Studio never writes `GlowyardProfiles_v1`.
  - DEV saves never reach production (D51).
  - `tools/cloud/data.sh` refuses every universe except DEV.

---

## 2. Decisions

### 2.1 D59 (lead appends to `vault/06 Log/Decisions.md` after D58)

```
### D59 — Pass 2: saving, round rewards, Next and the guided hint, the board look, teaching past the first mirror, the away moment, a sound toggle (2026-12-17)
The owner, after polish pass 1: "Start pass 2." Pass 2 is built from build/pass2/spec.md (the synthesis of the pass-2 proposals) by the PC session, which keeps the publish-ready claim.
1. **Saving and round rewards come before the Round Toy gate.** D25's stage order, D56 item 2 ("The yard is frozen at what chunks 1-3 built until that gate") and D29's freeze are relaxed for exactly the items in this entry. The R4 items "the DataService review and SMOKE-3 in the game; the save gains played boards, personal bests, medal counts; Glow from rounds into the yard with the daily cap and the first-round grant" move into pass 2. The league window stays in R4. D57's "R2 resumes after the pass-1 phone check" is waived: the pass-1 phone check runs inside the pass-2 phone script. The Round Toy gate is run on the pass-2 build: its marks are read with rewards, Next and saving on, and "points rising from round 1 to round 3" is compared within one recipe (a Classic 5 round is never compared with a Tight 5 one).
2. **Saving is live on DEV only.** Store `GlowyardProfiles_v1` in the DEV experience (D51), schema version 0, with the template in build/pass2/spec.md. In Studio the in-memory mock is used, unless the Workspace attribute `GlowyardStudioSaves` is true, and then the store `GlowyardProfiles_v1_studio`; Studio never writes the phone store. A server whose code is older than a stored profile refuses it and kicks with a rejoin message instead of writing it. A profile with a wrongly typed field is repaired, not refused. Every DEV publish is followed by restarting the servers. DataStore use stays as before: UpdateAsync only, the session lock with its 600 s expiry, BindToClose with 30 s, and the per-server budget of 60 + 40n per minute.
3. **A finished round pays Glow into the yard:** Bronze 120 s, Silver 180 s, Gold 240 s, Sun 300 s of the yard's base rate, never scaled by anything bought; no medal pays nothing. The first round that scores (no earlier recorded round scored any points) pays at least 180 s. The first 15 paid rounds each UTC day pay in full; later ones pay 25%. The reward lands in the same step that records the round, so a save holds both or neither. A round still in progress when the player leaves or the server closes is ended as Done if the player made at least one edit, and is then recorded and paid like any finished round; an untouched round is dropped, unpaid and unrecorded. A board counts as played when its round begins. Round rules, par and the medal thresholds do not change.
4. **Next and Deal ship** (Round Toy Contract R2 rules 1-4, on the saved history). The guided round's hint is one place, flip or pick-up step that raises the best, shown at GO and after each 10 s stall, at most 8 per round, computed by `Round.hint` from the round's own session and never from BoardAnswers. Pair hints, move hints, the Recipe row and the Keeper's line are pass 3. With no Recipe row, Next follows Deal rule 1 with no `want`: Classic 5 after the 2nd medal, and with no chip a player cannot go back to Tight 5 until pass 3. Single-step hints raise the best and reach Bronze but do not light a crossing (a probe: 0 of the 13 easy Tight 5 guide boards), so D27's crossing lesson moves out of the guided round: it is the yard walk of item 6, at home, inside the first two minutes, and Play's pulse waits while that walk is in progress (at most 120 s).
5. **The board look changes server Base colours and materials** through `Palette` and `BoardSkin` in `YardBlueprint`. Part counts, names, sizes and positions stay (base 39, pieces 5, beam 2, classesWhenFull). Rock shadows, geode tips and the crossed marker are client-only parts in `Client.Board`.
6. **Teaching past the first mirror is derived from the yard's state and the saved round history.** No onboarding flags are saved. The yard walk (a crystal, two mirrors, one pick-up, one mirror) lights the first crossing; it ends itself once a crossing is lit or a walk tile holds some other piece. The idle buy cue stops once any crystal has been upgraded. A tap on a cued tile places the cued piece at the cued orientation.
7. **One sound toggle** that cycles all sounds on, music off, all off; saved in the profile as two booleans (music; all other sounds). The D57 sound approval still applies.
8. **The away moment.** When the time away is 60 s or more, an AwayPanel shows the Lantern's pay once per visit: the time and "+Glow", with no words. The Lantern stays 8 hours; its pay is measured on DEV (VISIT and FUNNEL lines, the phone script) before any change.
9. **Release blockers in pass 2:** the 9th player is kicked before any load, and serverSize is 8; a 7-step onboarding funnel (AnalyticsService, each step once per profile, in order) and two yard milestones (the second crystal, the first crossing) reported as custom events, once per profile; Loading waits up to 75 s while the save loads.
10. **Not authorised:** the shop or monetization going live (MonetizationService and StoreService stay unstarted), a production experience, invite (D40), badges, any change to round rules, par or medal thresholds, and any change to the Lantern's 8 hours. Owner-only: the store page, the ratings questionnaire, sound approval, the production experience, the approval of the board look (D52; the pass-2 board look is a DEV candidate until the owner approves it on the phone), and every deletion of a DEV profile (`data.sh delete` marks the entry deleted, the next join starts fresh, and Roblox purges it after 30 days; it runs only after the owner's yes in chat for that profile).
11. **Pinned values that change:** Kit.ROUND1 `glowAfter1` 218.5 becomes 563.5 and `glowAfter2` 230 becomes 575.0, because round 1's Sun now pays 300 s x 1.15/s = 345 Glow and round 2's 211 points earn no medal. The ROUND-1 driver begins boards 1001, 1002 and 1003 by id (`Kit.ROUND1.boards`), because `RoundService.pick` deals through Deal. SMOKE-1's module count goes from 39 to 46. Golden `boot.chunk` goes from P1 to P2. Golden's five `bootModules` lists gain the modules the Main files now require (DataService, ProfileSchema, SettingsService, FunnelService; AwayPanel), and `Kit.ROUND1.hud` gains `SoundToggle` and `Next`, because pass 2 boots them. No other pinned value moves.
*Why:* the owner wants a publishable game, and a game that forgets the player cannot be published. Saving is the one change that can lose a player's progress, so it comes first, behind an adversarial review, a harness, a Route A task on a throwaway store and a read-back of a real phone save. Rewards, Next and the guided hint are what make a saved round history worth having. The board look answers the lead's v20 review (near-black tiles, invisible rocks and geodes, brown dull crystals, a ghost that reads as a glowing ball, islets invisible before first light).
```

### 2.2 Contract amendments (the lead pastes them; exact old text, then new text)

**A1. Round Toy Contract line 28 (the yard freeze).**
- Old: "**The yard is frozen (D56).** The only yard changes allowed are the ones this page names: one optional
  field in `Game.Data` (3.3), `YardGen.board` (3.3), the park and unpark of the yard session (3.7), and the Play
  button."
- New: the same, then "**D59 (pass 2)** adds: saving the yard (`profile.game` is `Game.Data` unchanged), Glow
  from rounds through the existing `Game.grantSeconds`, the board's colours and materials in `YardBlueprint`, and
  the cues of Yard Toy Contract rule 4 as amended. `Game`, `BeamSim` and `Accrual` are still not edited."
- The rest of the line stays as it is.

**A2. Round Toy Contract line 36 (RoundPurity).**
- Old: "The same check runs for `Deal` (R2: `Deal`, `BoardPool`, `Balance`, `Rng`, plus `Round`'s set if it
  requires `Round` for types)"
- New: "The same check runs for `Deal` (R2: `Deal`, `BoardPool`, `Balance`, `Rng`, `RoundHistory`, plus
  `Round`'s set if it requires `Round` for types). **D59:** `RoundPay` and `RoundHistory` are never reachable
  from `Round`; the spec asserts it."

**A3. Round Toy Contract line 165.**
- Old: "One round per player, on demand, on the player's own plot. No saving, no records, no Daily Board, no
  league, no Glow reward (all R4 and later). The server owns every session, as in the yard."
- New: "One round per player, on demand, on the player's own plot. **Amended by D59:** the round history
  (played boards, medal counts, personal bests, the day's paid-round count) is saved in the profile, and a
  finished round pays Glow into the yard (build/pass2/spec.md 3.2). No records, no Daily Board, no league (R4
  and later). The server owns every session, as in the yard."

**A4. Round Toy Contract line 461 (`close`).**
- Old: "drops a parked round with the slot; nothing is saved (no saving before R4)."
- New: "drops a parked round with the slot. **D59:** before `close`, the player layer's `YardService.finalize`
  lets RoundService end a touched live round as Done (recorded and paid) and bring an ended round home; an
  untouched live round is still dropped. The core `close` is unchanged, so ROUND-1 step 10 holds."

**A5. Round Toy Contract lines 758-759 (Deal signatures).**
- Old: `Deal.unlocked(results: { Round.Result }): { string }` and
  `Deal.next(results: { Round.Result }, key: number, want: string?): Pick`
- New: `Deal.unlocked(history: RoundHistory.History): { string }` ("tight5", then "classic5" once
  `RoundHistory.medalCount(history) >= unlockClassic`) and
  `Deal.next(history: RoundHistory.History, key: number, want: string?): Pick`.

**A6. Round Toy Contract lines 767-769 (Deal rules 2-4).**
- Rule 2: "(count of `results`)" becomes "(`history.n`, rounds finished over all visits)".
- Rule 3: "`fork(#results + 1)`" becomes "`fork(history.n + 1)`".
- Rule 4:
  - "(unplayed = not in `results`)" becomes "(unplayed = not in `history.played[recipe]`)".
  - "the least recently played one" becomes "the least recently played one, `history.played[recipe][1]`. A
    board counts as played when its round begins (`RoundHistory.saw`)".

**A7. Round Toy Contract line 337 (`Round.hint`) and line 521 (the hint search).**
- Line 337: append "**D59 (pass 2):** `Round.hint` searches single edits only, of type `place`, `flip` or
  `pickup` (moves have no gesture yet), from `Round.edits` in its order, and returns the first with the highest
  rate above `bestRate + 1e-9`. Pairs come back in pass 3. `Round.step` is unchanged."
- Line 521: append "**D59:** the first hint is due at GO (`hints == 0` and `stallFrom == startsAt`), and later
  hints after `stallSeconds` without a gain or a hint, at most `Balance.round.hintMax` (8) per round. The search
  is synchronous; it costs at most 0.6 ms in Lune on the 44 guide boards."

**A8. Round Toy Contract line 794 (R2 "Leaves out").**
- Old: "**Leaves out:** records, record ghosts, the Daily Board, the league, saving the played list (a rejoin
  starts over)."
- New: "**Leaves out:** records, record ghosts, the Daily Board, the league. **D59:** the played list is saved,
  so a rejoin continues it. Pair hints, move hints, the `Recipe` row and the Keeper's line (`Reveal`) move to
  pass 3."

**A9. Round Toy Contract line 864 (gate procedure).**
- Old: "Between testers the owner leaves the game completely, so each starts from a fresh yard and an empty
  round history."
- New: "With saving (D59), leaving no longer resets a player. Each tester plays on their own account (early
  testers can be invited to DEV, Owner Track.md:114), or, between testers on a shared account, the lead runs
  `tools/cloud/data.sh delete <userId> --yes` on DEV after the owner says yes in chat. Either way each tester
  starts from a fresh yard and an empty round history."

**A10. Round Toy Contract line 881.**
- Old: "- **R4 Saving and rewards:** the `DataService` review and SMOKE-3 in the game; the save gains played
  boards, the league window, personal bests, medal counts; Glow from rounds into the yard with the daily cap and
  the first-round grant."
- New: "- **R4 Saving and rewards:** moved into pass 2 by D59, except the league window, which stays here."

**A11. Round Toy Contract line 632 (the Lune-only specs).**
- Old: "Lune-only specs, skipped by the in-engine spec run: `Pacing`, `Signal` (as today) and `RoundPurity`."
- New: "... `Pacing`, `Signal`, `RoundPurity` and, from D59, `DataService` (it runs `tests/lib/ServerSandbox`,
  which reads files)."

**A12. Yard Toy Contract line 747 (the crossed part).**
- Old: "`Result.crossed: { [number]: boolean }`, the tile keys of crystals lit on both axes (`crossLit` stays the
  count). A crossed crystal gets one extra part named `Crossed_<x>_<y>`"
- New: "**D59:** `BeamSim` is not changed. `YardDress.crossed(result, pieces)` derives the crossed crystals from
  `result.segments`, and its spec proves the count equals `crossLit` on all 120 par layouts. A crossed crystal
  gets the client-only parts `Crossed_<x>_<y>_h` and `Crossed_<x>_<y>_v` in `Client.Board`, never in
  `Client.Pieces`."

**A13. Yard Toy Contract line 766 (cue rules).** Append: "**Amended by D59 (pass 2):**
- Rule (1b): while no crystal has ever been lit and no crystal is on the board, the cue is a ghost crystal on
  (3,5) when a crystal is in the bag.
- Once a crystal has been lit, rules (2)-(5) run only while the plot is at home. No Glow count ends them: the walk
  ends itself once a crossing is lit or a walk tile holds another piece, and rule (5) stops once any crystal has
  been upgraded.
- Rule (3)'s `crossingMove` is not built.
- Rule (4)'s starter pattern becomes the ordered walk `Balance.firstMinute.teach.walk`: crystal (2,3), `m1@4,3`,
  `m0@4,5`, pick up (3,3) (the `holdPiece` cue, then a pulse on `PickUp` once (3,3) is selected), `m1@2,5`. Its
  income never drops: 1.15 > 2.21 > 2.21 > 2.21 > 2.50 > 3.80 per second. A mirror step is done only at its own
  orientation; a walk mirror the player turned gets the flip cue. A tap on a cued tile places the cue's piece at
  the cue's orientation, and a crystal cue first points at `Tray_crystal` until the crystal is held. This walk is
  D27's crossing lesson (D59 item 4).
- Rule (5)'s cues are `Tray_crystal` (when a crystal is in the bag, or affordable under the cap) and an upgrade:
  a ring on the cheapest upgradable crystal, then `Upgrade` once it is selected (no Expand button exists yet). It
  never shows while the walk applies.
- In round mode, while `history.n < teach.roundCueRounds`, the round cue applies (build/pass2/spec.md 3.4)."

**A14. Pass-1 spec (build/polish/spec.md) 1.1 and 1.2.**
- 1.1, "Game rules, economy, prices, `Round` logic, save data, `Balance` values that exist today. Pass 1 adds
  exactly one key ..." becomes "See build/pass2/spec.md 1.1 (D59): three new `Balance` keys, and the save data
  is the D59 template."
- 1.1, "`YardBlueprint`, `ToyWorld`, `YardService`, `RoundService` and all of `src/server` are not edited"
  becomes "`ToyWorld` is not edited. `YardBlueprint` changes only colours and materials (D59). `YardService`,
  `RoundService` and `DataService` change as build/pass2/spec.md says."
- 1.1, "Only `CHUNK` changes: `"R1"` becomes `"P1"`" becomes "... `CHUNK` is `"P2"` (pass 2)."
- 1.2, "No new warn lines except `"[Glowyard] SCENE "`" becomes "Pass 2 adds exactly the warn prefixes of
  build/pass2/spec.md 3.9, each whitelisted in `engine_standin.luau`."
- 1.2, "Specs require only src/shared modules and no @lune/* library; otherwise the engine spec run reports a
  skip" gains "**except `DataService.spec`**, which is Lune-only and listed in `Kit.ALLOWED_SKIPS`."
- 1.2, "Pulse.Enabled is true before the first round and false after it" becomes "`Pulse.Enabled` is true while
  the saved `history.n == 0` and the teaching walk is off, complete, or 120 s old (build/pass2/spec.md 3.4.4), and
  false after the first finished round."
- 4.2 (the `Client` folder line): add `Board`.

**A15. Pass-1 spec section 6.** Add the rows of section 7 below.

**A16. First Playable Contract.**
- Template (lines 35-43): replace with the template in 3.1.2.
- Join (line 167): replace with the sequence in 3.1.7. The plot is reserved **before** the load,
  `MonetizationService` is not called (it is unstarted), and `collectAway` runs inside `YardService.open`
  before the slot becomes visible to the tick.
- Leave (line 168): replace with "`finalize` (RoundService ends a touched round and brings an ended one home;
  settle) → profile counters → `onClosing` → free the plot → `DataService.releaseAsync`; the same `finalize`
  runs from `DataService.onReleasing` at close."
- Boot order (lines 185-189, review finding 13): replace the server line with "`Net.setupServer()` →
  `StateService` → `ToyWorld` → `DataService.init` and `start` (BindToClose is bound before any join) →
  `YardService` → `RoundService` → `SettingsService` → `FunnelService`, each `init` then `start`.
  `MonetizationService`, `WorldService`, `EventsService` and `StoreService` stay unstarted (D59 item 10)", as
  build/pass2/spec.md 6.3 (a) and (b) wire it.

**A17. Owner Track.md.**
- O4 (lines 44-50): fix the stale DataStore-scope note. The DEV key already has every data store permission
  (Handoff to the PC session.md:18).
- Line 116: add that Studio saves go to `GlowyardProfiles_v1_studio`, and only with `GlowyardStudioSaves`.

**A18. D27's crossing lesson (review finding 42).**
- Competitive Rounds Proposal lines 199 and 290 ("One crossing ghost after a 10 s stall"; "guided round 1 with its
  crossing ghost") and Round Toy Contract lines 749 and 788 (hints "light a crossing after `crossStep` hints"):
  append "**D59 (pass 2):** single-step hints (A7) raise the best and reach Bronze, but they do not light a
  crossing (a probe: 0 of the 13 easy Tight 5 guide boards). D27's crossing lesson is the yard walk at home (Yard
  Toy Contract rule 4 as amended by A13), and Play's pulse waits for it (at most 120 s). The guided round's
  `Round.spec` and ROUND-2 marks are build/pass2/spec.md 5.2's: each hint raises the best and the round ends at
  Bronze or better. Pair hints, which can cross, come back in pass 3."

### 2.3 LEAD DECISIONS (each "must decide" item, with the recommended answer)

Each decision below is final for the build unless the lead overrides it before step 0. An override must be
written into section 12 (added after integration) with its reason, in the pass-1 spec's style.

| # | Question | **LEAD DECISION** (recommended) | Why |
|---|---|---|---|
| L1 | Which proposal is the base? | **safe**, with grafts from keep and feel (section 11) | The judges disagree; the summed totals are 71, 68 and 62 |
| L2 | Reward values | Bronze 120 s, Silver 180 s, Gold 240 s, Sun 300 s of base rate. No medal pays 0. The first round that scores (no earlier recorded round scored: `RoundHistory.bestEver(h) == 0`) pays at least 180 s. 15 a UTC day in full, then 25% | The design values (Competitive Rounds Proposal.md:175-179). A no-medal payout would make a quick Done farm Glow |
| L3 | How Glow is granted | `Game.grantSeconds(slot.session, seconds, nil)`: base rate, no live multiplier | Uses a function that already exists (the yard stays frozen), and nothing bought can scale it |
| L4 | A round in progress at leave or close | `edits > 0`: end as Done, record, pay. `edits == 0`: drop, no record, no pay. The board counts as played at begin either way | Leaving is never worth more than Done (it *is* Done), a tapped-through round is not lost, and leaving cannot re-roll a board |
| L5 | Where the reward lands | At `finish`, in the recording block, never at Home | A leave from the results screen keeps the reward; Home pays the away time once |
| L6 | Keep the 8 h Lantern (a starter yard gets 33,120 Glow after 8 h) | **Keep.** Measure it with the VISIT, FUNNEL and reward lines and the phone script, then the owner decides | D59 does not authorise balance changes |
| L7 | Studio saving | The mock by default. With the Workspace attribute `GlowyardStudioSaves = true`: `GlowyardProfiles_v1_studio`. Never the phone store | A Studio crash must never lock a phone profile, and a beginner owner should not hit DataStore errors in Play Solo |
| L8 | `game.JobId` | Read it in a pcall. Empty or failing gives `"studio"` | The stand-in throws on it (critic probe), and Route A tasks may differ |
| L9 | Schema newer than the code | Kick with `MESSAGE_NEWER` and write nothing, in both the acquire and the write transform | Old servers stay up after a publish |
| L10 | A wrongly typed field | Repair (`ProfileSchema.repair`, `Game.open`, `RoundHistory.repair`). A value that is not an envelope keeps today's "untouched + kick" | Repair keeps players in; overwriting unknown data is unsafe |
| L11 | Lock expiry | Keep 600 s. Add `data.sh unlock` on DEV (only for a lock more than 300 s old on server time whose job is not a running server, with the etag; 3.1.13), the `DATA event=kick reason=locked` line, and Loading's 75 s wait | A shorter expiry risks two writers, which is worse than a lockout |
| L12 | Board look route | **Server recolour** through `Palette` and `BoardSkin` in `YardBlueprint.base`, Color and Material only, with counts unchanged. Client-only extras in `Client.Board`. No client recolour of Base parts | Judge 2 leaned to feel's client skin. This keeps feel's colours, contrasts, shadows, geode tips and crossed marker, but drops the client skin, because: (a) the stand-in has no `ChildAdded` (pass-1 spec 4.7), which feel's skin needed; (b) the HaloInner occluder must match the tile colour, which one shared `BoardSkin.tileColor` guarantees; (c) the pass-1 1.2 client exception stays as narrow as it is; (d) golden pins no colour (critic), so this moves no pin |
| L13 | Crystal tier ladder | **Adopt** feel's table for tiers 2-15. Tier 1 and the top tier are unchanged. Lit caps use 0.3 toward `beamFocused` | It fixes pass-1 12.1's open "tier 2 and 3 caps both read lime"; it changes only colours, and no pin reads them |
| L14 | Ghost look | Feel's flat ghost (Neon footprint and bar, Glass pane, never ForceField) plus a true ring (Neon disc plus a tile-coloured occluder). Ghost Neon transparency at least 0.45, to stay under the bloom | The lead's "white glowing ball" is ForceField plus bloom |
| L15 | Hints | Guided round only. Single `place`, `flip` or `pickup` edits that raise the best. At GO, and after each 10 s stall. At most 8. No pairs, no moves, never BoardAnswers | Moves have no gesture. Probe: 3-4 hints on every guide board, each a gain, ending at Bronze, 0.59 ms worst |
| L16 | Results layout | Next above Home: Next is primary (icon) at 0.60-0.82 of the right column; Home is secondary at 0.84-1.0, where it is today | Home keeps its place (the pins and the owner's habit); Next is the big target |
| L17 | Recipe chip | **Defer to pass 3.** Next follows Deal rule 1 with no `want`. Without the chip, Classic 5 is permanent after the 2nd medal until pass 3: a player cannot go back to Tight 5 | Fewer UI moving parts; the Classic 5 unlock still happens. The Round Toy gate compares points within one recipe (D59 item 1) |
| L18 | Reward feedback | Ship the reward row with a count-up (0.9 s after the ceremony's last beat, then `coins` and a pop) | Grafted from feel and keep |
| L19 | Sound toggle | **One** icon toggle in the Hud's right column, `SoundToggle` at 0.59, cycling all on, music off, all off (3.6). Not a separate ScreenGui | Two 44 px toggles overlap by 4.8 px between Tray and Play at the worst inset (safe height 280 px); one fits with 25 px on each side. A Settings ScreenGui above Results would overlap Next (0.60-0.82); Results is up for seconds only |
| L20 | The away moment | keep's `AwayPanel` (ScreenGui `Away`, DisplayOrder 6), fed by the `away` key, shown once per visit at 60 s or more | Grafted from keep; the module already exists as a skeleton |
| L21 | Onboarding state | Derived from state; no flags saved. The only teaching-related saved fields are `funnel` and `funnelYard` (analytics, never read by a cue) | Critic contradiction resolved toward the teaching map |
| L22 | Funnel | 7 steps (joined, lit, round, finished, medal, next, returned), reported in order only: a step is reported only once every earlier step has been reported. The yard milestones `crystal2` and `crossed` are custom events, once per profile, outside the order. No `star` step (stars are chunk 5, not built) | Ordered reporting matches AnalyticsService semantics (skipped steps count as done); a step some players never reach (a crossing) would hold back every later step |
| L23 | MonetizationService for receipt safety | Stays unstarted; the template keeps `receipts`, `passGrants` and `products` | Not authorised (D59 item 10) |
| L24 | Capacity | FULL kick before any DataStore request, plus `serverSize = 8` by PATCH and a read-back | The kick is the backstop when a friend joins or for private servers |
| L25 | DEV tooling | `data.sh get`, `list`, `unlock` and `delete`, fenced to the DEV universe. `delete` marks the entry deleted (the next join starts fresh; Roblox purges it after 30 days), needs `--yes` and the owner's yes in chat for each profile | Deleting a player's progress is the owner's call |
| L26 | Crossed detection | Derived in `YardDress.crossed` from `result.segments`. `BeamSim` is untouched | The yard freeze; the spec proves equality with `crossLit` over 120 par layouts |
| L27 | Pass-1 phone check | Folded into the pass-2 phone script (section 8) | D57's gate is waived by D59 item 1 |
| L28 | The asleep board, dawn ripple and lit-path tint (feel) | **Out of scope.** Islets are lifted with colour and atmosphere instead | Each needs a client recolour of server Base parts (L12) |
| L29 | Where the walk's order comes from | safe's walk (crystal, `m1@4,3`, `m0@4,5`, pick up (3,3), `m1@2,5`) | Probe: the rate never drops. keep's order drops to 1.06, and feel's crossing pattern never crosses |
| L30 | How a tap meets a cue (review finding 35) | A tap on a cued empty tile places the cue's piece at the cue's `o` (`BuildController.setTapCue`); elsewhere `Game.bestOrientation` stays. `BuildController` moves to P4 | Through plain taps the walk is impossible: `bestOrientation` gives `o = 0` at (4,3), (4,5) and (2,5), and no order of the five steps both keeps the rate and crosses (a probe over all 120 orders) |
| L31 | D27's crossing lesson (review finding 42) | The yard walk is the crossing lesson; `mirrorFrom` 20 s; Play's `Pulse` waits for the walk, at most 120 s (A18) | Single-step hints never cross on the easy guide boards; the walk crosses at about 25-40 s for a prompt player |

---

## 3. Design per area

### 3.1 Saving

#### 3.1.1 Adversarial review of DataService (src/server/Services/DataService.luau, 781 lines, never run)

The core is sound:
- The session lock is inside the value, and UpdateAsync is the only write.
- The release transform is idempotent (286-328).
- A pending load is shared and can be cancelled (691-730, 750-758).
- The first save is staggered (528), and BindToClose has a 25 s budget (609-642).

Each finding below sits on the edges. The probes are in `scratch-safe/probe`.

| # | Finding | Fix (package) |
|---|---|---|
| F1 | **Schema skew.** acquire sets `existing.schemaVersion = #migrations` with no check for a newer stored version (438-447). Probe `ds1.luau`: v1 is rewritten to v0 and the migration runs twice | Add a `"newer"` outcome in both transforms: no write, a kick with `MESSAGE_NEWER`, and a `DATA event=newer` line. Restart servers after every publish (P1) |
| F2 | **ServerSandbox does not run under Lune 0.10.4.** `fs` calls run inside `__index` (yield across a metamethod) | Walk `src` once at sandbox creation into `dirs`/`files` tables; `node()` and `load()` read only those (P1) |
| F3 | **The stand-in cannot run DataService.** The `game.JobId` read throws (662). `GetDataStore` and `BindToClose` are "not a valid member". `Enum.DataStoreRequestType.StandardRead` is missing | pcall around JobId (L8). The stand-in game proxy gets `JobId`, `BindToClose` and an in-memory DataStoreService. `hasBudget` already fails open under pcall (P1) |
| F4 | **Studio locks phone profiles.** jobId is `"studio"`, and Studio API access writes the real DEV store | L7: the mock by default; opt-in `_studio` store (P1) |
| F5 | **The first stored write has `game = false`.** A crash within 60-120 s loses the first visit | `DataService.saveSoon(player)` after creating `game`, after every reward, and after a settings change (P1 API, P5 calls) |
| F6 | **A failed release keeps the lock for up to 600 s** | L11 (P1, P5) |
| F7 | **No storable check.** A mixed or sparse table, a cycle or a non-string key fails the write, then the release, and the player is locked out. What the engine does with a raw NaN or infinity is UNVERIFIED (it may fail, or store a value that does not load back as a number); DATA-1 step 8 records it as a report, with no pass mark (review finding 23) | `Storable.check` in both transforms. An unstorable release writes the last good **stored** copy with the lock cleared (P1) |
| F8 | **DataService warns are invisible to the tools** (`IS_CAUGHT`, session.sh:231-234) | `[Glowyard] DATA` lines for every outcome. session.sh counts the failure events and any `[DataService]` line except `failed (try` as failures (P1) |
| F9 | **The autosave loop keeps Lune alive.** dryrun_round1 has no `process.exit(0)` | Add `process.exit(0)` (P2). Every new dry run ends with `world.close()`, then `process.exit` |
| F10 | `YardService.start` joins existing players inline (451-453) | `task.spawn(join, player)` (P5) |
| F11 | **No joining guard.** PlayerAdded and the start loop can both join one player | A `joining[player]` set (P5) |
| F12 | **FULL is decided after the lock** once loads come first | Reserve a plot before the load; kick before any DataStore request (P5) |
| F13 | **`onClose` may release before PlayerRemoving** (the order is UNVERIFIED) | Everything a save needs runs in the non-yielding `finalize`, from both `leave` and `onReleasing` (P5). The phone script's shutdown step (8.1 step 8) proves it on DEV and records which fired first (review finding 4) |
| F14 | **A transform may run more than once** (creator-docs) | No arithmetic in transforms; the spec reruns them through ServerSandbox `ghostNext` (P1) |
| F15 | **The lock wait plus backoff exceeds Loading's 25 s** | The `GlowyardSave` attribute; Loading waits 75 s; the client prints `BOOT-WAIT` (P5, lead) |
| F16 | The budget enums differ between the engine and Lune | No change. DATA-1 asserts the engine returns numbers (P1) |
| F17 | `leave` returns early without a slot, so a leave during a load never calls `releaseAsync` | `leave` always calls `releaseAsync` (P5) |

#### 3.1.2 Profile template (schema version 0; `src/shared/Logic/ProfileSchema.luau`, P1)

Nothing has ever written `GlowyardProfiles_v1` (critic), so this shape needs no migration.

```lua
ProfileSchema.TEMPLATE = {
	game = false,          -- false until the first yard is made, then Game.Data (Game.newData(userId, now)); never holds `board`
	receipts = {},         -- MonetizationService (unstarted); DataService.init asserts it (648-651)
	passGrants = {},       -- MonetizationService (unstarted)
	products = {},         -- StoreService (unstarted): [productKey] = times granted
	firstJoinAt = 0,       -- os.time() of the join that made `game`
	visits = 0,            -- joins that loaded this profile (+1 at join)
	playSeconds = 0,       -- whole seconds in game over all visits (added at finalize)
	lastLeaveAt = 0,       -- os.time() of the last finalize
	rounds = {             -- RoundHistory.History (3.2.1)
		poolVersion = 1,   -- BoardPool.VERSION when last repaired
		n = 0,             -- rounds finished (recorded), all visits
		started = 0,       -- rounds begun, all visits (n <= started)
		medals = { none = 0, bronze = 0, silver = 0, gold = 0, sun = 0 },
		played = { tight5 = {}, classic5 = {} }, -- board ids, least recently begun first, each at most once
		best = {},         -- [tostring(boardId)] = best points, integer 0..1000
		day = 0,           -- UTC day number that paidToday counts: math.floor(os.time() / 86400)
		paidToday = 0,     -- rounds paid in full on `day`
	},
	settings = { music = true, sounds = true },
	funnel = 0,            -- highest funnel step reported (3.7.2)
	funnelYard = {},       -- [milestone name] = true once reported (3.7.2: crystal2, crossed)
}
```

A full profile is about 4 KB. Every table is a pure array or has only string keys.

#### 3.1.3 Pure APIs (P1)

```lua
-- src/shared/Logic/ProfileSchema.luau   requires: ./RoundHistory
ProfileSchema.STORE_NAME = "GlowyardProfiles_v1"
ProfileSchema.TEMPLATE: { [string]: any }                 -- 3.1.2, deep-frozen
ProfileSchema.MIGRATIONS: { (data: { [string]: any }) -> () } = {}   -- empty in pass 2
ProfileSchema.repair(profile: { [string]: any }): ()      -- in place; never throws or yields. A field of 3.1.2 with the
	-- wrong type gets TableUtil.deepCopy(the template value), never the deep-frozen TEMPLATE table itself (a frozen
	-- table in the profile would make the next write throw); `rounds` goes through RoundHistory.repair (and profile.rounds is set to its
	-- result); `settings` gets booleans; `funnelYard` keeps only string keys with the value true; `game`: a table keeps its fields except `board`, which is removed (Game.open
	-- repairs the rest); unknown keys are kept
ProfileSchema.settingsView(profile): { music: boolean, sounds: boolean }   -- a copy, for the `settings` key

-- src/shared/Util/Storable.luau   requires nothing
export type Why = "nan" | "inf" | "type" | "mixed" | "sparse" | "key" | "depth" | "size" | "cycle"
export type Problem = { path: string, why: Why }          -- path like "data.game.atlas.12"
Storable.MAX_DEPTH = 16
Storable.MAX_NODES = 20000
Storable.check(value: any): (boolean, Problem?)           -- never yields or throws; keys walked in sorted order

-- src/server/Logic/ProfileEnvelope.luau (amended)
ProfileEnvelope.isNewer(envelope: any, codeVersion: number): boolean
	-- type(envelope) == "table" and type(envelope.schemaVersion) == "number" and envelope.schemaVersion > codeVersion
```

`ProfileSchema.spec` (P1) repairs a profile whose every table field has the wrong type, then asserts that no table
in the result is frozen (`table.isfrozen`) and that no table in it is also a table of `TEMPLATE` (identity, walked
recursively), and that writing into each repaired table does not throw.

Storable rules:
- A leaf must be a boolean, a finite number or a string.
- A table is an array (keys exactly 1..n) or a dictionary (only string keys).
- A table reached twice is a `cycle`. More than 16 levels deep is `depth`, and more than 20,000 nodes is `size`.

#### 3.1.4 DataService changes (P1; exact)

1. **The JobId guard (L8).** Line 662 becomes:
   ```lua
   local jobOk, jobValue = pcall(function() return game.JobId end)
   jobId = if jobOk and type(jobValue) == "string" and jobValue ~= "" then jobValue else "studio"
   ```
2. **The Studio store (L7).**
   - `local STUDIO_SUFFIX = "_studio"` and `local STUDIO_SAVES_ATTRIBUTE = "GlowyardStudioSaves"`.
   - In `init`: if `isStudio` and `Workspace:GetAttribute(STUDIO_SAVES_ATTRIBUTE) ~= true`, switch to the mock
     before any request **without** `useMock`'s `[DataService] DataStores are unavailable in Studio (...)` warn
     (DataService.luau:165-171): the default is not a failure. A private `useMockQuietly()` sets the same state,
     and the store line reads `[Glowyard] DATA event=store name=<store> studio=true mock=true why=studio-default
     job=studio`. `useMock` and its warn stay for a real failure.
   - Otherwise, with `isStudio`, the store name is `current.storeName .. STUDIO_SUFFIX`.
   - The existing failure fallback to the mock stays.
3. **The skew guard (F1).**
   - In the acquire transform, between `isValid` (431) and `canAcquire` (434):
     `elseif ProfileEnvelope.isNewer(stored, #current.migrations) then outcome = "newer"; detail = tostring(stored.schemaVersion); return nil`.
   - In the write transform (286-328), the same test makes the transform return nil, and the outcome is
     handled as `"lost"`: forget the record and kick with `MESSAGE_NEWER`.
   - `MESSAGE_NEWER = "Glowyard was just updated. Please rejoin to load the newest version."` (under 500 bytes).
4. **The Storable guard (F7).** As the last step before either transform returns,
   `local ok, problem = Storable.check(envelope)`. When it is not ok:
   - acquire: outcome `"unstorable"`, return nil, and kick with `MESSAGE_UNREADABLE`;
   - save: return nil (the stored value stays) and `saveAsync` returns false;
   - release: if `ProfileEnvelope.ownedBy(stored, jobId)`, then `ProfileEnvelope.release(stored, now)` (the
     signature is `release(envelope, now)`, ProfileEnvelope.luau:93; `now` is the `os.time()` the transform already
     captured at DataService.luau:295) and `return stored, record.userIds` (the last good stored copy, unlocked);
     otherwise nil.
   Each case warns once, outside the transform. `Storable` is a shared module, so DataService requires it as
   `ReplicatedStorage.Shared.Util.Storable`.
5. **`saveSoon` (F5).** It never yields.
   - `SAVE_SOON_SECONDS = 6` and `SAVE_SOON_GAP_SECONDS = 15`.
   - `Record` gains `lastSaveAt: number`, set at a successful acquire and after every confirmed write;
     `dirtySeq: number` (0), raised by every `saveSoon`; and `soonAt: number` (`math.huge`), the earliest pending
     `saveSoon` time.
   - The body:
     ```lua
     function DataService.saveSoon(player: Player)
     	local record = records[player]
     	if record == nil or record.releasing or record.lost then return end
     	record.dirtySeq += 1
     	local at = math.max(os.clock() + SAVE_SOON_SECONDS, record.lastSaveAt + SAVE_SOON_GAP_SECONDS)
     	record.soonAt = math.min(record.soonAt, at)
     	if at < record.nextAutosaveAt then record.nextAutosaveAt = at end
     end
     ```
   - **A `saveSoon` during an in-flight write is kept (review finding 6).** Today a confirmed write sets
     `record.nextAutosaveAt = os.clock() + AUTOSAVE_SECONDS` (DataService.luau:311-313), which would push a
     `saveSoon` made while the request was yielding out to 120 s. So `write` declares `local seq: number = -1`
     before the request, its transform sets `seq = record.dirtySeq` (an assignment, not arithmetic; the last run of
     the transform is the one stored), and on success:
     ```lua
     record.lastSaveAt = os.clock()
     if record.dirtySeq == seq then
     	record.soonAt = math.huge
     	record.nextAutosaveAt = os.clock() + AUTOSAVE_SECONDS
     else
     	record.nextAutosaveAt = math.max(record.soonAt, record.lastSaveAt + SAVE_SOON_GAP_SECONDS)
     end
     ```
   - The existing autosave loop (571-607) does the saving, at most one save per tick.
6. **DATA lines** at the points listed in 3.1.12. The existing `[DataService]` warns stay.
7. **The release transform's already-released case** (review finding 8): see 3.1.12. `Record` gains
   `lastWriteAt: number`, the `os.time()` stamped by this server's last confirmed write.
8. **Nothing else changes:** the constants (46-68), the kick messages (71-78), `onClose`, `loadAsync`,
   `releaseAsync`'s flow, `LOCK_EXPIRY_SECONDS = 600`, and the public API.

#### 3.1.5 Migrations policy
- Pass 2 ships `MIGRATIONS = {}`, so stored version 0.
- Every server from pass 2 on carries the skew guard.
- Each later migration is pure and idempotent, with a spec case that runs it twice.
- **Every change to the saved shape appends a migration, additive ones included** (review finding 10). An added
  field that only `repair` would fill is still a migration (it can be `function(_) end`), because the migration
  count is the schema version: without it, a server from before the change would load a profile that holds the new
  field, keep it as an unknown key on load, and then write it back without the newer server's guarantees. With it,
  `isNewer` refuses the load on the older server (L9). The schema version 0 template of 3.1.2 is the only shape
  that ships without one, because nothing has stored it yet.
- **Restart after every publish.** The lead's publish checklist calls `restartServers` even when no session
  runs (session.sh:97-100 already does it).

#### 3.1.6 YardService core changes (P5; the scaffold lands the types first, section 6 step 0)

```lua
export type Slot = { ...existing fields (YardService.luau:58-71)...,
	history: RoundHistory.History,                           -- always set: profile.rounds live, RoundHistory.new() in tasks
	dealKey: number?,                                        -- RoundService, at the first pick
	lastPay: { seconds: number, share: number, why: string, amount: number }?,   -- RoundService.finish
	finalized: boolean?,                                     -- YardService.finalize
}
YardService.onFinalizing: Signal.Signal<Slot, number, number?>   -- fire(slot, nowUnix, roundNow?) inside finalize; never yields
YardService.open(key: number, name: string, now: number, data: Game.Data?, history: RoundHistory.History?): (Slot?, Game.Away?)
	-- data nil: a starter yard (every existing task call is unchanged). data given: Game.open(data), then
	-- Game.collectAway(session, now) BEFORE slots[index] = slot. The away is returned (nil for a starter)
YardService.finalize(slot: Slot, nowUnix: number, roundNow: number?)
	-- never yields; idempotent (slot.finalized). Sets finalized, fires onFinalizing, then
	-- Game.settle(slot.session, nowUnix) if slot.round == nil
YardService.swap(slot: Slot, round: Round.Round)             -- contract line 440; errors unless an ended round is parked
YardService.openCount(): number
YardService.markDirty(slot: Slot)                           -- player layer: DataService.saveSoon(the slot's player), if any; never yields
YardService.visitLine(event: "join" | "leave", slot: Slot, info: { [string]: any }?): string
```

`close` (196-206) is unchanged. A live round is still dropped there, which keeps ROUND-1 step 10 and the "two
rounds end" check (kit.luau:1693).

#### 3.1.7 Join sequence (YardService player layer, P5)

```lua
local MESSAGE_FULL = "This garden is full right now. Please join another server."
local AWAY_SHOW_SECONDS = 60
local joining: { [Player]: boolean } = {}
local sessionStart: { [Player]: number } = {}
local reserved = 0

local function join(player: Player)
	if slotOf[player] ~= nil or joining[player] then return end                 -- F11
	joining[player] = true
	player:SetAttribute("GlowyardSave", "loading")
	local waitStart = os.clock()
	if YardService.openCount() + reserved >= ToyWorld.MAX_PLOTS then            -- F12: before any DataStore request
		joining[player] = nil
		player:SetAttribute("GlowyardSave", "full")
		StateService.set(player, "ready", false)
		warn(`[Glowyard] FULL plots={ToyWorld.MAX_PLOTS} players={#Players:GetPlayers()}`)  -- text unchanged
		player:Kick(MESSAGE_FULL)
		return
	end
	reserved += 1
	local ok, profile = pcall(DataService.loadAsync, player)                     -- yields
	reserved -= 1
	joining[player] = nil
	if not ok or profile == nil then return end                                  -- kicked, left, or closing
	if player.Parent == nil then task.spawn(DataService.releaseAsync, player) return end
	-- From here to the end: no yield.
	ProfileSchema.repair(profile)
	local now = YardService.now()
	local first = profile.game == false
	if first then
		profile.game = Game.newData(player.UserId, now)
		profile.firstJoinAt = now
	end
	profile.visits += 1
	local slot, away = YardService.open(player.UserId, player.DisplayName, now, profile.game, profile.rounds)
	if slot == nil then                                                          -- impossible while `reserved` is held
		warn(`[Glowyard] FULL plots={ToyWorld.MAX_PLOTS} players={#Players:GetPlayers()}`)
		task.spawn(DataService.releaseAsync, player)
		player:Kick(MESSAGE_FULL)
		return
	end
	slotOf[player] = slot
	sessionStart[player] = now
	-- spawn location as today (YardService.luau:311-315)
	StateService.set(player, "plot", slot.index)
	StateService.set(player, "settings", ProfileSchema.settingsView(profile))
	StateService.set(player, "history", RoundHistory.view(slot.history))
	if away ~= nil and away.seconds >= AWAY_SHOW_SECONDS then
		StateService.set(player, "away", { seconds = away.seconds, gain = away.gain, full = away.full })
	end
	YardService.publish(player)
	StateService.set(player, "ready", true)
	player:SetAttribute("GlowyardSave", "ready")
	warn(YardService.visitLine("join", slot, { first = first, visits = profile.visits, away = away, waitMs = (os.clock() - waitStart) * 1000 }))
	YardService.onOpened:fire(player, slot.session)
	if first then DataService.saveSoon(player) end                              -- F5
end
```

`start()` uses `task.spawn(join, player)` for players already present (F10), and `PlayerAdded` connects to
`function(p) task.spawn(join, p) end`.

#### 3.1.8 Finalize, leave and close (P5; the RoundService handler is P2)

```lua
-- Player layer. Never yields. Called from leave and from DataService.onReleasing; twice is harmless.
local function fold(player: Player, slot: Slot)
	local now = YardService.now()
	YardService.finalize(slot, now)                 -- RoundService ends a touched round (L4), then the settle
	local profile = DataService.get(player)
	if profile ~= nil then
		local start = sessionStart[player]
		if start ~= nil then
			profile.playSeconds += math.max(0, now - start)
			sessionStart[player] = nil
		end
		profile.lastLeaveAt = now
	end
end

local function leave(player: Player)
	local slot = slotOf[player]
	if slot ~= nil then
		local roundState = if slot.round == nil then "none" elseif slot.round.endedAt == nil then "live" else "ended"
		fold(player, slot)
		warn(YardService.visitLine("leave", slot, { round = roundState }))
		YardService.onClosing:fire(player, slot.session)
		slotOf[player] = nil
		YardService.close(slot, YardService.now())  -- frees the plot at once
	end
	joining[player] = nil
	DataService.releaseAsync(player)                -- yields; cancels a pending load; no-op after close released it (F17)
end

-- in start():
DataService.onReleasing:connect(function(player: Player, _profile: any)
	local slot = slotOf[player]
	if slot ~= nil then fold(player, slot) end
end)
```

**The RoundService handler (P2), connected in `RoundService.start()`, and public for tasks:**

```lua
-- Never yields. A live round with edits > 0 ends as Done and is recorded and paid (L4); an ended round comes home;
-- an untouched live round is left for close to drop (its board is already in `played`, `started` already counted).
function RoundService.finalize(slot: Slot, nowUnix: number, roundNow: number?)
	local round = slot.round
	if round == nil then return end
	if round.endedAt == nil and round.edits == 0 then return end
	RoundService.home(slot, roundNow or RoundService.clock(), nowUnix)
end
-- start(): YardService.onFinalizing:connect(RoundService.finalize)
```

**Close (BindToClose).** `DataService.onClose` is unchanged:
1. It sets `closing`.
2. It spawns `releaseAsync` for each record. Each one fires `onReleasing` synchronously, which runs `fold`, and
   only then queues the release write.
3. It waits up to 25 s.

A load still in progress returns nil and gives its lock back. If a later PlayerRemoving runs `leave`, its fold is
a no-op (`finalized`), and its `releaseAsync` waits for the queued one.

**A round at leave or close:**

| State | Record | Reward | `started` / `played` | Yard income |
|---|---|---|---|---|
| At home | n/a | n/a | n/a | Settled at the fold |
| Live, `edits > 0` | `n + 1`, medal, best | By medal, as Done (L2) | Already counted at begin | `home` runs `unpark`, so `collectAway` pays the parked stretch now |
| Live, `edits == 0` | none | none | Already counted at begin | `settledAt` stays `parkedAt`; the next join's `collectAway` pays it (capped by the Lantern) |
| Ended, results showing | At finish | Already landed at finish | Already counted | `home` brings it home and pays the parked stretch |

`DismissAway` (already in RemoteNames) gets its handler here:
`Net.onServerEvent("DismissAway", fn, { rate = 1, burst = 2 })` clears the `away` key.

#### 3.1.9 How rewards land, so they are never lost or doubled
1. **One synchronous block** in RoundService's core `finish` (3.2.4). A save is a snapshot of `profile`, which
   holds the same tables, so it has both the record and the Glow, or neither.
2. **Once per round.** `finish` runs only while `round.endedAt == nil` (`tick`, `done` and `home` check this).
3. **No arithmetic in transforms** (F14).
4. **One writer**, because of the session lock. A server that loses the lock stops writing and kicks its player
   (`lost`): a reward is then lost, never doubled.
5. **`saveSoon`** after every reward, through `YardService.markDirty` from the core `finish`. A crash inside the
   6-15 s window loses the reward and the record together.

#### 3.1.10 Lock recovery

| Case | What happens | Wait seen by the player |
|---|---|---|
| Normal leave, then a rejoin | The release clears the lock | 0, up to about 30 s if the release is still in flight |
| Rejoin on the same server | `claimKey` waits for the old release | One write |
| The old server crashed, or its release failed | The lock holds until 600 s after its last refresh. The new server retries for about 30 s, then kicks with `MESSAGE_LOCKED` | Up to about 10 min |
| Studio | Never touches the phone store (L7) | 0 |
| DEV testing | `data.sh unlock <userId>` clears a lock only when it is more than 300 s old on server time and its job is not a running server (3.1.13) | n/a |

#### 3.1.11 Budget
At n = 8 the per-server budget is 380 requests a minute per type. The worst case is about 52 a minute:

| Source | Per minute |
|---|---|
| Loads and releases | 8 per full turnover |
| Autosave | 4 |
| `saveSoon` (at most every 15 s per player) | up to 32 |

The experience-level budget is shared with Open Cloud (`data.sh`); at DEV scale it is far from binding.

#### 3.1.12 DATA and VISIT lines (all `warn`, all start with `[Glowyard] `)

| Line | Where | session.sh |
|---|---|---|
| `DATA event=store name=<store> studio=<bool> mock=<bool> job=<first 8 of jobId>`, plus ` why=studio-default` when Studio uses the mock by default (3.1.4 item 2) | `DataService.init` | summary |
| `DATA event=load key=<key> fresh=<bool> version=<v> tries=<lockTries> ms=<ms>` | load, acquired | summary (max ms) |
| `DATA event=kick key=<key> reason=<locked\|corrupt\|migration\|unavailable\|newer\|unstorable\|error>` | load, each kick | **FAIL**, except `reason=locked` followed later in the same session's logs by a `DATA event=load` for the same key, which is a **WARN** (a rejoin that waited out the lock, the 8.1 step 7 case) |
| `DATA event=save key=<key> ok=<bool> why=<auto\|soon\|manual> ms=<ms>` | after a non-release write (every `soon`/`manual`; every 5th `auto`) | `ok=false` **FAIL** |
| `DATA event=release key=<key> ok=<bool> closing=<bool> ms=<ms>`, plus ` already=true` when the release transform found the lock already gone (below) | after a release write | `ok=false` **FAIL** |
| `DATA event=lost key=<key>` | write transform `lost` | **FAIL** |
| `DATA event=newer key=<key> stored=<v> code=<n>` | either transform | **FAIL** |
| `DATA event=unstorable key=<key> path=<path> why=<why> op=<acquire\|save\|release>` | either transform | **FAIL** |
| `DATA event=orphan key=<key>` | the autosave loop's orphan release (detection at DataService.luau:584-591, release at 602-605) | **FAIL** |
| `DATA event=close records=<n> busy=<n> ms=<ms>` | end of `onClose` | summary |
| `VISIT event=join plot=<i> first=<bool> visits=<n> away=<s> paid=<g, 2 dp> waitMs=<ms>` | join | summary; `waitMs` max |
| `VISIT event=leave plot=<i> round=<none\|live\|ended> glow=<g, 2 dp> playSeconds=<total>` | leave | summary |

session.sh also counts as a failure every `[DataService]` line except the ones containing `failed (try`. Those
are transient retries; the final failure prints its own DATA line.

**A release that finds the lock already gone (review finding 8).** The release transform today returns `lost`
when `ProfileEnvelope.ownedBy(stored, jobId)` is false (DataService.luau:291), and `ownedBy` is false when there is
no lock at all (ProfileEnvelope.luau:84). A release whose first attempt committed but whose reply was lost retries
and finds its own lock gone, which would print `release ok=false` and `lost` for a save that succeeded. So in the
release transform only: a stored envelope with `lock == nil` and `updatedAt >= record.lastWriteAt` (the
`os.time()` this server stamped on its last confirmed write; `Record` gains `lastWriteAt`) is treated as released:
the transform returns nil (writes nothing), and the line is `DATA event=release ... ok=true already=true`. Any other
lock state keeps today's `lost` path. DataService.spec case 19 covers both.

#### 3.1.13 DEV data tool (`tools/cloud/data.sh`, P1)

It uses the Open Cloud v2 data-store entry endpoints, always with the scope named:
`.../cloud/v2/universes/{u}/data-stores/{store}/scopes/global/entries[/{entry}]`, with GET, PATCH and DELETE.

| Command | Behaviour |
|---|---|
| `data.sh get <userId> [--store S] [--raw]` | Prints with jq: `schemaVersion`, the lock (job and age), `game.glow`, `game.layout`, `visits`, `rounds.n`, `rounds.started`, `rounds.medals`, `settings`, `funnel` and `funnelYard`. A tagged non-finite value (F7) prints as `nan` or `inf`. The raw value only with `--raw` |
| `data.sh list [--store S] [--prefix p_]` | Lists the keys. It never sends `showDeleted`, so a deleted entry is not listed |
| `data.sh unlock <userId> [--store S] [--force]` | See "unlock" below |
| `data.sh delete <userId> --yes [--store S] [--force]` | See "delete" below |
| Every command | Refuses unless the universe equals the DEV universe in `tools/cloud/dev.env`. The store defaults to `GlowyardProfiles_v1`; `--store ZZ_*` is allowed for task stores |

**unlock** (review findings 5 and 15). It clears a lock only when no server can still be writing:
1. GET the entry; keep its `etag`, `users` and `attributes`, and read `lock.jobId` and `lock.time`.
2. **Age on server time.** The age is the GET response's `Date` header (parsed as UTC) minus `lock.time`; the PC's
   own clock is never used. It refuses with "lock is <age> s old, under 300 s" unless the age is more than 300 s.
   `--force` does not skip this.
3. **No running server holds it.** It lists the running servers with the same GameServers request `session.sh`
   uses, and refuses with "job <first 8> is a running server" when the lock's job is among them. `--force` skips
   only this step (for when the BETA listing fails).
4. PATCH the same value with `lock = null`, sending the `etag` from step 1 and the same `users` and `attributes`.
   A precondition failure prints "changed since read, not unlocked" and exits non-zero; nothing is retried.
5. Print the change.

**delete** (review finding 21). Open Cloud marks the entry deleted; Roblox purges it 30 days later, and a GET with
`showDeleted` can still see it until then. For the game the effect is what matters: the next join finds no entry
and starts a fresh yard. So the help text and every message say "marks the DEV profile deleted; the next join starts
fresh; Roblox purges it after 30 days", never "permanent". It refuses a profile whose lock is less than 600 s old
(on server time, as above) unless `--force`, so a live session is never pulled out from under a server. It still
needs `--yes`, and the lead runs it only after the owner's yes in chat, one profile per yes.

`tools/cloud/place.sh serversize <n>` (P1) PATCHes
`/cloud/v2/universes/{u}/places/{p}?updateMask=serverSize` with `{"serverSize": n}`, with the same DEV guard. An
HTTP 409 (the place is open in Team Create, review finding 22) prints "close Studio Team Create on DEV, then rerun"
and exits non-zero. The read-back is `check_access.sh`'s place query (check_access.sh:93). It runs at the start of
step 8, before the publish and the restart (6.1, 6.6), so a refusal never leaves a published version running at the
old size.

`mock_cloud.luau` and `mocktest.sh` gain the five endpoints. `mock_cloud` keeps an `etag` per entry (changed by
every write), honours it on PATCH, serves a `Date` header from a fixed clock, and on DELETE marks the entry DELETED
and hides it from GET and list. `mocktest.sh` covers each refusal: a lock 299 s old, a lock whose job is running,
`--force` with a 299 s lock (still refused), an etag mismatch, a delete of a 10 s old lock without `--force`, a
deleted entry absent from list, a 409 from `place.sh`, and a non-DEV universe.

### 3.2 Rounds: history, rewards, Deal, Next and the guided hint

#### 3.2.1 RoundHistory (pure; written by the lead in the scaffold, step 0; then lead-reserved)

```lua
-- src/shared/Logic/RoundHistory.luau   requires: ../Config/BoardPool
export type Medal = "none" | "bronze" | "silver" | "gold" | "sun"
export type History = {
	poolVersion: number, n: number, started: number,
	medals: { none: number, bronze: number, silver: number, gold: number, sun: number },
	played: { [string]: { number } }, best: { [string]: number }, day: number, paidToday: number,
}
RoundHistory.new(): History
RoundHistory.repair(value: any): History    -- the same table repaired when it is a table, else a new one; never throws.
	-- Drops ids unknown to BoardPool.byId, duplicates and non-integers; played[recipe] keeps only ids of that recipe;
	-- clamps counts to integers >= 0; started = max(started, n). When poolVersion ~= BoardPool.VERSION (the pool was
	-- rebuilt, so an old id may now name a different board), it first clears `played` and `best` and keeps n,
	-- started, medals, day and paidToday (review finding 10); then it sets poolVersion = BoardPool.VERSION
RoundHistory.saw(h: History, board: number, recipe: string): ()          -- at begin: started += 1; the id moves to the END of played[recipe]
RoundHistory.record(h: History, board: number, points: number, medal: Medal): ()  -- at finish: n += 1; medals[medal] += 1; best = max
RoundHistory.medalCount(h: History): number  -- bronze + silver + gold + sun
RoundHistory.bestEver(h: History): number    -- the highest value in h.best, 0 when empty (RoundPay's first-round floor)
RoundHistory.view(h: History): { n: number, medals: number }   -- the `history` state key; no ids
```

`tests/specs/RoundHistory.spec.luau` (lead, step 0) checks:
- `saw` moves an id to the end and never duplicates it.
- `record` updates `n`, `medals` and `best` (taking the max).
- `repair` drops unknown, foreign-recipe and duplicate ids, clamps counts, and survives a JSON-like round trip.
- `repair` of a history whose `poolVersion` differs from `BoardPool.VERSION` empties `played` and `best`, keeps
  `n`, `started`, `medals`, `day` and `paidToday`, and sets `poolVersion`; a second `repair` changes nothing.
- `medalCount` and `bestEver` are correct (`bestEver` is 0 for `new()` and after a round recorded with 0 points).
- `view` holds no ids.

#### 3.2.2 Balance keys (lead scaffold, exact text added inside `Balance.round` after `mix = ...`)

```lua
	hintMax = 8, -- guided round: at most this many hints per round (D59)
	-- Glow from a finished round, in seconds of the yard's base rate (D59; Competitive Rounds Proposal 175-179)
	reward = {
		seconds = { none = 0, bronze = 120, silver = 180, gold = 240, sun = 300 },
		firstRound = 180, -- the first round that scores (no earlier recorded round scored) pays at least this
		fullPerDay = 15, -- rounds per UTC day paid in full
		lateShare = 0.25, -- share paid for each later round that day
	},
```

#### 3.2.3 RoundPay (pure, P2)

```lua
-- src/shared/Logic/RoundPay.luau   requires: ../Config/Balance, ./RoundHistory
export type Pay = { seconds: number, share: number, why: "first" | "medal" | "late" | "none" }
RoundPay.day(now: number): number           -- math.floor(now / 86400)
RoundPay.quote(h: RoundHistory.History, medal: RoundHistory.Medal, points: number, nowUnix: number): Pay   -- reads h before record; changes nothing
RoundPay.commit(h: RoundHistory.History, pay: Pay, nowUnix: number): ()   -- rolls h.day to day(now) (paidToday = 0 on a new day); paidToday += 1 when pay.seconds > 0
```

`quote` works in this order:
1. `base = seconds[medal]` and `why = "medal"`.
2. If `points > 0 and RoundHistory.bestEver(h) == 0` (no earlier recorded round scored; review finding 46), then
   `base = math.max(base, firstRound)` and `why = "first"`. A first round that scored 0 does not use up the floor;
   since `quote` reads `h` before `record`, the round being paid is never its own "earlier" round.
3. If `base == 0`, the result is `{ seconds = 0, share = 0, why = "none" }`.
4. If `day(now) == h.day and h.paidToday >= fullPerDay`, then `share = lateShare` and `why = "late"`.
   Otherwise `share = 1`.
5. `seconds = base * share`.

At the starter rate of 1.15/s, a Sun pays 345 Glow and a Bronze pays 138.

#### 3.2.4 RoundService (P2; exact where it matters)

```lua
-- core
local function finish(slot: Slot, round: Round.Round, now: number, by: "time" | "done")
	Round.finish(round, now, by)
	local result = Round.result(round)
	table.insert(slot.results, result)
	-- One block, no yield (3.1.9):
	local history = slot.history
	local pay = RoundPay.quote(history, result.medal, result.points, YardService.now())
	RoundHistory.record(history, result.board, result.points, result.medal)
	RoundPay.commit(history, pay, YardService.now())
	local amount = Game.grantSeconds(slot.session, pay.seconds, nil)
	slot.lastPay = { seconds = pay.seconds, share = pay.share, why = pay.why, amount = amount }
	YardService.markDirty(slot)
	RoundService.onEnded:fire(slot, result)
end
```

`YardService.now()` is the yard's whole-second clock. Before start, which covers tasks, it is `os.time()`. Only
the UTC day reads it: ROUND-1's two rounds never reach `fullPerDay`, so the pins do not depend on the day, and
ROUND-2 step 3 sets `history.day` from the same clock.

**`pick` and `begin`:**
- `RoundService.pick(slot): (BoardPool.Board, boolean)` keeps its signature. Its body:
  ```lua
  slot.dealKey = slot.dealKey or Deal.key(slot.session.data.playerSeed, slot.openedAt)
  local p = Deal.next(slot.history, slot.dealKey, nil)
  return p.board, p.guided
  ```
- `RoundService.begin(slot, board, now, nowUnix, guided?)` adds
  `RoundHistory.saw(slot.history, board.id, board.recipe)` before `Round.open`.

**New core functions:**
- `RoundService.next(slot, board, now, guided?): Round.Round` (contract line 476). It errors unless
  `slot.round ~= nil and slot.round.endedAt ~= nil`. Then, in order: `RoundHistory.saw`,
  `Round.open(board, now, guided)`, `YardService.swap(slot, round)`, `onStarted:fire(slot, round, now)`.
- `RoundService.finalize(slot, nowUnix, roundNow?)`: see 3.1.8.

**Hints (contract 3.8 names, D59 rules):**
- `RoundService.hintDue(slot, now): boolean` is true when all of these hold:
  - `round.guided`;
  - the round is live (`endedAt == nil`, `startsAt <= now < endsAt`);
  - `round.hint == nil`;
  - `round.hints < Balance.round.hintMax`;
  - and either `round.hints == 0 and round.stallFrom == round.startsAt` (GO), or
    `now - round.stallFrom >= Balance.round.stallSeconds`.
- `RoundService.showHint(slot, hint: Round.Hint?, now)`:
  - With a hint: `round.hint = hint`, `round.hints += 1`, `round.stallFrom = now`, a `hint` line, and
    `onHinted:fire(slot, hint, now)`.
  - With nil: `round.stallFrom = now` (the next try is `stallSeconds` later).
- `RoundService.onHinted: Signal<Slot, Round.Hint, number>`.
- `RoundService.hintTick(slot, now): Round.Hint?` is the core step that tasks call: if `hintDue`, then
  `showHint(slot, Round.hint(round), now)`, returning the hint.
- `RoundService.hintLine(slot, hint, now): string` is
  `[Glowyard] ROUND event=hint plot=<i> board=<id> t=<s since startsAt, 3 dp> steps=1 first=<type>@<x>,<y> o=<o or -> n=<hints>`.

**Other new functions:**
- `RoundService.rewardLine(slot, result): string` is
  `[Glowyard] ROUND event=reward plot=<i> board=<id> medal=<m> why=<first|medal|late|none> seconds=<s> share=<x> amount=<g, 2 dp> glow=<yard glow, 2 dp> n=<history.n> today=<paidToday>`.
  It uses `amount=`, not `paid=`, so session.sh's HOME check (paid = rate x away, session.sh:306-312) never
  matches it.
- `resultView` (186-201) gains `reward = math.floor((slot.lastPay and slot.lastPay.amount) or 0)` and
  `why = slot.lastPay and slot.lastPay.why`. It still holds no layout; `answer` stays nil (pass 3).

**The player layer:**
- **`onHeartbeat`:** after `RoundService.tick(slot, now)`, if `slot.round` is live, call
  `local hint = RoundService.hintTick(slot, now)`. When it is not nil, `warn(hintLine)` and
  `StateService.set(player, "round", RoundService.view(slot, now))`.
- **`route`:** also re-sends `round` when `round.hint` changed (the clearing rule). Contract line 517.
- **`onRound`:** gains `command == "next"`.
  - Nothing parked: `refuse(Reason.notInRound)`.
  - The round is live: `refuse(Reason.notOver)`. This is the first use of that reason (RoundService.luau:39).
  - Otherwise: `local board, guided = RoundService.pick(slot)`,
    `local round = RoundService.next(slot, board, RoundService.clock(), guided)`,
    `warn(RoundService.startLine(slot, round))`, `publishRound(player, slot, now)`,
    `YardService.publish(player)`, and return `{ ok = true }`.
- **The `onEnded` handler** adds `warn(RoundService.rewardLine(slot, result))` and
  `StateService.set(player, "history", RoundHistory.view(slot.history))`.
- **The `Round` remote** stays a string command: `"play" | "done" | "home" | "next"`. `ROUND_LIMIT` (2/s,
  burst 4) is unchanged.

#### 3.2.5 Round.hint and Round.afterEdit (pure, P2; Round.luau)

```lua
-- D59: single edits of type place, flip or pickup, from Round.edits in its order; the first with the highest rate,
-- if that rate > bestRate + 1e-9. `pause` is called every 1,000 traces (kept from the contract; singles never reach it).
function Round.hint(round: Round, pause: (() -> ())?): Hint?
-- Contract line 341, unchanged: on an accepted edit with a hint shown, if the edit equals hint.steps[1] (type, code,
-- x, y, o, toX, toY) and a second step exists, the hint becomes that step; otherwise round.hint = nil and
-- round.stallFrom = now.
function Round.afterEdit(round: Round, action: any, now: number)
```

`Round`'s require closure does not change.

#### 3.2.6 Deal (pure, P2)

```lua
-- src/shared/Logic/Deal.luau   requires: ../Config/BoardPool, ../Config/Balance, ../Util/Rng, ./RoundHistory
export type Pick = { board: BoardPool.Board, guided: boolean }
Deal.unlocked(h: RoundHistory.History): { string }
Deal.next(h: RoundHistory.History, key: number, want: string?): Pick
Deal.key(playerSeed: number, openedAt: number): number   -- Rng.new(playerSeed):fork("visit"):fork(openedAt):nextInt(1, 2147483646)
```

The rules are contract lines 765-769 as amended by A6. Deal only reads `h`. The spec cases are contract
line 771, plus one more: a history put through a JSON-like round trip and `RoundHistory.repair` deals the same
next board.

#### 3.2.7 Results: Next, Home and the reward row (P2, ResultsPanel.luau)

All positions are Scale, in the Results safe frame. Heights are fractions of the safe height.

| Name | Column | Band | Size, position | Style |
|---|---|---|---|---|
| `Next` (new) | right | 0.60-0.82 | `UDim2.fromScale(HudLayout.RIGHT_WIDTH, 0.22)` at `(1, 0.82)`, anchor `(1, 1)` | `Kit.button`, style `primary`, `Kit.icon("next")`, no text. ZIndex above the full-area `Skip` (420-428) |
| `Home` (existing, 504-514) | right | 0.84-1.0 | Unchanged: `(RIGHT_WIDTH, 0.16)` at `(1, 1)`, anchor `(1, 1)` | Becomes style `secondary` |
| `RewardRow` (new) | left | 0.69-0.79 | `(HudLayout.LEFT_WIDTH, 0.10)` at `(0, 0.69)`, under TickRow (0.59 + 0.08) | `Kit.icon("glow")` and `RewardText` (TextRoles `label`, Theme text colour), UIStroke in the medal colour |

- **Sizes** (review finding 16: measured at the worst inset `p3_hud` uses, `{ top 58, bottom 21, side 59 }`, plus
  the 8 px safe margin, never at a bare 390 px). On 667 x 375 the safe frame is 533 x 280 px: Next is 74.6 x
  61.6 px and Home is 74.6 x 44.8 px. On 852 x 393 it is 718 x 298 px: Next is 100.5 x 65.6 px and Home is 47.7 px
  tall. `Kit.button` adds its 44 px `UISizeConstraint`, so neither can fall below 44 px. `p7_rounds` measures both
  under both `p3_hud` insets at all three of its screens.
- **When Next and Home appear.** On the ceremony's last beat. `Skip` jumps there at once.
  - Next ignores taps for `NEXT_GUARD_SECONDS = 0.6` after it becomes visible, so a double tap of Done never
    deals a board.
  - A press dims Next, then (3.2.8) `TransitionController.coverFor(boardId)` with the shown result's board, then
    `RoundController.next()`. When the call returns `false`, it calls `TransitionController.uncover()`, Next
    un-dims, and `Kit.wobble(Next)` plus `Kit.playSound("refuse")` run.
- **The reward count-up.**
  - `RewardRow` is hidden when `result.reward == 0`.
  - Otherwise it shows "+0" at the ceremony's last beat, then `Kit.countTo(RewardText, 0, result.reward, 0.9,
    function(n) return "+" .. HudModel.glowText(n) end)`.
  - It ends with `Kit.playSound("coins")` and `Kit.pop(RewardRow)`.
  - `Skip` sets the final text at once.
  - A late (25%) reward shows the smaller number with no explanation (U6).
- **No offer, price or shop link** ever appears on Results (contract 3.9, line 583). The reward is Glow
  already earned.
- **Build path.** ResultsPanel stays safe to build server-side (ROUND-1 step 11): nothing new reads
  `LocalPlayer` at require or at build.

#### 3.2.8 RoundController and TransitionController (P2)
- **No require cycle (review finding 29).** `TransitionController` already requires `RoundController`
  (TransitionController.luau:23), so `RoundController` must never require `TransitionController`: a cycle errors
  in the engine and recurses in the stand-in, whose `require` caches a module only after its chunk returns
  (engine_standin.luau:878-891). The cover is therefore driven by `ResultsPanel` (3.2.7), which may require both.
  The require graph after pass 2: `ResultsPanel` requires `RoundController` and `TransitionController`;
  `TransitionController` requires `Kit`, `Theme`, `RoundController` and `YardRenderer` (for `drawn`);
  `RoundController` requires neither `ResultsPanel` nor `TransitionController`. `p7_rounds` asserts it by
  reading the three sources' requires.
- **`RoundController.next(): boolean`** is a plain call: `Net.invokeServer("Round", "next")`, returning
  `outcome.ok`. It touches no UI.
- **`TransitionController.coverFor(boardId: number)`:**
  - It shows `Cover` over 0.2 s.
  - It uncovers over 0.25 s once the plot's `BoardId` differs from `boardId` **and** `YardRenderer.drawn` has
    fired since.
  - The fallback is 2.0 s: uncover anyway.
- **`TransitionController.uncover()`** is public.
- A `BoardId` change while `Mode == "round"` that no Next caused also covers and uncovers the same way.
- No `Tween.Completed`: every step goes through `Kit.tween` and `Kit.animate`.

### 3.3 Board surface and piece looks (P3)

#### 3.3.1 Palette keys (new keys; existing values unchanged except `Palette.tier`, L13)

Contrast is the WCAG ratio, computed with Palette.spec's own formula (checked for this spec).

| Key | RGB | Used for | Contrast |
|---|---|---|---|
| `boardA` | 66, 64, 118 | Even tiles, via `BoardSkin.tileColor` | 1.93 vs `slab` (grout) |
| `boardB` | 76, 74, 134 | Odd tiles | 2.28 vs `slab`; 1.18 vs `boardA` (checker target 1.15-1.25) |
| `rockTop` | 168, 162, 198 | Rock Block (YardBlueprint.luau:99), Material Slate | 3.88 vs `boardA`, 3.29 vs `boardB` (target at least 3.0; old 1.35) |
| `rockBody` | 112, 106, 146 | Rock Wedges (104, 109), Material Slate | 1.87 / 1.58 |
| `rockShadow` | 14, 12, 30 | `Shadow_` discs (client) | 2.04 vs `boardA` |
| `boardGeode` | 150, 116, 210 | Geode Ball (120), Material Granite | 2.57 / 2.18 vs the board; 1.51 vs `rockTop`, and different in hue (violet against grey) (old 1.10) |
| `dullCool` | 120, 138, 200 | Unlit crystal: Glass `mix(dullCool, tier, 0.3)` at 0.15 (158); unlit caps `mix(dullCool, beam, 0.15)` at 0.2 (YardDress.luau:262) | Shard {152,169,211} 4.02 / 3.40; cap 3.20 (target at least 3.0) |
| `mirrorPane` | 170, 215, 255 | Mirror glass at transparency 0.25 (was `mirror` at 0.35) | 6.23 vs `boardA` |
| `isletTop` | 84, 80, 124 | `IsletTop` (Scenery) | 1.88 vs `haze` (old islet 1.12) |
| `isletEdge` | 110, 104, 160 | `IsletRock` (Scenery) | 2.77 vs `haze` |

Existing keys used in new places:
- `brass` (190,140,90) on the mirror pedestal: 3.18 vs `boardA`, where `pedestal` was 1.73.
- `beam` on the Waiting ring.
- `beamFocused` on the crossed marker: 8.54 vs `boardA`.
- `ghost` on every ghost part: 5.82 vs `boardA`.

Kept so that the UI does not drift: `tileA`, `tileB`, `dull`, `rock`, `rockDark`, `geodeShell`, `pedestal` and
`mirror` keep their values (Theme uses `tileB` and `dull`, and Scenery uses `dull`). Palette.spec's `PINNED` keys
are not touched.

**Tier ladder (L13).** `Palette.tier(t)` for t = 2..15 uses this table through `Palette.hsv`. Tier 1
{225,240,235} and the top tier (`gold`) are unchanged.

| t | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| hue | 165 | 195 | 222 | 255 | 285 | 315 | 342 | 14 | 34 | 140 | 180 | 238 | 272 | 320 |
| sat | .60 | .68 | .62 | .52 | .56 | .55 | .52 | .58 | .68 | .70 | .80 | .72 | .78 | .78 |
| val | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | .95 | 1 | 1 | 1 | 1 |

Lit caps change from `mix(tier, beam, 0.55)` to `mix(tier, beamFocused, 0.3)` (YardDress `LIT_CAP_MIX`). The
existing YardBlueprint.spec neighbour-distance check (at least 30) must still pass.

#### 3.3.2 BoardSkin (pure, P3; new `src/shared/World/BoardSkin.luau`, requires `../Config/Palette`)

```lua
BoardSkin.JITTER = 0.02      -- +-2% value, per tile, from a hash (review finding 20: 0.04 broke the checker)
BoardSkin.tileColor(x: number, y: number, n: number, seed: number): Palette.Color
	-- boardA when (x + y) is even, else boardB; scaled by 1 + JITTER * h, where
	-- h = (bit32.bxor(x * 73856093, y * 19349663, seed) % 2001) / 1000 - 1;
	-- each channel rounded and clamped to 0..255. `n` is kept in the signature (frozen, 4.2) but no longer changes
	-- the colour: there is no darker outer ring
BoardSkin.partLook(kind: "rockTop" | "rockBody" | "geode"): (Palette.Color, string)   -- colour and Material name
```

**Why no edge ring and a smaller jitter (review finding 20).** `boardB` against `boardA` is 1.18. With a 4% jitter
the worst orthogonal pair inside the board falls to about 1.07, and with the 0.94 edge scale an outer `boardB` tile
next to an inner `boardA` tile falls to about 1.00 with the order inverted (the odd tile reads darker). A grid search
(WCAG ratio, the same formula) gives a worst pair of 1.135 at a 2% jitter with no edge scale, the best of the
options tried (2% with 0.98: 1.10; 1% with 0.97: 1.11; no jitter with 0.94: 1.10). `BoardSkin.spec` (P3) asserts,
for sizes 5 to 8 and the seeds 0, 7, 12345 and 987654321, that every orthogonal neighbour pair has a ratio of at
least 1.10 and that the odd tile of each pair is the brighter one, and that every tile against `slab` is at least
1.85 (the computed worst is 1.135 for a pair and 1.90 against `slab`).

`YardBlueprint.base` colours every tile with `BoardSkin.tileColor(x, y, size, terrain.seed)` (the material
stays SmoothPlastic), rocks and wedges with `partLook`, and the geode shell with `partLook("geode")`.
`YardDress` colours `HaloInner_x_y` with the same `tileColor`, and so does YardRenderer for the ghost ring's
occluder. The tile, the occluder and the halo therefore always agree.

#### 3.3.3 Piece looks (YardBlueprint.pieces, client-drawn; part counts unchanged)
- **Unlit crystal:** Glass `mix(dullCool, tier, 0.3)` at transparency 0.15. It was `mix(dull, tier, 0.25)` at
  0.25.
- **Waiting ring** (`Waiting_x_y`, YardBlueprint.luau:206):
  - Cylinder 4.6 x 0.08 at y 0.27, Neon `beam`, transparency 0.6. It was 0.12 thick, `mix(dull, beam, 0.5)`,
    0.55.
  - `DressController` breathes at most 6 of them (nearest the beam's end first), 0.6 to 0.78 over 1.6 s, with
    `Kit.loop`. It re-makes the loops on every `drawn` and stops them on a rebuild. The ring is warm, never the
    cool ghost colour.
  - **They hold still while a cue is teaching** (review finding 45): no loop runs while
    `SessionController.lifetimeGlow() == 0` (the first-minute ghost owns the eye) or while
    `YardRenderer.cueShown()` is true (a tile cue or a hint ghost is drawn). The rings then rest at 0.6. P3 adds
    `YardRenderer.cueShown(): boolean` (4.2); `DressController` re-checks it on every `drawn` and on the
    `YardRenderer.cueChanged` signal (P3, fired by `setCue` and `hintGhost` when what is drawn changes).
- **Mirror:**
  - The pedestal becomes `brass`.
  - The glass becomes `mirrorPane` at 0.25.
  - The top bar stays Neon `trim`.

#### 3.3.4 Client.Board extras (client-only, P3)

`Plot.Client.Board` is a Folder made by the owner's client. `DressController` rebuilds it with the Dress on every
`drawn` and on every tier change, from:

```lua
YardDress.board(size: number, terrain: YardGen.Terrain, pieces: Layout.Pieces, result: BeamSim.Result, tier: Quality.Tier): Blueprint.Blueprint
YardDress.crossed(result: BeamSim.Result, pieces: Layout.Pieces): { [number]: boolean }
	-- a crystal tile key with result.pay[key] ~= nil that lies on at least one horizontal segment
	-- (y1 == y2 == y and x between x1 and x2, power > 0) and at least one vertical one
YardDress.BOARD_CAP = { low = 16, medium = 40, high = 64 }   -- parts; priority Crossed > GeodeTip > Shadow, then key order
YardDress.MAX_CROSSED = 8
```

| Part | Shape, size | Position (from the tile centre) | Material, colour, transparency | Tiers |
|---|---|---|---|---|
| `Crossed_<x>_<y>_h` and `_v` | Block {5.4, 0.04, 0.36}, along x and along z | y 0.28 | Neon `beamFocused`, 0.15 | all (2 parts each, at most 8 markers) |
| `GeodeTip_<x>_<y>_1` | Block {0.7, 1.4, 0.7}, rot {0, 45, 20} | (-0.6, 3.9, 0.4) | unlit: Glass `species`, 0.2; lit: Neon `species` | medium, high |
| `GeodeTip_<x>_<y>_2` | Block {0.5, 1.0, 0.5}, rot {0, 30, -25} | (0.7, 3.8, -0.3) | same | medium, high |
| `Shadow_<x>_<y>` (rock or geode) | Cylinder 4.4 across (geode 4.6) x 0.02 | y 0.215 | SmoothPlastic `rockShadow`, 0.35 | all |

- Every part has CanCollide, CanQuery, CanTouch and CastShadow false.
- `GeodeTip` is client-only, so golden's bounds (server parts) do not move.
- The Dress counts (19/19/13, 23/23/22) are unchanged, because the extras are not in Dress.

**Height bands** (amends the pass-1 band table):

| Part | y |
|---|---|
| `Shadow` | 0.215 |
| `HaloOuter`, `GhostRing`, `Selected` | 0.24 |
| `HaloInner`, `GhostRingCore`, `Press` | 0.25 |
| `Flash` | 0.26 |
| `Waiting` | 0.27 |
| `Crossed` | 0.28 |
| `GhostTrace` | 0.29 (0.28-0.30) |

A Crossed marker sits on a lit crystal and a Waiting ring on an unlit one, so they never share a tile. A ghost is
drawn only on an empty tile, so `GhostTrace` never shares one with either. `GhostTrace` sits above
`GhostRingCore` (an opaque disc whose top is at 0.27): at the old 0.22 the core hid it (review finding 17).

#### 3.3.5 Ghosts (YardRenderer, P3; replaces YardRenderer.luau:173-227's ForceField parts)

All ghost parts are in `Plot.Client.Ghost`, with CanCollide, CanQuery, CanTouch and CastShadow false. No ghost
part is ForceField, and a Neon ghost part is never below transparency 0.45 (L14).

| Cue | Parts |
|---|---|
| ghost mirror (`kind = "mirror"`, at `cue.o`) | `GhostGlass` Glass `ghost` {5.4, 3.2, 0.3}, yaw by `o`, at y 2.3, transparency 0.55; `GhostBar` Neon `ghost` {5.6, 0.25, 0.45} at y 4.0, 0.5; `GhostTrace` Neon `ghost` Block {5.4, 0.02, 0.5} at y 0.29, `rot = {0, yaw, 0}` with the same yaw as `GhostGlass`, 0.45; `GhostRing` Neon `ghost` Cylinder 5.2 x 0.04 at y 0.24, breathing 0.45 to 0.8 over 1.1 s; `GhostRingCore` SmoothPlastic `BoardSkin.tileColor(x, y, n, seed)` (below) Cylinder 4.6 x 0.04 at y 0.25, transparency 0. 5 parts |
| ghost crystal (`kind = "crystal"`) | `GhostShard` Glass `ghost` {1.1, 2.6, 1.1}, rot {0, 45, 0}, at y 1.5, 0.45; `GhostRing`; `GhostRingCore`. 3 parts |
| `holdPiece` and `upgrade` (ring only) | `GhostRing`; `GhostRingCore`. 2 parts |

`YardRenderer.hintGhost(hint: Round.Hint?)` (contract line 585) draws a round hint's one step:
- a `place` is a ghost piece (a mirror at `o`, or a crystal);
- a `flip` is a ghost mirror in the new direction;
- a `pickup` is the ring only.

`nil` clears it. It shares `Client.Ghost` with `setCue`; the caller (OnboardingController, 3.4) never shows
both at once.

**The occluder's colour (review finding 31).** `GhostRingCore` takes `BoardSkin.tileColor(x, y, n, seed)` with
`n = session.data.yardSize` and `seed = session.terrain.seed` from the session being drawn
(`SessionController.session()`, the round's session in round mode). The plot's `YardSeed` attribute is never the
seed source: it holds `data.yardSeed`, which is 0 for the starter, while the starter's terrain comes from
`YardGen.starter()` with `YardGen.STARTER_SEED` 7, the seed `YardBlueprint.base` used for the server tiles.
`p4_input` asserts that on the starter yard the occluder's colour equals the server Base tile's colour under it,
and the same on a round board.

**Checks (P3, `p4_input`).** The trace's top (0.30) is above the core's top (0.27); the trace's yaw equals
`GhostGlass`'s for both orientations; no ghost part is ForceField; ghost Neon transparency is at least 0.45.

#### 3.3.6 Scene before first light (P3)
- **SceneController.applyPost:** Atmosphere Density 0.36 becomes 0.30, and Haze 1.4 becomes 1.2. Bloom, the grade
  and the lighting triad are unchanged.
- **Scenery:** `IsletTop` takes `isletTop` and `IsletRock` takes `isletEdge`. The counts stay 36 / 64 / 84.
- No asleep board, no dawn ripple, and no lit-path tile tint (L28).

### 3.4 Teaching past the first mirror (P4)

#### 3.4.1 Balance (lead scaffold, exact text added inside `Balance.firstMinute` after `ghost = ...`)

```lua
	-- Teaching past the first mirror (D59; build/pass2/spec.md 3.4). Cues are derived from state; nothing is saved.
	-- No Glow threshold ends them: the walk ends itself, and the buy cue stops once a crystal has been upgraded.
	teach = {
		-- Seconds after the yard is visible before the walk's mirror steps show (D27: the crossing within 2 minutes).
		mirrorFrom = 20,
		idle = 12, -- seconds without input before the tray or upgrade cue shows
		-- Play's Pulse waits while the walk is in progress, at most this many seconds after the yard is visible.
		pulseAfter = 120,
		-- The starter crossing, in this order; the income never drops (1.15 > 2.21 > 2.21 > 2.21 > 2.50 > 3.80).
		walk = {
			{ kind = "crystal", x = 2, y = 3 },
			{ kind = "mirror", x = 4, y = 3, o = 1 },
			{ kind = "mirror", x = 4, y = 5, o = 0 },
			{ pickup = true, x = 3, y = 3 },
			{ kind = "mirror", x = 2, y = 5, o = 1 },
		},
		roundCueRounds = 1, -- the round cue shows while the saved history.n is below this
	},
```

**Timing (D27).** The starter bag holds 3 mirrors (`Balance.mirror.free`) and a crystal costs 12 Glow, so a
prompt player has the first mirror down at about 5 s (1.15/s), the crystal at about 16 s, and the two walk mirrors
from 20 s; the crossing (3.80/s) lands at about 25-40 s, about when Play first shows at 40 lifetime Glow
(`playAfterGlow`, unchanged). Play's `Pulse` waits while the walk is in progress, for at most `pulseAfter` (3.4.4), so the pulse does
not pull a slow player away from the lesson, and nobody waits more than two minutes for it.

#### 3.4.2 Onboarding (pure; `src/shared/Logic/Onboarding.luau`)

```lua
-- requires (new): ./HudModel (for tray usability) and ./Round (for the Hint type); both are pure shared modules
export type Context = {
	t: number, idle: number, glow: number, lifetimeGlow: number, star: any?,
	rounds: number?,                       -- history.n (new, optional)
	tool: string?,                         -- BuildController.tool() (new, optional)
	selected: { x: number, y: number }?,   -- BuildController.selection() (new, optional)
}
Onboarding.cue(session: Game.Session, context: Context): Cue?            -- extended, rules below
export type RoundContext = { rounds: number, tool: string?, selected: { x: number, y: number }? }  -- `tool` replaces the old `selected: string?`
Onboarding.roundCue(session: Game.Session, context: RoundContext): Cue?  -- new; the round's own session, never BoardAnswers
Onboarding.hintCue(hint: Round.Hint, context: RoundContext): Cue         -- new; how a round hint's step is shown (below)
Onboarding.walkStep(session: Game.Session): (number?, Cue?)               -- new; the index of the first walk step not done (nil when the walk is off or complete), and its cue
Onboarding.playPulse(session: Game.Session, context: Context): boolean   -- new; 3.4.4
Onboarding.tapOrientation(cue: Cue?, x: number, y: number): number?      -- new; the cue's `o` when `cue` is a tile cue on (x, y) with an `o`
	-- and a `kind` of "mirror" or none (the D58 ghostMirror cue may carry no kind), else nil
Onboarding.BUY_CRYSTAL = "buy_crystal"; Onboarding.CROSSING = "crossing"; Onboarding.ROUND_CRYSTAL = "round_crystal"
Onboarding.PLACE_CRYSTAL = "place_crystal"   -- rule 1b
Onboarding.UPGRADE = "upgrade"               -- rule 4: a ring on the crystal to upgrade
```

**Taps follow the cue (review finding 35).** `BuildController.tapTile` on an empty tile places with `currentTool`,
and a mirror takes `Game.bestOrientation`. On the starter yard that is `o = 0` at (4,3), (4,5) and (2,5) (a probe:
both orientations give the same rate at (4,3) and (4,5), so the tie goes to 0), which is the wrong mirror for the
walk: no order of the five steps played through plain taps keeps the rate from dropping and ends at `crossLit 1`
(a probe over all 120 orders, keys 1, 4242, 12345 and 987654321). So:
- `BuildController` (P4 from pass 2, 5.4) gains `BuildController.setTapCue(cue: Onboarding.Cue?)`, a setter, so
  `BuildController` never requires `OnboardingController` (which requires it).
- `OnboardingController` calls it on every change of what is shown: with the yard cue at home, and in round mode
  with a cue built from the hint's step when that step is a mirror `place`.
- In `tapTile`, on an empty free tile with the mirror tool, `o = Onboarding.tapOrientation(tapCue, x, y) or
  Game.bestOrientation(session, tool, x, y)`. Nothing else in `tapTile` changes; a tap on any other tile behaves as
  today.

**Which tool a place cue needs (finding 36).** A crystal place cue (walk step 1, rule 1b, a round hint whose step
places a crystal, the round cue) shows as `{ where = "tray", button = "Tray_crystal" }` while `context.tool ~=
"crystal"`, and as its ghost once the crystal tool is held. A mirror place cue shows as `{ where = "tray", button =
"Tray_mirror" }` while the tool is set and is not `"mirror"`. The id is the place cue's own id in both forms.

**`cue` rules.** The first match wins.
1. **Rule 1 (no crystal ever lit).** While `lifetimeGlow == 0` and no crystal is lit:
   - 1b (new): if no crystal is on the board, a crystal is in the bag, and (3,5) is free, the cue is a ghost
     crystal on (3,5), id `place_crystal` (in its tray form while the crystal tool is not held). This closes
     pass-1 12.3's gap.
   - Otherwise the D58 recovery list applies, unchanged (Onboarding.luau:306-325).
2. If the plot is not at home, there is no yard cue (round mode uses `roundCue` and `hintCue`). The old
   "`lifetimeGlow >= untilGlow` gives no cue" rule is removed (finding 38): the walk ends itself, and rule 4 has
   its own end.
3. **The walk.** It applies only when all of these hold:
   - `data.yardSize == 5`;
   - `session.result.crossLit == 0`;
   - every walk tile other than (3,3) is empty or holds its step's kind (a crystal on (2,3); a mirror at either
     orientation on (4,3), (4,5) and (2,5)).
   Otherwise the walk is off and this rule gives no cue. It never stops on a Glow count: a player who builds over a
   walk tile, or lights any crossing, ends it. When it applies, the cue is the first step not done:
   - **Crystal (2,3).** Done when a crystal is at (2,3). The cue is a ghost crystal (`buy_crystal`) when the
     crystal is usable (`HudModel.tray(session, "crystal", glow).usable`: in the bag, or affordable under the cap),
     in its tray form while the crystal tool is not held. Otherwise there is no cue.
   - **Mirror steps (4,3) and (4,5).** Done when the tile holds a mirror **at the step's `o`** (finding 37). These
     show only from `t >= teach.mirrorFrom`.
     - If the tile holds a mirror at the other orientation, the cue is `flipPiece` on it (`Onboarding.FLIP_PIECE`,
       the pass-1 flip ring): one tap turns it back.
     - If the tile is empty, the cue is a ghost mirror at the step's `o` (`crossing`) if the mirror is usable
       (`HudModel.tray(session, "mirror", glow).usable`). Otherwise there is no cue.
   - **Pickup (3,3).** Done when (3,3) holds no mirror. While (3,3) is not selected, the cue is `holdPiece` on
     (3,3) (`Onboarding.HOLD_PIECE`, with HoldRing's looping hold hint). Once (3,3) is selected
     (`context.selected`), the cue is `{ id = "holdPiece", where = "bar", button = "PickUp" }` (finding 40).
   - **Mirror (2,5).** The same as the other mirror steps (the picked-up mirror is in the bag).
4. **Buy or upgrade (finding 39).** It runs only when `idle >= teach.idle`, the walk (rule 3) does not apply, and
   every crystal in the layout and the bag is tier 1 (no `c2` or higher code), so it stops for good once a crystal
   has been upgraded. Of these two, the cheaper one that is usable now is cued:
   - **a crystal**, when `HudModel.tray(session, "crystal", glow).usable` (cap-aware; a crystal in the bag costs
     0): `{ id = "buy_crystal", where = "tray", button = "Tray_crystal" }`;
   - **an upgrade**, on the placed crystal with the lowest `Game.upgradePrice` (ties: lowest y, then x) when
     `glow >= ` that price: a ring on it, `{ id = "upgrade", where = "tile", x, y }` (ring only, the
     `holdPiece` ring look), until that crystal is selected; then `{ id = "upgrade", where = "bar", button =
     "Upgrade" }`.
5. Otherwise nil.

Stars are not built (chunk 5), so pass 2 has no star rule. The walk asks for a flip only to restore a walk mirror
the player turned.

**`roundCue`.** It runs in round mode only, while `rounds < teach.roundCueRounds`, and only when the round view has
no hint (the hint wins):
- If a crystal is lit on the board, there is no cue.
- If there is no crystal on the board, the round bag holds one, and `tool ~= "crystal"`, the cue is
  `{ id = "round_crystal", where = "tray", button = "Tray_crystal" }`.
- If `tool == "crystal"` and there is no crystal on the board, the cue is a ghost crystal on the first free
  tile along the Sunseed's entry line (from `session.terrain`'s entry side and index), stopping at the first
  rock. If there is no such tile, the cue is the tray pulse.

**`hintCue(hint, context)`.** The hint has one step (A7). The result is:
- a `place` of a crystal while `tool ~= "crystal"`: `{ id = "hint", where = "tray", button = "Tray_crystal" }`;
- a `place` of a mirror while the tool is set and is not `"mirror"`: the same with `Tray_mirror`;
- a `pickup` whose tile is selected: `{ id = "hint", where = "bar", button = "PickUp" }`;
- otherwise `{ id = "hint", where = "tile", x, y, o, kind }` from the step (the hint ghost).

**Cost bound.** `cue` plus `roundCue` plus `hintCue` take at most 2.5 ms in Lune on any state in the spec.

#### 3.4.3 OnboardingController (client)
- **Requires (new):** `Hud` (for `Hud.pulse` and `Hud.setPlayPulse`). `Hud` does not require
  `OnboardingController`, and neither does anything `Hud` requires, so there is no cycle.
- **Home mode.** It keeps its 2 Hz update, and passes `rounds` from `StateController.get("history")` (nil while
  the key is missing), `tool` from `BuildController.tool()` and `selected` from `BuildController.selection()` (as
  `{ x, y }` when it returns two numbers, else nil).
  - Tile cues go to `YardRenderer.setCue(cue)`.
  - `tray` and `bar` cues go to `Hud.pulse(cue.button)`; `nil` goes to `Hud.pulse(nil)`.
  - `HOLD_PIECE` on a tile also runs the existing HoldRing hint (`driveHint`, which converts the tile to screen
    pixels before `HoldRing.hint(screenX, screenY)`).
  - Every change calls `BuildController.setTapCue(cue)` (nil when no tile cue is shown).
  - `Hud.setPlayPulse(Onboarding.playPulse(session, context))` on every poll whose value changed.
- **Round mode** (new):
  - If `RoundController.view().hint` is set: `YardRenderer.setCue(nil)`, then `Onboarding.hintCue(hint, ctx)`:
    - `tile`: `YardRenderer.hintGhost(hint)`; for a `pickup` step also the HoldRing hint on the tile, converted to
      screen pixels exactly as `driveHint` does (`HoldRing.hint` takes screen pixels, HoldRing.luau:359); for a
      mirror `place` step also `BuildController.setTapCue({ id = "hint", where = "tile", kind = "mirror", x, y, o })`.
    - `tray` or `bar`: `YardRenderer.hintGhost(nil)` and `Hud.pulse(cue.button)`.
  - Otherwise: `YardRenderer.hintGhost(nil)`, and `roundCue` routed like the home cues.
  - Leaving round mode clears both, `Hud.pulse(nil)` and `BuildController.setTapCue(nil)`.
- **Cache key** (graft from keep). It drops the raw `glow` and uses affordability booleans instead
  (crystal, mirror, upgrade), plus:
  - layout and bag;
  - `lifetimeGlow > 0`;
  - mode, the tool, the selection and `history.n`;
  - the round view's hint;
  - `idle >= teach.idle`, `t >= teach.mirrorFrom` and `t >= teach.pulseAfter`.
  A Glow tick then recomputes nothing.
- **The `CUE` line** (client `warn`, on every change of what is shown, and at most one per poll):
  `[Glowyard] CUE id=<id|hint|none> where=<tile|tray|bar|none> x=<x|-> y=<y|-> t=<seconds since start, 1 dp>`.

#### 3.4.4 Hud (P4)
- **`Hud.pulse(name: string?)`** adds a UIStroke named `CuePulse` to the named button (`Tray_crystal`,
  `Tray_mirror`, `Upgrade` or `PickUp`).
  - `ApplyStrokeMode` is `Border`, like `Selected` and `Pulse` (Hud.luau:976-983, 1133-1141), so the stroke
    outlines the button and never the text.
  - Its colour is Theme `text` (not `accent`, which `Selected` uses), and its `ZIndex` is the `Selected` stroke's
    `ZIndex + 1`, so it stays visible on a selected card.
  - It pulses through `Enabled` plus one `Kit.loop` on `Transparency`, at the same rate as the Play `Pulse`.
  - Only one is shown at a time; `nil` removes it.
  - The reserved `Pulse` and `Selected` strokes are untouched.
- **`Hud.setPlayPulse(on: boolean)`** (new). The Play `Pulse` becomes `Play.Visible and historyN == 0 and
  playPulse`, where `playPulse` is the last value set (true until the first call, so a client whose
  `OnboardingController` has not polled yet keeps today's behaviour). `historyN` comes from the `history` key, and
  falls back to `RoundController.roundsPlayed()` when the key is missing.
- **`Onboarding.playPulse(session, context)`** is `(context.rounds or 0) == 0 and (Onboarding.walkStep(session) ==
  nil or context.t >= teach.pulseAfter)`: Play pulses once the walk is off or complete, or after two minutes.

### 3.5 The away moment (P5, `src/client/UI/AwayPanel.luau`; replaces the skeleton)

```lua
AwayPanel.init()        -- nothing is built until needed; safe to require server-side
AwayPanel.start()       -- StateController.observe("away", fn) (StateController has init, start, get, observe and
                        -- waitUntilReady; there is no `changed`), plus the LocalPlayer attribute GlowyardDrawn
AwayPanel.open(away: { seconds: number, gain: number, full: boolean })
AwayPanel.close()       -- fires DismissAway, then destroys the ScreenGui
AwayPanel.isOpen(): boolean
```

**When it shows.** It opens once per visit, when both of these hold:
- the `away` key is present;
- the LocalPlayer attribute `GlowyardDrawn` is true, so it never shows under Loading.

It never shows on a first visit, because the key is only set at 60 s or more.

**Layout.** Everything is built with `Kit` and Scale only.

| Name | What | Placement |
|---|---|---|
| ScreenGui `Away` | `Kit.screen("Away", Theme.displayOrder.Away)` | DisplayOrder 6 (above Results 5, below Touch 20) |
| `AwayDim` | Frame, Theme `ink` at transparency 0.6 | Size `(1 + 2 * DIM_OVERHANG, 1 + 2 * DIM_OVERHANG)` with a local `DIM_OVERHANG = 0.5`, at `(0.5, 0.5)`, anchor `(0.5, 0.5)`, exactly as ResultsPanel's `Dim` (ResultsPanel.luau:58, 409). `Kit.screen` insets the ScreenGui to `CoreUISafeInsets`, so a Scale-1 frame would leave the notch and home-bar bands undimmed |
| `AwaySkip` | Full-area ghost `Kit.button`, Edge disabled, no text | Tap anywhere: `close()` |
| `AwayCard` | `Kit.panel`, centred | Size `(0.40, 0.56)` at `(0.5, 0.5)`, anchor `(0.5, 0.5)` |
| `AwayTime` | `Kit.icon("timer")` and `Format.clock(away.seconds)` (role `title`) | Card band 0.08-0.30 |
| `AwayGain` | `Kit.icon("glow")` and "+N" (role `hero`), counting from 0 to `math.floor(gain)` over 1.2 s with `Kit.countTo`, then `Kit.playSound("coins")` | Card band 0.34-0.74 |
| `AwayFull` | `Kit.progressBar` at 1.0 in Palette `lantern`, only when `away.full` (the Lantern was full) | Card band 0.80-0.88 |

**Behaviour.**
- It pops in with `Kit.pop(AwayCard)`.
- It closes on a tap or after 6 s.
- It has no words and no offer.
- `Theme.displayOrder.Away = 6` is added by the lead's scaffold.
- The `Away` ScreenGui sets `ClipToDeviceSafeArea = false` inside a `pcall`, as ResultsPanel does
  (ResultsPanel.luau:418); a ScreenGui property, not a Frame one. `p5_shell` asserts `AwayDim`'s size, anchor and
  position and the ScreenGui's `ClipToDeviceSafeArea == false`.

### 3.6 Sound toggle (P4 client, P5 server)

**Why one toggle (review findings 16 and 43).** Two 44 px toggles do not fit between Tray and Play at the worst
inset `p3_hud` uses (`{ top 58, bottom 21, side 59 }` on 667 x 375): the safe height is 375 - 58 - 21 - 16 = 280 px,
Tray ends at 140 and Play starts at 235.2, a free band of 95.2 px. Two toggles at 0.52 and 0.66 grow to their 44 px
minimum and overlap by 4.8 px (145.6-189.6 and 184.8-228.8). One toggle fits with room on both sides.

**Placement** (Hud right column, inside the safe frame; L19):
- `SoundToggle` at `Position (1, 0.59)`, a `Kit.button` style `ghost`, `Size (RIGHT_WIDTH, 0.12)`, anchor
  `(1, 0)`, with a `UIAspectRatioConstraint` of 1, inside the free 0.50-0.84 (Tray 0-0.50, Play 0.84-1.0).
- At the worst inset on 667 x 375 (safe height 280 px) it is 44 px square at 165.2-209.2 px: 25.2 px below Tray and
  26 px above Play. On 852 x 393 (safe height 298 px) it is at 175.8-219.8 px, with Tray ending at 149 and Play
  starting at 250.3. On 1024 x 768 it is larger and the gaps grow.
- It shows at home and in rounds; Results covers it.

**States and icons.** A tap cycles **all on, music off, all off, all on**:

| State `{ music, sounds }` | Icon | Next state |
|---|---|---|
| `{ true, true }` | `Kit.icon("sound")` | `{ false, true }` |
| `{ false, true }` | `Kit.icon("music", { off = true })` | `{ false, false }` |
| `{ false, false }` | `Kit.icon("sound", { off = true })` | `{ true, true }` |
| `{ true, false }` (only from an old or hand-made save) | `Kit.icon("sound", { off = true })` | `{ true, true }` |

`off` adds an `IconSlash` bar in Theme `warn`. The button's attributes `Music` and `Sounds` mirror the state. The
saved shape stays two booleans, so the server and the profile do not change; only "music on, sounds off" is no longer
reachable from the button.

**State.**
- `HudModel.nextSound(s: { music: boolean, sounds: boolean }): { music: boolean, sounds: boolean }` returns a copy:
  the next state of the table above.

**A tap:**
1. computes the new state with `HudModel.nextSound`;
2. applies it at once (`SoundController.applySettings`);
3. calls `Net.fireServer("SetSettings", music, sounds)`.

**`SoundController.applySettings(s)`:**
- The scaffold adds it as a no-op stub (`function SoundController.applySettings(_s: { music: boolean, sounds:
  boolean }) end`, 6.2), so the lead's amendment of `p5_shell` can call it before P4 lands; P4 fills the body.
- It keeps handles to its SoundGroups (66-76) and sets the `Music` volume to
  `if s.music then Sounds.GROUP_VOLUME.Music else 0`, and the same for `Ui` and `Sfx` with `s.sounds`.
- It listens to the `settings` key.
- `setMusic` (172) only remembers the track. The music starts after the first `applySettings`, or 5 s after
  `start` (`SETTINGS_WAIT_SECONDS = 5`), so a player who muted music never hears a blip at join. `p5_shell` step 5
  starts the music by calling `SoundController.applySettings({ music = true, sounds = true })` right after
  `SoundController.start()` (the scaffold's amendment, 6.2), so its "musicYard is playing right after start" and
  fade checks (p5_shell.luau:495-555, 780-789) keep passing. P4's `p3_hud` tests the gate itself: no music before
  the first `applySettings`, music after it, and music 5 s after `start` with no call.

**Server (`src/server/Services/SettingsService.luau`, P5).**
- It registers `Net.onServerEvent("SetSettings", handler, { rate = 2, burst = 4 })`.
- The handler requires `type(music) == "boolean" and type(sounds) == "boolean"` and
  `DataService.get(player) ~= nil`, and silently ignores anything else.
- It writes `profile.settings`, calls `StateService.set(player, "settings", {...})` and
  `DataService.saveSoon(player)`, then warns `[Glowyard] SETTINGS plot=<i> music=<bool> sounds=<bool>`.

### 3.7 Release blockers

#### 3.7.1 The 9th player and serverSize
- **Server:** the FULL check before any load (3.1.7), then a kick with `MESSAGE_FULL`.
- **Place:** `tools/cloud/place.sh serversize 8`, read back with `check_access.sh`. If the key lacks
  `universe.place:write`, the owner sets Max Players 8 in the Creator Hub.

#### 3.7.2 Onboarding funnel (P5)

AnalyticsService's onboarding funnel counts a skipped step as done, so it is reported strictly in order (L22). A
step that many players never reach would hold back every later step, so the ordered funnel holds only the steps
every player passes on the way to a second visit (review finding 41). The two yard milestones (the second crystal and
the first crossing) are reported apart, as custom events, each once per profile.

```lua
-- src/shared/Logic/FunnelSteps.luau   requires: ./RoundHistory
export type Step = { step: number, name: string }
FunnelSteps.NAMES = { "joined", "lit", "round", "finished", "medal", "next", "returned" }
FunnelSteps.MILESTONES = { "crystal2", "crossed" }
FunnelSteps.due(profile: { [string]: any }, session: Game.Session?): { Step }
	-- in order from profile.funnel + 1, stopping at the first step whose fact does not hold (L22)
FunnelSteps.milestonesDue(profile: { [string]: any }, session: Game.Session?): { string }
	-- in MILESTONES order: each name whose fact holds and profile.funnelYard[name] ~= true
```

| Step | Name | Fact |
|---|---|---|
| 1 | joined | `session ~= nil` |
| 2 | lit | `session.data.bestRate > 0` |
| 3 | round | `profile.rounds.started >= 1` |
| 4 | finished | `profile.rounds.n >= 1` |
| 5 | medal | `RoundHistory.medalCount(profile.rounds) >= 1` |
| 6 | next | `profile.rounds.n >= 2` |
| 7 | returned | `profile.visits >= 2` |

| Milestone | Fact |
|---|---|
| `crystal2` | crystals in the layout plus the bag `>= 2` |
| `crossed` | `session.result.crossLit >= 1` (the yard session) |

`src/server/Services/FunnelService.luau` runs one Heartbeat with a 1 s accumulator. For each player with a slot
and a profile:
- for each due step, it:
  1. calls `Telemetry.funnel(player, step, name)` (Telemetry.luau:46, unchanged);
  2. warns `[Glowyard] FUNNEL step=<k> name=<s> plot=<i> visit=<v> t=<seconds since join>`;
  3. sets `profile.funnel = k`;
- for each due milestone, it:
  1. calls `Telemetry.custom(player, "yard_" .. name, 1)` (Telemetry.luau:79, unchanged);
  2. warns `[Glowyard] FUNNEL milestone=<s> plot=<i> visit=<v> t=<seconds since join>`;
  3. sets `profile.funnelYard[name] = true`.

So each step is reported once per profile, in order, and each milestone once per profile, in any order.

#### 3.7.3 Loading and the lock wait (P5)
- The player attribute `GlowyardSave` is:
  - `"loading"` from the start of join;
  - `"ready"` once the player is ready;
  - `"full"` on FULL.
- **Loading.client.luau:**
  - While the attribute is `"loading"`, the limit is `SAVE_READY_LIMIT = 75`; otherwise `READY_LIMIT = 25`
    (line 40) stays.
  - After 25 s, a slow breathing Lantern glow is added, with no words.
  - `"full"` closes Loading, so the kick dialog shows.
- **Main.client (lead, section 6):** `BOOT-WAIT` at 60 s while loading, and `BOOT-FAIL` only at 120 s.

### 3.8 Remotes, state keys and attributes (frozen)

| Kind | Name | Shape | Owner |
|---|---|---|---|
| RemoteEvent (new) | `SetSettings` | client to server `(music: boolean, sounds: boolean)`; 2/s, burst 4 | name: lead scaffold; handler: P5; client: P4 |
| RemoteEvent (existing, now handled) | `DismissAway` | client to server, no arguments; 1/s, burst 2 | handler P5; client P5 (AwayPanel) |
| RemoteFunction (existing) | `Round` | new command `"next"`; returns `Game.Outcome` (`not_over`, `not_in_round`) | P2 |
| Private state | `settings` | `{ music: boolean, sounds: boolean }`; set at join before `ready`, and on every SetSettings | P5 |
| Private state | `away` | `{ seconds: number, gain: number, full: boolean }`; set at join when away is 60 s or more; removed by DismissAway | P5 |
| Private state | `history` | `{ n: number, medals: number }`; set at join and after every round end | P5 (join), P2 (end) |
| `round` view | `hint` (existing field) | `Round.Hint?`, one step | P2 |
| `result` view | `reward`, `why` | `reward: number` (whole Glow), `why: string?` | P2 |
| Player attribute | `GlowyardSave` | `"loading" \| "ready" \| "full"` | P5 |
| Workspace attribute (Studio only) | `GlowyardStudioSaves` | `true` opts Studio into `GlowyardProfiles_v1_studio` | P1 reads |

### 3.9 New log lines (frozen; each is a `warn` starting `[Glowyard] `)

| Line | Side | Defined in | Whitelisted by |
|---|---|---|---|
| `DATA event=...` | server | 3.1.12 | `"[Glowyard] DATA "` |
| `VISIT event=...` | server | 3.1.12 | `"[Glowyard] VISIT "` |
| `ROUND event=reward ...` | server | 3.2.4 | existing `"[Glowyard] ROUND "` |
| `ROUND event=hint ...` | server | 3.2.4 | existing `"[Glowyard] ROUND "` |
| `SETTINGS plot=...` | server | 3.6 | `"[Glowyard] SETTINGS "` |
| `FUNNEL step=...` and `FUNNEL milestone=...` | server | 3.7.2 | `"[Glowyard] FUNNEL "` |
| `CUE id=...` | client | 3.4.3 | `"[Glowyard] CUE "` |
| `BOOT-WAIT side=client ...` | client | 3.7.3 | `"[Glowyard] BOOT-WAIT "` |
| `FULL plots=...` | server | unchanged | **not** whitelisted (only `dryrun_save` f expects it) |

session.sh (P1):
- It prints all of these.
- It counts as failures the DATA failure events of 3.1.12 and `[DataService]` lines without `failed (try`.
- It prints a `kick reason=locked` that a later `DATA event=load` for the same key follows as `WARN` (the player got
  in after the wait), and counts it as a failure only when no such load follows (review finding 8). Its verdict
  line is `PASS`, `PASS with WARN` or `FAIL`.
- It does not count `BOOT-WAIT` as a failure. A session whose client printed `BOOT-WAIT` and later `BOOT-OK`
  passes.

---

## 4. Frozen shared interfaces

Every signature here is frozen at the scaffold (section 6, step 0). A package may add private functions, but it
may not change a frozen signature. A needed change goes to the lead, who amends this section and tells every
package.

### 4.1 Modules and owners

| Module | Kind | Owner | New or changed |
|---|---|---|---|
| `Shared/Logic/RoundHistory` | pure | lead (scaffold) | new |
| `Shared/Logic/ProfileSchema`, `Shared/Util/Storable` | pure | P1 | new |
| `Server/Logic/ProfileEnvelope` | pure | P1 | `isNewer` |
| `Server/Services/DataService` | server | P1 | 3.1.4 |
| `Shared/Logic/RoundPay`, `Shared/Logic/Deal` | pure | P2 | new |
| `Shared/Logic/Round` | pure | P2 | `hint`, `afterEdit` |
| `Server/Services/RoundService` | server | P2 | 3.2.4 |
| `Client/UI/ResultsPanel`, `Client/Controllers/RoundController`, `Client/Controllers/TransitionController` | client | P2 | 3.2.7-3.2.8 |
| `Shared/Config/Palette`, `Shared/World/BoardSkin` (new), `Shared/World/YardBlueprint`, `Shared/World/YardDress`, `Shared/World/Scenery` | pure | P3 | 3.3 |
| `Client/Controllers/YardRenderer`, `DressController`, `SceneController` | client | P3 | 3.3 |
| `Shared/Logic/Onboarding`, `Shared/Logic/HudModel` | pure | P4 | 3.4, 3.6 |
| `Client/Controllers/OnboardingController`, `SoundController`, `BuildController`, `Client/UI/Hud` | client | P4 | 3.4, 3.6 (`BuildController`: `setTapCue` only, L30) |
| `Server/Services/YardService` | server | P5 (types and stubs from the scaffold) | 3.1.6-3.1.8 |
| `Server/Services/SettingsService`, `FunnelService` (new; compile-safe stubs from the scaffold), `Shared/Logic/FunnelSteps` (new) | server, pure | P5 | 3.6, 3.7 |
| `Client/UI/AwayPanel` (no-op stub from the scaffold), `First/Loading.client` | client | P5 | 3.5, 3.7.3 |
| `Config/Balance`, `Net/RemoteNames`, `Client/UI/Kit`, `Client/UI/Theme`, both Main files | config, entry points | lead | scaffold and integration |

### 4.2 Cross-package signatures (by consumer)

| Signature | Provider | Consumers |
|---|---|---|
| `RoundHistory.*` (3.2.1) | lead | P1, P2, P4 (view only), P5 |
| `Balance.round.reward`, `Balance.round.hintMax`, `Balance.firstMinute.teach` | lead | P2, P4 |
| `Kit.icon("next" \| "music" \| "sound", props?)` with `props.off: boolean?` | lead | P2, P4 |
| `RoundHistory.bestEver(h)` | lead | P2 |
| `Theme.displayOrder.Away = 6` | lead | P5 |
| RemoteNames `SetSettings` | lead | P4, P5 |
| `YardService.Slot` fields `history`, `dealKey`, `lastPay`, `finalized` | lead (type), P5 | P2 |
| `YardService.onFinalizing: Signal<Slot, number, number?>` | lead (declared), P5 (fires) | P2 (connects `RoundService.finalize`) |
| `YardService.markDirty(slot)` | lead (no-op stub), P5 (body) | P2 |
| `YardService.swap(slot, round)` | lead (complete in the scaffold) | P2 |
| `DataService.saveSoon(player)`, `ProfileEnvelope.isNewer`, `ProfileSchema.*`, `Storable.check` | P1 | P5 |
| `RoundService.finalize(slot, nowUnix, roundNow?)`, `RoundService.hintTick`, `RoundService.next` | P2 | P5 (tasks), lead |
| `RoundController.view().hint` (existing view field), `RoundController.next(): boolean` | P2 | P4 (view), P2 (ResultsPanel) |
| `TransitionController.coverFor(boardId)`, `TransitionController.uncover()` | P2 | P2 (ResultsPanel only; never RoundController, 3.2.8) |
| `YardRenderer.setCue(cue)` (existing; new kinds `crystal`, ring-only `holdPiece` and `upgrade`), `YardRenderer.hintGhost(hint: Round.Hint?)` (no-op stub from the scaffold) | P3 | P4 |
| `YardRenderer.cueShown(): boolean`, `YardRenderer.cueChanged: Signal<>` | P3 | P3 (DressController) |
| `BoardSkin.tileColor(x, y, n, seed)` | P3 | P3 only |
| `Hud.pulse(name?)`, `Hud.setPlayPulse(on)` | P4 | P4 (OnboardingController) |
| `BuildController.setTapCue(cue?)` | P4 | P4 (OnboardingController) |
| `Onboarding.hintCue`, `Onboarding.playPulse`, `Onboarding.tapOrientation`, `Onboarding.walkStep` | P4 | P4 |
| `SoundController.applySettings(s)` (no-op stub from the scaffold), `HudModel.nextSound(s)` | P4 | P4; the lead's `p5_shell` amendment (6.2) |
| `FunnelSteps.due(profile, session)`, `FunnelSteps.milestonesDue(profile, session)` | P5 | P5 |
| `SettingsService.init/start`, `FunnelService.init/start`, `AwayPanel.init/start/open/close/isOpen` | lead (stubs), P5 (bodies) | lead (Main wiring at step 3) |

**Scaffold code in YardService.luau** (the lead writes it in step 0; P5 owns the file afterwards and keeps these
signatures):
```lua
-- Player layer: P5 replaces the body with DataService.saveSoon for the slot's player. Never yields.
function YardService.markDirty(_slot: Slot) end

-- R2 Next (Round Toy Contract line 440): replaces an ended parked round with a new one. parkedAt stays, so the
-- yard's away time keeps counting from the first park.
function YardService.swap(slot: Slot, round: Round.Round)
	local parked = slot.round
	if parked == nil or parked.endedAt == nil then
		error("YardService.swap: no ended round is parked on this slot", 2)
	end
	slot.round = round
	YardService.refreshPlot(slot)
end
```
`swap` is complete in the scaffold, so P2 can test Next end to end in its own clone.

### 4.3 Stand-in additions (P1, `tools/cloud/engine_standin.luau`; the whitelist lands in the scaffold)

| Addition | Behaviour |
|---|---|
| `game.JobId` | `"standin-job"` |
| `game:BindToClose(fn)` | Stores `fn`. `world.close()` runs each callback on its own thread (`task.spawn`) and returns when every callback has returned, or after 30 s of real time (the engine's limit), whichever is first. It does not "drain the scheduler": Lune's `task` has no such call (review finding 3) |
| `os.clock` in the server and task vms (review findings 3 and 30) | Returns Lune's `os.clock() + w.offset`, so `world.skip` moves DataService's clocks (DataService.luau:199, 312, 538, 577, 611; autosave, `saveSoon`, the orphan wait, `onClose`) the way it already moves `os.time()` and `GetServerTimeNow`. The client vm keeps Lune's own `os.clock`: `Kit`, `Loading` and `OnboardingController` time real animations and real idle. `task.wait` and `task.delay` stay real time in every vm (they are `@lune/task`) |
| `w.osClock()` | The server vms' clock, `os.clock() + w.offset` |
| `GetService("DataStoreService")` | `DataStoreStandin.new(w.osClock)` (`tests/lib/DataStoreStandin.luau`): `GetDataStore(name)`, `UpdateAsync(key, fn)` (a transform returning nil writes nothing), `GetRequestBudgetForRequestType()` (returns 1e9). By default synchronous, with no failures. `latency(seconds)` waits real seconds (`task.wait`) |
| `GetService("AnalyticsService")` (review findings 2, 14 and 24) | A stub table: `LogOnboardingFunnelStepEvent(player, step, name)` appends `{ userId, step, name }` to `w.funnel`; `LogCustomEvent(player, name, value?, fields?)` appends `{ userId, name, value }` to `w.custom`; `LogEconomyEvent(...)` appends its arguments to `w.economy`. Today an unknown service falls through to the Lune DataModel, the call fails inside `Telemetry`'s pcall, and `Telemetry` warns `[Telemetry] funnel failed: ...` (Telemetry.luau:26-31; the first failure always warns), which no whitelist accepts. `[Telemetry]` is **not** whitelisted: a Telemetry warn in a dry run stays a failure |
| `w.store` | `peek(store, key)`, `poke(store, key, value)`, `latency(seconds)`, `failNext(n)`, `requests(store, key): number`, `ghostNext()` (the next transform runs twice) |
| `Player:Kick(message)` | Records `{ userId, message }` in `w.kicks` and removes the player |
| `task` in the vm | From `@lune/task` if missing |
| warn whitelist (scaffold) | Adds `"[Glowyard] DATA "`, `"[Glowyard] VISIT "`, `"[Glowyard] FUNNEL "`, `"[Glowyard] SETTINGS "`, `"[Glowyard] BOOT-WAIT "`, `"[Glowyard] CUE "` |

World type fields added: `kicks: { { userId: number, message: string } }`, `store: any`, `close: () -> ()`,
`osClock: () -> number`, `funnel: { { userId: number, step: number, name: string } }`,
`custom: { { userId: number, name: string, value: number? } }`, `economy: { any }`. There is no `w.clock`.

**What a skip does to DataService, exactly.** `world.skip(s)` adds `s` to `w.offset`. The autosave loop
(DataService.luau:571-607) wakes every second of **real** time (`task.wait(1)`) and compares the virtual
`os.clock()` with `nextAutosaveAt`. So a dry run that wants the autosave to fire calls `world.skip(n)` and then waits
at least 1.1 s of real time (`task.wait(1.1)`); a skip alone never runs the loop. `dryrun_save`, `p6_save` and
`DataService.spec` use exactly this pattern.

### 4.4 Reserved and new names

The reserved names (pass-1 spec 1.2 and 4.9; Round Toy Contract 3.9) are never reused.

| Where | New names |
|---|---|
| Hud | `SoundToggle` (attributes `Music` and `Sounds`), `CuePulse` (UIStroke). `MusicToggle` is not used (one toggle, 3.6) |
| Results | `Next`, `RewardRow`, `RewardText` |
| Away (new ScreenGui) | `Away`, `AwayDim`, `AwaySkip`, `AwayCard`, `AwayTime`, `AwayGain`, `AwayFull` |
| Kit icon parts | `IconSlash`, `IconChevronA`, `IconChevronB`, `IconNote`, `IconStem`, `IconSpeaker`, `IconCone`, `IconWave` |
| World (client) | `Board`, `Shadow_x_y`, `GeodeTip_x_y_1`, `GeodeTip_x_y_2`, `Crossed_x_y_h`, `Crossed_x_y_v`, `GhostTrace`, `GhostBar`, `GhostRingCore`, `GhostShard` |
| Attributes | `GlowyardSave` (Player), `GlowyardStudioSaves` (Workspace) |

---

## 5. Work packages

### 5.0 Rules for every package
- **One owner per file.** Only the package that owns a file edits it; the lists below do not overlap. A file on
  no list is lead-reserved (5.6).
- **The scaffold first.** The lead's scaffold (section 6, step 0) lands before any package branches. Packages
  clone the integration branch at that commit (P5 later; see the order).
- **Order.**
  - P1, P2, P3 and P4 start in parallel from the scaffold.
  - P5 starts after P1 and P2 have merged and the lead has booted DataService and wired the P5 stubs (section 6,
    steps 1-3), because its join calls `DataService.loadAsync` and its tasks call `RoundService.finalize`.
- **Every package must:**
  - run `bash tools/verify.sh` green in its own clone (format, sourcemap, strict typecheck, Lune specs, place
    build, cloud tools, `selftest`);
  - run its own dry runs and polish checks green;
  - make no edit outside its list.
- **Hard rules apply everywhere:** section 1.2.
- **Golden.** No package regenerates `build/cloud/golden.json`; the lead does (section 6). The selftest writes
  its own golden.

### 5.1 P1 DATA: the saving core and the data tools

**Owns:**
- `src/server/Services/DataService.luau`
- `src/server/Logic/ProfileEnvelope.luau`
- `src/shared/Logic/ProfileSchema.luau` (new)
- `src/shared/Util/Storable.luau` (new)
- `tests/specs/DataService.spec.luau` (new), `tests/specs/ProfileSchema.spec.luau` (new),
  `tests/specs/Storable.spec.luau` (new), `tests/specs/ProfileEnvelope.spec.luau`
- `tests/lib/ServerSandbox.luau`, `tests/lib/DataStoreStandin.luau` (new)
- `tools/cloud/engine_standin.luau` (after the scaffold's whitelist edit)
- `tools/cloud/tasks/data1.luau` (new)
- `tools/cloud/data.sh` (new), `tools/cloud/place.sh` (new), `tools/cloud/mock_cloud.luau`,
  `tools/cloud/mocktest.sh`, `tools/cloud/session.sh`, `tools/cloud/README.md`

**Builds:** 3.1.1-3.1.5, 3.1.10-3.1.13, 4.3 (including the `os.clock` offset, `w.osClock` and the
`AnalyticsService` stub), and the session.sh rules of 3.9.

**Lune specs:**
- `DataService.spec` (Lune-only through ServerSandbox; already in `ALLOWED_SKIPS` from the scaffold):
  1. A fresh load stores the template with a lock and `schemaVersion 0`, `game == false`, and prints a
     `DATA event=load fresh=true` line.
  2. Save, then release: the stored lock is nil.
  3. Stored `schemaVersion 1` against 0 migrations: kicked with `MESSAGE_NEWER`, the stored value is deep-equal
     to before, `DATA event=newer` is printed, and the request log shows no write (regression for probe
     `ds1.luau` step 2).
  4. A newer stored version met by the write transform: treated as lost, and the player is kicked.
  5. A value that is not an envelope: unchanged, and kicked with `MESSAGE_UNREADABLE`.
  6. A live foreign lock: kicked with `MESSAGE_LOCKED` after 25-35 s of virtual time.
  7. A lock older than 600 s is acquired.
  8. `game.glow = 0/0`: `saveAsync` returns false, the stored value is unchanged, and
     `unstorable op=save` is printed.
  9. An unstorable release: the stored copy keeps its last good data, and the lock is nil.
  10. `ghostNext`: the stored value equals the live data, and no field is incremented twice.
  11. A release with `failNext = 50`: the lock stays, `release ok=false` is printed, a rejoin within 600 s is
      kicked as locked, and a rejoin after 600 s loads.
  12. `saveSoon` right after a load: the first stored `game` table is there by t = 16 s.
  13. `close()` with 3 records: every lock is nil, and changes made in `onReleasing` are saved.
  14. Studio:
      - `isStudio` without the attribute: the mock, with zero store requests, the line
        `DATA event=store ... mock=true why=studio-default`, and no `[DataService]` warn.
      - With `GlowyardStudioSaves = true`: the store is `<name>_studio`.
  15. `game.JobId` throwing: `jobId == "studio"`, and init does not throw.
  16. A leave during a load with latency: the lock is handed back, and there is no record.
  17. Two `loadAsync` calls for one player: exactly one UpdateAsync.
  18. `saveSoon` during an in-flight write (`latency(2)`; review finding 6): after the write returns,
      `nextAutosaveAt <= soonAt`, and a second write lands within `SAVE_SOON_GAP_SECONDS` + 1.1 s of the first
      (skip, then a real 1.1 s wait, 4.3). With no `saveSoon` during the write, `nextAutosaveAt` is the write's
      time + 120.
  19. A release whose first attempt committed but whose reply failed (`failNext` after the commit, then a retry
      that finds `lock == nil` and a newer `updatedAt`): `release ok=true already=true`, no `lost` line, no kick.
      A stored lock held by another job keeps today's `lost` path.
- `ProfileSchema.spec`:
  - Every template field has the right type, and `Storable.check(TEMPLATE)` passes.
  - `repair` fixes each wrong type, keeps unknown keys, removes `game.board`, and normalises `rounds` after a
    JSON-like round trip.
  - After `repair` of a profile whose every table field has the wrong type, no table in it is frozen and none is
    shared with `TEMPLATE` (3.1.3; review finding 11).
  - `MIGRATIONS` is empty, and `STORE_NAME` is `"GlowyardProfiles_v1"`.
- `Storable.spec`: each `Why` has a case, the first problem's path is stable, and a 120-id `played` with 120
  `best` entries passes.
- `ProfileEnvelope.spec`: the `isNewer` truth table (nil, a string, an equal version, a lower one, a higher
  one).

**Dry runs and checks:**
- `dryrun_chunk2`, `dryrun_chunk3`, `dryrun_round1` and `dryrun_polish` pass on the changed stand-in
  (DataService not yet booted).
- `mocktest.sh` passes for `data.sh` get, list, unlock and delete, for `place.sh serversize`, and for the
  refusal of a non-DEV universe.
- `session.sh` on canned mock logs:
  - each DATA failure event fails;
  - `[DataService] request ... failed (try 1 of 5)` does not fail;
  - `[DataService] ... could not be loaded` fails;
  - `BOOT-WAIT` followed by `BOOT-OK` passes;
  - `kick reason=locked` followed by a `DATA event=load` for the same key is a `WARN` and the verdict is
    `PASS with WARN`; with no such load it fails;
  - `release ok=true already=true` passes.

**Route A:** SMOKE-3 (first run ever, unchanged), then **DATA-1** (new; self-checking, no `--@check`,
`--@timeout 240s`, store `ZZ_Data1`). DATA-1 uses fake players
`{ UserId = -91001 - i, Name, DisplayName, Parent = Players, Kick = fn }`. Its steps:
0. Print `game.JobId`, `RunService:IsRunning()`, the seconds `task.wait(0.1)` took, and
   `GetRequestBudgetForRequestType(StandardRead/StandardWrite)`. Count how many times a transform runs for one
   UpdateAsync on a fresh key. Check that a transform returning nil leaves the value unchanged. Remove leftover
   keys.
1. `DataService.init({ storeName = "ZZ_Data1", template = ProfileSchema.TEMPLATE, migrations = {} })`, with no
   `start()`.
2. Load A fresh, then read it raw.
3. Set `game`, record one round with `RoundHistory.record`, `saveAsync`, then read raw.
4. **Number precision** (keep): store 1234.5678901234567, 0.1 + 0.2, 2^53 - 1 and 1e15 + 0.5 as
   `products.n1` to `products.n4`, `saveAsync`, then read raw.
5. **Size** (keep): fill `rounds.played` with 120 ids and `best` with 120 entries, then
   `#HttpService:JSONEncode(envelope)`.
6. Write `schemaVersion = 1` raw to C, then load C.
7. Write `"garbage"` raw to D, then load D.
8. `game.glow = 0/0`, `saveAsync`; then `glow = 5`, `saveAsync`. Then, as a report with no pass mark (review
   finding 23): a raw `UpdateAsync` on key F whose transform returns `{ x = 0/0, y = math.huge }`; print
   `DATA-1 fact nan-write ok=<bool> read=<raw JSON or error>`, then remove F.
9. Release A.
10. Load B, make it unstorable (a mixed table), and release B.
11. Only if step 0's `task.wait` resumed: put a live lock `other-job` on E, then load E, timed.
12. Remove every key.

Pass marks:
- 0: the facts are printed, the budgets are numbers, and the transform ran at least once. The run count is printed
  (`DATA-1 fact transform-runs=<n>`) and recorded; a count above 1 is a fact for F14, not a failure (review
  finding 7).
- 2: `game == false`, the lock's job equals `if game.JobId ~= "" then game.JobId else "studio"` (the same rule as
  3.1.4 item 1; a Route A task's JobId may be empty), version 0, and a `DATA event=load fresh=true` line.
- 3: raw `rounds.n == 1`.
- 4: every number reads back with a relative error of at most 1e-12; each one's error is printed
  (`DATA-1 fact precision n1=<err> ...`) and whether all four were exact is recorded.
- 5: under 10,000 bytes.
- 6: `MESSAGE_NEWER`, the raw value is unchanged (equal JSONEncode), and `DATA event=newer`.
- 7: `MESSAGE_UNREADABLE`, and the raw value is unchanged.
- 8: `false`, then `true`, the raw glow stays finite, and one `unstorable op=save`.
- 9: the raw lock is nil.
- 10: the raw lock is nil, and the raw `game == false` (the last good copy).
- 11: `MESSAGE_LOCKED` after 25-40 s.
- 12: every get is nil.

It prints `DATA-1 OK` or `DATA-1 FAIL <step>: <why>`. The printed engine facts go into Verified in Engine.

**In the stand-in (review finding 12).** When `game.JobId == "standin-job"` (4.3), DATA-1 skips steps 0 and 11
(engine facts and a real 25-40 s lock wait) and step 8's raw NaN report, and prints `DATA-1 OK standin` when the
rest pass. The selftest runs it this way against `DataStoreStandin` (6.3 d), so a broken task is found on the PC,
not after a publish.

**Acceptance:** verify.sh green (its selftest runs DATA-1 in the stand-in), `mocktest.sh` green, and the four
existing dry runs green.

### 5.2 P2 ROUNDS: rewards, Deal, Next, the guided hint

**Owns:**
- `src/shared/Logic/Deal.luau` (new), `src/shared/Logic/RoundPay.luau` (new), `src/shared/Logic/Round.luau`
- `tests/specs/Deal.spec.luau` (new), `tests/specs/RoundPay.spec.luau` (new), `tests/specs/Round.spec.luau`,
  `tests/specs/RoundPurity.spec.luau`
- `src/server/Services/RoundService.luau`
- `src/client/UI/ResultsPanel.luau`, `src/client/Controllers/RoundController.luau`,
  `src/client/Controllers/TransitionController.luau`
- `tools/cloud/tasks/kit.luau`, `tools/cloud/make_golden.luau`, `tools/cloud/tasks/round1.luau` (each after
  the scaffold's edit), `tools/cloud/tasks/round2.luau` (new), `tools/cloud/compare.luau`
- `tools/cloud/dryrun_round1.luau` (after the scaffold's Play-check edit, 6.2 item 13b), `tools/cloud/dryrun_round2.luau`
  (new)
- `tools/cloud/polish/p7_rounds.luau` (new)

**Builds:** 3.2.3-3.2.8. It also keeps the two glue models in step (critic):
- `make_golden.luau` round1Driver mirrors the new `finish`: `slot.history = RoundHistory.new()`, `saw` at
  begin, and quote, record, commit and grant at finish.
- `Kit.ROUND1.contract` gets `glowAfter1 = 563.5` and `glowAfter2 = 575.0`, with the reason in a comment
  (D59 item 11).
- `Kit.checkRound1` adds the two reward lines:
  - `why=first seconds=300 amount=345.00`;
  - `why=none seconds=0 amount=0.00`.

**Lune specs:**
- `Deal.spec`: contract line 771's cases on `RoundHistory`, plus the JSON round trip (3.2.6).
- `RoundPay.spec`:
  - each medal gives its seconds;
  - the first round pays `max(medal, 180)`, and 0 when `points == 0`;
  - a first round recorded with 0 points does not use up the floor: the next round that scores gets
    `why=first`, and a round after a scoring round never does (review finding 46);
  - the 16th paid round of a day is `late` at 0.25;
  - a new UTC day resets `paidToday`;
  - `none` does not count;
  - `quote` does not change `h`.
- `Round.spec` additions:
  - On every `guide` board (44), from an empty guided round, following `Round.hint` through `Round.act` gives
    1 to 8 hints.
  - Each hint is a single `place`, `flip` or `pickup` that raises `bestRate`.
  - The final medal is at least Bronze (the probe gives 3-4 hints and 352-530 points).
  - An edit that is not the hint clears it and sets `stallFrom`.
  - `Round.hint` takes at most 5 ms each in Lune (the probe's worst is 0.59 ms).
- `RoundPurity.spec`:
  - `Deal`'s closure equals `{ Deal, BoardPool, Balance, Rng, RoundHistory }`;
  - `Round`'s closure is unchanged and contains neither `RoundPay` nor `RoundHistory`.

**Dry runs:**
- `dryrun_round1`:
  - Its Play check (dryrun_round1.luau:250-259) is the scaffold's tolerant version (6.2 item 13), which P2 keeps:
    P4's held pulse (3.4.4) is not in P2's clone. The lead tightens it at step 6 (6.3 e).
  - It plays whatever board Deal deals: it reads `BoardId` after Play and sends that board's answer from
    `BoardAnswers`.
  - It expects 1000 points (sun) and a reward line `why=first amount=` equal to 300 x the yard rate.
  - It ends with `process.exit(0)`.
  - Its other checks are unchanged.
- `dryrun_round2` (new; run with `--golden build/cloud/selftest/golden.json`, the golden verify.sh's selftest
  writes, never `build/cloud/golden.json`, which only the lead regenerates; review finding 33):
  - Play gives a guided round. At GO the `round` view's `hint` is set. P2 checks the view only: `Client.Ghost` is
    drawn by P3's `hintGhost` and driven by P4's `OnboardingController`, neither of which is in P2's clone
    (review finding 27).
  - Following it (the hint's step sent through the `Act` remote exactly as `BuildController` sends an edit, with
    the hint's `o`) raises the score and clears it. 10 s idle gives the next hint.
  - The lead's step-6 edit (6.3 e) adds, once P2, P3 and P4 are merged: `Client.Ghost` holds the hint ghost at GO,
    and the hint is followed with taps (a tray tap first for a crystal step, 3.4.2).
  - Done, then Next (an icon button at least 44 px in the band 0.60-0.82, ZIndex above `Skip`):
    - the cover plays;
    - `BoardId` changes;
    - `RewardText` ends at `"+" .. HudModel.glowText(reward)`.
  - Next twice gives three different boards.
  - `"next"` with a live round returns `not_over`.
  - No client state key holds a layout string.
  - `w.errors` is empty, and it ends with `process.exit(0)`.
- `p7_rounds` (polish):
  - Next and Home geometry under both `p3_hud` insets at its three screens, both at least 44 px (3.2.7).
  - `RoundController`'s source requires neither `TransitionController` nor `ResultsPanel` (3.2.8).
  - Home's style is `secondary`.
  - `RewardRow` is hidden when the reward is 0.
  - A tap on Next within 0.6 s of it showing does nothing.
  - `ctx.pixelSized` is empty.

**Route A:** ROUND-1 amended (pins above). **ROUND-2** is new (`--@check round2`, `--@timeout 120s`, with
`compare.luau round2`).

Steps:
1. Deal alone, key 7, a fresh history: six picks, with `saw` and `record` after each, using medals bronze,
   none, silver, gold, none, bronze. Pick 5 has `want = "tight5"`.
2. Through RoundService, on a slot opened with key 7 at a fixed `openedAt`:
   - `play`, then `hintTick` at GO;
   - apply the hint, then `hintTick` 10 s later;
   - the answer, then `done`;
   - `next` while live (refused), then `next` after the end;
   - the answer, `done`, `next`, then `home` at once.
3. A history with `day = RoundPay.day(YardService.now())` and `paidToday = 15`: a Sun.
4. A live round with one edit, then `RoundService.finalize(slot, nowUnix, roundNow)`; and a live round with
   zero edits, then `finalize`.
5. Read every view.

Pass marks (golden from make_golden's model):
- 1: no repeat; picks 1-2 are easy `tight5` and only pick 1 is guided; `classic5` is first offered right after
  the 2nd medal; pick 5 is `tight5`.
- 2:
  - round 1's board has `guide = true`;
  - the GO hint is a single place, flip or pickup equal to golden's; the hint after 10 s equals golden's;
  - the reward is `why=first`; the live `next` gives `not_over`;
  - round 2's board differs from round 1's, and round 3 follows Deal;
  - `home` pays the away time once, and the yard's Glow equals golden's sum.
- 3: `why=late share=0.25 seconds=75`.
- 4:
  - the touched round is recorded (`n + 1`) and paid by its medal;
  - the untouched one is not recorded, but `started` counted it and its board is in `played`.
- 5: no view holds a layout string, and `resultView.reward` matches the reward line.

**Acceptance:** verify.sh green (its selftest runs dryrun_round1 against the selftest golden written by the
changed make_golden), `dryrun_round2 --golden build/cloud/selftest/golden.json` and `p7_rounds` green, and
`RoundPurity` green.

### 5.3 P3 LOOK: the board, the pieces, the ghosts, the islets

**Owns:**
- `src/shared/Config/Palette.luau`
- `src/shared/World/BoardSkin.luau` (new), `src/shared/World/YardBlueprint.luau`,
  `src/shared/World/YardDress.luau`, `src/shared/World/Scenery.luau`
- `src/client/Controllers/YardRenderer.luau`, `src/client/Controllers/DressController.luau`,
  `src/client/Controllers/SceneController.luau`
- `tests/specs/Palette.spec.luau`, `tests/specs/BoardSkin.spec.luau` (new), `tests/specs/YardBlueprint.spec.luau`,
  `tests/specs/YardDress.spec.luau`, `tests/specs/Scenery.spec.luau`
- `tools/cloud/polish/p1_scene.luau`, `tools/cloud/polish/p2_dress.luau`, `tools/cloud/polish/p4_input.luau`
- `tools/scenes/yard.luau`, `tools/scenes/dress.luau`, `tools/scenes/scenery.luau`

**Builds:** 3.3. `YardRenderer.hintGhost` is P3's (it replaces the scaffold's no-op stub); P4 calls it.
`YardRenderer.cueShown` and `cueChanged` are P3's too, for the still Waiting rings (3.3.3).

**Lune specs:**
- `Palette.spec`:
  - a "pass 2" block with the new keys' values, and every contrast in 3.3.1 at least its table value minus
    0.01;
  - the ladder's neighbour distance is at least 30, and neighbouring lit caps differ by at least 40;
  - `PINNED` is unchanged.
- `BoardSkin.spec`:
  - `tileColor` is deterministic;
  - the checker parity holds;
  - jitter stays within 2%, and there is no edge scale (`n` does not change the colour);
  - for sizes 5-8 and seeds 0, 7, 12345 and 987654321: every orthogonal neighbour pair is at least 1.10 with the
    odd tile the brighter, and every tile is at least 1.85 against `slab` (3.3.2);
  - `partLook` gives the 3.3.1 colours and materials.
- `YardBlueprint.spec`:
  - tiles use `BoardSkin.tileColor`, rocks and wedges Slate `rockTop`/`rockBody`, the geode Granite
    `boardGeode`;
  - the unlit crystal, the Waiting ring (Neon `beam`, 0.08, 0.6) and the mirror (brass, `mirrorPane` 0.25) are
    as specified;
  - **counts unchanged**; `GoldenGuard.spec` passes untouched (39; 5/2; 7/3).
- `YardDress.spec`:
  - line 146 becomes `inner.color == BoardSkin.tileColor(3, 5, 5, seed)`;
  - `crossed` equals `crossLit` on the starter (0), on the walk layout `c1@2,3;m1@4,3;m1@2,5;c1@3,5;m0@4,5`
    (1), and on all 120 par layouts;
  - `board()` respects `BOARD_CAP` and the priority, with at most 8 crossed markers;
  - the Dress counts 19/19/13 and 23/23/22 are unchanged;
  - the lit cap mix is 0.3 toward `beamFocused`.
- `Scenery.spec`: the counts 36/64/84 are unchanged, and the islet parts use `isletTop`/`isletEdge`.

**Polish checks:**
- `p1_scene`: Atmosphere 0.30/1.2; everything else unchanged.
- `p2_dress`:
  - the server Base tiles' colours equal `BoardSkin.tileColor`, and the rocks are Slate;
  - `Client.Board` exists, with one `Crossed_` pair on the walk layout and none on the starter;
  - the Waiting-ring loops are at most 6, and none survive a tier rebuild;
  - no Waiting-ring loop runs while `lifetimeGlow == 0` or while `YardRenderer.cueShown()` is true; the loops
    come back on the next `drawn` after the cue clears (3.3.3);
  - the Board parts are within `BOARD_CAP`;
  - the existing Dress checks pass.
- `p4_input`:
  - the ghost mirror has 5 parts (`GhostGlass`, `GhostBar`, `GhostTrace`, `GhostRing`, `GhostRingCore`), none
    ForceField, every Neon part at transparency 0.45 or more, all CanQuery false;
  - `setCue({ kind = "crystal" })` draws 3 parts;
  - `hintGhost` for a place, a flip and a pickup draws 5 (mirror) or 3 (crystal), 5, and 2 parts;
  - `GhostTrace`'s top is above `GhostRingCore`'s top, and its yaw equals `GhostGlass`'s for `o = 0` and `o = 1`
    (3.3.5);
  - on the starter yard and on a round board, `GhostRingCore`'s colour equals the colour of the server Base tile
    under it (3.3.5);
  - `cueShown()` is true while `setCue` or `hintGhost` holds a cue, and `cueChanged` fires once per change;
  - the existing tap and pose checks pass.

**Route A:** no new task. CHUNK-1 to CHUNK-3 and ROUND-0 run as regressions, since no colour or material is
pinned.

**Studio look list (the lead, section 6 step 7):** items 1-6 of section 8.2.

**Acceptance:** verify.sh green; p1, p2 and p4 green.

### 5.4 P4 TEACH: teaching, the cue pulse, Play pulse, the sound toggle, the tap cue

**Owns:**
- `src/shared/Logic/Onboarding.luau`, `src/shared/Logic/HudModel.luau`
- `src/client/Controllers/OnboardingController.luau`, `src/client/Controllers/SoundController.luau` (after the
  scaffold's `applySettings` stub)
- `src/client/Controllers/BuildController.luau` (new to a package in pass 2; P4 adds `setTapCue` and the one
  `tapTile` change of 3.4.2, nothing else; L30)
- `src/client/UI/Hud.luau`
- `tests/specs/Onboarding.spec.luau`, `tests/specs/HudModel.spec.luau`
- `tools/cloud/polish/p3_hud.luau` (after the scaffold's `NEW_NAMES` edit)

**Builds:** 3.4, and the client half of 3.6.

**Lune specs:**
- `Onboarding.spec`:
  - **The walk through tap semantics** (review finding 35; it replaces "through `Game.dispatch`"). From the first
    light, each cue is followed the way a player's taps would follow it: a `tray` cue sets the tool; a `bar` cue
    on `PickUp` picks up the selection; a `holdPiece` ring selects its tile; a `flipPiece` ring flips; a tile cue
    on an empty tile places the tool's kind with `o = Onboarding.tapOrientation(cue, x, y) or
    Game.bestOrientation(...)`, exactly as `BuildController.tapTile` (3.4.2). Granting the Glow each step needs,
    this gives the rates `1.15, 2.21, 2.21, 2.21, 2.50, 3.80` and ends with `crossLit 1`, for player keys 1,
    4242, 12345 and 987654321. The same walk with `tapOrientation` forced to nil must fail (the regression the
    finding found).
  - **A turned walk mirror** (finding 37): after each mirror step, a flip of that mirror gives a `flipPiece` cue
    on it; following the cues from there restores the rate and ends with `crossLit 1`.
  - **The tool** (finding 36): with the mirror tool held, the crystal step's cue is
    `{ where = "tray", button = "Tray_crystal" }`; with the crystal tool, the ghost crystal on (2,3). The same for
    rule 1b and for `hintCue` on a crystal `place`.
  - **The pickup** (finding 40): with (3,3) selected, the cue is `{ where = "bar", button = "PickUp" }`.
  - The walk turns off when a walk tile holds a piece of another kind, and once `crossLit >= 1`.
  - Rule 1b: the starter crystal picked up, with Glow 0, gives a ghost crystal on (3,5).
  - **The end of the cues** (finding 38): with the walk off, rule 4 cues at `idle >= 12` while every crystal is
    tier 1, and gives nil once any crystal is `c2` or higher, at any `lifetimeGlow` (for example 100 and 1e6).
  - **Rule 4** (finding 39): at the crystal cap with an empty bag the crystal is not cued (an upgrade is, if
    affordable); a crystal in the bag is cued at Glow 0; when an upgrade is cheaper than a crystal the cue is the
    `upgrade` ring on the cheapest crystal, and with that crystal selected it is `{ where = "bar", button =
    "Upgrade" }`; rule 4 gives nil while the walk applies.
  - `roundCue` gives the tray pulse, then (with the crystal tool) a tile on the entry line before the first
    rock, then nil once a crystal is lit, and nil once `rounds >= 1`.
  - `hintCue`: a mirror `place` gives a tile cue with the hint's `o`; a `pickup` with its tile selected gives the
    `PickUp` bar cue.
  - `playPulse` (finding 42): false while the walk is in progress and `t < 120`; true at `t >= 120`, once the walk
    is complete or off, and never once `rounds >= 1`.
  - `Onboarding`'s require closure has no `src/server` path.
  - The D58 recovery cases are unchanged.
  - The worst `cue` cost over the spec's states is at most 2.5 ms.
- `HudModel.spec`: `nextSound` follows the 3.6 table from each of the four states and returns a copy; the
  existing cases are unchanged.

**Polish check `p3_hud`** (amended; the existing cases stay):
- `SoundToggle` is at least 44 px and, under both `INSETS` (`{ 36, 0, 0 }` and `{ 58, 21, 59 }`) at all three
  `SCREENS` (667 x 375, 852 x 393, 1024 x 768), at least 8 px below `Tray` and 8 px above `Play` (review findings
  16 and 43).
- Three taps cycle the attributes `Music`/`Sounds` through `{false, true}`, `{false, false}`, `{true, true}`,
  swap the icon (`IconSlash` present when anything is off), and each fires `SetSettings` with two booleans
  (spied).
- `Hud.pulse("Tray_crystal")` adds `CuePulse` with `ApplyStrokeMode` `Border`, a colour other than `Selected`'s,
  and a `ZIndex` above `Selected`'s; `Hud.pulse("PickUp")` and `Hud.pulse("Tray_mirror")` work the same; `nil`
  removes it (review finding 19).
- Play's `Pulse` (step 4 of the check, p3_hud.luau:700-710, amended): off while the walk is in progress (the
  last `CUE` id is a walk id), on once `Hud.setPlayPulse(true)`, and off at `history.n = 1`.
- With `BuildController.setTapCue` given the walk's (4,3) cue (`kind = "mirror"`, `o = 1`), a tap on an empty
  (4,3) with the mirror tool places `m1`; after `setTapCue(nil)` the same tap places `m0` (review finding 35).
  The check sets the cue directly, so it never waits for `mirrorFrom`.
- **Round hints without P3's renderer** (review finding 27): the check injects a `round` view with a hint
  through `StateController`, spies `YardRenderer.hintGhost` (the scaffold's stub until P3 lands), and asserts
  one call with that hint plus a `CUE id=hint` line; a crystal `place` hint with the mirror tool gives `CuePulse`
  on `Tray_crystal` instead and no `hintGhost` call. The drawn `Client.Ghost` is checked by the lead at step 6
  (6.3 e).
- With no hint and no crystal on the board, `Tray_crystal` gets `CuePulse`.
- **The music gate** (review finding 28): no music `IsPlaying` before the first `applySettings`; music after it;
  music 5 s (`SETTINGS_WAIT_SECONDS`) after `start` with no call.

**Route A:** none new. CHUNK-3's HUD build now includes the toggle, and its at-least-44-px check covers it.

**Acceptance:** verify.sh green; p3 green; the existing p4 still green (P3 edits p4's ghost counts, P4 does
not).

### 5.5 P5 VISIT: join, finalize, leave, close, the away moment, settings, funnel, Loading

**Starts** after P1 and P2 have merged and the lead has booted DataService and wired the P5 stubs into both Main
files (section 6, step 3). So P5's clone already requires, inits and starts `SettingsService`, `FunnelService` and
`AwayPanel`, and P5's own dry runs exercise its bodies through the real `Main.server` and `Main.client` (review
findings 1 and 25: with the wiring at step 5, scenarios d, k, l and m could not pass in P5's clone).

**Owns:**
- `src/server/Services/YardService.luau` (after the scaffold)
- `src/server/Services/SettingsService.luau`, `src/server/Services/FunnelService.luau` (after the scaffold's
  compile-safe stubs; P5 writes the bodies and keeps `init()` and `start()`)
- `src/shared/Logic/FunnelSteps.luau` (new), `tests/specs/FunnelSteps.spec.luau` (new)
- `src/client/UI/AwayPanel.luau` (after the scaffold's no-op stub)
- `src/first/Loading.client.luau`
- `tools/cloud/tasks/save1.luau` (new), `tools/cloud/dryrun_save.luau` (new)
- `tools/cloud/polish/p5_shell.luau` (after the scaffold's `applySettings` call), `tools/cloud/polish/p6_save.luau`
  (new)

**Builds:** 3.1.6-3.1.8, 3.5, the server half of 3.6, 3.7.

**Lune spec:** `FunnelSteps.spec`:
- each fact on a constructed profile and session;
- `due` is ascending, starts at `funnel + 1`, and stops at the first false step;
- a later true step behind a false one is never returned;
- `milestonesDue` returns `crystal2` and `crossed` in that order when both hold, skips a name already true in
  `funnelYard`, and ignores `funnel` (a profile at step 7 with no crossing still gets `crossed` later).

**Dry run `dryrun_save.luau`** (boots the stand-in with the real `Main.server` at this point, which now inits
DataService; ends with `w.close()` and `process.exit`). Scenarios a to m except i run in the table's order in one
world. **Scenario i runs last, in its own fresh world** (a new stand-in world and vm, the real `Main.server`
again): `w.close()` leaves DataService closing for good, so nothing can join after it (review finding 9). A
virtual-time wait is always a `w.skip(n)` followed by a real `task.wait(1.1)` (4.3).

| # | Scenario | Pass |
|---|---|---|
| a | Fresh join | `GlowyardSave = "ready"`, `VISIT event=join first=true`, the stored envelope is locked, and after `w.skip(20)` plus a real 1.1 s wait the stored `game.layout == "c1@3,5"` (saveSoon; the autosave loop compares the skipped `os.clock`, 4.3) |
| b | Place the ghost mirror; play a round with the board's answer; Done; Next; Done; Home | Two `ROUND event=reward` lines; the yard Glow equals the start plus both rewards plus the away pay once |
| c | Leave | The stored lock is nil; `rounds.n = 2`; `played.tight5` has 2 ids; `visits = 1` |
| d | Rejoin after `osTime + 3600` | `VISIT ... away=3600`, with `paid` = 3600 x the rate; the `away` key is present; AwayPanel opens after `GlowyardDrawn`; firing `DismissAway` removes the key |
| e | Start a round, make no edit, leave | Stored `settledAt == parkedAt`; `started == n + 1`; the next join's `collectAway` pays from `parkedAt` |
| e2 | Start a round, make one edit, leave | `rounds.n` went up by 1; a reward line by medal; the stored lock is nil |
| f | 9 players | The 9th sees `FULL` (removed from `w.errors` by this scenario only), is kicked with `MESSAGE_FULL`, and `w.store.requests(..., "p_<id9>") == 0` |
| g | PlayerAdded fired twice for one player | One slot and one load request |
| h | A leave during a load with `latency(2)` | The lock is handed back; no slot, no plot attributes |
| i | In its own fresh world: 3 players (home, a touched live round, an ended round), then `w.close()` | `w.close()` returns within 30 s; every lock is nil; the ended round's and the touched round's rewards are stored; `DATA event=close records=3` |
| j | Poke a profile with `schemaVersion 1`, then join | Kicked as newer; the stored value is unchanged |
| k | `SetSettings(false, true)`, leave, rejoin | The stored `settings.music` is false; the `settings` key is set before `ready` |
| l | `SetSettings("x", 1)` | Ignored: no SETTINGS line, no change |
| m | The funnel through a, b and d, then a second crystal | After a and b, FUNNEL steps 1-6 have fired in order (joined, lit, round, finished, medal, next); after d, step 7 (`returned`); `profile.funnel == 7`; no step was reported twice; `w.funnel` (the `AnalyticsService` stub, 4.3) equals the FUNNEL step lines in order. No milestone has fired. Then a crystal bought and placed on (2,3) gives one `FUNNEL milestone=crystal2` line and one `yard_crystal2` in `w.custom`; picking it up and placing it again repeats neither |
| n | Every scenario, in both worlds | `w.errors` is empty, and no `[Telemetry]` warn was printed |

**Polish checks:**
- `p6_save` (review findings 3 and 30: Loading times itself with the client's real `os.clock`, which
  `world.skip` does not move, Loading.client.luau:196-217):
  - it runs a copy of Loading's source with `READY_LIMIT` replaced by 0.5 and `SAVE_READY_LIMIT` by 1.5, the
    way `p5_shell` already replaces `READY_LIMIT` (p5_shell.luau:46-47), and asserts the source lines it replaces
    exist exactly once;
  - while `GlowyardSave = "loading"`, Loading stays up past 0.5 s and closes by 1.5 s; set to `"ready"`, it closes
    within 1 s;
  - `"full"` closes it;
  - Loading never shows a TextLabel with words.
- `p5_shell`: unchanged cases still pass (with the scaffold's `applySettings` call, 6.2). It adds: `AwayPanel`
  builds only with the `away` key and `GlowyardDrawn`, has DisplayOrder 6, and uses Scale only; `AwayDim` is
  `(2, 2)` Scale at `(0.5, 0.5)` with anchor `(0.5, 0.5)`, and the `Away` ScreenGui's `ClipToDeviceSafeArea` is
  false (review finding 18).

**Route A:** **SAVE-1** is new (self-checking, `--@timeout 120s`, store `ZZ_Save1`, fake player -92001).

Steps:
1. Load P and create `game` at now = 1000. `YardService.open(-92001, "T", 1000, profile.game, profile.rounds)`.
2. Place `m1@3,3`. Tick to 1010.
3. `RoundService.begin(slot, board1001, 2000, 1010, false)` (round time 2000, yard time 1010; GO at 2003, the end
   at 2123). Send its answer at round times 2004.0, 2004.1, ..., then `done` at 2010. `home(slot, 2011, 1100)`.
4. `YardService.finalize(slot, 1100)`, then `close` and `releaseAsync`. Read raw.
5. Load P again, `open` at 1200, and read the away pay.
6. `begin` board 1002 at 1200 (round time 3000), one answer piece at 3004, then
   `YardService.finalize(slot, 1210, 3010)` (RoundService's handler is connected through
   `RoundService.finalize`, which the task calls directly first, as `RoundService.start` is not run in tasks),
   `close`, `releaseAsync`, and read raw.
7. Remove the key.

Pass marks (hand values at the starter rate 1.15/s; dryrun_save scenario b confirms the arithmetic in the
stand-in). Every number is compared with `Kit.TOLERANCE` relative (kit.luau:26, the `abs(value - want) <=
TOLERANCE * max(1, abs(want))` rule of kit.luau:303), never with `==` (review finding 7):
- the reward line `why=first seconds=300 amount=345.00`;
- after step 4, raw:
  - `rounds.n 1`, `medals.sun 1`, `played.tight5 = {1001}`, `best["1001"] = 1000`, lock nil;
  - `game.glow = 460.0` (11.5 + 345 + 103.5);
- after step 5: away 100 s pays 115.0, so the glow is 575.0;
- after step 6: `rounds.n 2`, `started 2`, `played.tight5 = {1001, 1002}`, lock nil, and the reward line
  `why=` medal or none for one piece.

It prints `SAVE-1 OK` or `SAVE-1 FAIL <step>: <why>`. In the stand-in (`game.JobId == "standin-job"`) it runs
unchanged against `DataStoreStandin`; the selftest runs it and requires `SAVE-1 OK` (6.3 d; review finding 12).

**Acceptance:** verify.sh green (its selftest runs SAVE-1 in the stand-in); `dryrun_save` a-n green; p5 and p6
green; every older dry run green with DataService booted.

### 5.6 Lead-reserved files

These stay with the lead throughout:
- `src/server/Main.server.luau` and `src/client/Main.client.luau`.
- `src/shared/Config/Balance.luau`, `src/shared/Net/RemoteNames.luau`, `src/client/UI/Kit.luau` and
  `src/client/UI/Theme.luau`.
- `src/shared/Logic/RoundHistory.luau` and `tests/specs/RoundHistory.spec.luau`.
- `src/shared/World/BlueprintBuilder.luau` (no change).
- `tools/cloud/selftest.luau`, `tools/cloud/polish/p0_kit.luau` and `tools/cloud/polish/p0_rules.luau`.
- `tools/cloud/dryrun_chunk2.luau`, `tools/cloud/dryrun_chunk3.luau` and `tools/cloud/dryrun_polish.luau`.
- `build/cloud/golden.json`, `specs.project.json` (no change: it maps folders) and `default.project.json`
  (no change).
- `vault/**` and `build/pass2/**`.

The scaffold also edits or creates these, which packages then own:
- `engine_standin.luau` (P1);
- `kit.luau`, `make_golden.luau`, `round1.luau` and `dryrun_round1.luau` (the tolerant Play check) (P2);
- `YardRenderer.luau` (the `hintGhost` stub; P3);
- `SoundController.luau` (the `applySettings` stub) and `p3_hud.luau` (`NEW_NAMES`) (P4);
- `YardService.luau`, `SettingsService.luau` and `FunnelService.luau` (stubs), `AwayPanel.luau` (no-op stub) and
  `p5_shell.luau` (the `applySettings` call) (P5).

`BuildController.luau` is no longer lead-reserved: P4 owns it for `setTapCue` (L30).

---

## 6. Integration (lead)

### 6.1 Order

| Step | What | Who |
|---|---|---|
| 0 | Scaffold commit (6.2), then verify.sh green | lead |
| A | P1, P2, P3 and P4 build in parallel from the scaffold | packages |
| 1 | Merge P1; verify.sh, `mocktest.sh`, every dry run | lead |
| 2 | Merge P2; verify.sh (selftest now uses the reward model and pins), `dryrun_round2`, `p7_rounds` | lead |
| 3 | Boot DataService in `Main.server` (6.3a), and wire the P5 stubs into both Main files (6.3b, 6.3c); every dry run green with DataService started, the stubs started and no load yet | lead |
| B | P5 builds from step 3 | P5 |
| 4 | Merge P3 and P4, in either order, at any time after step 0 (recommended before step 5) | lead |
| 5 | Merge P5; finish the wiring (6.3c2, 6.3d) | lead |
| 6 | The `dryrun_round1` and `dryrun_round2` edits (6.3e), the local proof (6.4), `make_golden` and the golden review (6.5) | lead |
| 7 | Studio look list (8.2) at 844 x 390 and 1024 x 768, on low, medium and high | lead |
| 8 | DEV: serverSize first (`place.sh serversize 8` and its read-back; on a 409, close Team Create and rerun), then publish, `restartServers`, then Route A (6.6) | lead |
| 9 | Vault: D59, A1-A18, Verified in Engine rows (with DATA-1's engine facts), Build Log, Handoff; every quoted key as `p_<owner>` (8.2) | lead |
| 10 | The owner's phone script (8.1). Then `session.sh logs <version>` and the `data.sh get` read-back | owner, then lead |

Before step 3, the lead confirms that `dryrun_chunk2`, `dryrun_chunk3` and `dryrun_polish` end with
`process.exit(0)` (lead files), and adds it where missing, because DataService's autosave loop keeps Lune alive
(F9).

**Which golden a dry run reads during integration (review finding 33).** `dryrun_round1` and `dryrun_polish`
default to `build/cloud/golden.json` (dryrun_round1.luau:53, 74; dryrun_polish.luau:103) and take `CHUNK` from its
`boot.chunk`, but that file is regenerated only at step 6. So at every step before 6, and in every package clone,
each standalone dry run is passed `--golden build/cloud/selftest/golden.json` (the golden verify.sh's selftest has
just written from the current code). From step 6 on, after `make_golden`, the default is right again.

### 6.2 Scaffold (step 0; exact edits)

1. **`Balance.luau`:** the text of 3.2.2 inside `Balance.round` after `mix = ...`, and the text of 3.4.1 inside
   `Balance.firstMinute` after `ghost = ...`.
2. **`RemoteNames.luau`,** in `events`, after the `DismissAway` line:
   `"SetSettings", -- client -> server: (music: boolean, sounds: boolean); 2/s, burst 4 (D59)`.
3. **`Kit.luau`:**
   - `IconKind` gains `"next" | "music" | "sound"`.
   - Props gain `off: boolean?`, which draws `IconSlash`: a bar rotated 45 degrees across the icon, in Theme
     `warn`, Scale only.
   - `next` is two bars, `IconChevronA` and `IconChevronB`, rotated +45 and -45 degrees to form a ">".
   - `music` is `IconNote` (a round head) plus `IconStem` (a bar).
   - `sound` is `IconSpeaker` (a box), `IconCone` (a wedge) and `IconWave` (an arc ring through UIStroke).
   - The header's built-list line gains "pass 2: icons next, music, sound".
   - **`p0_kit.luau`:** `ICON_KINDS` gains the three kinds.
4. **`Theme.luau`:** `Theme.displayOrder = { Hud = 0, Results = 5, Away = 6, Touch = 20, Fx = 30, Fade = 90 }`.
5. **RoundHistory:** `src/shared/Logic/RoundHistory.luau` and `tests/specs/RoundHistory.spec.luau` (3.2.1).
6. **`YardService.luau`:**
   - require `ReplicatedStorage.Shared.Logic.RoundHistory`;
   - the `Slot` fields of 3.1.6;
   - `history = RoundHistory.new()` in `open`'s slot literal;
   - `YardService.onFinalizing = Signal.new() :: Signal.Signal<Slot, number, number?>`;
   - `markDirty` and `swap` exactly as in 4.2. Nothing fires `onFinalizing` yet.
7. **`engine_standin.luau`:** the whitelist `if` (762-771) gains six lines of the form
   `and not string.find(line, "[Glowyard] DATA ", 1, true)`, for `DATA `, `VISIT `, `FUNNEL `, `SETTINGS `,
   `BOOT-WAIT ` and `CUE `. Update the comment above it to name them.
8. **`p0_rules.luau` R6:** a pass-1 file's `warn(` passes when its call text contains `"[Glowyard] SCENE"` or
   `"[Glowyard] CUE"`. Update the header comment, and keep the negative test.
9. **`kit.luau`:**
   - `Kit.ALLOWED_SKIPS = { Pacing = true, Signal = true, RoundPurity = true, DataService = true }`, with the
     comment "DataService runs tests/lib/ServerSandbox, which reads files (D59)".
   - `Kit.ROUND1` gains `boards = { 1001, 1002, 1003 }, -- begun by id: pick deals through Deal (D59)`.
   - In `Kit.round1`, the three `d.pick(slot)` calls (829, 873, 893) become `d.board(plan.boards[1])`, `[2]` and
     `[3]`.
   - The driver comment gains `board(id) -> board`.
10. **The drivers:** `make_golden.luau` round1Driver and `tasks/round1.luau` each gain
    `function d.board(id: number): any return BoardPool.byId(id) end`.
11. **Stubs for P5** (review findings 1 and 25), each `--!strict`, with literal requires and a header naming
    3.6, 3.7 or 3.5 and "body: P5":
    - `src/server/Services/SettingsService.luau`: `function SettingsService.init() end` and
      `function SettingsService.start() end`.
    - `src/server/Services/FunnelService.luau`: the same two.
    - `src/client/UI/AwayPanel.luau`: the skeleton's `error(...)` bodies become no-ops with the 3.5 signatures:
      `init()`, `start()` (new; the skeleton has none), `open(_away)`, `close()` and `isOpen()` returning false.
12. **Stubs for P3 and P4** (review findings 27 and 28):
    - `YardRenderer.luau`: `function YardRenderer.hintGhost(_hint: Round.Hint?) end`, with
      `local Round = require(ReplicatedStorage.Shared.Logic.Round)` for the type. `YardRenderer` does not require
      `Round` today; `Round` is pure and requires no client module, so there is no cycle.
    - `SoundController.luau`: `function SoundController.applySettings(_s: { music: boolean, sounds: boolean }) end`.
13. **`p5_shell.luau`** (review finding 28): in its step 5, right after `SoundController.start()`, add
    `SoundController.applySettings({ music = true, sounds = true })` with the comment "pass 2: the music starts on
    the first applySettings (build/pass2/spec.md 3.6)". With the stub it changes nothing; with P4's body it starts
    the music, so the step's "musicYard is playing" and fade checks (p5_shell.luau:495-555, 780-789) keep passing.
13b. **`dryrun_round1.luau`'s Play check** (dryrun_round1.luau:250-259; review finding 42). P4's held pulse
    (3.4.4) turns Play's `Pulse` off after the 40 s skip, because the walk is in progress (the crystal step), and
    the selftest runs this dry run in every clone. So the check waits up to 1.5 s of real time for the client's
    first `[Glowyard] CUE` line and then accepts either `Pulse.Enabled == true` (no CUE line: a clone without P4)
    or `Pulse.Enabled == false` with the last CUE id a walk id (`buy_crystal` or `crossing`). Play must be visible
    either way.
14. **`p3_hud.luau` `NEW_NAMES`** (review finding 26) gains `SoundToggle`, `CuePulse`, `Next`, `RewardRow`,
    `RewardText`, `IconSlash`, `IconChevronA`, `IconChevronB`, `IconNote`, `IconStem`, `IconSpeaker`, `IconCone`
    and `IconWave`. Without them its "names outside spec 1.2 and 4.9" check (p3_hud.luau:500-512) fails in P2's
    clone (Next, the reward row) and in P4's (the toggle, the cue pulse).
15. **Vault:** `build/pass2/spec.md` (this file), D59, A1-A18, and the Handoff claim line.
16. **Check:** verify.sh green, and every dry run green. The boards and the Glow values of ROUND-1 do not change
    at this step: by id they are the same three boards, and there are no rewards yet.

### 6.3 Main wiring (exact text)

**(a) Step 3, `src/server/Main.server.luau`.** Add the requires after the existing ones:
```lua
local DataService = require(script.Parent.Services.DataService)
local ProfileSchema = require(ReplicatedStorage.Shared.Logic.ProfileSchema)
```

The boot block becomes:
```lua
Net.setupServer()
StateService.init()
StateService.start()
ToyWorld.init()
DataService.init({
	storeName = ProfileSchema.STORE_NAME,
	template = ProfileSchema.TEMPLATE,
	migrations = ProfileSchema.MIGRATIONS,
})
DataService.start() -- BindToClose is bound before any join
YardService.init()
YardService.start()
RoundService.init()
RoundService.start()
```

Remove `DataService` from the header's "Not started" list, and add a header paragraph:
"PASS 2 (D59) adds DataService (init after ToyWorld, start before YardService), SettingsService and FunnelService
(after RoundService)."

**(b) Step 3 as well (moved from step 5; review findings 1 and 25), `Main.server.luau`.** Require
`SettingsService` and `FunnelService` (`script.Parent.Services.*`), and after `RoundService.start()`:
```lua
SettingsService.init()
SettingsService.start()
FunnelService.init()
FunnelService.start()
```
They are the scaffold's stubs until P5 merges, so every dry run stays green, and P5's clone (cut at step 3) runs
its own bodies through this wiring.

**(c) Step 3 as well, `src/client/Main.client.luau`:**
- `local AwayPanel = require(script.Parent.UI.AwayPanel)` after the `HoldRing` require.
- `AwayPanel.init()` after `HoldRing.init()`, and `AwayPanel.start()` after `ShellController.start()`.

**(c2) Step 5, after P5 merges:**
- `Main.server.luau`: `local CHUNK = "P2"`.
- `Main.client.luau`: `local CHUNK = "P2"`, and the BOOT-WAIT block below.
- Replace the `task.delay(BOOT_WAIT_SECONDS, ...)` block (119-127) with:
```lua
local BOOT_WAIT_SAVE_SECONDS = 120

local function bootFail(waited: number)
	warn(
		`[Glowyard] BOOT-FAIL side=client stage={STAGE} chunk={CHUNK} reason=no-draw ready={tostring(
			StateController.get("ready")
		)} plot={tostring(StateController.get("plot"))} waited={waited}`
	)
end

task.delay(BOOT_WAIT_SECONDS, function()
	if booted then
		return
	end
	local localPlayer = Players.LocalPlayer
	if localPlayer ~= nil and localPlayer:GetAttribute("GlowyardSave") == "loading" then
		warn(`[Glowyard] BOOT-WAIT side=client stage={STAGE} chunk={CHUNK} reason=save waited={BOOT_WAIT_SECONDS}`)
		task.delay(BOOT_WAIT_SAVE_SECONDS - BOOT_WAIT_SECONDS, function()
			if not booted then
				bootFail(BOOT_WAIT_SAVE_SECONDS)
			end
		end)
		return
	end
	bootFail(BOOT_WAIT_SECONDS)
end)
```

**(d) Step 5, the tools:**
- `kit.luau`:
  - `Kit.SWEEP_MODULES` gains `"ReplicatedStorage.Shared.World.BoardSkin"`.
  - `Kit.ROUND1.hud.Hud` gains `"SoundToggle"` (one toggle, 3.6).
  - `Kit.ROUND1.hud.Results` gains `"Next"`.
- `selftest.luau`:
  - `TASKS` (line 240) becomes
    `{ "smoke1", "chunk1", "chunk2", "chunk3", "round0", "round1", "round2", "smoke3", "data1", "save1", "run_specs" }`.
  - **DATA-1 and SAVE-1 run, not only compile** (review finding 12). Like CHUNK-1 to ROUND-0 today, the bundled
    `data1` and `save1` run under Lune in the stand-in's task vm, where `DataStoreService` is `DataStoreStandin`
    (4.3) and `game.JobId` is `"standin-job"`. The selftest requires `DATA-1 OK standin` and `SAVE-1 OK`. SMOKE-3
    stays bundle-and-compile only.
  - After the `dryrun_round1` run (543-544), add the same two-line pattern for `dryrun_round2.luau` and
    `dryrun_save.luau`, each passed `--golden` with the selftest's own golden, as `dryrun_round1` already is.
  - Update the header list (items 2 and 7 gain the new tasks and dry runs).

**(e) Step 6, `dryrun_round1.luau` and `dryrun_round2.luau`** (lead edits after P2, P3 and P4 are merged; review
findings 27 and 42). In `dryrun_round1`, the Play check of 6.2 item 13b now requires the second form
(`Pulse.Enabled == false` with a walk CUE id). In `dryrun_round2`, add the checks that need all three packages: at GO `Client.Ghost` holds the hint ghost (5 parts for a mirror `place`, 3 for a
crystal, 2 for a `pickup`); the client printed `CUE id=hint`; following the hint with taps (a `Tray_crystal` tap
first for a crystal step, `Onboarding.hintCue`) raises the score and clears both the view's hint and
`Client.Ghost`. P2 then owns both files again.

### 6.4 Local proof (step 6)
1. `bash tools/verify.sh`: ALL CHECKS PASSED.
2. Every dry run, each with `--golden build/cloud/selftest/golden.json` (6.1; `make_golden` has not run yet):
   `dryrun_chunk2`, `dryrun_chunk3`, `dryrun_round1`, `dryrun_round2`, `dryrun_save`, and `dryrun_polish` with
   p0-p7.
3. `mocktest.sh`: 0 FAIL.

A warn, an error or a count drift bounces to the owning package.

### 6.5 Golden (step 6)

Run `lune run tools/cloud/make_golden.luau` and review the diff of `build/cloud/golden.json`. Allowed changes
only:
- `boot.chunk` P1 becomes P2.
- **The boot module lists, by full path** (review finding 32). Golden records them under
  `chunk1.bootModules`, `chunk2.bootModules`, `chunk3.bootModules`, `round0.bootModules` and
  `round1.bootModules`, each with `server` and `client` lists of full paths. In each of those five:
  - `.server` gains exactly `ServerScriptService.Server.Services.DataService`,
    `ReplicatedStorage.Shared.Logic.ProfileSchema`, `ServerScriptService.Server.Services.SettingsService` and
    `ServerScriptService.Server.Services.FunnelService`;
  - `.client` gains exactly `StarterPlayer.StarterPlayerScripts.Client.UI.AwayPanel`.
  make_golden lists only the Main file's direct requires (make_golden.luau:157; today `round1.bootModules.server`
  is Net, RoundService, StateService, ToyWorld and YardService), so nothing else is added. The lead diffs each list
  as a set: any other addition or any removal is a regression.
- `smoke1` module names: 39 becomes 46. The new names are `Shared.Util.Storable`, and in `Shared.Logic`
  `ProfileSchema`, `RoundHistory`, `Deal`, `RoundPay` and `FunnelSteps`, plus `Shared.World.BoardSkin`. If
  make_golden counts differently, the lead records the real number in D59's line in Verified in Engine with the
  reason.
- `specs` names and counts, with `DataService` in the cannot-run list.
- `round1`:
  - `glowAfter1` 563.5 and `glowAfter2` 575.0 (to 1e-6 relative);
  - the two reward lines;
  - boards still 1001, 1002 and 1003;
  - round 1 1000 (sun), round 2 211 (none).
- A new `round2` block.

Anything else is a regression: stop and bounce it. That covers `baseParts`, `pieces`, `beam`,
`classesWhenFull`, `facts`, bounds, lighting, and every key of chunk2, chunk3 and round0 **except their
`bootModules`** (above), and `paid1`.

### 6.6 Route A on DEV (step 8, in this order; each must pass before the next)

| # | Task | Pins and pass |
|---|---|---|
| 1 | SMOKE-3 (first run ever) | Every step's line. It also proves a DataStore call resumes inside a task |
| 2 | **DATA-1** (new, P1) | `DATA-1 OK`; engine facts recorded |
| 3 | **SAVE-1** (new, P5) | `SAVE-1 OK` (460.0, then 575.0, and the step 6 marks) |
| 4 | SMOKE-1 | **46 modules** (was 39) |
| 5 | CHUNK-1, CHUNK-2, CHUNK-3 | Unchanged: base 39, pieces 5, beam 2, classesWhenFull, the lighting triad; the boot module lists as 6.5 says; CHUNK-3's HUD includes `SoundToggle`, every button at least 44 px |
| 6 | ROUND-0 | Unchanged |
| 7 | **ROUND-1** (amended) | `firstBoard 1001`, `secondBoard 1002`, `paid1 207`, `glowBefore 11.5`, `away1 180` and `starterBase 39` unchanged; **`glowAfter1` 563.5** (was 218.5) and **`glowAfter2` 575.0** (was 230), with the reason "round rewards (D59 item 3)"; boards begun by id (`Kit.ROUND1.boards`), with the reason "`pick` deals through Deal (D59 item 4)" |
| 8 | **ROUND-2** (new, P2) | Golden `round2` (5.2) |
| 9 | Spec run (`specs.sh`) | The same counts as Lune minus `DataService`; skips are exactly `Pacing`, `Signal`, `RoundPurity` and `DataService` |
| 10 | serverSize (already done at the start of step 8, before the publish; review finding 22) | `check_access.sh` still reads 8 |
| 11 | One join (lead's account) | `session.sh logs <version>` shows `BOOT-OK chunk=P2`, `DATA event=store name=GlowyardProfiles_v1 studio=false mock=false`, `DATA event=load`, `VISIT event=join`, a `SCENE ... why=initial` line, and no DATA failure |

**Changed pins, with their reasons:**
- `Kit.ROUND1.glowAfter1` and `glowAfter2`: round rewards (D59 item 3).
- The ROUND-1 board source: Deal (D59 item 4).
- The SMOKE-1 count: 7 new pure modules.
- `boot.chunk`: P2.
- The five `bootModules` lists: the services and the panel pass 2 boots (6.5; D59 items 2, 7, 8 and 9).
- `Kit.ROUND1.hud`: `SoundToggle` and `Next` are new names to find (D59 items 4 and 7).

Nothing else moves.

---

## 7. Performance budget additions (amends pass-1 section 6; every pass-1 line stays)

| Item | Budget | Checked by |
|---|---|---|
| `Client.Board` extras | At most 16 / 40 / 64 parts (low / medium / high), at most 8 crossed markers | `YardDress.spec`, `p2_dress` |
| Ghost parts | At most 5 (mirror), 3 (crystal), 2 (ring); never ForceField | `p4_input` |
| Infinite tweens | Waiting breathing at most 6 (none while `lifetimeGlow == 0` or a cue is shown, 3.3.3), ghost ring 1, `CuePulse` 1, Play `Pulse` 1 (each a `Kit.loop`) | `p2_dress`, `p3_hud`, `p4_input` |
| New client Heartbeat or RenderStepped | None. AwayPanel uses `Kit.countTo` and `Kit.animate`; OnboardingController keeps its 2 Hz poll | `p0_rules` |
| ScreenGuis | Pass-1 list plus `Away`, which exists only until dismissed | `p5_shell` |
| Server hint search | `Round.hint` at most 5 ms in Lune (probe worst 0.59 ms); at most 1 search per `stallSeconds` per guided round | `Round.spec`, ROUND-2 |
| Server Heartbeats | FunnelService: 1 Hz accumulator, O(players). No other new Heartbeat. The hint check rides RoundService's existing `onHeartbeat` | Code review at merge |
| DataStore requests | At most about 52 per minute for 8 players (3.1.11) against 60 + 40 x 8 = 380 | 3.1.11 arithmetic; the DATA `save` and `release` lines count them in a session |
| `saveSoon` | The first write 6 s after the call (`SAVE_SOON_SECONDS`), then at most 1 write per player per 15 s (`SAVE_SOON_GAP_SECONDS`); a `saveSoon` during a write is kept, not pushed to 120 s; autosave stays 120 s (`AUTOSAVE_SECONDS`) | `DataService.spec` 12 and 18 |
| Onboarding cost | `cue` + `roundCue` + `hintCue` at most 2.5 ms in Lune per evaluation, at most 2 Hz | `Onboarding.spec` |
| Profile size | Under 10,000 bytes of JSON at 120 played ids (DataStore limit 4 MB) | DATA-1 step 5 |
| Part counts on the server | Unchanged (base 39; Dress 19/19/13 and 23/23/22; Scenery 36/64/84) | `GoldenGuard.spec`, CHUNK-1 to CHUNK-3 |

Phone gate (unchanged from pass-1 section 6): on the 2-3 GB Android at quality low, frame time at or under 33 ms
with no spike over 50 ms, at home while the walk's crossing lights (the first crossing is at home now, A18), and in
a round.

---

## 8. Phone script

### 8.1 For the owner (about 30 minutes; iPhone 16 first, then the iPad, then the 2-3 GB Android)

**Before.**
- The lead publishes to DEV, restarts the servers, and confirms Route A is green.
- To start fresh, the lead asks the owner in chat whether to mark the owner's DEV profile deleted with
  `data.sh delete <userId> --yes` (the next join starts a fresh yard; Roblox purges the old entry after 30 days).
  It runs **only with the owner's yes, given for this action**. Otherwise the run continues on the existing save,
  and the lead notes it.

**Steps.**
1. Join. Note how many seconds pass before the yard appears.
   - **Look:** can you see the sea and the small islands before anything lights up?
   - **Look:** is the board a two-tone checker you can read, with no near-black tiles?
   - **Look:** are the grey rocks easy to see, and is the purple geode clearly different from the rocks, with
     crystal tips?
   - **Look (approval, D52):** would you approve this board look for the game: yes, no, or not yet? Until you say
     yes it stays a DEV candidate (D59 item 10).
2. Light the crystal using the see-through mirror.
   - **Look:** does the see-through mirror look like a mirror (a pane on a ring), not a white ball?
   - **Look:** does the unlit crystal look like a pale crystal, not a brown crate?
   - Keep playing, and follow whatever the game shows you, without help from this script.
3. Keep following what the game shows you (see-through pieces, rings, pulsing buttons) until something new lights
   up.
   - Was there any moment where you could not tell what the game wanted? Write down what you tried.
   - Does a bright cross mark appear under a crystal? About how many seconds after you joined?
   - Did your Glow per second ever go down?
   - Did the Round button pulse before the cross appeared?
4. Press the Round button (it pulses once the cross has appeared, or after two minutes).
   - In the round, did a see-through piece show you a move at the start? Follow it. Then wait 10 seconds
     without touching. Did another one appear?
   - Finish the round. On the results, do you see a medal and a "+" number counting up with a Glow icon?
   - Press the big arrow button above Home. Was it a new board, with a quick cover between?
   - Play it, then press Home.
5. Tap the speaker icon in the right column once, and listen; then again; then again. Write down what you hear
   after each tap (it should be: music off with sounds on; then silence; then everything back). Tap it once more
   to leave music off and sounds on.
6. Close the Roblox app completely. Wait 2 minutes. Rejoin.
   - Is it the same yard?
   - Did a card with a time and a "+" number pop up, and did it go away on a tap?
   - Is the music still off?
   - Is the Round button no longer pulsing?
7. Start a round, place one piece, then close the app in the middle of it. Rejoin straight away.
   - How long until the yard appears?
   - Did a message appear before you got in?
8. **A server shutdown** (review finding 4; the lead tells you in chat when). Start a round, place one piece, and
   stay in the game. The lead republishes DEV and runs `session.sh restart` (a restart only takes effect after a
   new version is published, session.sh:40), so your server closes and you are disconnected. Rejoin.
   - Is the yard the same, with the round you were in counted (its reward added)?
9. On the iPad, with the same account: join while the iPhone is still in the game. Write down what each device
   shows.
10. On the Android, with MicroProfiler at low: at home while a crossing lights (pick up a crossed mirror and put it
    back), and in a round.
    - Are frames at or under 33 ms, with no spike over 50 ms?
    - Then run the pass-1 phone checks (pass-1 spec section 9). D57's check is folded in here (L27).

**Send back:** the answers, the timings, and one screenshot of the board from step 1 on each device.

### 8.2 The lead's read-back and Studio look list

**After 8.1:**
- `session.sh logs <version>` (for each version the script spans) shows:
  - a `PASS` or `PASS with WARN` verdict: no FAIL; a `kick reason=locked` followed by a later load of the same key
    is the only WARN allowed (3.9; review finding 8);
  - `VISIT event=join first=false` with `away` around 120;
  - FUNNEL steps through 7, and `FUNNEL milestone=crystal2` and `FUNNEL milestone=crossed` once each;
  - the CUE timeline of step 3: the walk's cues in order, and the `t` of the first crossing (the FUNNEL
    `milestone=crossed` line), which should be under 120 s;
  - `ROUND event=reward` lines;
  - at least one `ROUND event=hint` line;
  - `SETTINGS ... music=false sounds=true`;
  - the step-7 rejoin: either a quick join, or a `kick reason=locked` line followed by a later successful join;
  - the step-8 shutdown, on the old version's server: `DATA event=close`, a `DATA event=release ... closing=true
    ok=true` for the owner's key, and a `ROUND event=reward` for the touched round. The lead writes into Verified
    in Engine which came first on that server, PlayerRemoving (`VISIT event=leave`) or BindToClose (`DATA
    event=close`), which settles F13.
- `data.sh get <owner userId>` shows:
  - `lock` null; `visits` at least 4; `rounds.n` at least 4 (the touched rounds of steps 7 and 8 count);
  - `settings` music false, sounds true;
  - `funnel` 7, and `funnelYard` with `crystal2` and `crossed`;
  - `game.layout` containing `c1@2,3`.

**Quoting logs (review finding 13).** DATA and VISIT lines and `data.sh` output carry the store key
`p_<userId>`. Before any of it goes into the vault, the Build Log or a handoff, the lead replaces every
`p_<digits>` with `p_<owner>` (or `p_<tester>`) and every bare UserId with `<userId>`. The raw logs stay under
`build/cloud/`, which is not quoted.

**Studio look list** (section 6, step 7, before the publish; at 844 x 390 and at 1024 x 768, on low, medium and
high, in the Studio mock):
1. The checker reads at a glance: every odd tile is a little brighter than its neighbours, and there is no darker
   outer ring (review finding 20).
2. The rocks read light grey with a dark shadow disc. The geode is violet Granite with two tips (on medium and
   high).
3. The unlit crystals are pale blue-white, and the Waiting rings are a soft warm glow that breathes once a crystal
   has been lit, and holds still while a ghost or a ring cue shows (review finding 45).
4. The ghost mirror is a pane, a bar, a trace line lying on the ring in the pane's direction, and a ring. It is
   never a ball (review finding 17).
5. The lit crossing shows a bright cross on the crossed crystal.
6. The islets are visible against the haze before the first light.
7. `SoundToggle` sits between the tray and Play with clear space above and below, at 844 x 390 and in the device
   emulator on a notched phone (review finding 16).

Screenshots go to `build/pass2/look/`, with the Build Log line naming them.

---

## 9. Risks and open questions

### 9.1 Risks (most severe first)

| # | Risk | Mitigation |
|---|---|---|
| R1 | Profile loss through schema skew after a later migration (proven by probe `ds1.luau`) | The `newer` guard ships before the first write (L9), with a spec regression, DATA-1 step 6, `dryrun_save` j, and a restart after every publish |
| R2 | A DataStore call or `task.wait` does not resume inside a Luau Execution task, so DATA-1 and SAVE-1 hang | SMOKE-3 runs first. DATA-1 step 0 times `task.wait`. The lock-wait step runs last and only if waits resume. The task timeout is the backstop |
| R3 | A lockout of up to about 10 min after a crashed server | Keep 600 s (L11), the unlock at release, the `kick reason=locked` line, Loading's 75 s wait, and `data.sh unlock` on DEV (refused for a lock under 300 s old or held by a running server, with the etag, 3.1.13) |
| R4 | The stand-in store yields and breaks dry runs that expect a synchronous join | The default store is synchronous. Latency is opt-in, used only in `dryrun_save` h and `DataService.spec` 16 and 18 |
| R5 | An unstorable value locks a player out | `Storable.check` in the transforms, and a release keeps the last good copy (F-table) |
| R6 | Pinned values change | Exactly the pins in 6.6, each with its reason. The boards are fixed by id |
| R7 | Economy pace: 15 full rewards a day plus the 8 h Lantern (33,120 Glow at the starter rate) | No Balance value changes beyond D59's three keys. `ROUND event=reward` and FUNNEL lines measure it (Q1, Q4) |
| R8 | Interface drift between packages | One owner per file, the scaffold first, frozen signatures (section 4), and the merge order (6.1) |
| R9 | The crossed marker disagrees with `crossLit` | `YardDress.spec` over all 120 par layouts plus the walk and the starter |
| R10 | A Next tap also triggers Skip, or a double tap deals a board | ZIndex and the 0.6 s guard, checked by `p7_rounds` |
| R11 | The colour change makes something else unreadable (HUD, the halo, the beam) | Every new pair has a contrast target in 3.3.1, checked in `Palette.spec`; HaloInner follows `BoardSkin`; the Studio look list on three tiers |
| R12 | A hint on a board where no single raises the best leaves a guided player stuck | `Round.hint` returns nil, `showHint(nil)` retries after `stallSeconds`, and the round's timer still ends it. The probe found a single on every guide board (3-4 hints, all reach Bronze) |
| R13 | AnalyticsService duplicates or drops funnel steps, or a step few players reach holds back the rest | `profile.funnel` reports each step once per profile; only steps every returning player passes are in the order, and the yard milestones are custom events (L22); the FUNNEL line is the ground truth |
| R16 | The teaching cues and the tap disagree (a tap places a different piece or orientation than the cue shows) | A tap on a cued tile uses the cue's `o` (L30); a crystal cue points at the tray until the crystal is held; `Onboarding.spec` plays the walk through tap semantics (5.4) |
| R17 | The walk's crossing lands after the player has left for a round | `mirrorFrom` 20 s and Play's pulse held for the walk (at most 120 s, L31); the CUE timeline and the `crossed` milestone's `t` are read back after the phone script (8.2) |
| R14 | Receipts are in the template while MonetizationService is unstarted | Harmless in pass 2: nothing can be bought (L23). The Stage 2 review must cover the receipt ledger under the lock |
| R15 | Studio, with the mock by default, never exercises the real store | DATA-1, SAVE-1 and the phone read-back cover the real store. A tester opts in with `GlowyardStudioSaves` (L7) |

### 9.2 Open questions, with recommended answers

| # | Question | Recommended answer |
|---|---|---|
| Q1 | The reward values? | Bronze 120 s, Silver 180 s, Gold 240 s, Sun 300 s; the first round at least 180 s; 15 full a day, then 25% (L2). The owner signs off after the phone script |
| Q2 | Should a round with no medal pay? | No, except the first round that scores, when no earlier recorded round has scored (the `firstRound` floor, `RoundHistory.bestEver(h) == 0`). A quick Done must not farm Glow |
| Q3 | Kick the 9th player, or let them watch? | Kick before the load (L24); serverSize 8 makes it rare |
| Q4 | Keep the 8 h Lantern despite the 33,120 Glow shock? | Keep it for pass 2 (L6). Re-decide with phone data |
| Q5 | Early testers' DEV progress at launch? | Never carried over (D51) |
| Q6 | Should Studio save to the real DEV store? | No. The mock by default; an opt-in `_studio` store (L7) |
| Q7 | Start MonetizationService now? | No. Not authorised (L23) |
| Q8 | With no Recipe chip, what does Next deal? | Contract rule 1 with no `want`; the chip waits for pass 3 (L17) |
| Q9 | Save onboarding progress as flags? | No. Cues come from state (L21) |
| Q10 | Shorten the lock expiry? | No (L11) |
| Q11 | Should the reward land at finish or at Home? | At finish (L5) |
| Q12 | Does an abandoned round's board count as played? | Yes, at begin (L4), so leaving never re-rolls a board |
| Q13 | Show the away card on a first visit? | No. The key is only set at 60 s or more of away time |
| Q14 | serverSize by API or by the owner? | By API if the key has `universe.place:write`; otherwise the owner sets it in the Creator Hub (L24) |
| Q15 | Are hints only for guided rounds? | Yes. `guided` is true only for a player's first rounds (Deal); unguided rounds never hint (L15) |
| Q16 | Should the walk teach a flip? | No. The walk uses place and pick up only, because the D59 walk keeps the income rising at every step (L29). It shows a flip cue only to restore a walk mirror the player turned (3.4.2) |
| Q17 | One sound toggle, or two? | One, cycling all on, music off, all off (L19): two do not fit at the worst inset. "Music on, sounds off" is not reachable from the button; the saved shape still allows it |

---

## 10. Out of scope for pass 2

- **Not authorised by D59:** the shop and any purchase going live, MonetizationService, products, a production
  experience, invites (D40), badges, and any change to round rules, par or medal thresholds.
- **Owner only:** the store page, the ratings questionnaire, sound approval, the approval of the board look (D52),
  and the production experience.
- **Rounds:**
  - the Recipe chip on Results (L17);
  - the Keeper's line and `resultView.answer`;
  - pair and move hints (only singles in pass 2);
  - league, the Daily Board and records.
- **Look:**
  - the asleep board, the dawn ripple, the lit-path tile tint, and the arena tile tint (L28);
  - `BeamSim.crossed` (the marker is derived in YardDress, L26).
- **Other:**
  - onboarding flags in the save (L21);
  - the Toast, Sunrise and Shop panels;
  - the Expand button;
  - any Lantern change (L6);
  - stars (chunk 5).

---

## 11. Traceability and review log

### 11.1 Judge findings fixed (each checked against the repo)

| Finding | Fix in this spec |
|---|---|
| keep's reasoning about `glowAfter2` | `glowAfter2` = 230 + 345 + 0 = **575.0** (round 2 is `none`), not a sum with a second reward |
| A store name like `Glowyard_DEV_1` | The store is `GlowyardProfiles_v1` (D51 keeps it DEV-only), with `_studio` for Studio's opt-in |
| Design reward values differ between proposals | One table, L2 and Balance (3.2.2) |
| feel's crossing walk is invalid (cross 0 on every order) | safe's walk, probed: 1.15 > 2.21 > 2.21 > 2.21 > 2.50 > 3.80, crossLit 1 (L29) |
| Kicking a player on a wrongly typed field | `ProfileSchema.repair` (L10); kick only for a newer schema or an unreadable value |
| SMOKE-1's new modules | Counted through `SWEEP_FOLDERS` (Shared.Util, Shared.Config, Shared.Logic); BoardSkin added to `SWEEP_MODULES` (World is not a sweep folder); 39 becomes 46 |
| A ghost crystal built from ForceField | Glass shard, ring and occluder (3.3.5) |
| A Waiting ring in the ghost colour | Warm Neon `beam` (3.3.3) |
| Move hints | Dropped. Singles only: place, flip, pickup (L15) |
| SAVE-1's pass marks | Hand values: 460.0 (11.5 + 345 + 103.5), then 575.0 after 100 s away (5.5) |
| `d.pick` in Kit.round1 would deal through Deal and move the board pins | Boards by id, `d.board(id)` (6.2) |
| `dryrun_round1` has no `process.exit(0)` | P2 adds it; the lead checks the other three dry runs (6.1) |

### 11.2 Grafts (by source)

| Idea | From | Where |
|---|---|---|
| `RoundService.finalize` at leave and close | keep | 3.1.8 |
| AwayPanel | feel | 3.5 |
| A flat ghost with an occluder ring | feel | 3.3.5 |
| The board-swap cover | feel | 3.2.8 |
| DATA lines | safe | 3.1.12 |
| The reward count-up | feel | 3.2.7 |
| The JobId guard | keep | 3.1.4 |
| Studio mock by default | keep | L7 |
| Number precision and the JSON size check | keep | DATA-1 steps 4-5 |
| Next's tap guard | feel | 3.2.7 |
| Rule 1b | safe | 3.4.2 |
| The CUE line | feel | 3.4.3 |
| An ordered funnel | safe | 3.7.2 |
| The IS_CAUGHT refinement | keep | 3.1.12 |
| The LOOK package's colours, extras and ladder | feel | 3.3 |
| Islets and the atmosphere | feel | 3.3.6 |

### 11.3 Review log

A review of this spec returned 48 findings in four lenses (data 1-13, engine 14-23, build 24-34, design 35-48).
Each was checked against the repo at aef5c39 (read-only) and, where it was a claim about behaviour, with a Lune
0.10.4 probe from the scratch folder. All 48 are real; none is declined. Duplicates point at the fix they share.

| # | Finding | Verdict | Why, and where it is fixed |
|---|---|---|---|
| 1 | P5's acceptance cannot pass: SettingsService, FunnelService and AwayPanel are wired only at step 5, after P5 merges | fixed | Verified (dryrun_save boots the real Main files; AwayPanel's skeleton throws). Compile-safe stubs in the scaffold (6.2 item 11) and the wiring moved to step 3 (6.1, 6.3 b, c); 4.1, 4.2, 5.5, 5.6 updated |
| 2 | The stand-in has no AnalyticsService, so `Telemetry.funnel` warns `[Telemetry] ... failed`, which no whitelist accepts | fixed | Verified (Telemetry.luau:26-31; stand-in stubs list). `AnalyticsService` stub recording into `w.funnel`, `w.custom`, `w.economy` (4.3); `[Telemetry]` stays unwhitelisted (1.1); scenario m and n check it |
| 3 | `w.clock` does not exist, `world.skip` never moves `os.clock`, and "drain the scheduler" is not a Lune call, so scenario a, the autosave and close cannot work as written | fixed | Verified (World type; vm `os` virtualises only `time`; `task` is real). Server and task vm `os.clock` offset, `w.osClock`, close semantics, the skip-then-real-wait pattern (4.3); scenario a, i, p6_save rewritten (5.5) |
| 4 | Nothing proves a server shutdown saves and pays a live round (F13) | fixed | Phone step 8 (republish plus `session.sh restart`, which restarts only after a new publish, session.sh:40) and its read-back (8.1, 8.2, F13) |
| 5 | `data.sh unlock` can clear a live server's lock (120 s on the PC clock, no running-server check, no etag) | fixed | 300 s on server time, the running-server check (`--force` skips only that), the etag, `users` and `attributes` kept (3.1.13, 3.1.10, L11, R3); mocktest refusals |
| 6 | A `saveSoon` made during an in-flight write is pushed to 120 s by the write's success path | fixed | Verified (DataService.luau:311-313). `dirtySeq` and `soonAt`, the success branch, DataService.spec case 18 (3.1.4 item 5, 5.1, 7) |
| 7 | DATA-1 marks assume one transform run, a non-empty JobId and exact doubles; SAVE-1 has no tolerance or round times | fixed | Marks 0, 2 and 4 now record facts and use the JobId rule and 1e-12; SAVE-1 states its times and uses `Kit.TOLERANCE` (5.1, 5.5) |
| 8 | session.sh fails a run on a `kick reason=locked` that resolved, and a retried release that already committed reads as `lost` | fixed | Verified (`ownedBy` is false with no lock, ProfileEnvelope.luau:84). The WARN rule (3.9, 3.1.12), `already=true` (3.1.12), DataService.spec case 19, the 8.2 verdict |
| 9 | dryrun_save scenario i closes the world, so j-m after it cannot join | fixed | Scenario i runs last in its own fresh world; n covers both worlds (5.5) |
| 10 | `RoundHistory.repair` keeps ids after a BoardPool rebuild, and an additive saved-shape change has no migration | fixed | Repair clears `played` and `best` on a pool-version change (3.2.1, spec cases); 3.1.5 rule: every shape change appends a migration |
| 11 | `ProfileSchema.repair` would put deep-frozen TEMPLATE tables into a live profile | fixed | `TableUtil.deepCopy` of the template value; ProfileSchema.spec asserts no frozen or shared table (3.1.3, 5.1) |
| 12 | The selftest only bundles DATA-1 and SAVE-1, so a broken task is found after a publish | fixed | Both run in the stand-in's task vm against `DataStoreStandin` (DATA-1 skips steps 0 and 11 there); the selftest requires their OK lines (5.1, 5.5, 6.3 d) |
| 13 | Small errors: `release(stored)` lacks `now`; the orphan citation; the Studio default mock warns `[DataService]`; A16 lacks the boot order; quotes may carry the owner's key | fixed | `release(stored, now)` (3.1.4 item 4); 584-591 and 602-605 (3.1.12); `why=studio-default` with no warn (3.1.4 item 2, 5.1 case 14); A16 boot-order bullet; the log-quoting rule (8.2, 6.1 step 9) |
| 14 | AnalyticsService missing from the stand-in | fixed (same as 2) | 4.3 |
| 15 | data.sh PATCH drops `users` and `attributes`, has no etag, and leaves the scope implicit | fixed (merged into 5) | 3.1.13 unlock steps 1 and 4; the path names `/scopes/global/entries/` |
| 16 | The two toggles overlap at the worst inset (safe height 280 px), and the "390 px" sizes hide it | fixed | Verified by arithmetic (4.8 px overlap). One `SoundToggle` cycling three states at 0.59 (3.6, L19, D59 item 7, 4.4, 6.3 d, 8.1 step 5, 8.2, Q17); 3.2.7 sizes restated at the worst inset; p3_hud checks both insets at three screens |
| 17 | `GhostTrace` at y 0.22 sits under the opaque `GhostRingCore` and has no yaw | fixed | y 0.29, a 0.02 Block with `GhostGlass`'s yaw; the band table; p4_input checks (3.3.4, 3.3.5, 5.3, 8.2 item 4) |
| 18 | `AwayDim` at Scale 1 inside a safe-inset ScreenGui leaves the notch bands undimmed; `ClipToDeviceSafeArea` is a ScreenGui property | fixed | Verified (Kit.screen uses CoreUISafeInsets; ResultsPanel.luau:58, 409, 418). The overhang and the ScreenGui pcall; p5_shell asserts both (3.5, 5.5) |
| 19 | `CuePulse` has no stroke mode, shares `Selected`'s accent colour and can sit under it | fixed | `Border`, Theme `text`, `ZIndex` above `Selected`, `Enabled` plus one `Kit.loop`; p3_hud asserts it (3.4.4, 5.4) |
| 20 | BoardSkin's 4% jitter and 0.94 edge scale break the checker (worst pair about 1.00, inverted) | fixed | Verified by computation. Jitter 2%, no edge scale (worst pair 1.135, 1.90 against slab, no inversion over sizes 5-8 and four seeds); BoardSkin.spec bounds; look item 1 (3.3.2, 5.3, 8.2) |
| 21 | `data.sh delete` is described as permanent, but Open Cloud marks the entry deleted and purges it after 30 days | fixed | Reworded everywhere (D59 item 10, L25, 3.1.13, 8.1); `list` never shows deleted entries; delete refuses a lock under 600 s old |
| 22 | `place.sh serversize` fails with 409 while Team Create is open, and runs after the publish | fixed | The 409 message, and serverSize moved to the start of step 8 (3.1.13, 6.1, 6.6) |
| 23 | F7 states that a NaN fails every write, which is not verified | fixed | F7 reworded; DATA-1 step 8 records the raw NaN behaviour as a report; `data.sh get` prints tagged non-finite values (3.1.1, 3.1.13, 5.1) |
| 24 | AnalyticsService missing from the stand-in | fixed (same as 2) | 4.3 |
| 25 | P5's dry runs cannot exercise its services, which are wired only after it merges | fixed (same as 1) | 6.2 item 11, 6.3 b and c |
| 26 | p3_hud's `NEW_NAMES` lacks the new names, so its "names outside spec" check fails in P2's and P4's clones | fixed | Verified (p3_hud.luau:75-105, 500-512). Scaffold item 14 adds the 13 names (6.2) |
| 27 | dryrun_round2 (P2) checks `Client.Ghost`, which P3 draws and P4 drives | fixed | A scaffold `hintGhost` stub; P2 checks the view only; p3_hud spies the stub; the lead adds the `Client.Ghost` and tap checks at step 6 (6.2 item 12, 5.2, 5.4, 6.3 e) |
| 28 | P4's music gate breaks p5_shell's "music playing right after start" checks | fixed | Verified (p5_shell.luau:495-555, 780-789). A scaffold `applySettings` stub and a scaffold edit of p5_shell that calls it; P4 tests the gate in p3_hud (3.6, 6.2 items 12-13, 5.4) |
| 29 | `RoundController.next` requiring `TransitionController` makes a require cycle (TransitionController requires RoundController) | fixed | Verified (TransitionController.luau:23; the stand-in's require caches after return). ResultsPanel drives the cover; `RoundController.next` is a plain call; p7_rounds checks the graph (3.2.7, 3.2.8, 4.2, 5.2) |
| 30 | The stand-in's clock cannot drive DataService's autosave | fixed (same as 3) | 4.3 |
| 31 | The occluder calls `tileColor(x, y)` with two arguments, and the YardSeed attribute (0) is not the starter's terrain seed (7) | fixed | Verified (Game, YardGen.STARTER_SEED 7, YardService's YardSeed). `n` and `seed` from the drawn session; p4_input compares with the server tile (3.3.5, 5.3) |
| 32 | 6.5 names the boot modules loosely and its regression sentence would flag the expected `bootModules` changes | fixed | Verified (golden lists full paths of the Main files' direct requires). Exact paths per list, excluded from the regression sentence; D59 item 11 and 6.6 list the pin (6.5) |
| 33 | Standalone dry runs read `build/cloud/golden.json`, which is stale until step 6 | fixed | Verified (dryrun_round1.luau:53, 74; dryrun_polish.luau:103). `--golden build/cloud/selftest/golden.json` before step 6 and in every clone (6.1, 6.4, 5.2) |
| 34 | `StateController.changed` does not exist, and `HoldRing.hint` takes screen pixels, not a tile | fixed | Verified (StateController API; HoldRing.luau:359). `observe("away", fn)`; the tile-to-screen conversion of `driveHint` (3.5, 3.4.3) |
| 35 | A tap places a mirror with `Game.bestOrientation`, which is `o = 0` on the walk's tiles, so the walk cannot be followed by tapping | fixed | Verified by probe: all 120 step orders fail through taps for four keys. `BuildController.setTapCue` and `Onboarding.tapOrientation` (BuildController to P4); Onboarding.spec plays the walk through tap semantics (3.4.2, L30, 4.1, 5.4, 5.6, R16) |
| 36 | A crystal cue shows a ghost on a tile while the tool is the mirror, so the tap places a mirror | fixed | Verified (the tool resets to mirror). Crystal place cues point at `Tray_crystal` until the crystal is held; `tool` and the selection are in the context and the cache key (3.4.2, 3.4.3) |
| 37 | A walk mirror the player flips counts as done, and the walk can no longer reach the crossing | fixed | Verified by probe (a flip at (4,3) gives 1.06 and no crossing). A mirror step is done only at its `o`; otherwise a flip cue (3.4.2, A13, 5.4) |
| 38 | The 2,500 lifetime Glow stop cuts the walk off for a slow player and keeps buy cues forever for a fast one | fixed | `untilGlow` removed; the walk ends itself; rule 4 stops once a crystal is upgraded (3.4.1, 3.4.2, D59 item 6, A13) |
| 39 | Rule 4 ignores the crystal cap and cues `Upgrade` with nothing selected | fixed | Cap-aware `HudModel.tray(...).usable`; an `upgrade` ring on the cheapest crystal, then the `Upgrade` bar once selected; never while the walk applies (3.4.2, 3.3.5, 5.4) |
| 40 | The pickup step has no cue once (3,3) is selected, and the phone script tells the owner the gesture | fixed | A `PickUp` bar cue (`Hud.pulse` allows it); phone step 3 has no instructions (3.4.2, 3.4.4, 8.1) |
| 41 | The ordered funnel puts `crystal2` and `crossed` before the round steps, so a player who never crosses reports nothing after step 2 | fixed | 7 ordered steps plus two custom-event milestones once per profile (`funnelYard`) (3.7.2, 3.1.2, L21, L22, D59 item 9, 5.5 m, 8.2, R13) |
| 42 | D27's crossing lesson is lost: single-step hints never cross, and Play pulses the player away before the walk's mirror steps | fixed | Verified by probe (0 of 13 easy guide boards cross). The walk is the lesson; `mirrorFrom` 20; Play's pulse waits for it at most 120 s; A18 amends the contract and proposal; the dryrun_round1 Pulse check made tolerant in the scaffold and tightened at step 6, and p3_hud's amended (D59 item 4, 3.4.1, 3.4.4, A14, L31, 5.2, 5.4, 6.2 item 13b, 6.3 e, 7, 8.1, R17) |
| 43 | The two toggles do not fit | fixed (same as 16) | 3.6 |
| 44 | The ghost trace is hidden | fixed (same as 17) | 3.3.5 |
| 45 | Up to 6 breathing Waiting rings compete with the teaching cues | fixed | No Waiting loop while `lifetimeGlow == 0` or a cue is shown (`YardRenderer.cueShown`); p2_dress and look item 3 (3.3.3, 4.2, 5.3, 7, 8.2) |
| 46 | The first-round floor is spent by a first round that scores 0 | fixed | `points > 0 and RoundHistory.bestEver(h) == 0`; a RoundPay.spec case; ROUND-1 pins unchanged (round 1 scores) (3.2.1, 3.2.2, 3.2.3, D59 item 3, L2, Q2, 5.2) |
| 47 | The board look ships without the owner's approval that D52 requires | fixed | D59 item 10 makes it owner-only and a DEV candidate until approved; a yes/no look question in phone step 1 (8.1, 10) |
| 48 | The Round Toy gate's marks change meaning with rewards, Next and saving on, and Classic 5 becomes permanent without the chip | fixed | D59 item 1 runs the gate on the pass-2 build and compares points within one recipe; L17 states the permanence until pass 3; D59 item 4 |

Totals: 48 fixed, 0 declined. Seven of the 48 share another finding's fix (14, 15, 24, 25, 30, 43 and 44), so there
are 41 distinct fixes.
