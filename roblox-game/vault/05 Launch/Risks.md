---
tags: [glowyard, launch, risk]
status: living
---
# Risks

Ordered by how much they threaten the goal (revenue).

| Risk | Why it matters | What I am doing about it |
|---|---|---|
| **Nothing has run in Roblox** | The code is type-checked and the rules are unit-tested, but camera, touch, UI layout, lighting and live services are unverified. | Thin glue, a headless runtime in progress, and a first Studio session budgeted for fixing ([[Testing Without Studio]]). |
| **Narrow audience** | A thinking game may bounce younger or impatient players, and puzzle-incremental players spend less. All three judges flagged revenue as the weak point. | One-tap first minute, stars as an action beat, a Hint button, and a launch audience (16+) that suits it. Revenue expectations kept modest ([[Monetization]]). |
| **Solved puzzle** | If one layout is best everywhere, the game becomes a plain idle. | Rule changes in [[Beam Rules]], yard traits, daily modifier, and a solver to check before launch. |
| **Reach** | A new game is shown only to age-checked 16+ players until owner-only steps are done. | [[Publishing Checklist]]. |
| **Balance** | Every number is a first guess. | Economy bot with pacing assertions; numbers in one config module. |
| **Purchases** | Receipts arrive out of order, on join, or on two servers at once; passes can be on trial or refunded. | Session-locked saves, a purchase ledger, grant-then-save-then-acknowledge, live ownership checks. Needs a real purchase test. |
| **Phone performance** | 8 yards of parts and beams on low-end devices. | One light per yard, pooling, reduced detail at distance. Unmeasured. |
| **Content rating** | Arranging fixed pieces on a grid is not drawing, but could be judged as user creation, which would cap the audience at 16+. | Answer the questionnaire accurately; no free placement of decorative parts. |
| **Solo live-ops** | The genre expects weekly updates and events. | Content is data rows; events are scheduled from config. Still a standing commitment. |
| **Name** | "Glowyard" was only checked by web search. | Check in Roblox search first. |
| **Build capacity** | The first build session hit the account's 5-hour usage limit after running three agent workflows at once, which stopped most of them mid-task. | Run one workflow at a time and commit after each step ([[Build Log]]). |
