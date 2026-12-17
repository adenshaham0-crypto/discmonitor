---
tags: [glowyard, design, proposal]
status: "accepted 2026-12-16 (D56); Race Room price 50 R$"
updated: 2026-12-16
---
# Competitive Rounds Proposal

> [!note] Status
> **Accepted by the owner on 2026-12-16 ([[Decisions]] D56):** rounds plus the yard as home; the Round Toy is built next; the Race Room costs 50 R$ a month (not the 100 recommended below).
>
> This was a proposal. Nothing in it is built, and no other note has been changed to match it. If the owner accepts it, a later session records the decisions in [[Decisions]] (a D56-style entry), updates [[Roadmap]], [[Game Design Document]] and [[Monetization]], and writes a Round Toy contract next to [[Yard Toy Contract]].
>
> Every number marked "guess" is a starting value, not a measured fact. Round lengths, medal lines and rewards are config keys, and the five-phone test sets them (D33 recorder).

## 1. The owner's request and the short answer

The owner, after playing chunks 1-3 on an iPhone:

> "Ok it works. One suggestion. Make it a competitive game to drive motivation. I think having rounds and randomized boards would be a better game."

**Short answer: yes.** Glowyard becomes a game of short timed **Rounds**. Each round deals a fresh random board and a fixed set of pieces. Everyone who plays that board gets the same board and the same pieces, so the best puzzle solver wins. Rounds are the main button and the main reason to play.

Three things are worth knowing up front:

1. **At launch, "competitive" mostly means competing with people who are not online at the same time.** A server will usually hold 0-3 players. So the rivals are the medal lines set by our own solver, the record holder of each board (shown as a ghost bar), and today's Daily Board. A live race with other players in the server comes on top, and it is built last. No round ever waits for another player.
2. **Nothing you can buy changes a round.** A round reads only the board, the pieces and your taps. A test in the code enforces this.
3. **The yard stays, as home.** The built yard becomes your home base: rounds pay Glow into it, and it is where the proven paid items of the genre live (Double Glow, Lantern, Time Skips). It is frozen at what is built today until rounds pass their test with five people. If rounds win, the yard grows. If they do not, nothing large was spent on it.

## 2. The recommended game in one paragraph

You land on your small glowing yard. You place one mirror, the beam bends into a crystal, and it lights. About a minute in, a big **Play** button pulses. Press it and your plot swaps to a fresh random board, with a tray of pieces: say 8 mirrors and 6 crystals. You have 2:30 to bend one beam through as much light as you can. A bar shows your score climbing past Bronze, Silver, Gold and Sun marks. Next to it, a ghost bar shows how fast the board's record holder climbed. When the timer ends (or you tap Done), you get your medal. Then you see the best layout our solver knows, laid over your board as ghost pieces, and the record holder's layout in their own beam colours. The Glow you earned flies home to your yard. **Next round** deals another board you have never seen. Every day there is one Daily Board, the same for everyone in the world. Your league (Spark to Zenith) shows how good you are against the boards themselves, so it works even when nobody else is online. Pitch line: **"Same board. Same pieces. Who bends the light best?"**

## 3. The round, second by second

One round per player, started on demand on your own plot. There are no server-wide rounds and no global clock.

| Time | What happens | Notes |
|---|---|---|
| Tap **Play** | Your plot swaps from your yard to the round board. Your yard is settled and parked on the server; it earns for the time you are away (rate x time) and is paid when you come back. | One live session per player at a time, so the state sync built in chunks 1-3 stays a single mirror. |
| 0:00-0:03 | Countdown 3-2-1. The board is shown during it: rocks, any geode, the Sunseed and its side. The tray shows the fixed pieces with a count on each. | 10 s instead of 3 s only when the live race (chunk R8) invites other players. |
| 0:03 to the end | Place, move, flip and pick up with the existing tap-a-tile controls. Every edit goes through the server, as today. Each edit pops its change ("+120"). | No buying, no upgrades, no randomness after the deal. |
| During play | **Score bar** at the top: your live score, your best so far, ticks at Bronze / Silver / Gold / Sun, and a ghost bar. The ghost is the record holder's score at the same second; if the board has no record yet, it is the solver's line. | Other players' layouts are never shown during play. |
| During play | **Done** ends the round at once. It never changes the score. | A solo player never sits waiting. |
| Last 15 s | The timer turns gold with a soft tick. | A real game timer, not a sales countdown. |
| End | Edits lock. The server confirms your best score. | |
| +0 to +3 s | Medal burst and points. "First on this board: you set the record" or "Record: 871 by Name". | |
| +3 to +8 s | **The Keeper's line:** the solver's best layout appears as ghost pieces over your board. One tap swaps to the **record layout**, drawn in the holder's own cosmetics. | This is where the crossing trick gets taught, and where bought cosmetics get seen. |
| +8 to +12 s | Glow reward flies to your yard. League bar moves. | |
| Buttons | **Next round** (big, default), Daily Board, Back to yard. | No offer ever appears on this screen. A loss is not a sales moment. |

