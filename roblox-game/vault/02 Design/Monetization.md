---
tags: [glowyard, design, monetization]
status: v0.2
updated: 2026-12-15
---
# Monetization

The goal of the project is revenue, earned honestly from an audience that includes minors. Part of [[Game Design Document]]. Platform rules are in [[Monetization and Policy (Dec 2026)]].

> [!note] Changed on 2026-12-15
> The launch shop is smaller, it now says when an offer appears, the Starter Kit is reworked, and I have stopped claiming that no purchase can move any leaderboard. The decisions are D34 to D37, D41, D42 and D53 in [[Decisions]], and D54 for the points those left open; the reasons are in [[Replan (Dec 2026)]] and [[Plan Critiques (Dec 2026)]].
>
> Nothing here has been sold or test-bought. The shop rules (`ShopRules`, `Entitlements`, `Catalog`, `ReceiptLedger`) are written and pass their specs. The two services that talk to Roblox (`MonetizationService`, `StoreService`) are written but have no spec. All of it is unreviewed and has never run in Roblox ([[Systems Map]]).

## Rules I hold the shop to
1. **Nothing random can be bought.** No Robux item, and no currency Robux can buy, leads to a random outcome or changes any odds. The game has no loot boxes, eggs or spins at all.
2. **Free players reach everything.** Purchases save time, add convenience or are cosmetic. Paid power is a head start that counts toward the normal caps.
3. **Exact value before the prompt.** A Time Skip button shows the exact Glow it grants and what that Glow buys; the server grants at least that. It is never labelled as minutes of play saved (D37). It also says, in plain words, that the Glow counts toward the next Sunrise (D54 item 21). Multiplier passes show income before and after.
4. **No pressure.** No countdowns, no "last chance", no sales, neutral button labels.
5. **Prices are never hard-coded.** The shop fetches each player's live price; the numbers below are only what to enter on Creator Hub.
6. **Pass benefits are never saved.** Ownership is checked live, so trials and refunds behave correctly.
7. **A purchase cannot hurt another player.** For leaderboards the honest position today is narrower than I used to write: only Daily Beam and Longest Beam are purchase-proof. Brightest Yard is not, because Glow from a Time Skip counts toward Rays. See "Time Skips and Rays" below (D37, which corrects D8). No board is in the launch build.
8. **Spending guard:** the shop stops offering Time Skips after 5 in one day. The 1-hour skip inside the Starter Kit does not count against it. The guard stays a flat count per day for now and is looked at again with the Sunrise ladder (D30, D54 item 19).

## When the shop opens
The shop is on in Stage 2 - Thin public build, small and behind flags (D34). The owner's goal is revenue and spend is one of the signals Roblox ranks on, so I do not hold the shop back until retention is proven. I hold it back until it is proven correct:

- Every launch item has been bought once on a test account and granted exactly once, including after leaving and rejoining.
- The first-session funnel and the shop funnel are being recorded (D32).
- Every product and every pass perk reads a remote config flag, falling back to the built-in defaults if the flag cannot be read. A broken purchase can then be switched off without publishing a new version (D32).

A player never sees the shop in their first 10 minutes or before their first expansion (D34). "First 10 minutes" means the player's first 10 minutes of play ever, not the first 10 minutes of each session, and the first expansion must also have happened (D54 item 18). The shop panel itself appears after the first return visit (D45).

## Launch catalogue
Keys match `Shared/Config/Catalog`. Prices are suggestions. The owner sets the real ones in Creator Hub, and the shop always fetches each player's live price (D54 item 9).

### Game passes
| Key | Name | Suggested price | Effect |
|---|---|---|---|
| `double_glow` | Double Glow | 249 R$ | All Glow you earn is doubled, online and in the Lantern. The main pass. |
| `long_lantern` | Long Night Lantern | 149 R$ | The Lantern stores 24 hours instead of 8. |

### Developer products
| Key | Name | Suggested price | Effect |
|---|---|---|---|
| `light_beacon` | Light the Beacon | 59 R$ | A 10-minute Aurora (x2 Glow) for every player on the server, announced with the buyer's display name. Queue capped at 60 minutes; the button is disabled at the cap. |
| `skip_15m` | Time Skip 15 min | 10 R$ | 15 minutes of your base Glow rate, exact amount shown. |
| `skip_1h` | Time Skip 1 hour | 39 R$ | 60 minutes of base rate. |
| `skip_8h` | Time Skip 8 hours | 149 R$ | 8 hours of base rate. |
| `starter_kit` | Starter Kit | 49 R$ (my proposal, no data behind it; D54 item 9) | Once per account. Reworked, see below. |

