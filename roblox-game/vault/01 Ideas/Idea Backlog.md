---
tags: [glowyard, idea, backlog]
status: living
updated: 2026-12-15
---
# Idea Backlog

Ideas that are good but not in the first release. Since the replan of 2026-12-15 this note has two jobs: it holds everything that was cut from launch (D40, D34 and D54 in [[Decisions]]), and it holds the older ideas from the runner-up concepts and the judges ([[Judges' Verdicts]]).

## How an item gets picked
Nothing here is built before the public build has been measured. In Stage 3 - Data-chosen updates the weakest measured window picks the next item, one or two weeks per update ([[Roadmap]]). So each item below says which number it would serve.

The windows are Roblox's own ([[Retention and Social]], D47):
- **Day 1:** the first session. First-play bounce and 5-minute survival.
- **Days 2-7:** distinct days played in the first week, starting with whether the player comes back at all.
- **Days 8-28:** distinct days played in the rest of the month.

Revenue lines are named as in [[Monetization]].

## Cut from launch (D40)
The order is the order of the decision, not a ranking. The one fixed point: **Daily Beam and Today's modifier are the default first update**, unless the data points elsewhere. Where I had no earlier note to go on, the window is my reading and is marked as such.

| # | Item | Would serve | What it needs, and cautions |
|---|---|---|---|
| 1 | **Atlas beyond 12-16 species.** The design has 48; launch ships 12-16. | Days 8-28: a collection that is still unfinished. | Species are data rows, so this is cheap. Which yard holds which species is shown before the choice; nothing is rolled. |
| 2 | **Daily Beam and Today's modifier.** One seeded yard a day with the same pieces for everyone, and one date-seeded rule change a day. | Days 2-7: the only planned features that pose the routing puzzle afresh each day. The judges called Daily Beam the best day-2 hook. | Default first update. No purchase touches Daily Beam, so its board is purchase-proof (D37). |
| 3 | **"Lantern full" notification opt-in.** One message when the Lantern is full, offered after the first Lantern collection. | Days 2-7: a reason to open the game that day. Also the revenue line that depends on returning sessions (Creator Rewards). | Roblox's usage limits for notifications have to be read first; that page was not read in the research. Only for opted-in players aged 13+. One message only. |
| 4 | **Invite button.** The platform's invite prompt, landing the friend beside the inviter. | Days 2-7, my reading: playing together. It also brings new players. | Friends who join by invite do not count toward Home ranking (D47), so this buys company, not rank. |
| 5 | **Hint.** A button that highlights one move that would improve the layout. | Day 1: bounce and 5-minute survival, if people stall. | Moves into Stage 2 if the Yard Toy playtest shows stalls. A hint that is too good solves the puzzle for the player. |
| 6 | **Meteor Showers.** Every ten minutes on the clock, 60 seconds of tripled stars for the whole server. | Day 1 and session length: something is never more than ten minutes away. Also helps a return session reach 10 minutes. | The timer shown must stay a real clock, never a sales countdown. The values are already in Balance. |
| 7 | **Constellations.** Each Aurora draws a sky creature above the Beacon. | Day 1, my reading: it makes the first Aurora worth watching and photographing. | See "Constellation album" below for the collecting version, which would serve days 8-28. |
| 8 | **Spark Posts.** Visit a yard and tap its post; both players get a small bonus for 10 minutes. | Session length and the social layer, my reading. | Needs populated servers and walk mode. A new game launches to nearly empty servers. |
| 9 | **Friend bonus.** More Glow per friend in the server. | Days 2-7: playing together on more days. | Has no path to it without the Invite button (item 4), and needs friends in the same server. |
| 10 | **Plaza boards.** Leaderboards on the walkway round the Beacon. | Days 8-28: mastery, something with no ceiling. | Needs the plaza. Brightest Yard is not purchase-proof until the Sunrise ladder caps Rays (D37, D30). |
| 11 | **Longest Beam.** A board for the longest single beam. | Days 8-28: mastery. | Purchase-proof (D37). |
| 12 | **Calendar.** A 28-day track of small gifts, shown in full, where a missed day pauses and nothing resets. | Days 2-7. | As designed its gifts are about 1% of one night's Lantern, so it would need new rewards to matter (D39). |
| 13 | **Rewarded video hook.** Opt-in, 13+ only, reward one 15-minute Time Skip. | Revenue: income from players who do not buy. | Not in the launch build. Built as a post-launch update when monthly visitors approach 2,000 (D54 item 27). Needs an ID-verified owner with 2-step verification ([[Owner Track]]). Earnings per view on Roblox are unknown. |

### Added to this list by D54
These were in the older design and in no stage. "Would serve" is my reading for all four.

| # | Item | Would serve | What it needs, and cautions |
|---|---|---|---|
| 14 | **Plaza features, bridges and walk mode.** A ring walkway round the Beacon, a glass bridge to each yard, and normal Roblox movement for visiting other yards (D54 item 3). | Session length and the social layer. | Needs populated servers. Spark Posts (item 8) and the plaza boards (item 10) need it first. In Stage 2 the avatar spawns at its own yard and nothing is built for walking around. |
| 15 | **Dawn sweep.** When someone takes a Sunrise, dawn sweeps across the map and everyone on the server gets a short +10% (D54 item 22). *(from Tiny Suns)* | Session length; it makes another player's Sunrise good news. | Needs other players on the server at the moment of a Sunrise, which a new game rarely has. |
| 16 | **Photo button.** Hides the UI for a few seconds so a yard or an Aurora can be captured cleanly (D54 item 22). *(from Chainbloom)* | Sharing, which may bring new players. | Players who arrive through a shared picture or link do not count toward Home ranking (D47). |
| 17 | **The cosmetics ladder.** A free palette pick for everyone, tap-to-preview, the native pass trial, and single palettes as products (D54 item 29). | Revenue: a cosmetic line with a low first step. | Waits with the Spectrum Pack below. At launch the only cosmetic choice is the Starter Kit's palette, one of three. |

## Deferred from the launch shop (D34)
Both wait until their feature exists and players ask.

| Item | Would serve | Why it waits |
|---|---|---|
| **Spectrum Pack** (cosmetic pass) | Revenue: a cosmetic line. | Cosmetics need to be visible from a distance first. |
| **Blueprint Book** (saved layouts pass) | Revenue: a convenience line. | A Sunrise invalidates saved layouts, and one free slot for everyone covers the use. |

## Older ideas, soon after launch
These came before the replan. None is scheduled, and each would have to earn its place the same way.
- **Linked yards:** a beam can leave through a gate into the Beacon or a neighbour's receiver crystal and pay both players. Turns eight parallel puzzles into a shared one. *(from Chainbloom)*
- **Constellation album:** each Aurora completes part of a named sky creature; bronze, silver and gold per creature. *(from Chainbloom)*
- **Banked Beacon minutes:** if the server closes mid-Aurora, unused bought minutes return to the buyer next session. *(from Glowswarm)*
- **Night Card:** three date-seeded daily goals, the same for everyone, so friends can compare. *(from Chainbloom)*
- **Automatic quality drop:** a frame-time watchdog that lowers detail on slow devices. *(from Glowswarm)* The device test on a low-end Android phone (D49) will say whether this is needed sooner.

## Later
- **Pieces that change tactics, not numbers:** a filter that tints the beam for colour-matched crystals, a splitter that fans three ways, a delay line.
- **Wanderer:** send one crystal away for 4, 8 or 20 real hours for a fixed, pre-shown reward that waits for you. *(from Tiny Suns)*
- **Weekly skill board** that spending cannot move.
- **Referral reward** using Roblox's own referred-by join data.
- **Haptics** on mirror flip and star catch.
- **Seasonal sky events** as data rows (New Year, Lunar New Year).

## Not in year one (D40)
- A season pass.
- A subscription, including the **Keeper's Club** idea (monthly cosmetics).
- Sales.
- A/B experiments.
- Paid randomness. This one is not coming back in any year (D5).

## Considered and dropped
- Raiding or stealing from other yards: against the tone and bad for first-session players.
- Trading: scam and policy load for a solo developer.
- Any egg, crate or spin: rules out the cleanest policy position and is not needed.
- Player-typed yard names or signs: would need text filtering and moderation.