**Round types.** Each type is a "recipe": board size plus a fixed tray. All crystals are plain (tier 1). Every round is 3:00 or shorter.

| Recipe | Board | Tray | Length (guess) | Unlocked by |
|---|---|---|---|---|
| Tight 5 | 5x5 | 5 mirrors, 4 crystals | 2:00 | start |
| Classic 5 | 5x5 | 8 mirrors, 6 crystals | 2:30 | 2 rounds with a medal |
| Prism 6 | 6x6 | 7 mirrors, 6 crystals, 1 prism | 3:00 | 5 Silver medals in Classic 5 |

- The full 6x6 tray (9 mirrors, 9 crystals) and 7x7 boards are **not** timed rounds. The solver runs showed random climbers stay under a third of the best score on them after 300 edits: too deep for 3 minutes on a phone. They can return later as an untimed calm mode, if players ask.
- Unlocks come **only from round play**. Nothing in the yard, and nothing bought, opens a round type earlier.

## 4. Boards: randomized, seeded, fair, difficulty from the solver

**Where boards come from.** A new Lune tool, `tools/lab/boards.luau`, builds a **board pool** offline. It uses the existing seeded generator ([[Beam Rules]] terrain, `YardGen`) and the existing [[Layout Solver Results|Solver]]. Boards are made and checked before any player sees one. The solver never runs inside Roblox (it would take seconds of server time per board).

For each candidate board the tool:
1. Generates terrain with `YardGen.generate(seed, options)`: the seed, rock density 0.08-0.16, entry side and entry index. These options already exist. No rotations or mirror images in version 1 (they need piece directions remapped and are a known source of quiet bugs).
2. Finds **par**, the best score it can, with 12 or more solver restarts. It keeps the board only if the two best runs agree within 2%. Boards that fail get more search, not a pass.
3. Runs three bot players on it and stores their results:
   - **greedy**: always makes the single edit that raises the score most (stalled at 16-34% of par in the solver experiments);
   - **planner**: looks two edits ahead (reached about 63% of par on 5x5 in about 16 edits);
   - **tinkerer**: makes random edits; its share of par after 1,000 edits labels the board's difficulty.
4. Applies the **fairness filters**:

| Reject the board if | Why |
|---|---|
| a straight line of crystals with no mirrors scores 40% of par or more | too easy |
| random tinkering reaches 90% of par in 3,000 edits | mashing would win |
| par is outside the middle 80% for its recipe | trims the spread between boards |
| the two best solver runs differ by more than 2% | par cannot be trusted |

5. Labels the board easy, medium or hard by the tinkerer's 1,000-edit share (easy 70%+, medium 55-70%, hard under 55%: guesses).

**Two files, one public and one secret.** The project maps `src/shared` to ReplicatedStorage, which every client can read. So the pool is split:

| File | Location | Holds |
|---|---|---|
| `Shared/Config/BoardPool` | ReplicatedStorage (clients can read it) | id, recipe, seed, generator options, medal lines in points, difficulty |
| `Server/Data/BoardAnswers` | ServerScriptService (clients cannot read it) | par layout, the bots' results |

The par layout and record layouts are sent to a player only after they have played that board.

**Size.** Start with 60 boards for each of Tight 5 and Classic 5 (chunk R0), then 300 per recipe and 366 Daily Boards before launch. At about 80 bytes each that is well under 100 KB. Build time is about 2-10 s per board under Lune, so a few hours on one machine (it may double if many boards need extra search).

