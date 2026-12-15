---
tags: [glowyard, launch, checklist]
status: not started
updated: 2026-12-15
---
# Publishing Checklist

The checklist for the public launch at the end of Stage 2 - Thin public build. It is not the list for getting a first build into Roblox; that is Stage 0 and the "Now" steps in [[Owner Track]].

This note used to say that only the account owner could do any of this. That is out of date. With the owner's API key I can publish the place, set the server size, create the passes and products and write their ids into the code ([[Real Engine Testing]]). The decisions behind this page are D23 to D54 in [[Decisions]]. Platform rules behind the account items are in [[Monetization and Policy (Dec 2026)]].

**Where this stands today (2026-12-15):** nothing on this page has been done. The private DEV experience has run the Stage 0 build (place version 5, see [[Verified in Engine]]), but nothing public exists.

## Who does what
Every box starts with who does it.

- **Owner:** only the account owner can do it. The steps are written out in [[Owner Track]].
- **Me:** I do it from the build environment with the API key. Every one of these is from Roblox's documentation and none has been tried yet.
- **Both:** I do the work and the owner checks or approves it.

Still owner-only whatever the key allows: account verification and 2-step verification, creating the API key, the content questionnaire, audience and release settings, and the avatar type.

## Before this checklist starts
- [ ] **Both:** the Stage 1 - Yard Toy gate has passed ([[Roadmap]]).
- [ ] **Me:** every Stage 2 feature has run inside real Roblox and has its line in [[Verified in Engine]] (D23).
- [ ] **Owner:** O1 is done and the name is settled. If "Glowyard" is taken, a new name is picked before any icon or thumbnail work.

## Two experiences (D51)
A private "DEV - Glowyard" for testing, and a separate production experience for the public. Saved data belongs to one game, so test saves never mix with real ones.

- [ ] **Owner:** create the production experience (O8e). It stays private until release.
- [ ] **Owner:** create a second API key for the production experience only, as in O4 (O8e, D54 item 16). It gets the smallest set of permissions the work needs. The DEV key never gains access to the production experience.
- [ ] **Owner:** "Enable Studio Access to API Services" is on for the DEV experience only. It must never be on for the live game.
- [ ] **Me:** publish the release build to the production place and confirm the version number.
- [ ] **Me:** set the maximum players per server to **8**.
- [ ] **Me:** switch on phone, tablet and computer.
- [ ] **Me:** run the cloud smoke test against the production place before anyone joins, so a build whose modules fail to load never goes public.

## Account and settings
- [ ] **Owner:** account in good standing, age-checked and at least 2 days old. A game cannot be released without this.
- [ ] **Owner:** 2-step verification on.
- [ ] **Owner:** Content Ratings questionnaire answered accurately (O8a). Target: Minimal.
- [ ] **Owner:** avatar type **R15 only** (O8b). It is required for the better US 18+ cash-out rate.

## Private testing before release
Roblox's own ladder is a small group, then a limited-time public test, then an open beta (D53). Stages 1 and 2 follow it.

- [ ] **Owner:** invite early testers, up to 10: Studio > File > Invite early testers. Testers see a preview watermark, and age-range rules limit who can be invited.
- [ ] **Owner:** for a wider private test, the Playtesters audience: Creator Dashboard > Publish settings > Manage Audience > Manage access > Playtest tab. I cannot manage this list with the key.
- [ ] **Me:** read the testers' session logs and fix what they show.

Tester numbers are for finding bugs. They are never read as "the number" (D47).

## Launch catalogue (D34)
Seven items, not the old nine. Spectrum Pack and Blueprint Book are deferred until their features exist and players ask.

- [ ] **Owner:** add the two permissions for creating passes and products to the key of the experience the items are made in. I will name them when it is time. Extra permissions (session logs, analytics, creating passes and products) are added when first needed, one request each (D54 item 17).
- [ ] **Me:** create each item through the API and write its id into `src/shared/Config/Catalog.luau`.
  - [ ] Pass: Double Glow
  - [ ] Pass: Long Night Lantern
  - [ ] Product: Light the Beacon
  - [ ] Product: Time Skip 15 min
  - [ ] Product: Time Skip 1 hour
  - [ ] Product: Time Skip 8 hours
  - [ ] Product: Starter Kit, reworked (D36)
- [ ] **Both:** prices. I propose and the owner sets them in Creator Hub (O8g). The proposals are in [[Monetization]]. The Starter Kit at 49 Robux is my proposal with no data behind it (D54 item 9). The shop always shows each player's live price and never a hard-coded one.
- [ ] **Me:** the Starter Kit's palette picker offers one of the three non-default palettes that ship at launch (D54 item 19).
- [ ] **Me:** every product and pass perk reads a remote switch, so a broken purchase can be turned off without a publish (D32). Check it by switching one item off and on in the DEV experience.
- [ ] **Me:** the shop is never shown in the first 10 minutes or before the first expansion, and offers follow the three surfaces in D35. "The first 10 minutes" means the player's first 10 minutes of play ever, not of each session (D54 item 18). The Roblox Plus perk has one surface only, the rotating line on the Lantern return screen (D54 item 20).

Passes and products belong to one experience, so DEV and production have different ids. `Catalog.luau` will hold the ids per environment, and the id of the running experience will choose the set (D54 item 16). The exact shape is fixed in Stage 2. None of this is written yet: today `Catalog.luau` has one set of ids, all 0.

## Purchase test (D34)
The shop's gate is correctness. It does not open until this passes.