### The Starter Kit, reworked (D36)
The kit becomes the cheapest durable purchase in the shop, so its price has to sit below both passes. My proposal is 49 R$ (D54 item 9). It has no data behind it, and the owner sets the real price in Creator Hub.

Its contents are things a new player can read at the moment it is offered:
- one permanent beam palette, chosen from the three non-default palettes that ship at launch (D54 item 19);
- an immediate 1-hour Time Skip, with the exact Glow shown. It does not count against the daily Time Skip guard (D54 item 19);
- three mirrors at the start of every run.

The lens and the 5,000 Glow are dropped. 5,000 Glow is about two minutes of play before minute 5 and nothing after minute 10, and the lens cannot be placed until the yard is 8x8. Under rule 3 the old kit would have had to show how little it was worth.

`Catalog.luau` still holds the old kit (79 R$, 3 mirrors, 1 lens, 5,000 Glow) and changes when the shop is built in Stage 2. The kit needs a small palette picker even though the Spectrum Pack is deferred. The picker offers three palettes and is built in Stage 2 (D54 item 19). Which three palettes those are is not chosen yet: today the code has the default gold beam only.

### Deferred until the feature exists and players ask (D34)
| Key | Name | Why it waits |
|---|---|---|
| `spectrum_pack` | Spectrum Pack | Cosmetics need to be visible from a distance first. Today a beam colour on a flat yard is hard to see from across the map. |
| `blueprint_book` | Blueprint Book | A Sunrise replaces the yard, so saved layouts stop fitting. One free layout slot for everyone covers the use. |

Both rows are still in `Catalog.luau`. They get no Creator Hub item and the launch shop does not list them.

The rest of the cosmetics ladder waits with the Spectrum Pack, in the backlog for updates after launch (D54 item 29): a free palette pick for everyone, tap-to-preview, the native pass trial, and single palettes sold as products. At launch the only cosmetic choice is the kit's palette.

## When an offer appears
Until now nothing said when a player is offered anything. These are the rules (D35):

- At most **one offer surface per session**.
- No stacked pop-ups.
- An offer the player dismissed is not shown again that day.
- Nothing in the player's first 10 minutes of play ever, or before the first expansion (D54 item 18).

There are three surfaces and no others.

1. **The Lantern return screen** is the main one. The Lantern is the largest source of Glow, so this is the moment a player most wants more.
   - If the 8-hour cap was hit, the screen shows the exact Glow that was lost and a neutral link to Long Night Lantern.
   - Otherwise it shows one line with the exact extra Glow the player would have had from Double Glow, or from the matching Time Skip. One line per return, rotating.
   - The Roblox Plus perk takes its turn in the same rotation. That line is its only surface (D54 item 20).
2. **The Beacon bar** carries Light the Beacon. The button is disabled when buying would be wasted.
3. **The starter offer** appears once: after the first Sunrise choice, or on the day-2 return.

Every surface is recorded in the shop funnel (surface shown, opened, item tapped, prompt shown, purchased), tagged with the surface, the session number and the minutes into the session (D32). If the return-screen line reads as nagging in a game sold as calm, day-1 retention and session length are the numbers that will show it.

## Time Skips and Rays
I used to write that no purchase can move a leaderboard. As the game is built today that is false for one board, and this section says so plainly (D37).

- Glow from a Time Skip counts toward the Glow earned in the run. Run Glow decides how many Rays a Sunrise gives. Rays are permanent and raise base rate. Brightest Yard ranks base rate.
- The size of it, from the simulator: at the engaged bot's minute 60 (7.47M Glow/s) an 8-hour skip is about 215B Glow. That is roughly 10.8 times the Sunrise threshold, worth 16 Rays where a free player gets 5. A 1-hour skip (26.9B) crosses the threshold on its own.
- So for now **only Daily Beam and Longest Beam are purchase-proof.** Neither is in the launch build, and nor is Brightest Yard (D40).

The fix belongs to the Sunrise ladder (D30), which is fitted in Stage 2. Once Rays per Sunrise are capped, a skip can bring a Sunrise sooner but cannot make it bigger, and the runaway disappears. Until that is fitted and checked, I do not claim more than the line above.

