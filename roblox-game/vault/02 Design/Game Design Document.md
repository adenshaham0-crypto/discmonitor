---
tags: [glowyard, design, gdd]
status: v0.1 — numbers untuned
---
# Game Design Document — Glowyard

> [!note] Status
> This is the design I am building. The rules are final enough to implement; every number is a first guess that the economy bot ([[Testing Without Studio]]) has to confirm before launch. Detail lives in the linked notes.

## 1. Identity
- **Pitch:** You get one beam of light. Bend it through everything.
- **Genre:** puzzle-incremental (a simulation core with a spatial strategy layer). 8 players per server. Mobile-first, keyboard and mouse first-class.
- **Fiction:** the sky over the Glass Sea has gone dark. Each player is a Keeper with a small yard floating on the black water and one Sunseed, a caged spark that fires a single beam. Crystals glow only while the beam touches them, and glowing crystals make **Glow**, the only currency. In the middle of the sea stands the dead Beacon. Stars still fall; catch enough and the Beacon lights, and the Aurora returns for everyone.
- **Tone:** calm, bright, toy-like. No enemies, no combat, no loss. Target content rating: Minimal.
- **Mascot:** Glim, a small spark sprite that hovers by your Sunseed and gives one-line hints.

## 2. Who it is for
A new Roblox game is shown only to age-checked 16+ players until the owner completes the steps in [[Publishing Checklist]]. That launch audience suits an optimisation game, and US 18+ spend pays out at a better rate. The first minute still has to work for a 10-year-old on a phone: one tap, one visible effect, no reading.

## 3. First 60 seconds
| Time | What happens |
|---|---|
| 0-5 s | You spawn at the edge of your 5x5 yard in Yard View (camera above it). The Sunseed's gold beam crosses the yard and hits nothing. One dull crystal sits off the beam. One tile on the beam pulses with a ghost mirror. No text box. |
| 5-10 s | Tap the tile. A mirror drops in, the beam snaps 90° into the crystal, the crystal turns neon, numbers float up and the Glow counter starts. |
| 10-25 s | At 10 Glow the Crystal button pulses. Place a second crystal on the beam. Glim: "Longer beam = more Glow." |
| 25-45 s | You hold three mirrors. Tap a placed mirror to flip it. Snake the beam and watch Glow/s climb. Every edit shows its exact change (+2.4/s) and can be undone. |
| 45-60 s | The first star falls on a tile one flip away from the beam. Tap it, or run onto it: a burst, a lump of Glow, exactly enough to expand to 6x6. The goal chip reads "Next: light 5 crystals at once". |

The first yard is a fixed, hand-authored seed so this script is deterministic and testable.

## 4. Loops
**Core (10-40 s):** route → light → earn → buy → re-route. Every purchase changes which route is best.

**Session (10-20 min):**
1. Collect the Lantern (what the yard earned while you were away) and the calendar gift.
2. Spend it: more crystals, higher tiers, mirrors, a prism, a bigger yard.
3. Catch stars while you tinker. Every catch charges the Beacon; a full Beacon starts a 3-minute Aurora (x2 Glow for everyone).
4. Play the Daily Beam.
5. Visit a neighbour, tap their Spark Post (both get a small bonus).
6. Leave with the next goal on screen and the Lantern filling.

**Long term:**
- **Sunrise** (prestige): once a run has earned enough, trade the yard for a new one. You keep **Rays** (a permanent Glow multiplier) and choose the next yard from three shown in advance, each with a visible trait and its own geodes.
- **Atlas:** every geode holds one named crystal species. Keep a geode lit long enough and the species joins your Atlas. Which species a yard holds is shown before you choose it. Nothing is rolled.
- **Goals:** 40 sequential milestones on an always-visible chip, plus the long goal ("Sunrise at 20B").
- **Boards:** Brightest Yard (base rate, purchases excluded), Longest Beam, Daily Beam.