**Which board you get.**
- You never get a board you have played. The server keeps a compact list of played board ids in your save.
- The first two rounds ever are easy Tight 5 boards. After that the mix is about 40% easy, 40% medium, 20% hard (a guess).
- **Active window.** At launch only about 60 boards per recipe are in play, so that several players meet the same boards and records form quickly. The window grows with daily players (a config key). If one keen player has played the whole window, their own window widens into the next boards, so they never repeat and never run out.
- **The Daily Board** is `DailyPool[days since a fixed date, mod 366]`. Every server worldwide computes the same board from the UTC date with no coordination. It is a Classic 5 board, so every player can play it from day one.

**Why randomness is fair here.** Scores are a share of par (section 5), so a hard board does not cost you. Within one board everyone has identical terrain and identical pieces, and the rules are deterministic. The only luck is which board you were dealt, and par removes that from every cross-board number.

## 5. Scoring

**Points = round(1000 x best rate / par).**
- "Best rate" is the highest Glow per second your board reached at any moment during the round, traced by the server with the unchanged `BeamSim`. A late experiment cannot lose points you already had. This rewards the planning moves (setting up a crossing) that pay nothing until the last piece lands.
- 1000 = matching our solver's best. **Above 1000 is possible** (the solver is a search, not a proof) and earns the Sun medal.
- **Tie-break:** the earlier moment the score was first reached, stamped by the server.

**Why Glow per second is a good competitive score.** It is deterministic, continuous (few ties), and rewards the real skills of the rules: crossings pay per direction and longer beams pay more. The solver runs show a big skill gap. One-step greedy play stalls at about 31% of par on 5x5; a two-step planner reaches about 63%; random tinkering needs about 1,000 edits for 68%. A good player should reliably beat a weak one on the same board.

**Medal lines are set per board from the bots, not as one flat percentage.** This fixes a problem all three drafts had: a flat Bronze at 40-50% sat above the measured greedy plateau, so a new player who follows the "+X" pops would fail round 1, inside Roblox's first-play bounce window.

| Medal | Line on each board | Typical on 5x5 |
|---|---|---|
| Bronze | the greedy bot's plateau on this board (kept between 200 and 400 points) | about 300 |
| Silver | the planner bot's plateau on this board (kept between 500 and 700) | about 630 |
| Gold | 850 | 850 |
| Sun | 1000 or more | 1000 |

So **anyone who follows the "+X" numbers earns Bronze**, Silver needs a planned route, Gold needs crossings, and Sun means matching the solver.

**Round 1 is a guided round:** an easy Tight 5 board, unranked for the league, with one ghost piece that shows a crossing once the player stalls for 10 seconds. It still counts for records.

**Rankings, all of which work with nobody else online:**
1. Medal on each board.
2. **Board record:** the highest points on that board, ever. It changes hands only on a strictly higher score. Everyone who reaches 1000 or more joins that board's **Sun Club**, a shared list shown with the first to get there on top. That way top boards stay open to new players instead of freezing with their first holder.
3. **Daily Board rank:** same board for everyone that UTC day. Unlimited tries, best counts, and your first-try score is shown beside it.
4. **League:** the mean of your best 5 of your last 10 ranked rounds. Shown as "provisional" after 3 ranked rounds, final after 10. It does not decay, and one bad round barely moves it.

| League (guess) | Points |
|---|---|
| Spark | under 300 |
| Ember | 300-499 |
| Flare | 500-649 |
| Nova | 650-799 |
| Corona | 800-899 |
| Zenith | 900+ |

5. **In-server placement** when 2+ players share a live race (chunk R8): shown on the results, plus a "race wins" count.

**Cheating, honestly.** The server checks every edit, so the only cheat is to solve the board outside the game and copy the answer in by hand. A score of 1000 or more reached within 20 seconds of the start is flagged and kept off the Daily top 10 until checked. Records need strictly higher scores, so copying a known layout cannot take a record. There are no money prizes, so the damage is limited to trust in the boards.

## 6. What a solo player sees

This is the normal case at launch.

- **Play starts a round in 3 seconds.** Nothing waits for anybody.
- **Three rivals on every board:**
  1. the medal ticks on the score bar;
  2. the record holder's ghost bar: a real past player's climb, second by second, labelled with their name and "record". If nobody has played the board yet, the solver's line, labelled "Keeper's line". There are no fake players; the solver line is never presented as a person;
  3. everyone in the world on today's Daily Board.
