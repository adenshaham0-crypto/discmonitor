---
tags: [glowyard, launch, owner, checklist]
status: not started
updated: 2026-12-15
---
# Owner Track

Some things only the account owner can do, and under the new plan they run alongside the build instead of waiting at the end (D43 in [[Decisions]]). The game cannot be tested inside real Roblox until the first steps are done (O3 and O4 at the least), so those come first.

**Where this stands today (2026-12-15):** the boxes below are not ticked, because the owner has not confirmed them here. But [[Verified in Engine]] records that on 2026-12-15 the DEV experience existed (O3), a key with the publish and Luau Execution permissions worked after two fixes (O4), and the owner opened the game on an iPhone 16 (O5). Place version 5 ran in Roblox. I tick O3, O4 and O5 when the owner confirms them.

## How to use this page
- Each step fits in 15 minutes or less and ends with exactly what to send back to me.
- The steps do not have to be done in one sitting. O1 and O2 can be done from a phone right now.
- **Never paste the API key into chat.** Not in a message, not in a screenshot, not in a file in this vault. It goes only into the secure form I open (step O4).
- I wrote the click paths from Roblox's documentation. I have not clicked through them myself. If a menu has a different name on your screen, send me a screenshot and carry on with the next step.
- If a step fails, send me the error text. That is a useful result too.

Why each step exists is in [[Replan (Dec 2026)]]. What I do with the results is in [[Real Engine Testing]].

## Now
Stage 0 - Engine smoke needs two of these: O3 and O4. O1, O2 and O5 are wanted at the same time but do not block it (D54 item 1 in [[Decisions]]).

- [ ] **O1. Check the name (2 min).**
  Open Roblox (app or roblox.com) and search for `Glowyard`.
  **Send back:** whether a game already uses the name. If one does, send its name exactly as shown.

- [ ] **O2. Check the account (5 min).**
  In the Roblox account settings, look for two things: whether the account is age-checked or ID-verified, and whether 2-step verification is on. I have not verified the exact menu names for this one.
  **Send back:** yes or no for each. Do not turn anything on yet unless you want to; I only need to know where we stand.

- [ ] **O3. Create the private test game (15 min, needs a Windows or Mac computer).**
  1. Install Roblox Studio and sign in with the account that will own the game.
  2. Pick the **Baseplate** template.
  3. Click **File > Publish to Roblox**. Type the name `DEV - Glowyard`. Click **Save**.
  4. It is private by default. Only you can open it. Leave it that way.
  5. Universe ID: go to the Creator Dashboard (create.roblox.com/dashboard/creations), find the `DEV - Glowyard` tile, click its **...** menu, click **Copy Universe ID**.
  6. Place ID: click the experience, open the **Places** tab, click the place. The Place ID is the number after `/places/` in the address bar.

  **Send back:** the two numbers, labelled "Universe ID" and "Place ID". These are not secrets.

- [ ] **O4. Create the API key (10 min).**
  This key lets me publish builds to the test game and run code there without you.
  1. Go to **Creator Dashboard > API Keys > Create API Key**. Create it under your own user account, not a group. A group key cannot publish.
  2. Name it `GLOWYARD_DEV_AGENT`.
  3. Under Access Permissions, add these for the `DEV - Glowyard` experience only:
     - universe: read, write, publish
     - universe-places: write
     - universe.place: write
     - universe.place.luau-execution-session: read, write
     - **D59 (2026-12-17):** data stores (read, list, create, update, delete). The DEV key already has every data store permission (checked 2026-12-16, [[Handoff to the PC session]]), which saving on DEV (pass 2) uses, so nothing more is needed here.
  4. Leave **Restrict IP addresses** off.
  5. Click **Save & Generate key** and copy the key.
  6. Tell me "key ready". I then open a secure form for the host `apis.roblox.com` and the header `x-api-key`. Paste the key into that form and nowhere else.
  7. You may also see a prompt asking to allow the network host `apis.roblox.com`. Approve it. Everything I do with the key goes to that one host.

  **Send back:** the words "key ready", and the name of any permission the form would not let you add. The permission names on the form may not match my list exactly; I have not seen the form.
  Good to know: a key that goes unused for 60 days switches itself off. If I report a "401" error, open the key and switch **Enable Key** off and on again (1 minute).
  This key is for the DEV experience only, for good. The public game later gets a key of its own (O8e), and this one is never given access to it (D54 item 16).

- [ ] **O5. Put Roblox on a phone (2 min).**
  Install the Roblox app on a phone and sign in with the same account.
  **Send back:** the phone model. A low-end Android phone with 2 to 4 GB of RAM is the most useful test device there is, so say if you have one or can borrow one.