- [ ] **Me:** find out whether a test purchase in a private experience spends real Robux. The documents I read do not say.
- [ ] **Owner:** on a second account, buy each of the seven items once (O8d).
- [ ] **Me:** confirm from the logs that each was granted exactly once.
- [ ] **Owner:** leave and rejoin. **Me:** confirm nothing was granted a second time and nothing was lost.
- [ ] **Me:** the first-session funnel is recording.

## Art pass (D52, D54 item 6)
The art pass happens inside Stage 2: after the Stage 1 gate has passed, and before the device gate and the store page below.

- [ ] **Both:** the look is settled first: reference images approved by the owner (O7a), a one-page art spec, all UI through one Theme module.
- [ ] **Me:** the art pass, run in real Roblox and recorded in [[Verified in Engine]].

## Device gate (D49)
Run on the build that has the art pass in it.

- [ ] **Owner:** a 10-minute session on a real low-end Android phone (2 to 4 GB of RAM). Note the frame rate at minute 1 and minute 10.
- [ ] **Me:** read that session's lowest frame rate and memory from the logs and compare.

Why this phone: Roblox's rough figures for larger games are about 65% of players on Android and about 60% of those on 2 to 4 GB ([Hardware Testing Guide](https://www.youtube.com/watch?v=m6zSJpk6neU)). Studio's Device Simulator is for layout and tap-target checks only. If no such phone is available, this gate is not met; say so in O5.

## Store page (D48)
A release gate. A game with only the default thumbnail receives no Home impressions at all.

- [ ] **Both:** the art pass above is done, so the screenshots show the game as it ships.
- [ ] **Both:** a custom icon and at least three thumbnails, from real in-game screenshots of a lit yard. Thumbnail personalisation on.
- [ ] **Both:** an honest title and description that say "calm mirror-and-beam puzzle with idle earnings". No borrowed keywords, no off-platform links or handles.
- [ ] **Owner:** a 15 to 30 second video of real play (O8c). No overlays. Roblox allows up to three uploads a month and a person reviews each one.
- [ ] **Me or owner:** upload. The documentation says the key can update icons and thumbnails. That is not tried, and it says nothing about the video. If it does not work, the owner uploads in Creator Hub.

## Paid private servers (D42)
- [ ] **Me:** confirm the Beacon maths at 1 to 8 players first.
- [ ] **Owner:** switch on paid private servers at a low price. It is a Creator Hub setting and needs no code. My proposal is 50 Robux a month (D54 item 9). It has no data behind it, and the owner sets it. I have not verified the click path.

## Measurement in place (D32, D47)
- [ ] **Me:** the onboarding funnel with step timing, one event per goal, progression markers, Glow sources and sinks, and the shop funnel are all sending.
- [ ] **Me:** every session is tagged with where the player came from.

## Release
- [ ] **Owner:** set the audience and release the game.
- [ ] **Me:** restart servers after each later publish so new joins get the new version.
- No paid ads before day-1 retention and first-session length are measured (D47). Ads buy players to learn from. They do not train the recommendation system.

## First week
The numbers use Roblox's own definitions, as of June 2026 ([Recommended for you algorithm Q&A (Jun 2026)](https://www.youtube.com/watch?v=B3R1ybI3yzs)):

| Number | What it means |
|---|---|
| Play-through rate | Roblox's measure of how often being shown the game leads to a play. That is my wording; the exact formula is not in my notes. It replaced "qualified play-through rate". |
| First-play bounce | New players who left within 60 seconds, and those who left within 61 to 180 seconds. Counted against the game. |
| Play days | Distinct days a player came back, in three windows: day 1, days 2 to 7, days 8 to 28. Ranked above playtime. |
| Playtime | Minutes played in the same three windows. Counted up to 60 minutes per player per day. |

North star: distinct days played within 28 days. Only players who arrive from Home recommendations count toward ranking. Friends, testers, direct links and players bought with ads do not.

- [ ] **Me:** read the telemetry daily and report in plain words.
- [ ] **Owner:** once a week, read the Home Recommendations tab and retention by source, and paste the numbers into the log. The routine is in [[Owner Track]].
- [ ] **Me:** work on **5-minute survival** first. It is the one lead number for week one.
- [ ] **Me:** if a purchase misbehaves, switch that item off by its flag the same hour.

**The Stage 2 gate** is judged after a few hundred new players and not before 72 hours of data. There is no penalty for a weak start, so the build ships early and is not judged early.

- [ ] First-play bounce
- [ ] 5-minute survival
- [ ] Day-1 retention at or above the platform median of about 10% to keep investing. The project target is 15 to 20%.
- [ ] Share reaching the first expansion
- [ ] Share of returners who collect a Lantern
- [ ] Share reaching Sunrise by day 3
- [ ] Share of returning-day sessions reaching 10 minutes. This is the number Creator Rewards pay on (D41, D53).

Only day-1 retention has a fixed pass mark today. For each of the others the pass mark is the benchmark line Roblox shows on that chart of the Home Recommendations dashboard, where one exists (D54 item 8). They are written into [[Roadmap]] as numbers once the first 72 hours of data show what the dashboard offers. I have not seen that dashboard yet.

## Later
- [ ] **Rewarded video at 2,000 monthly visitors.** Opt-in, for players of 13 and over. The hook is not in the launch build. It is a post-launch update, built when monthly visitors approach 2,000 (D40, D54 item 27), and switched on when the game holds 2,000. Needs an ID-verified owner with 2-step verification.
- [ ] **Under-16 reach: a decision for the owner (O8f).** Two months of Roblox Plus or the refundable 1,000 Robux fee, chosen only after the 16+ retention data is in. The game then needs 100 plays by highly engaged age-checked 16+ players within 60 days. The documents I read differ slightly on the refund terms; re-check before paying.
- [ ] **Owner:** nominate for the Standout Games sort once it looks finished.