How a Time Skip is sold:
- The button shows the exact Glow and what that Glow buys right now.
- It is never labelled "saves N minutes of play". Income grows so fast that for the engaged bot a 1-hour skip at minute 60 equals roughly the next 10 to 12 minutes of play, so a label in hours would overstate it about fivefold.
- The free Lantern already pays 8 hours at full rate, so a skip competes with something the player gets for nothing. I keep the Lantern as it is. It is the reason to come back on day 2, and weakening it to sell skips would trade retention for a few sales.
- The line states the Rays effect in plain words: this Glow counts toward the next Sunrise. So a Time Skip line shows three things: the Glow amount, the most valuable thing that Glow affords right now, and the Sunrise note (D54 item 21). The exact wording is settled when the shop is built.

## Income that needs no purchase

### Creator Rewards
Roblox pays creators for engagement by players who spend on the platform. The facts I plan around (D53, from [Creator Rewards](https://create.roblox.com/docs/creator-rewards)):

- **Daily Engagement** pays 5 Robux per Active Spender per day, only if this game is among the first three they launch that day and they spend 10 minutes or more in it. Time is summed across visits that day.
- **Audience Expansion** needs the game to average 100 or more daily users. I leave it out of early projections.
- Cash-out needs 30,000 earned Robux.

A natural check-in on an idle game is 2 to 3 minutes, which earns nothing from this programme. So **the share of returning-day sessions that reach 10 minutes** is a headline number (D41) and part of the Stage 2 gate. The day-2 session is designed to get there on its own: collect the Lantern, spend it with "upgrade all", take the Sunrise and rebuild, catch stars to an Aurora. See [[Retention and Social]].

No reward is ever gated behind a 10-minute timer. That would be pressure (rule 4), and it would look like gaming the programme. If real sessions stay at 3 minutes, this income line does not exist, and the plan has to live without it.

### Paid private servers
On the launch checklist at a low monthly price (D42). It is a Creator Hub setting and needs no code. The creator keeps 70%, as with passes. It is recurring income that promises no new content, which suits a solo project better than a subscription.

Before switching it on I confirm that the Beacon maths works with 1 to 8 players in one server (D38). My proposal for the price is 50 Robux a month (D54 item 9). It has no data behind it, and the owner sets it in Creator Hub. Uptake will be small while traffic is small.

### Roblox Plus perk
Subscribers get +10% Glow, read live. A neutral "Get Roblox Plus" button uses the platform prompt; Roblox pays the creator up to 750 Robux per new subscriber who signs up through it. The perk is in the rules code. It is kept, and it ships with the Stage 2 shop (D54 item 20). Its only surface is the rotating line on the Lantern return screen, which is surface 1 under "When an offer appears". The neutral "Get Roblox Plus" link sits on that line and nowhere else.

## Later, not at launch
- **Rewarded video** (13+ only, opt-in): the reward is one `skip_15m`, deterministic and also sold in the shop, as the ad rules require. Behind a flag. It is not in the launch build. It is a post-launch update, built when monthly visitors approach 2,000, which is the platform's bar (D40, D54 item 27). It also needs an ID-verified owner with 2-step verification ([[Owner Track]]).
- **Spectrum Pack** and **Blueprint Book**: see the deferred table above.

## What is deliberately absent
- Paid randomness of any kind: no eggs, crates, spins or odds.
- Countdowns, "last chance" offers, expiring rewards, streak resets.
- Sales and discounts.
- A season pass or a subscription (the Keeper's Club idea), in year one (D40). Both are content treadmills a solo project cannot keep up, and neither makes sense before retention is measured.
- A/B price experiments in year one. They need far more players than this game will have.
- Offers in the first 10 minutes, stacked pop-ups, and more than one offer surface per session.
- Any reward tied to staying a set number of minutes.
- Time Skip labels in "minutes saved".

## What a sale is worth
The creator keeps 70%. A 99 R$ sale is about 69 Robux, roughly $0.26 at the standard cash-out rate (more for US 18+ buyers if avatars are R15-only). Cash-out starts at 30,000 earned Robux, about $114. That first cash-out alone is about 433 sales at 99 R$.

## Honest expectation
The revenue judge ranked this concept third of four for money: a thinking game has a narrower, lower-spending audience on Roblox, and the catalogue's repeat purchases are modest. The median paid-out Roblox creator earned about $1,500 in a year, and that band is the likely outcome for a game like this. The plan is to find out cheaply and quickly whether Glowyard can beat it.

Revenue is traffic x retention x conversion. All three are guesses until real players arrive, so I make no forecast. Revenue figures quoted by YouTubers in the research are unverified and are not used anywhere ([[Game-Building Research (Dec 2026)]]).

Nothing here guarantees revenue. The shop opens with the first public build, but it only earns if players stay, and nothing pays out before the 30,000 Robux threshold. See [[Risks]].