## Soon
- [ ] **O6. Let an agent see the screen (about 45 minutes in total, in parts of 15 minutes or less).**
  This sets up Route B in [[Real Engine Testing]]. It is the only route where an agent can look at the game, start a playtest and click in it. It needs the same computer as O3. The parts can be done on different days.

  - [ ] **O6a (15 min).** Install Git (from git-scm.com) and Claude Code or Claude Desktop, and sign in to Claude. **Send back:** "Windows" or "Mac", and which Claude app.
  - [ ] **O6b (5 min).** Clone the project's repository into a folder and open its `roblox-game` folder in the Claude app. **Send back:** the full folder path.
  - [ ] **O6c (10 min).** Ask the Claude on that computer to install Rojo and its Studio plugin. Restart Studio. **Send back:** what `rojo --version` prints.
  - [ ] **O6d (5 min).** In Studio, open **Assistant** (upper right), click **...**, click **Manage MCP Servers**, and turn on **Enable Studio as MCP server**. Expand **Quick connect** and turn on Claude Code or Claude Desktop. If your Claude app is not listed, restart Studio. Look for the green indicator with a count of connected clients. **Send back:** a screenshot of that panel.
  - [ ] **O6e (3 min).** In Studio: **File > Beta Features**, turn on **New Device Simulator**, restart Studio. **Send back:** nothing.
  - [ ] **O6f (10 min).** Type this to the Claude on that computer: "Use the Roblox Studio MCP. Build the place with rojo, open build/game.rbxl by absolute path, start a playtest, wait 10 seconds, get the console output, take a screenshot, stop the playtest, and commit the results to the branch." Approve the tool prompts it shows. **Send back:** "done", or the error text.

  One warning from Roblox's own page: a connected client can read and change any place you can open in Studio, not only this one. Connect only the Claude app.

## Before the Yard Toy test
Stage 1 - Yard Toy ends with five people playing on a phone. These two can be started any time.

- [ ] **O7a. Reference images.**
  Pick 5 to 10 images that show how the game should look, or ask me for my pick and approve or reject it. They can be screenshots of other games, photos or drawings. The Toy itself stays plain on purpose; the images are for the art pass. That happens in Stage 2: after the Stage 1 test has passed, and before the phone test and the store page (D52, D54 item 6).
  **Send back:** the images, or "use your pick".
  Time: not fixed in the plan.

- [ ] **O7b. Five people.**
  Find five people who will each play for five minutes on a phone. People who have not seen the game are best.
  **Send back:** "five people lined up" and roughly when.

- [ ] **O7c. Run the test (about an hour with five people; that figure is an estimate).**
  I tell you which version is live. Then, for each person:
  1. Sound off. Hand them the phone with the game open. Give no help and no explanation.
  2. Watch silently for five minutes. Note the clock time they started.
  3. At about 60 seconds, ask: "What are you doing, and why?"
  4. At the end, ask three questions: "Was there a point you wanted to stop?", "Did you miss seeing your character?", "Does it look like a finished game?"

  **Send back, per person:** the start time, their answer at 60 seconds, their three answers at the end, and whether they were still playing at 5 minutes. The game records every tap with its time (D33), so you do not need a stopwatch for the rest.
  What I am looking for is on the [[Roadmap]] under Stage 1. The pass marks are my proposal and you may change them.

## Before public launch
Stage 2 - Thin public build ends with the public launch. The full list, with who does what, is in [[Publishing Checklist]]. Your part is below. The plan gives no times for these yet. I will cut each one into steps of 15 minutes or less, with exact clicks, when we get there.

- [ ] **O8a. Content-rating questionnaire.** Answer it accurately. **Send back:** the rating it gives.
- [ ] **O8b. Avatar type R15 only.** The old checklist gave the path as Game Settings > Avatar; I have not re-checked it. **Send back:** "R15 set".
- [ ] **O8c. Store page.** Approve the icon and at least three thumbnails, made from real screenshots of the game. If O6 is done an agent takes the screenshots; if not, they come from you. Record a 15 to 30 second video of real play, with nothing drawn over it. **Send back:** the video file, and "approved" or what to change.
- [ ] **O8d. Test purchases.** On a second Roblox account, buy each launch item once. **Send back:** the time of each purchase and what you saw. Whether a test purchase in a private game spends real Robux is not answered in the documents I read; I will find out before asking you to buy anything.
- [ ] **O8e. A separate production experience, with its own key.** Two parts:
  1. The experience: the same clicks as O3, with the real name. **Send back:** its Universe ID and Place ID.
  2. A second API key, made the same way as in O4 but restricted to the production experience only (D54 item 16). It gets the smallest set of permissions the work needs; I will give the exact list and a name for it when we get there. The DEV key is never given access to the production experience. **Send back:** "production key ready", and paste the key only into the secure form, as in O4.
