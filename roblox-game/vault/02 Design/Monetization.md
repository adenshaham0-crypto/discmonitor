---
tags: [glowyard, design, monetization]
status: v0.1
---
# Monetization

The goal of the project is revenue, earned honestly from an audience that includes minors. Part of [[Game Design Document]]. Platform rules are in [[Monetization and Policy (Dec 2026)]].

## Rules I hold the shop to
1. **Nothing random can be bought.** No Robux item, and no currency Robux can buy, leads to a random outcome or changes any odds. The game has no loot boxes, eggs or spins at all.
2. **Free players reach everything.** Purchases save time, add convenience or are cosmetic. Paid power is a head start that counts toward the normal caps.
3. **Exact value before the prompt.** A Time Skip button shows the exact Glow it grants; the server grants at least that. Multiplier passes show income before and after.
4. **No pressure.** No countdowns, no "last chance", no permanent sales, neutral button labels.
5. **Prices are never hard-coded.** The shop fetches each player's live price; the numbers below are only what to enter on Creator Hub.
6. **Pass benefits are never saved.** Ownership is checked live, so trials and refunds behave correctly.
7. **Purchases cannot move a leaderboard** and cannot hurt another player.
8. **Spending guard:** the shop stops offering Time Skips after 5 in one day.

## Catalogue
Keys match `Shared/Config/Catalog`.

### Game passes
| Key | Name | Suggested price | Effect |
|---|---|---|---|
| `double_glow` | Double Glow | 249 R$ | All Glow you earn is doubled, online and in the Lantern. |
| `long_lantern` | Long Night Lantern | 149 R$ | The Lantern stores 24 hours instead of 8. |
| `spectrum_pack` | Spectrum Pack | 129 R$ | 12 beam palettes, 6 crystal glow styles, yard trim colours. Cosmetic only. |
| `blueprint_book` | Blueprint Book | 99 R$ | Save 6 yard layouts and swap in one tap (1 slot is free for everyone). |

### Developer products
| Key | Name | Suggested price | Effect |
|---|---|---|---|
| `starter_kit` | Starter Kit | 79 R$ | Once per account: 3 mirrors and 1 lens that survive every Sunrise (inside the normal caps) plus 5,000 Glow. |
| `light_beacon` | Light the Beacon | 59 R$ | A 10-minute Aurora (x2 Glow) for every player on the server, announced with the buyer's display name. Queue capped at 60 minutes; the button is disabled at the cap. |
| `skip_15m` | Time Skip 15 min | 10 R$ | 15 minutes of your base Glow rate, exact amount shown. |
| `skip_1h` | Time Skip 1 hour | 39 R$ | 60 minutes of base rate. |
| `skip_8h` | Time Skip 8 hours | 149 R$ | 8 hours of base rate. |

### No purchase needed
- **Roblox Plus perk:** subscribers get +10% Glow. A neutral "Get Roblox Plus" button uses the platform prompt; Roblox pays the creator up to 750 Robux per new subscriber who signs up through it.
- **Creator Rewards:** 5 Robux a day per active spender who plays 10+ minutes when this is one of the first three games they play that day. The calendar, the Lantern and the ten-minute Meteor Shower are aimed at exactly that.

## Phase 2 (needs 2,000 monthly visitors and a verified owner)
- **Rewarded video** (13+ only, opt-in): reward is one `skip_15m`. Deterministic and sold in the shop, as the ad rules require. Behind a feature flag.
- **Keeper's Club subscription** (Robux-priced): a monthly cosmetic set and a small daily gift. Not before the base game retains.

## What a sale is worth
The creator keeps 70%. A 99 R$ sale is about 69 Robux, roughly $0.26 at the standard cash-out rate (more for US 18+ buyers if avatars are R15-only). Cash-out starts at 30,000 earned Robux, about $114.

## Honest expectation
The revenue judge ranked this concept third of four for money: a thinking game has a narrower, lower-spending audience on Roblox, and the catalogue's repeat purchases are modest. The median paid-out Roblox creator earned about $1,500 in a year. Nothing here guarantees revenue; retention has to come first, and the shop only matters once players stay. See [[Risks]].