## 5. Rules of light
The whole economy is one pure function shared by server and client. Full specification: [[Beam Rules]].
- The beam leaves the Sunseed and moves tile to tile in four directions.
- **Mirrors** turn it 90°. **Rocks** stop it. It passes through **crystals** and lights them.
- A lit crystal pays its tier value x the beam's strength there. Strength grows a little with every tile travelled.
- A crystal pays once **per axis**, so a crystal sitting where the beam crosses itself pays twice.
- **Prisms** split the beam in two. **Lenses** double the beam for the next six tiles. **Tunnels** (after the first Sunrise) carry it across the yard.
- **Geodes** are fixed crystals in awkward spots. Each one pays a tenth of everything your lit crystals are worth, and holds a species for the Atlas.
- Glow accrues on the server as rate x elapsed time. There is no per-tick loop; every layout change settles at the old rate first.

## 6. Stars, Beacon, Aurora
- A **star** lands on an open tile of your yard every 50-80 s and waits 30 s. Step on it or tap it to catch it: you get 20 s of your base Glow rate. If the tile is lit by your beam at that moment the catch is **charged**: double the Glow and double Beacon charge. Consecutive catches build a streak (+5% each, up to +50%).
- Every catch charges the shared **Beacon**. At 10 charges per player present the **Aurora** starts: x2 Glow for everyone for 3 minutes, the sky lights up and a constellation creature is drawn above the Beacon.
- Every ten minutes on the wall clock (:00, :10, :20 …) a 60-second **Meteor Shower** triples the star rate for the whole server. The timer shown is a real clock, not a sales countdown.

## 7. Coming back
- **Lantern:** the yard earns 100% of its rate for up to 8 hours while you are away. The return screen itemises it and can say "Sunrise ready".
- **Calendar:** a 28-day track of small gifts, shown in full in advance. A missed day pauses it; nothing resets.
- **Today's modifier:** one date-seeded rule change for everyone each UTC day (for example "crossings pay x1.5"), with tomorrow's visible.
- **Daily Beam:** one seeded yard per day with the same fixed pieces for every player. Score is the Glow/s of your best layout. No purchase touches it.

More in [[Retention and Social]].

## 8. Other people
Nothing a player does can reduce another player's progress.
- Yards sit in a ring around the Beacon; each has a light column whose height shows its rate, so status is visible across the map.
- **Spark Posts:** visit a yard and tap its post; both players get +5% Glow for 10 minutes (stacks to +25%).
- **Friend bonus:** +10% Glow per friend in the server, up to +30%.
- A Sunrise sweeps dawn across the map and gives everyone a short +10%.
- Default Roblox chat only. No player-typed text anywhere, no links.

## 9. Money
Four passes, a one-time starter kit, a server-wide gift and three Time Skips. No randomness, no purchase a free player cannot eventually match, exact amounts shown before every prompt, prices always fetched live. Full catalogue and the ethics rules: [[Monetization]].

## 10. Look
Neon on midnight: dark surfaces, Neon parts and Bloom do the work, which is what primitive parts are best at. Detail in [[World and Visual Language]].

## 11. Controls
- **Yard View** (default in your yard): top-down camera; tap a tile to place the selected piece, tap a placed piece to flip or pick it up. A tap is mapped to a tile by intersecting the camera ray with the yard plane, so it needs no physics query.
- **Walk mode:** normal Roblox movement for visiting, catching stars on foot and the plaza. One HUD button switches; another teleports between yard and plaza.
- Bottom tray: Mirror, Crystal, Prism, Lens, Expand. Top: Glow, Glow/s, goal chip. Every target is at least 44 px.
- A **Hint** button highlights one move that would improve the layout (found by trying single changes through the beam function).

## 12. Analytics from day one
Onboarding funnel: first mirror → first crystal → first star → first expand → 5 minutes → first Aurora → 10 minutes → first Sunrise. Economy events for every source and sink. Shop funnel: open → prompt → purchase.

## 13. Release plan
- **v0.1 first playable:** beam rules, yard, pieces, costs, expansion, Yard View editing, HUD, saving, stars, Beacon and Aurora, Lantern, first 20 goals, shop.
- **v0.2 launch candidate:** Sunrise with yard choice and traits, Atlas, Daily Beam, Today's modifier, calendar, Spark Posts, boards, hint, constellations, Meteor Showers.
- **After launch:** see [[Idea Backlog]].

Progress is tracked in [[Roadmap]].