- [ ] **O8f. Younger players: a decision, not a task yet.** A new game is shown only to age-checked players of 16 and over. Reaching under-16s needs either two months of Roblox Plus or a refundable 1,000 Robux fee, on top of a verified account, 2-step verification and the questionnaire. Decide between the two only after the retention numbers from the 16+ players are in. The prerequisites (O2, O8a) can be done earlier.
- [ ] **O8g. Prices.** You set every price, in Creator Hub. The shop reads each player's live price from Roblox, so no price is written into the game. My proposals are in [[Monetization]]. Two of them are new and have no data behind them: the Starter Kit at 49 Robux and a paid private server at 50 Robux a month (D54 item 9). If I create the shop items through the API, I enter the prices you send back, and you can change any of them in Creator Hub afterwards. **Send back:** "use your proposals", or the prices you want.

## Small things I will ask for along the way
- **Play a short checklist on the phone (5 to 10 minutes per test).** When I say "version N is live", open the game and do what the checklist says, for example "tap three tiles, place a mirror, leave, rejoin". The first time, get the link from **Creator Dashboard > hover the experience thumbnail > ... > Copy URL**, send it to your phone, open it and press Play. After that it should sit under "Continue" in the app. **Send back:** the time you started, what felt wrong in one or two sentences, and a screenshot or recording of anything odd. I can read the logs of your session, but I cannot see your screen.
- **Add a permission to the key (5 minutes each time).** Reading phone-session logs, reading analytics and creating shop items each need a permission that the O4 list does not include. I ask for each one when it is first needed, one request at a time, and name the exact permission then (D54 item 17). **Send back:** "key updated".
- **Invite early testers (10 minutes, later).** Up to 10 people: **Studio > File > Invite early testers**, pick friends, click **Invite**. You may be asked for an age check. **Send back:** how many accepted.
- **When save testing starts (10 minutes, on the DEV game only).** Open the DEV place in Studio, then **File > Experience Settings > Security > Enable Studio Access to API Services > Save**. This must never be switched on for the live game. **D59 (pass 2):** Studio saves go to the store `GlowyardProfiles_v1_studio`, never the phone store, and only when the Workspace attribute `GlowyardStudioSaves` is true; otherwise Studio keeps its saves in memory.

## What each step unlocks
| Step | What it unlocks |
|---|---|
| O1 | A settled name before any icon or thumbnail is made. |
| O2 | Knowing how far the account is from being allowed to release a game. Release needs an age-checked account; 2-step verification is needed for the under-16 route and for ads later. |
| O3 + O4 | Stage 0 - Engine smoke. I can publish a build and run code inside real Roblox on my own (Route A): do the modules load, do the rules give the same answers as here, does the yard get built, does saving work. |
| O5 | The first proof on a real phone (Route C1): touch, the camera, speed. A low-end Android phone also covers the device gate before launch (D49). |
| O6 | An agent that can see the game and click in it (Route B). Without it, every look at the screen is a screenshot from you. |
| O7 | The Stage 1 test and its gate, and the art direction (D52). |
| O8 | The public launch at the end of Stage 2. |

## Weekly routine after launch
Once the game is public, one short job a week (time not measured yet):

1. Open **Creator Hub > Analytics > Acquisition > Home Recommendations**.
2. Note the numbers Roblox ranks the game on (D47): play-through rate; first-play bounce, both "left within 60 seconds" and "left within 61 to 180 seconds"; play days and playtime for day 1, days 2 to 7 and days 8 to 28.
3. Open the retention chart split by source and note the retention of players who came from Home recommendations. Only those players count toward ranking. Friends, testers and direct links do not, so their numbers are never "the number".
4. Paste the numbers into [[Build Log]] under the date, or send me a screenshot and I will write them in.

I use these to choose the next update (Stage 3 - Data-chosen updates). With the key I may be able to read some of these numbers myself; that is not tried yet.

Sources for this routine: [Recommended for you algorithm Q&A (Jun 2026)](https://www.youtube.com/watch?v=B3R1ybI3yzs) and [How Home Recommendations & Ads Actually Work (Oct 2025 webinar)](https://www.youtube.com/watch?v=tUz_OekIIiU), both listed in [[Research Sources (Dec 2026)]].