- **"First on this board: you set the record."** At launch this will happen often. It is a small, real reward.
- **"Your record on board #214 was taken."** Said neutrally on your next visit, with a one-tap "play it again" (a rematch on a board you already played is unranked but can win the record back). A reason to come back that needs nobody online.
- **Leaderboards start with you.** The default view is you, the two players above and below you, your friends, and your personal best. The global top 10 is a second tab. Counts under 5 are hidden ("first to post on this board"), so nobody sees "1st of 1" or "4th of 4".
- **The league needs nobody.** It measures you against the boards.
- **Server look:** the camera stays on your own plot. The minimal ring of plots (D54 item 3) stays, so empty plots are not in your face.

With 2-3 players in the server, chunk R8 adds a Join banner, live score bars and a placement line. It is a bonus, not the core.

## 7. Progression and why people come back

Nothing here changes a round score.

| What persists | How it is earned | Why it matters |
|---|---|---|
| League (Spark to Zenith) | best 5 of last 10 ranked rounds | skill you can see grow; each new league gives a free beam colour |
| Medal counts and Suns | rounds | a trophy shelf of primitive plinths beside your yard, visible to anyone in the server |
| Records held, Sun Clubs joined | rounds | a number that can rise and fall: the async rivalry |
| Round types unlocked | medals in rounds | Tight 5, then Classic 5, then Prism 6 |
| Personal bests per recipe | rounds | the main motivator for players who are not near the top |
| Days played (a total) | playing on a day | never a streak that resets |
| Your yard | Glow from rounds, plus its own idle earning | something owned that grows between sessions, so day 7 is not day 1 |

**Glow from rounds into the yard** (all guesses, set after the test):
- Bronze 120 s of your yard's base rate, Silver 180 s, Gold 240 s, Sun 300 s.
- Your yard also keeps earning while you race, so a round always beats idling.
- Full pay for the first 15 rounds a day, then a quarter. Rounds feed the yard but are not a farm.
- The very first round pays a fixed grant (like the scripted first star).

