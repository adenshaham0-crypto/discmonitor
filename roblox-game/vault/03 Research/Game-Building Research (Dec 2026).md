---
tags: [glowyard, research]
status: complete
date: 2026-12-15
updated: 2026-12-15
---
# Game-Building Research (Dec 2026)

What I learned from the research the owner asked for on 2026-12-15: how profitable games are built, and how Roblox games are built with AI. Every source is listed with its link and rating in [[Research Sources (Dec 2026)]]. Three reviews of the old plan against these lessons are in [[Plan Critiques (Dec 2026)]]. What changed is in [[Replan (Dec 2026)]] and [[Decisions]] (D23-D54).

## What I looked at
- **99 sources**: 30 YouTube videos, 20 official Roblox videos and 49 official Roblox guide pages.
- **Kinds**: two GDC conference talks, Roblox's own workshops, webinars and guides, independent design videos, creator breakdowns, and tutorials on building with AI.
- **How they were read**: in full, as text. Videos were read as caption transcripts, so nothing shown only on screen was seen. Guide pages came from Roblox's documentation repository (commit of 2026-12-12). Each source got a rating from 1 to 5 and a list of lessons, each backed by a quoted passage: 136 lessons in round one (design, economy, monetization, discovery) and 80 in round two (building with AI, growth, engine technique).
- **Not reached**: about 20 videos, after YouTube answered with a bot check. I did nothing to get around it. They include the best-known GDC talk on idle games and several "my AI game made X Robux" videos.
- **Strength labels** below: **data** (measured numbers), **official guidance** (Roblox's own advice or rules), **experienced practitioner** (someone speaking from games they shipped), **opinion**.

## The ten things that matter most

**1. Build in small pieces and run each one in the real engine before starting the next.**
Roblox's advice for working with an AI agent: write the design yourself, ask for a plan cut into chunks you can test, stop at each chunk, playtest, revise. Asking for the whole game at once is called "also terrifying".
- Evidence: [How to make a game using AI on Roblox (Roblox Creators, 2026-06-11)](https://www.youtube.com/watch?v=XsY8xhluuZM) and [Build with a coding harness](https://create.roblox.com/docs/ai/coding-harness). Official guidance.
- For Glowyard: I did the opposite for two days. D23 (done means it ran in Roblox), D25 (stages with gates), D46 (one chunk per session).

**2. An agent can now run and watch the game inside Roblox Studio.**
Studio's Assistant and its MCP server can start a playtest, read the output log, take screenshots and send clicks and key presses.
- Evidence: [Assistant, MCP server, and more: Roblox staff Q&A (2026-03-31 webinar)](https://www.youtube.com/watch?v=4jd-Yo-hFow). Official guidance, shown live. Staff admit limits: high token use, and UI generation is not specially tuned.
- For Glowyard: "this cannot be tested without a person in Studio" is out of date. D24 (the home-made runtime is abandoned) and the routes in [[Real Engine Testing]].

**3. Home ranking counts only players who arrive from Home recommendations, and it does not punish a weak start.**
The main signals are play-through rate, first-play bounce (left within 60 seconds, or within 61-180 seconds), play days and playtime, in three windows: day 1, days 2-7, days 8-28. Play days rank above playtime, which is capped at 60 minutes per player per day.
- Evidence: [Recommended for you algorithm Q&A (Jun 2026)](https://www.youtube.com/watch?v=B3R1ybI3yzs), [Discovery (written guide)](https://create.roblox.com/docs/discovery) and [Discovery FAQ](https://create.roblox.com/docs/discovery-faq). Official guidance, the newest I have.
- For Glowyard: D47. The north star is distinct days played within 28 days. Tester and ad traffic are never read as "the number". The thin public build ships early.

**4. The store page is a gate.**
A game with only the default thumbnail gets no Home impressions. Fewer than half of the people who reach a game's page press Play.
- Evidence: [Discovery (written guide)](https://create.roblox.com/docs/discovery) and [Learn more about Video Previews on Roblox (Nov 2025)](https://www.youtube.com/watch?v=ag569uHM96E). Official guidance.
- For Glowyard: D48. A custom icon, at least three thumbnails from real screenshots, an honest description and a short gameplay video come before release.

**5. Test on a real low-end Android phone.**
Roblox's rough figures for games with 1,000 or more concurrent players: about 65% of players on Android, and about 60% of those on 2-4 GB of RAM. Studio's simulator shows that something is visible. Only a phone shows that it is playable.
- Evidence: [Hardware Testing Guide](https://www.youtube.com/watch?v=m6zSJpk6neU). Data from Roblox, rounded, and it varies by game.
- For Glowyard: D49, a 10-minute session on a low-end phone before the public build. Owner step O5 asks which phone is available.

**6. Teach the first minute by showing, then check it on people who have never seen the game.**
Roblox players leave easily and skip text. A highlight on the thing to tap beats a sentence. A hint should appear only for players slower than most, just after the time most players need.
- Evidence: [Onboarding techniques (doc page)](https://create.roblox.com/docs/production/game-design/onboarding-techniques), [Design for Roblox (doc page)](https://create.roblox.com/docs/production/game-design/design-for-roblox) and, for testing on real devices with outsiders, [Prototyping (doc page)](https://create.roblox.com/docs/production/game-design/prototyping). Official guidance.
- For Glowyard: D26 and D27. The scripted first minute is part of the Yard Toy. The Stage 1 test is five people on a phone, sound off, no help.

**7. A good puzzle leads the player to a discovery, and presentation decides how hard it feels.**
The best puzzles lure the player into a wrong assumption, then reveal a logical consequence of the rules that becomes a tool. A trick the player cannot experiment with feels unfair.
- Evidence: [What Makes a Good Puzzle?](https://www.youtube.com/watch?v=zsjC6fa_YBg). Experienced practitioner.
- For Glowyard: the discovery is that a crystal crossed from two directions pays twice. Nothing taught it, and the tutorial line taught the weaker idea. D27 adds the crossing lesson and draws the beam so it explains itself.

**8. Goals need three layers, and the middle one matters most.**
Short goals last one session, mid goals days to a week, long goals weeks to months. With only short and long goals, players feel they are not progressing.
- Evidence: [Designing Player Goals](https://www.youtube.com/watch?v=hD2Ive5RqtE). Official guidance, no data.
- For Glowyard: D39. Three visible layers replace 40 sequential milestones.

**9. Offer a purchase at the moment of need, one at a time, with contents a new player can read.**
Roblox warns against a starter pack on first load and against stacked pop-ups. Brookhaven's contextual prompt gave +10% revenue per user and +18% payer conversion with no change in playtime or retention. Adopt Me's clearer starter contents gave +6% new-user conversion.
- Evidence: [Contextual purchases](https://create.roblox.com/docs/production/game-design/contextual-purchases), official guidance. [How Top Studios Use Analytics and Experimentation to Grow / RDC 2025](https://www.youtube.com/watch?v=j6OPA95-1O0), data from very large games' own experiments.
- For Glowyard: D35 (three offer surfaces, one per session), D36 (the Starter Kit is reworked), D34 (no shop in the first 10 minutes).

**10. Creator Rewards pays only for days with 10 or more minutes of play.**
Daily Engagement pays 5 Robux per Active Spender per day, only if the game is among the first three they launch that day and they stay 10+ minutes. Audience Expansion needs 100+ average daily users. Cash-out needs 30,000 earned Robux.
- Evidence: [Creator Rewards](https://create.roblox.com/docs/creator-rewards) and [How do I make money?](https://create.roblox.com/docs/get-started/monetization). Official guidance (the programme's own rules).
- For Glowyard: D41 and D53. Returning-day sessions that reach 10 minutes become a headline number. No reward is ever gated behind a timer.

## Building with AI agents
- **Start with the world and the core action. Leave UI and scoring for later.** Each step should produce something playable. [Build your first game with Assistant](https://create.roblox.com/docs/ai/build-with-assistant), official guidance. This is the Toy's chunk order.
- **Asked for a change, Assistant tends to make it in the editor instead of writing a script that makes it when the game runs.** [Assistant prompt guide and examples](https://create.roblox.com/docs/assistant/prompt-engineering), official guidance. D46: all world content comes from code in Git. Studio is only for running, observing and screenshots.
- **Ask the agent to explain its choices in plain words, and expect to read and rework its code.** [How to make a game using AI on Roblox (Roblox Creators, 2026-06-11)](https://www.youtube.com/watch?v=XsY8xhluuZM), experienced practitioner. D46: every chunk ends with a plain note for the owner, including what could not be verified.
- **Keep short linked notes as project memory, and let the human supply taste.** The creator lets the agent decide nothing creative, feeds it reference images, builds grey shapes first, and picks sounds from the Toolbox. [Stop Making AI SLOP in Roblox (Claude Code Tutorial)](https://www.youtube.com/watch?v=erYImfnGv-0), part experienced practitioner, part opinion, one creator. D46 adds [[Verified in Engine]] so plans are never mistaken for facts. D44 and D52 cover references and sound.
- **AI can write the code. It cannot give the game a look.** In one honest post-mortem of a Claude-built game, the first player comment called it AI slop because the menus looked undesigned, and the UI did not fit on phones. [6 Mistakes That Killed My Roblox Game (I Built It With Claude)](https://www.youtube.com/watch?v=ccZnA-t0JDc), experienced practitioner, one creator's account. D52 makes the look a gate item.

## The first minute and onboarding
- **Every action needs visible feedback.** Without it players think they did something wrong or the game is broken. [Onboarding techniques (doc page)](https://create.roblox.com/docs/production/game-design/onboarding-techniques), official guidance. D27: unlit crystals get a "waiting" look and the beam's end gets a marker.
- **Teach a feature when the player first meets it, and show only what matters now.** Same page and [UI and UX design (doc page)](https://create.roblox.com/docs/production/game-design/ui-ux-design), official guidance. D27 reveals tray buttons one at a time. D45 shows panels when relevant.
- **Make early progress fast, then slow the curve.** [Onboarding Essentials](https://www.youtube.com/watch?v=XfxbdKtSbOI), official guidance. D28 pulls 7x7 and the first prism forward.
- **Playtest in stages**: a small group, a limited-time public test, an open beta. [Recommended strategies](https://create.roblox.com/docs/get-started/strategies), official guidance. Stages 1 and 2 follow this ladder (D53).

## Incremental and puzzle design
- **Work backwards from time.** Decide how long each step should take, then set costs. [It's About Time: System Design for Mobile Free-to-Play](https://www.youtube.com/watch?v=tSyt0alpoyg), experienced practitioner. Glowyard already does this. D28 changes the targets, not the method.
- **An upgrade must never pay worse, or seem to.** Same talk. As built, a new yard after a Sunrise comes back to an empty Lantern. D30 requires a fix.
- **Income grows in a line and costs in a curve, so the player hits walls. A prestige reset is one way through.** [Here's What Makes Incremental Games FUN!](https://www.youtube.com/watch?v=hty_r4LIRb0), experienced practitioner, a toy example. The check I took from it: is a second run clearly faster than the first? D30 sets the target that run 2 takes at most 60-70% of run 1.
- **Show what unlocks and when.** [What makes an incremental game good?](https://www.youtube.com/watch?v=CjnIt7MHC6U), opinion. D30 names each Sunrise's unlock in advance. D28's goal text reads "Grow to 7x7: unlocks Prisms".
- **Hook inside five minutes, add something new when the loop goes flat, and hand repeated chores to the game.** [So you want to make an Incremental Game?](https://www.youtube.com/watch?v=S-JsFaJhs88), experienced practitioner. D28 and D31 ("upgrade all"). His question, "was there a point you wanted to stop?", is in the Stage 1 test.

## Goals and retention
- **Check goals as states ("have 10"), not purchases ("buy 10"),** so earlier work counts. [Writing Quests, Achievements & Dailies with BreakfastCandy](https://www.youtube.com/watch?v=iWSZJSE2NEc), official guidance. D39. Its rules for goal text (numerals, a character limit, a glossary) are in D45.
- **Give each new feature a goal that makes the player use it, and read goal progress as drop-off data.** [Introduction to Quests, Achievements & Dailies with BreakfastCandy](https://www.youtube.com/watch?v=d4g30UupgKw), official guidance. D39, and one telemetry event per goal in D32.
- **"Your game will always be easier for you than for most of your players."** [Designing Quests, Achievements & Dailies with BreakfastCandy](https://www.youtube.com/watch?v=1stxDQeHhr8), official guidance. The speaker also tells of a game where harder quests raised spending until casual players burned out and the big spenders followed. One first-hand account.
- **A season pass or subscription is a monthly content promise.** [Season pass design (official Roblox guide)](https://create.roblox.com/docs/production/game-design/season-pass-design) and [Subscription design (official Roblox guide)](https://create.roblox.com/docs/production/game-design/subscription-design), official guidance. D40: neither in year one.

## Monetization on Roblox
- **Sell time and say plainly what it buys.** [It's About Time: System Design for Mobile Free-to-Play](https://www.youtube.com/watch?v=tSyt0alpoyg), experienced practitioner. Kept. D37: a Time Skip shows Glow and what that Glow buys.
- **Free players are the base. Keep the pass list short and do not sell the end of the game.** [Monetizing a Roblox Experience with Erythia, MrFergie & Shawnyg](https://www.youtube.com/watch?v=YdplC2WVkWc), experienced practitioners. D34 keeps the launch shop small.
- **Include a very cheap item.** Conversion cannot rise if the cheapest purchase is out of reach. [Clip! Increasing Conversion Rates with Erythia](https://www.youtube.com/watch?v=Cli3ogW-azk), experienced practitioner, and [Monetization analytics](https://create.roblox.com/docs/production/analytics/monetization), official guidance. D36 makes the Starter Kit the cheapest durable purchase.

## Discovery and the recommendation algorithm
- **Niche games are fine.** Signals are averages per player, so a small game is not at a disadvantage. [How Home Recommendations & Ads Actually Work (Oct 2025 webinar)](https://www.youtube.com/watch?v=tUz_OekIIiU), official guidance. I judge early results per player, not by visit counts (D47).
- **Ads do not hurt ranking and do not train it.** Players who first arrive through an ad are left out of the signals. [Discovery FAQ](https://create.roblox.com/docs/discovery-faq), official guidance. D47: no paid ads before day-1 retention and first-session length are measured.
- **Genre tags do not rank a game. A misleading description causes bounces.** [Recommended for you algorithm Q&A (Jun 2026)](https://www.youtube.com/watch?v=B3R1ybI3yzs), official guidance. D48.
- **Preview videos must be real gameplay. Three uploads a month, and a rejected one still uses the quota.** [Thumbnails](https://create.roblox.com/docs/production/publishing/thumbnails), official guidance. D48.
- **Impressions move for reasons that are not the game.** They can fall 25-30% with flat signals (same webinar). One creator adds that early data lags by one to three days ([My Roblox game makes $28,910/mo, here's what I learned...](https://www.youtube.com/watch?v=EZzztgpSaTU), self-reported). The Stage 2 gate waits for 72 hours of data.

## Analytics, configs and experiments
- **A remote flag is a kill switch.** A config change reaches all players in about 15 seconds to a minute, with no publish. [Experience configs](https://create.roblox.com/docs/production/configs), official guidance. D32: every product and pass perk reads a flag.
- **Configs live on the server.** Values must be passed on to players' devices. [How to use Configs and Experimentation to grow your game faster](https://www.youtube.com/watch?v=-CdXP025MvU), experienced practitioner. In Glowyard the server reads the config and sends overrides to the client in the existing `live` key of the state sync, and the client applies them to its copy of Balance before it computes prices (D54 item 30). Not built yet.
- **A/B tests need volume.** Games under about 1,000 daily users may learn nothing, and tests run 14-60 days. [Experiments](https://create.roblox.com/docs/production/experiments), official guidance. D40: none in year one.
- **Count how many new players finish each first-session step, treat five minutes as the deadline for fun, and track where currency comes from and goes.** [Retention](https://create.roblox.com/docs/production/analytics/retention) and [Roblox Creator Docs: Balance virtual economies](https://create.roblox.com/docs/production/game-design/balance-virtual-economies), official guidance. D32. The lead metric for week one is 5-minute survival.

## Devices and performance
- **Studio's Device Simulator checks layout and tap targets only.** Its memory numbers are "dramatically inflated", and long play can slow a phone by up to 40%. Waiting until the game is feature complete means redoing work. [Hardware Testing Guide](https://www.youtube.com/watch?v=m6zSJpk6neU), official guidance. D23 and D49.
- **A top-down camera is a scripted camera updated every frame, and the sample switches off the default walking controls.** Otherwise a tap also moves the avatar. [How to make a top down camera system (MOBAs, RTS) on Roblox](https://www.youtube.com/watch?v=qx7T7EDPqPA), official guidance. D50.
- **Show a cheap action at once and let the server confirm it.** [How client-server architecture works on Roblox](https://www.youtube.com/watch?v=ougjxNrDvQo), official guidance. D50: flips and placements feel instant. Purchases wait for the server.

## What I did not find
- **No video teaches how to make a Roblox game succeed with AI.** The independent AI-build videos were setup tours or advertisements, with nothing on retention, monetization or phones. [I Let My Claude Make A VIRAL Roblox Game. It Has 37K CCU](https://www.youtube.com/watch?v=Vawb3InVQgA) advertises a paid asset generator. The "37K CCU" is the game being copied, not the creator's result.
- **No verified revenue figure.** Creators' income claims are self-reported, and one comes from a course seller. None is used in any forecast.
- **No conversion rates or prices for a small game.** The pass and subscription sources describe large games with content teams.
- **How a tap becomes a point in the world.** Neither the camera video nor the cross-platform page shows it. D50 keeps that step as a pure function I can test outside Roblox.
- **Notification limits and rewarded-video detail.** The usage rules for notifications and the rewarded-video playbook for incremental games sit in pages that were not read. What rewarded video pays per view is unknown.

## Where sources disagree
- **When to build the first-time experience.** [Onboarding Essentials](https://www.youtube.com/watch?v=XfxbdKtSbOI) says it is the last content to finish. The Prototyping page says to test the core loop early. I build a rough first minute now (D27) and polish it last.
- **Expiring rewards.** Roblox's pass and content guides treat retired and limited-time rewards as a strong lever. The quest workshop says "it's not ethical to burn out your players". Glowyard's rule stays: nothing expires.
- **Experiments.** Several guides recommend A/B tests. The Experiments page puts the floor near 1,000 daily users. The floor wins (D40).
- **What ads are for.** In the 2025 webinar the speaker used ads to get charted at launch. The same session says to check ad players' retention first, and the FAQ says ad players do not count toward ranking (D47).
- **Testing without Studio.** The AI pages describe no workflow without Studio open. The same documentation has cloud APIs to publish a place and run code in it: Route A in [[Real Engine Testing]].