**Why come back tomorrow** (play days are Roblox's strongest ranking signal, see [[Retention and Social]]):
- a new Daily Board;
- your Daily rank from yesterday;
- records that may have changed hands;
- your league bar, a few points from the next league;
- after Stage 2, your Lantern pile.

No streaks, no expiring rewards, no countdowns to the next Daily (the no-pressure rules in [[Monetization]] stay). Seasons (a monthly soft league reset) wait for Stage 3 data.

## 8. The first ten minutes

The first minute is the one already built and verified (chunks 1-3). The race arrives at about minute one. No text walls, no shop (D34, first ten minutes ever).

| Time | What happens |
|---|---|
| 0:00-0:20 | Starter yard, as built. Tap a tile: the mirror lands, the beam turns into the crystal, it lights, Glow starts. |
| 0:20-1:00 | Buy a second crystal at 12 Glow and place it on the beam (chunk 3, as built). |
| about 1:00 | The **Play** button appears with a pulse: one icon and "Round". |
| 1:05-3:15 | **Round 1**: guided, easy Tight 5, 2:00. Bronze should come from just following the "+X" pops. One crossing ghost after a 10 s stall. **D59 (pass 2):** single-step hints (A7) raise the best and reach Bronze, but they do not light a crossing (a probe: 0 of the 13 easy Tight 5 guide boards). D27's crossing lesson is the yard walk at home (Yard Toy Contract rule 4 as amended by A13), and Play's pulse waits for it (at most 120 s). The guided round's `Round.spec` and ROUND-2 marks are build/pass2/spec.md 5.2's: each hint raises the best and the round ends at Bronze or better. Pair hints, which can cross, come back in pass 3. |
| 3:15-3:30 | Results: medal, "you set the record" (likely at launch), the Keeper's line as ghost pieces, Glow flies home. |
| 3:30-5:45 | **Round 2**: Tight 5, ranked. |
| 5:45-8:30 | Most press Next round again; Classic 5 unlocks after two medals. |
| about 9:00 | After round 3: provisional league ("Ember: 40 points to Flare"). The Daily Board button appears with today's real player count, shown only when it is above 0. |
| 10:00 | In round 4. The 10-minute mark (Creator Rewards and the playtime signal) is reached by playing, not by a wait. |

Targets to measure, not facts: first tap within 10 s, first medal within 3:30, 3 of 5 testers start round 3 unprompted.

## 9. Money: each item, a price idea, and why it cannot buy a win

**The rule:** a round reads only the board, the tray and your taps. A spec fails the build if the `Round` module (or anything it requires) requires `Entitlements`, `Accrual`, `Catalog`, `Costs` or `ShopRules`. Prices are suggestions; the owner sets them in Creator Hub, and the game fetches live prices. Nothing is random. No sales, no countdowns, at most one offer surface per session (D35), and never on the round results screen.

### Home layer (built in Stage 2, only after rounds pass their test)
These are the genre's proven earners, and the only repeatable purchases. Spend days and Robux spent per user are both Home ranking signals.

| Item | Price idea | Why it cannot buy a win |
|---|---|---|
| Double Glow (pass) | 249 R$ | doubles yard Glow, including Glow a round pays into the yard. The round's points are untouched. |
| Long Night Lantern (pass) | 149 R$ | the yard earns longer while you are away. Home only. |
| Time Skips (consumables) | 10 / 39 / 149 R$ | Glow for the yard. Home only. The only consumable, so it carries spend days. |
| Starter Kit (once) | 49 R$ | yard pieces plus one beam colour of your choice. Rounds use their own tray, never your pieces. |
| Roblox Plus perk | free with Plus | +10% yard Glow, home only (D54 item 20). |

### Cosmetics (direct purchase)
They sell when others see them. With few players online, the main place they are seen is the **record layout**: every later player on that board opens it, drawn in the holder's colours. They also show in the Daily top 10 and in live races.

| Item | Price idea | Why it cannot buy a win |
|---|---|---|
| Beam colours | 79 R$ each, 3 for 199 R$ | colour only. Rule: no cosmetic may hide or blur the beam. |
| Finish burst (plays when your medal lands, and on your record layout) | 99 R$ | plays after the score is fixed |
| Name colour or title on boards | 49 R$ | text colour |
| Crystal or Sunseed skins | 79 R$ (later) | look only |

Free league rewards give beam colours too, so non-payers visibly progress.

### Rooms and platform programmes
| Item | Price idea | Why it cannot buy a win |
|---|---|---|
| **Race Room** (paid private server): pick the recipe and round length, rematch a board, race friends | 100 R$ a month (owner decision 2) | room scores never enter records, the Daily Board or the league |
| "Get Roblox Plus" link | free | one neutral line on the yard, not the results screen. Up to 750 R$ per new subscriber. |

### Never sold
Extra time, extra or better pieces, retries or extra Daily attempts, hints in ranked rounds, seeing the par layout before playing, board rerolls or previews (a paid reroll would also be a paid random item under Roblox policy), league protection, XP or anything that counts toward the league, paid entry to events, crates.

### Honest expectation
- **The home passes stay the main earner**, and they only exist after Stage 2.
- **Cosmetics** earn little until there are players to see them.
- **Creator Rewards are near zero below about 100 daily players.** Daily Engagement pays 5 R$ only for Active Spenders, only on days this game is among the first three they launch and they play 10+ minutes. Audience Expansion needs 100+ average daily users (D53).
- **Plus private-server pay will be rare early:** the subscriber must have created the server, spent 60+ minutes in it in 30 days, and it must be among their top five paid private servers across Roblox. It pays 70% of the price, capped at 100 R$.
- The bet: rounds raise play days and session length (Home ranking signals), which bring traffic, which the home layer converts. No revenue forecast. A Stage 2 gate number checks the bet: **do round players buy home items?**

## 10. Kept, changed, dropped

### Kept as built (pure, tested, verified in the engine)
- `BeamSim` (round scoring as is), `Layout`, `Rng`, `YardGen` (its options already randomise rock density, entry side and index from a seed).
- `Solver` (offline par and bot results; the server never runs it).
- `YardBlueprint`, `BlueprintBuilder`, `YardRenderer` (draws a round board exactly like a yard), `YardView` (camera, tap a tile), `BuildController`, `SessionController`, `StateService`, `Net`, `Guard`, `RateLimiter`, `Format`, `Signal`, Theme/Kit, `PlotGrid`, `ToyWorld`.
- The working method: `tools/verify.sh`, Open Cloud publish and tasks, `specs.sh`, D23/D46 chunks verified in the engine ([[Verified in Engine]], [[Real Engine Testing]]).
- The chunk 1-3 yard: starter yard, place and flip, Glow ticking, buy a crystal, upgrade.

### Changed
- **`Game` reducer:** reused, not rewritten. A new pure `Round` module opens a `Game` session with a synthetic save whose `bag` is the round's tray, and refuses buy, upgrade, expand and Sunrise. Place, move, flip and pick-up keep their checks and fuzz invariants. One small change: `Game` today picks terrain from `yardSeed` only (`terrainOf`), so `Round` needs a way to supply the board's own terrain.
- **`YardService`:** a per-player mode, home or round. Entering a round settles and parks the home session; leaving settles it again for the time away. One session is synced at a time.
- **`Hud`:** a big Play button on the yard; a round HUD (timer, score bar with medal ticks and ghost, tray counts, Done); a results panel.
- **Goals:** round goals ("earn a Silver", "light a crossing in a round").
- **Toy chunk 6 (recorder):** moved forward, and it records rounds. It sets round lengths and medal lines.
- **`Catalog`:** cosmetics move up; the deferred Spectrum Pack becomes single colours plus a finish burst.

### New
`Shared/Logic/Round`, `Shared/Config/BoardPool`, `Server/Data/BoardAnswers`, `tools/lab/boards.luau`, `RoundService` (start, clock, results, rewards), `RecordStore` (one DataStore key per board), `DailyBoard` (one OrderedDataStore per UTC day), `League` (pure), and the round HUD.

### Frozen until rounds pass their test (not deleted)
Yard expansion past 5x5, the Lantern, the shop and passes, Toy chunks 4 and 5 as designed, the D28 refit. The Pacing spec gets a scoped exception to D29 when round Glow is added.

### Moved to Stage 3 (chosen by data)
Sunrise and Rays (D30), the Atlas, the Beacon and Aurora with Light the Beacon, seasons, the live tournament, untimed 7x7 calm mode, rotated boards.

### Dropped or replaced
- The Brightest Yard and Longest Beam boards (Brightest Yard was never purchase-proof, D37). Rounds replace them.
- "Daily Beam" becomes the Daily Board; "Today's modifier" becomes new recipes.
- MemoryStore at launch: not needed (see R6).

## 11. The new build order

Each chunk is one session under D46: plan, code, `verify.sh`, engine run, a line in [[Verified in Engine]]. A chunk is done only when its check passes in real Roblox. Chunks 1-3 are done (version 11). The cheapest test of fun comes first, and everything the owner can check alone with one iPhone comes before anything that needs two devices.

| Chunk | Build | Check in the real engine |
|---|---|---|
| **R0** Pure round and first pool | `Round` module wrapping `Game` with a fixed tray; best rate with server time; points and medals. `boards.luau` writes 60 Tight 5 and 60 Classic 5 boards, split public/secret. Specs: tray limits, refused edits, best-rate rule, fuzz invariants, "every par layout traces to its par", the no-entitlements require check. | Route A task ROUND-0: re-trace every stored par layout with `BeamSim` in Roblox, all equal to Lune; replay 20 scripted actions on one board, points equal to Lune. Confirm `BoardAnswers` is not visible from a client. |
| **R1** One solo round on your plot | Play button, 3-2-1, the board drawn by `YardRenderer`, edits through the existing Act remote in round mode, timer, score bar with medal ticks and the solver ghost line, Done, results (medal and points), back to the yard. The yard settles on return. | Route A task: start, act, tick, end equal to Lune; yard Glow after return = before + rate x time away. Owner plays 3 rounds on the iPhone; logs show `ROUND` lines. **First measure: seconds to Bronze.** |
| **R2** Endless random boards | Next round, no repeats within the session, easy boards first, recipe unlocks, the Keeper's-line reveal after each round, guided round 1 with its crossing ghost. **D59 (pass 2):** single-step hints (A7) raise the best and reach Bronze, but they do not light a crossing (a probe: 0 of the 13 easy Tight 5 guide boards). D27's crossing lesson is the yard walk at home (Yard Toy Contract rule 4 as amended by A13), and Play's pulse waits for it (at most 120 s). The guided round's `Round.spec` and ROUND-2 marks are build/pass2/spec.md 5.2's: each hint raises the best and the round ends at Bronze or better. Pair hints, which can cross, come back in pass 3. | Route A task for board choice and unlocks. Owner plays 4 rounds in a row on the iPhone. |
| **R3** Recorder and phone pass | The D33 recorder for rounds (Toy chunk 6 re-scoped). | Owner phone run; a recording replays in Lune to the same points. |
| **GATE: Round Toy** | Five people on phones, no help, recorded. | Pass marks (proposed): 4 of 5 get Bronze in round 1; 3 of 5 start a 3rd round unprompted; 3 of 5 still playing at 8 minutes; recordings show points rising from round 1 to round 3; testers asked "did the timer feel stressful?". The recordings set round lengths and medal lines. |
| **R4** Saving and rewards | DataService review and SMOKE-3 (the DataStore round trip). Save: played boards, league window, personal bests, medal counts. Glow reward to the yard with the daily cap. | DEV experience task: save, rejoin, same league and played list. |
| **R5** Records and ghosts | One DataStore key per board (points, user, name, date, layout, 15-point climb curve); `UpdateAsync` only on a strictly higher score; Sun Club; record ghost; record layout reveal with the holder's colours; "first on this board"; "record taken" note. | Two test accounts one after the other: A sets a record, B sees A's ghost and layout, then beats it. No two devices at once. |
| **R6** Daily Board and league | One OrderedDataStore per UTC day (integer points). Read with `GetSortedAsync` and cache 60 s per server: the default server limit is only **5 + 2 per player requests a minute**, and writes 30 + 5 per player (local docs, data store limits). Neighbours come from a score-range query around your own score, not a full rank. League bar and league rewards. | DEV task writes and reads back; two accounts see each other; request budget checked with `GetRequestBudgetForRequestType`. |
| **R7** Stage 2 public slice | The home layer, trimmed: yard expansion to 7x7 and 8x8, Lantern, Double Glow, Starter Kit, Time Skips. Cosmetics shop (direct purchase, live prices). Race Room settings. Telemetry funnel (round 1, medal, round 3, Daily played). Art pass (D52), device gate (D49), store page leading with the race (D48). Pool grown to about 300 per recipe and 366 Daily Boards. | As the old Stage 2 gate (D54 item 8). |
| **R8** Live race | Join banner (10 s) for idle players in the server, live score bars, placement and race wins. | Two clients: Studio multi-client (Route B/C2) or two devices. Last because it is the hardest check for one owner and matters least at 0-3 players. |

## 12. Risks and how to measure them

| Risk | What could go wrong | How we find out | What we do |
|---|---|---|---|
| Too hard under a timer | Kids feel stupid, not motivated; first-play bounce rises | R1 "seconds to Bronze"; Round Toy gate line "4 of 5 get Bronze in round 1" | Bronze from the greedy bot; Tight 5 first; guided round 1; the Keeper's line teaches after every round. If it still fails: an untimed "par hunt" with an edit budget. |
| The timer breaks the calm feel | The audience the calm yard attracts is the one the timer repels | ask the five testers; watch round 3 starts | the yard is one tap away; Done; best-reached scoring; Daily Board has no rush within the day |
| Competition feels hollow when alone | Most rounds are solo at launch | share of sessions with 2+ rounds; D1 return rate of players who saw a record ghost | records, Sun Club, "first on this board", Daily Board; never fake players |
| Rounds become a side mode or a Glow farm | Players ignore rounds, or grind them for Glow | rounds per session; share of Glow from rounds | Play is the main button; daily pay cap |
| Revenue stays small | Cosmetics need viewers; home passes only after Stage 2 | Stage 2 gate: share of round players who buy home items | record layouts show cosmetics to every later player; the home layer carries repeatable spend |
| Par is wrong | Medals feel unfair on some boards | the 2% agreement filter; R0 re-trace in Roblox | 12+ restarts; Sun allowed above 1000 |
| Answers leak | A replicated module hands exploiters every par layout | R0 check that `BoardAnswers` is not visible to a client | the split pool |
| Cheating with an outside solver | Daily top 10 fills with copied answers | the fast-par flag count | hold flagged scores off the top 10; first-try score shown beside best |
| Records never form | Too few players meet the same boards | records per board in the first week | shrink the active window (config key) |
| Data limits | Daily Board reads throttle at 5 + 2 per player a minute | R6 budget check | 60 s cache; no MemoryStore at launch |
| Scope for one owner | Two layers (rounds and yard) | chunk count to the Round Toy gate: 4 | the home layer stays frozen until the gate passes |
| Every number is a guess | lengths, medal lines, rewards, leagues | the D33 recordings | all are config keys |

## 13. Decisions the owner must make

1. **Rounds first with the yard as home (recommended), or a full pivot to rounds only?**
   - *Recommended: rounds first, yard as home.* Rounds are the main button and the store-page promise. The yard keeps the proven paid items and gives a loss something to grow. It costs nothing extra now, because the yard is frozen at what is built until the Round Toy gate.
   - *Alternative: rounds only* (section 14, "Lightrace"). Cleaner and slightly faster to launch, but with no repeatable purchase it earns almost nothing per player at 0-3 players a server.
2. **Race Room price: 100 R$ a month (recommended) or 50 R$ (D54 item 9)?** Changing the price later cancels every subscription, so pick once. Plus subscribers' time pays the creator 70% of the price, capped at 100 R$, so 100 R$ earns 70 R$ per qualifying Plus subscriber against 35 R$ at 50.
3. **Pause the Yard Toy now and build the Round Toy (recommended)?** That means Toy chunks 4-5 (expansion, prism, first-minute script, star) wait; the recorder (chunk 6) moves into R3; the next session starts R0. The Stage 1 gate becomes the Round Toy gate in section 11.

## 14. Alternatives considered

Three directions were designed and scored by three reviewers (revenue and platform fit, player motivation, build feasibility and risk), out of 10.

| Direction | Revenue | Motivation | Feasibility | Total | In one line |
|---|---|---|---|---|---|
| **B. Hybrid: rounds plus the yard as home** (the base of this proposal) | 7 | 7.5 | 6 | **20.5** | Best revenue and the only async rivalry that builds up (board records); risk of scope and a split identity |
| A. Lightrace: full pivot to rounds | 6 | 6.5 | 7 | 19.5 | Purest competitive game and smallest scope; earns almost nothing per player early, scored on the final layout, no lasting records |
| C. Beam Rounds: global 4-minute UTC slots and a Glim bot | 4 | 5.5 | 5 | 14.5 | Best difficulty evidence (small trays); global slots add waiting and buy no competition at launch traffic |

**What this proposal took from each:**
- From B: the closed-box round inside a living yard; persistent board records with ghosts, "first on this board" and record layouts shown in the holder's cosmetics; the shrinkable active window; the cheapest-first chunk order; the no-entitlements spec.
- From A: Done ends a round at once; the Keeper's line reveal after every round; participation rewards so weaker players progress; the Daily Board in an OrderedDataStore with only small caches.
- From C: small-tray recipes (Tight 5) for new players; answers kept server-only; counts under 5 hidden; days played as a total, never a streak.

**What the reviewers made us fix:**
- Rounds are the main button and the store promise, not a side mode reached after an idle tutorial.
- The yard is frozen until the Round Toy gate; Sunrise, the Atlas and the Beacon move to Stage 3.
- Round types unlock only by round play, never by yard size or purchase.
- Medal lines come from the greedy and planner bots on each board, not a flat 40-50% that new players would miss.
- Every round is 3:00 or shorter.
- Round Glow has a daily cap, and the yard earns during rounds, so rounds beat idling without becoming a farm.
- Par ties form a shared Sun Club so top records stay contestable.
- Answers live on the server only.
- The Daily Board uses an OrderedDataStore with the real per-server limits, not a multi-day MemoryStore map.
- One round per player on demand; the live race is built last.
- Best-reached scoring, not the layout at the buzzer.
- No rotated or mirrored boards in version 1.
- Creator Rewards and Plus private-server pay are counted as near zero until 100+ daily players.

Related: [[Game Design Document]], [[Monetization]], [[Retention and Social]], [[Beam Rules]], [[Layout Solver Results]], [[Plan Critiques (Dec 2026)]], [[Game-Building Research (Dec 2026)]], [[Market Landscape (Dec 2026)]], [[Roadmap]], [[Decisions]], [[Systems Map]], [[Yard Toy Contract]].
