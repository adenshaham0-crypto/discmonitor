---
tags: [glowyard, engineering, testing]
status: living
updated: 2026-12-15
---
# Real Engine Testing

How a piece of Glowyard gets run inside real Roblox. Since 2026-12-15 a piece of work is "done" only when it has run there (D23 in [[Decisions]]). The checks that run on the build machine are the fast guard before each run and are described in [[Testing Without Studio]].

> [!warning] Written before the first run; what has run since is in Verified in Engine
> I wrote this from Roblox's documentation (the local copy, commit of 2026-12-12) on 2026-12-15, before any request had been sent to Roblox. Later that day Route A was used (place version 5 published, SMOKE-1 and SMOKE-2 passed) and the owner opened version 5 on an iPhone 16 (Route C1). Route B has not been tried. Reading a live session's logs (`tools/cloud/session.sh`) and the in-engine spec run have not run either. [[Verified in Engine]] is the record; where it and this page disagree, it is right. Where a line says "inference", the documentation does not state it and I am reasoning from what it does state.

The owner's part of Routes A, C1 and B is written out step by step in [[Owner Track]] and is not repeated here. This page says what each route needs, what I do, and what the result can and cannot prove.

## The four routes

| Route | Where it runs | Who drives it | The only route that... |
|---|---|---|---|
| **A. Cloud only** | Roblox servers, from the build machine | me, unattended | I can run with nobody present |
| **C1. Owner's phone** | the real Roblox app on a real phone | the owner plays, I read the logs | proves real touch and phone performance |
| **B. Owner's computer** | Roblox Studio, through its built-in MCP server | an agent on that computer | lets an agent see the screen and send clicks |
| **C2. Studio command line** | Roblox Studio, one scripted run | the owner pastes one command | needs no key and no agent on that computer (fallback) |

**Order chosen:** Route A first, then C1, then B as soon as the owner has about 45 minutes at a computer. C2 is a fallback.

**Two experiences (D51).** Everything on this page runs against a private experience named "DEV - Glowyard". A separate production experience is created at launch. Data stores belong to one experience, so test saves can never touch live saves. The setting "Enable Studio Access to API Services" is only ever turned on for DEV, never for the live game. The production experience gets its own API key with the least access it needs, and the DEV key never gains access to it (D54 item 16).

## Route A. Cloud only: publish the place, run Luau in it

I publish the Rojo-built place file with an API key, then ask Roblox to run a Luau script inside that exact version, and read the result and the log back.

### What a task is
The Luau Execution API "executes a given Luau script in the context of a specific version of a place". It is server-like, but it is not a running game:

- "Physics simulation does not run. Server and local scripts within the place also do not automatically run."
- The script "may access and update the data model of the place, including invoking any module scripts". Changes "are local to the task and cannot be persisted".
- It "can also invoke engine APIs that read and/or modify data stored in the cloud, such as those for DataStores".
- `RunService` in this environment reports `IsStudio` false, `IsClient` false, `IsServer` true, `IsRunning` false, `IsRunMode` false.
- There is no client.

### What it proves
1. Roblox accepts the Rojo-built place, and it becomes a real place version.
2. Every ModuleScript loads in the real engine. This includes the pure modules' relative string requires (`require("./Sibling")`), which is the largest unproven assumption in [[Architecture]].
3. The pure rules give the same answers in Roblox as under Lune.
4. World-generation code creates instances the real engine accepts. The task inspects the tree and returns it as JSON.
5. Real `DataStoreService` calls against the DEV experience.

### What it cannot prove
- Anything on a client: LocalScripts, UI, camera, tap input, rendering, sound, phone performance.
- Physics.
- The real boot of `Main.server.luau`. Scripts do not auto-run, so a task would have to require the service modules and call `init` and `start` itself (inference).
- `PlayerAdded` flows, remote round trips and `ProcessReceipt`, because no client exists. That there are no Player objects at all is an inference.
- Anything driven by `Heartbeat` or `task.wait`, until tried, because `IsRunning` is false.

### What it needs
- The private DEV experience and its two numbers, the Universe ID and the Place ID (owner step O3).
- A user-owned API key restricted to the DEV experience (owner step O4). It must be a user key: "Group-owned API keys can't be granted the publish permission".
- Scopes: `universe:publish`; `universe-places:write` (save without publishing); `universe.place.luau-execution-session:write` and `:read`; `universe.place:write` and `universe:write` for settings.
- The build machine allowed to reach `apis.roblox.com`, with the key added as the `x-api-key` header by the secure form. I never see the key. `develop.roblox.com` is needed only for listing templates in step 2b.
- Software already on the build machine: Rojo 7.7.0, curl, jq.
- Cost: the documentation states no fee for any of this.

### My steps
All endpoints are on `https://apis.roblox.com`. `{u}` is the Universe ID, `{p}` the Place ID.

1. **Build.** `tools/verify.sh`, which ends with `rojo build default.project.json -o build/game.rbxl`.
2. **Check access.** `GET /cloud/v2/universes/{u}` and `GET /cloud/v2/universes/{u}/places/{p}` with header `x-api-key`. Expect 200, `visibility: PRIVATE`, and a `serverSize`. Limit 100/min.
   - 2b. Only if the owner could not create the experience in Studio: `POST /universes/v1/universes/create` with JSON `{"templatePlaceId": <id>, "isPublish": <bool>}`. Returns `{universeId, rootPlaceId}`. Scope `universe:write` with an empty target. Stability EXPERIMENTAL. The body fields have no descriptions in the spec. Template ids appear to come from `GET https://develop.roblox.com/v1/gametemplates`, a different host with no authentication listed (inference).
3. **Publish.**
   ```
   curl --request PATCH 'https://apis.roblox.com/assets/v1/assets/{placeId}' \
     --header 'x-api-key: …' \
     --form 'request={"assetId": {placeId}, "assetType": "Place", "published": true}' \
     --form 'fileContent=@build/game.rbxl;type=application/octet-stream'
   ```
   Response: `{"path":"operations/{operationId}"}`. `published` must be true to publish. With false it only saves a version, and needs `universe-places:write` instead. Limit 120/min. Stability BETA.
4. **Wait for the publish.** Poll `GET /assets/v1/operations/{operationId}` until `done: true`. On success `response.revisionId` is the new version number and `isPublished` is true. On failure read `error.code` and `error.message`. Limit 300/min.
   - 4b. Fallback publish, still in the spec as BETA: `POST /universes/v1/{u}/places/{p}/versions?versionType=Published` (or `Saved`), `Content-Type: application/octet-stream`, body the `.rbxl` file. Returns `{"versionNumber": n}`. Scope `universe-places:write`. Limit 30/min.
5. **Create the task.** `POST /cloud/v2/universes/{u}/places/{p}/versions/{version}/luau-execution-session-tasks` with JSON `{"script": "<Luau source>", "timeout": "120s"}`. Returns the task with `path` = `universes/{u}/places/{p}/versions/{v}/luau-execution-sessions/{sessionId}/tasks/{taskId}` and `state: QUEUED`. Scope `universe.place.luau-execution-session:write`. Limit 5/min per key owner. 429 when ten tasks on the place are incomplete. 503 is possible.
6. **Wait for the task.** Poll `GET /cloud/v2/{path}` until `state` is `COMPLETE`, `FAILED` or `CANCELLED`. The default view, BASIC, leaves out the script. Limit 200/min.
   - `COMPLETE`: read `output.results`. Return values that cannot be turned into JSON come back as null.
   - `FAILED`: read `error.code` (`SCRIPT_ERROR`, `DEADLINE_EXCEEDED`, `OUTPUT_SIZE_LIMIT_EXCEEDED`, `INTERNAL_ERROR`) and `error.message`.
7. **Read the log.** `GET /cloud/v2/{path}/logs?view=STRUCTURED` after completion. Each `print()` is one message. STRUCTURED adds `messageType` (`OUTPUT`, `INFO`, `WARNING`, `ERROR`) and `createTime`. Up to 10000 per page, `nextPageToken` for more. Limit 45/min.
8. **Bundle.** Many checks go into one task that returns a single JSON table, because of the 5/min limit on creating tasks. I always use the versioned endpoint, so the result is tied to the version just published.
9. **Optional settings with the same key.** `PATCH /cloud/v2/universes/{u}/places/{p}?updateMask=serverSize` with `{"serverSize": 8}` (scope `universe.place:write`). `PATCH /cloud/v2/universes/{u}?updateMask=mobileEnabled,tabletEnabled,desktopEnabled` (scope `universe:write`).
10. **Later, store items.** `POST /game-passes/v1/universes/{u}/game-passes` and `POST /developer-products/v2/universes/{u}/developer-products`, multipart with name, description, price, isForSale. They return `gamePassId` and `productId`, which I write into `src/shared/Config/Catalog.luau`. Ids are held per environment and chosen by the running experience's id, because DEV and production items have different ids; the shape is fixed in Stage 2 (D54 item 16). Scopes `game-pass:write` and `developer-product:write`. BETA. Limits 5/s and 3/s. The key from owner step O4 does not carry these two scopes. They are added when first needed, one owner request each, through the "Add a permission to the key" step in [[Owner Track]] (D54 item 17).

### Documented limits
- **Task:** script up to 4 MB. Runs up to 5 minutes (`timeout` defaults to 5 minutes). Return values up to 4 MB as JSON. 450 KB of log kept, older lines discarded. Task information kept 24 hours. At most ten incomplete tasks per place.
- **Rate limits per key owner:** create task 5/min, get task 200/min, logs 45/min, binary input 5/min (100 MiB, valid 15 minutes), Assets update 120/min, legacy publish 30/min.
- **Stability:** Luau execution STABLE. Assets publish BETA. Create-universe EXPERIMENTAL.
- **Publishing does not update** EditableImage, EditableMesh, PartOperation, SurfaceAppearance or BaseWrap instances. The world is built from primitive Parts, so this should not apply (inference). It would start to matter if generated meshes are ever used under D44.
- **Key expiry:** an unused key expires after 60 days. If calls start returning 401, that is the first thing to check.
- Undocumented limits may apply. A 429 is handled with the `retry-after` header or a backoff.

### Not stated in the documentation
Which version the unversioned task endpoint runs. Whether a saved but unpublished version can be targeted. Whether `task.wait` or `Heartbeat` advance. Whether `Players` or `HttpService` exist in a task. Any way to cancel a task.

## Route C1. Owner's phone: I publish, the owner plays, I read the session

This adds the missing client. It is the only proof of real touch input and of how the game runs on a phone.

### What it proves
- The real Roblox client on a real phone: touch on tiles, the Yard View camera, legibility, load time, frame rate and memory on the device.
- Live-server DataStores: save, rejoin, away earnings.
- With invited testers, real multiplayer on an 8-player server.
- I get measured data that does not depend on the owner's description. Per session: platform, operating system, lowest frame rate, peak client memory, exit reason (`Crashed`, `Ended`, `Active`), place version and funnel progress. Plus client log lines and server log lines with stack traces.

### What it cannot prove
- I cannot see the screen. Look and feel still come from the owner's words, screenshots or screen recordings.
- It is as fast as a person is. Each round waits for the owner.
- How quickly logs appear and how long they are kept is not stated.
- Whether purchases in a private experience can be tested without spending Robux is not covered by the documentation I read.

### What it needs
- Everything in Route A.
- `universe:read` on the key (owner step O4 includes it). `universe.analytics:read` for grouped error details and for analytics; O4 does not include it, so it is added when first needed ([[Owner Track]], "Add a permission to the key"; D54 item 17). Possibly the "QueryPlaySessions" operation on "universe-session-metadata-service": one guide page asks for it while the spec lists `universe:read`. Which one the key form shows has to be tried.
- A phone with the Roblox app, signed in as the experience's owner (owner step O5). A private experience is playable by its creator: "new games are only accessible to you as the creator".
- For early testers: up to 10 friends within the documented age ranges. The owner may be asked for an age check.
- Cost: none stated.

### My steps
1. Build and publish as in Route A steps 1 to 4. Note the version number N.
2. Make sure the next join gets the new version. Players are not moved off old servers when a place is published. `POST /cloud/v2/universes/{u}:restartServers` with `{}` (scope `universe:write`, STABLE, 30/min). By default it restarts only servers on older versions.
3. Tell the owner "version N is live" with a short checklist, for example "tap three tiles, place a mirror, leave, rejoin". Wait. The owner sends back the time they started, what felt wrong in a sentence or two, and a screenshot or recording of anything odd.
4. Find the session. `POST /universe-session-metadata-service/v1/universes/{u}/play-sessions/query` with JSON such as `{"platforms":["Phone"],"placeVersions":[N]}`. Returns up to 500 sessions with `playSessionId`, `jobId`, `platform`, `os`, `minFps`, `clientUsedMemoryMegabytes`, `exitReason`, `durationMilliseconds`, `funnelProgresses`. The window is at most 31 days, with no paging. Scope `universe:read`. EXPERIMENTAL. 50/min.
5. Client log. `GET /server-management/v1/universes/{u}/places/{p}/game-servers/{jobId}/client-sessions/{sessionId}/logs?MaxPageSize=100`. Optional `Filter` (CEL on `severity`, `message_timestamp`, `search`) and `OrderBy`. Entries carry `message`, `severity` (0 output, 1 info, 2 warning, 3 error), `stackTrace`, `placeVersion`. Scope `universe:read`. BETA. 100/min.
6. Server log. `GET /server-management/v1/universes/{u}/places/{p}/versions/{N}/game-servers/{jobId}/logs`, same paging and filters. To list servers: `GET .../versions/{N}/game-servers`, which returns `jobId`, occupancy, `frameRate`, `memoryUsageBytes`, status. BETA. 100/min.
7. Grouped errors with stack traces. `GET /universe-performance-raqi/v1/events/logging/universe/{u}/log-details?messageHashIds=…`. Scope `universe.analytics:read`. 60/min.
8. Later, for Stage 2 - Thin public build: the Analytics Query API at `/analytics-query-api/v1/universes/{u}/metrics` (scope `universe.analytics:read`) for daily users, retention and revenue, and the `funnelName` and `largestStep` filters on play sessions for the onboarding funnel.
9. Fix, run `tools/verify.sh`, republish, repeat. The owner is never asked to play a build whose modules fail to load: a Route A task passes on that version first.

### Documented limits
- **Stability:** play-session query EXPERIMENTAL. Game-server and client-session logs BETA. `restartServers` STABLE.
- **Play-session query:** at most 500 sessions, no paging, 31-day window, 50/min. The response does not say which player.
- **Log endpoints:** 25 entries per page by default, 100 at most, 100/min. Entries can be merged (`skippedCount`) or dropped by rate limiting (`rateLimitedCount`).
- **Early testers:** up to 10. They see a preview watermark. Testers under 16 are limited by the content maturity rating.
- **Going public** is a release action with account requirements: an age check, an account at least 2 days old, the content questionnaire. Up to 5 never-released games can be released per day.
- **Playtester management** (`develop.roblox.com/v1/universes/{id}/configuration/playtesters`) lists cookie authentication only, so I cannot use it with an API key.
- **Not stated:** how late logs arrive and how long they are kept; whether sessions and logs are recorded at all for a private experience with one player; whether `print()` output is always captured.

## Route B. Owner's computer: Studio's built-in MCP server

Roblox Studio now includes an MCP server (Assistant > "…" > Manage MCP Servers > Enable Studio as MCP server). An agent connected to it can open the built place, start and stop a playtest, read the console, take screenshots or video, send mouse and keyboard input, and run Luau in the edit, client or server data model. This is the only route where an agent sees pixels.

"The agent" in this route is Claude running on the owner's computer. The documentation describes a local process only: "The server runs as a local process on your machine and communicates with the AI client using stdio transport". So I hand work over by pushing a Git branch. If the owner attaches that computer to my cloud session I might drive it directly; the documentation does not cover that and it is untested.

### What it proves
1. The real client and server boot: `Main.server.luau` and `Main.client.luau` run in a solo playtest, which the documentation describes as two separate simulations and "a close simulation of the game running on the Roblox application".
2. Console output from both sides.
3. What the screen looks like, as screenshots or playtest video.
4. UI and tile interaction through simulated mouse and keyboard.
5. State checks by running Luau in the Edit, Client or Server data model.
6. Layout on simulated phones through Device Simulator.
7. Several clients at once: up to 8 simulated clients, which matches the 8-player server.
8. Real DataStores, if the place belongs to the published DEV experience and API access is enabled for it.

### What it cannot prove
- Real multi-touch feel or phone performance. Device Simulator imitates screen size, density and touch on a desktop. D49 keeps the real low-end Android phone as the gate; the simulator is for layout and tap-target checks only.
- Real purchases, and live-server behaviour.
- No touch tool is documented, only mouse and keyboard.
- A local `.rbxl` file gets no Open Cloud permissions, which "are saved per game, so unpublished local places can't use them".

### What it needs
- A Windows or Mac computer. Studio is "available on Windows and Mac", so it cannot run on the Linux build machine.
- The latest Studio, signed in to the Roblox account.
- Claude Code or Claude Desktop on that computer, signed in. Both are quick-connect clients.
- Git, and Rojo 7.7.x with a matching Studio plugin.
- The "New Device Simulator" beta feature turned on in Studio, for phone layouts.
- No Roblox API key and no change to network settings.
- Permission settings are per person and per game, and each game starts at "Balanced". High-risk scopes (money, publish, bans, secrets, cloud Luau) need "Full access" or a custom setting.
- For save testing only: "Enable Studio Access to API Services" on the DEV experience, plus the "Save & load data" read and update scopes under MCP Permissions.
- Cost: Studio is free. The documentation states no cost for MCP.

Owner step O6, parts a to f in [[Owner Track]], sets all of this up except the save-testing settings, which are a separate small step there.

### The agent's steps
1. `git pull`, then `rojo build default.project.json -o build/game.rbxl`.
2. `list_roblox_studios` to get the `studio_id`. Every tool call takes it. Call it again after closing a place, because the id can change.
3. `open_place` with the absolute path of `build/game.rbxl`. One place per Studio instance, so `close_place` first if needed; it waits up to 60 s on a save prompt.
4. Iterate one of two ways. (a) Rebuild and reopen each time. (b) Run `rojo serve` and have the owner click Connect in the Rojo plugin once; code changes then sync live.
5. `get_studio_state`, then `start_stop_play` to start.
6. `get_console_output` for the Studio output log.
7. `screen_capture` for a screenshot, optionally with a custom camera position. During a playtest it can also record video.
8. `execute_luau` with `datamodel_type` Edit, Client or Server to check state, for example counting yard parts on the server or reading the PlayerGui tree on the client. `search_game_tree` and `inspect_instance` to explore.
9. Input: `user_mouse_input` (move, click, button down/up, scroll, wait; aimed at an instance or at screen coordinates), `user_keyboard_input`, `character_navigation`.
10. Devices: the `skill` tool lists "device simulation". `StudioDeviceSimulatorService` (`GetDeviceListAsync`, `SetDeviceAsync`, `SetOrientationAsync`) can be called through `execute_luau` in Edit or Play Client. Its state-changing methods error in PlayServer.
11. Multiplayer: `StudioTestService:ExecuteMultiplayerTestAsync` is plugin-facing and supports up to 8 simulated clients. `start_stop_play` starts a single Play Client session.
12. `start_stop_play` to stop. Commit logs and screenshots to the branch so I can read them from the build machine (the hand-off is my inference, not documented).
13. `save_place` saves and never publishes. Publishing is the owner's File > Publish, or `open_cloud_invoke` (method, endpoint under apis.roblox.com, body, scopes, files) on a published game, with no API key. Whether the Studio token can publish a place is not stated.
14. Other tools: `subagent` with type `playtest` or `explore`; `script_read`, `multi_edit`, `script_search` (10 results), `script_grep` (50 matches). `submit_feedback` can send a report to Roblox without asking, but says so each time and stops if asked.

Under D46 these tools are used to run, observe and screenshot. They are never used to hand-edit the place. All world content comes from code in Git.

### Documented limits
- **Security:** "MCP clients can read and modify content in any place you can open in Studio, not only the place you have open. Make sure to only connect clients you trust".
- **Tool limits:** `script_search` 10 results; `script_grep` 50 matches; `close_place` waits 60 s; one place per Studio instance; a never-saved place must be saved once by a person before `save_place` works.
- **Beta:** Device Simulator and Script Sync.
- **Data stores through MCP** need both the "Save & load data" scopes and "Enable Studio Access to API Services", and "Studio uses your live data stores". This is one reason for the separate DEV experience (D51).
- "Some endpoints also reject the token Studio uses", and some scopes cannot be granted to an MCP client.
- **Script Sync:** Roblox's walkthrough maps top-level folders named after services (`ServerScriptService/`, `ReplicatedStorage/`, `StarterPlayerScripts/`). This repository uses `src/shared`, `src/server`, `src/client`, which does not match, so I keep Rojo (inference; the Script Sync reference page is missing from my copy of the documentation).
- One older documentation page still points at an open-source "studio-rust-mcp-server". The newer page says the server is built into Studio. I use the built-in one.
- **Not stated:** whether mouse input counts as touch on a simulated phone; whether screenshots include ScreenGui UI; any quota on tool calls.

## Route C2. Studio command line: one scripted run

A fallback. The owner pastes one command; Studio opens the built place, runs one Luau file, writes its output to a file and quits.

### What it proves
A Luau file runs inside real Studio against the built place. The file can check that every ModuleScript loads, that golden values match Lune, and that world generation produces the expected instance tree. The script runs "after a place finishes loading" and "at the same permission level as the Studio command bar".

### What it cannot prove
By itself, nothing about a running game. The documentation does not say the script can start a playtest, and calling `StudioTestService` from this context is untested. No screenshots and no input. It overlaps with Route A without needing a key, but it needs the owner's computer every time.

### What it needs
- A Windows or Mac computer with Studio installed and signed in.
- The built `.rbxl` file and the script file at absolute paths.
- No API key, no MCP client, no change to network settings. Cost: none.
- The owner's steps for this route are not in [[Owner Track]] yet. They get written if the fallback is needed.

### My steps
1. Write the check script (the same Luau as the Route A smoke task, printing its results) and commit it together with the exact command line for the owner's operating system and paths. `--runScriptFile` and `--localPlaceFile` take absolute paths. Paths with spaces must be quoted. Arguments are case-insensitive.
   - Windows form: `"%localappdata%\Roblox\Versions\[version]\RobloxStudioBeta.exe" --task RunScript --localPlaceFile "C:\...\roblox-game\build\game.rbxl" --runScriptFile "C:\...\smoke.luau" --outputFile "C:\...\out.log" --quitAfterExecution`
   - Mac form: `/Applications/RobloxStudio.app/Contents/MacOS/RobloxStudio` with the same arguments, plus optional `--background`.
2. Variant against the published place: `--task RunScript --placeId <id> --universeId <id> --runScriptFile … --outputFile … --quitAfterExecution`.
3. Read the `out.log` the owner sends back or commits. Studio also writes verbose logs to standard output when started from a command line.
4. If my session is later attached to a folder on the owner's computer, I could run the same command there and read `out.log` myself (inference about the Claude side; Roblox's documentation does not cover it).
5. Related: `--task EditFile --localPlaceFile <path>` opens the built place for a look by hand. `--api <path>` writes the engine API as JSON for type-checking.

### Documented limits
- Arguments not on the command-line page "are for internal use only and are subject to change without notice". `--background` is Mac only.
- With `--placeId`, Studio opens the latest published version for editing, which touches the DEV place.
- **Not stated:** whether RunScript needs a signed-in Studio for a local file; exit codes; whether the script can yield or start a playtest; whether `--outputFile` captures warnings and errors; any time limit.

## What the key lets me do, and what stays with the owner
With the owner's key I can publish the place, set the server size to 8, set device flags, create game passes and developer products and write their ids into `Catalog.luau`, restart servers, and read sessions, logs and analytics. Not all of that is on the key from the start: the permissions for session logs, analytics and creating passes and products are added when first needed, one owner request each (D54 item 17). The documentation also has a guide for updating icons and thumbnails through Open Cloud; the runbook names the guide but records no endpoint details, so that part is not written up here.

Still owner-only: account verification and 2-step verification, creating the API key, the content questionnaire, audience and release settings, and the avatar type (R15). The avatar setting appears only on a cookie-authenticated `develop.roblox.com` endpoint, so it probably stays manual (inference).

## The smoke tests

Four small tests, in order. Together they are how Stage 0 - Engine smoke is checked ([[Roadmap]]).

### SMOKE-1: the place loads its modules and computes what Lune computes
Route A only. The owner's part is steps O3 and O4.

**What is built.** Nothing new in `src`. The current tree is built as it is. Two new files are written when the test is run, not before: a task script and a driver (curl plus jq). The runbook suggests `tools/cloud/smoke1.task.luau` and `tools/cloud/run_task.sh` as names. Neither exists yet.

**Golden values.** Before publishing, I compute a few values under Lune and embed them in the task script:
- the first five `Rng.new(12345):nextInt(1, 1000000)` values;
- the fixed strings from [[Architecture]] section 5: `Format.abbreviate(1234) == "1.23K"`, `Format.duration(3725) == "1h 2m"`, `Format.clock(65) == "01:05"`;
- one `BeamSim` result on a fixed 5x5 layout.

**Task script (sketch).**
```luau
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local Run = game:GetService("RunService")
local out = { placeVersion = game.PlaceVersion, isServer = Run:IsServer(), isStudio = Run:IsStudio(),
  isRunning = Run:IsRunning(), streaming = workspace.StreamingEnabled, loaded = 0, failed = {}, golden = {} }
local function sweep(root)
  for _, m in root:GetDescendants() do
    if m:IsA("ModuleScript") then
      local ok, err = pcall(require, m)
      if ok then out.loaded += 1 else table.insert(out.failed, m:GetFullName() .. ": " .. tostring(err)) end
    end
  end
end
sweep(RS.Shared.Util); sweep(RS.Shared.Config); sweep(RS.Shared.Logic); sweep(SSS.Server.Logic)
-- then compare Format / Rng / BeamSim results with the embedded golden values into out.golden
out.hasServerMain = SSS.Server:FindFirstChild("Main") ~= nil
out.hasClientMain = game.StarterPlayer.StarterPlayerScripts.Client:FindFirstChild("Main") ~= nil
print(if #out.failed == 0 then "SMOKE-1 OK" else "SMOKE-1 FAIL")
return out
```
Only the pure folders are swept: `Shared/Util`, `Shared/Config`, `Shared/Logic` and `Server/Logic`, 23 files in the repository today. Two of them, `Goals` and `Stars`, are skeletons. They load under Lune because they only throw when a function is called, so I expect them to load in Roblox too (inference). The glue modules (`Net`, `World`, `Services`) are left for SMOKE-2, because requiring them may touch Roblox services at load time.

**Driver steps.**
1. `PATCH https://apis.roblox.com/assets/v1/assets/{placeId}` with `request={"assetId":{placeId},"assetType":"Place","published":true}` and `fileContent=@build/game.rbxl;type=application/octet-stream`.
2. Poll `GET /assets/v1/operations/{operationId}` until `done`. Take `response.revisionId` as N.
3. `POST /cloud/v2/universes/{u}/places/{p}/versions/{N}/luau-execution-session-tasks` with `{"script": <file contents>, "timeout": "60s"}`.
4. Poll `GET /cloud/v2/{task.path}` until the state is terminal.
5. `GET /cloud/v2/{task.path}/logs?view=STRUCTURED`.

**What counts as a pass.**
- The publish operation returns `done: true`, `isPublished: true` and a `revisionId`.
- The task `state` is `COMPLETE`.
- `output.results[1]` shows `failed` empty, `loaded` equal to 23, every golden comparison true, `hasServerMain` and `hasClientMain` true, `streaming` false, `isServer` true, `isStudio` false.
- The log contains the line `SMOKE-1 OK`.
- Also recorded: `placeVersion` (expected to equal N; inference) and `isRunning` (expected false, per the `RunService` reference).

**What a failure means.**
- A publish error: the Rojo place is not accepted as built.
- `FAILED` with `SCRIPT_ERROR`, or entries in `failed`: most likely the relative string requires do not resolve in Roblox the way they do under Lune. This is the single biggest unproven assumption in the architecture, and this test settles it in one run.
- A golden mismatch: a difference in numbers or strings between Lune and Roblox.

### SMOKE-2: world generation
Route A. SMOKE-2 builds the one Stage 0 starter yard with `YardBlueprint` and `BlueprintBuilder` inside the task and returns its part counts and bounds. It does not call `WorldService` (D54 item 13).

The reason: `WorldService` and `WorldGen` are still skeletons that throw "not implemented" ([[Systems Map]]). The runbook's version of this test requires `ServerScriptService.Server.Services.WorldService`, calls `init()`, and returns the counts and bounding boxes of the generated plots. That version cannot pass today. It follows when the ring of plots is built in Stage 2.

The task script is `tools/cloud/tasks/smoke2.luau`. A run in this form is recorded in [[Verified in Engine]].

### SMOKE-3: a DataStore round trip
Route A. Set, get and remove one throwaway key in a data store of the DEV experience.

### SMOKE-4: first proof on a client
Route C1. The owner opens the private place on a phone for one minute, and I pull that session's client and server logs.

### The in-engine spec run
Route A. This is how "the in-engine spec run matches the Lune run" is checked (D54 item 12).

- A second Rojo project file, `specs.project.json`, builds a test-only place that mirrors the repository layout: `src` and `tests` side by side. The existing spec files' relative requires then resolve unchanged, so the files that run in Roblox are the same files that run under Lune.
- A runner task executes every spec that does not depend on Lune-only libraries and returns pass and fail counts per spec.
- Specs that need Lune are listed as skipped, not failed. The pacing spec is one: it drives the economy bot.
- A pass means the same pass count as the Lune run for every spec that ran in both, and no failures.

The project file, the runner task (`tools/cloud/tasks/run_specs.luau`) and the driver (`tools/cloud/specs.sh`) are written. The run has not been made against Roblox yet, so one assumption is still untested: that relative requires resolve between `src` and `tests` in the test place the way they do on disk.

### How the smoke tests meet the Stage 0 gate
| Gate item | What answers it |
|---|---|
| The place loads with no errors in the Output or log | SMOKE-1 and SMOKE-2 for the server side. A real boot with a client is first seen in SMOKE-4 (logs) or in a Route B playtest. |
| The yard is visible (a screenshot or the owner's eyes) | SMOKE-4 (the owner's eyes and a phone screenshot) or a Route B `screen_capture`. Route A cannot show this. |
| The in-engine spec run matches the Lune run | The in-engine spec run above (D54 item 12): a test-only place built from a second Rojo project file, a runner task that returns pass and fail counts per spec, and the Lune-only specs listed as skipped. Not run yet. SMOKE-1 compares a few golden values only. |

The boot scripts are staged (D54 item 14): `Main.server` and `Main.client` start only what the current stage has implemented, listed explicitly in the file. The full boot order stays documented in [[First Playable Contract]] for Stage 2.

## Open questions that only trying will answer
- **Relative string requires.** Do `require("./Sibling")` and `require("../Util/Rng")` resolve between ModuleScripts in the real engine as they do under Lune? My copy of the documentation only mentions "absolute require-by-string semantics" on the command-line page and has no reference page for `require`. SMOKE-1 answers it.
- **Luau execution, version targeting.** Which version does the unversioned endpoint (`/places/{place_id}/luau-execution-session-tasks`) run? Can a version that was saved but not published be targeted? The spec says only "a specific version of a place".
- **Luau execution, runtime.** Do `task.wait`, `task.spawn` and `RunService.Heartbeat` advance when `IsRunning` is false and physics does not run? Does a `Players` service with no players exist? Is `HttpService` usable? Is 5 minutes a hard ceiling for `timeout`? The state list has `CANCELLED` but the spec has no cancel endpoint.
- **Luau execution and DataStores.** The spec says tasks can call DataStore APIs. It does not say whether any experience setting must be on, or whether request budgets match a live server.
- **API key form.** The exact names of the API systems for Luau execution and for universe "publish" in the Creator Dashboard. Whether a prefill link accepts `universe.place.luau-execution-session`, `universe-places` and `universe` with `publish` as scope types. The documentation says invalid ones are "skipped and listed".
- **Play-session scope.** One guide says to grant "QueryPlaySessions on universe-session-metadata-service"; the spec lists `universe:read`. Which one the key form shows must be tried.
- **Create-experience endpoint** (`POST /universes/v1/universes/create`, EXPERIMENTAL). What `templatePlaceId` must be, what `isPublish` does, whether the result is private, and whether a key restricted to specific experiences can call it. It may need "Restrict by Experience" off, which would widen the key to all the owner's games.
- **A Rojo-built place uploaded over a Baseplate place.** The Rojo tree has only Workspace, ReplicatedStorage, ServerScriptService and StarterPlayer, with no SpawnLocation and no Lighting settings. Does Roblox accept it, and where does the character spawn?
- **Private play on a phone.** How does the owner find a never-played private experience in the app? The documentation gives "Copy URL" on the Creator Dashboard. Does a private experience need any age check or questionnaire before the owner alone can play it?
- **Session and log endpoints** (BETA and EXPERIMENTAL). How long after play do sessions and logs appear, how long are they kept, and are they recorded for a private experience with a single player?
- **Studio MCP input.** Does `user_mouse_input` register as touch when Device Simulator is set to a phone? No touch or multi-touch tool is documented. Does `screen_capture` include ScreenGui UI or only the 3D view?
- **Studio MCP reach.** The documentation describes only a local client on the same machine as Studio. Whether a cloud Claude session attached to the owner's computer can use it is not covered.
- **Studio MCP publishing.** Can the Studio token publish a place? The permissions table lists `universe-places:write` but not `universe:publish`, and warns that some endpoints reject the token.
- **Studio command line.** Does RunScript need a signed-in session for a local file, can the script yield or start a playtest, what exit code does it return, and does `--outputFile` include warnings and errors?
- **Script Sync.** Its reference page is missing from my copy of the documentation, so whether it can map this repository's layout is unknown.
- **Rojo versions.** The project uses 7.7.0 and the documentation's examples pin 7.7.1. Does the Studio plugin connect cleanly to a 7.7.0 server? The documentation recommends a `rokit.toml` so every machine uses the same version; the project has none yet.
- **Test purchases.** Nothing I read says whether buying a game pass or developer product inside a private experience spends real Robux, or how to test the receipt flow safely. D34 requires every launch item to be bought once on a test account, so this must be answered before Stage 2.
- **Device and avatar settings by API.** Device flags can be set with the key. The avatar type probably cannot (see above).

## How a chunk gets verified (D46)
One chunk per session. A chunk is small, about one system, and small enough to run in the engine the same day.

1. **Plan.** I write down what the chunk builds, what it assumes about the Roblox API, and a pass/fail check.
2. **Code.** All world content comes from code in Git.
3. **`tools/verify.sh`.** Format, strict types, the Lune specs, the place build. This is the guard, not the finish line ([[Testing Without Studio]]).
4. **Engine run.** By the cheapest route that can prove the check:
   - rules, module loading, world generation, saving: Route A;
   - anything on screen or under a finger: Route B for an agent's eyes, Route C1 for a real phone;
   - a build goes to the owner's phone only after a Route A task has passed on that same version.
5. **Commit.** For Route B the code has to travel to the owner's computer by Git, so it is pushed to the work branch before the engine run. The chunk counts as done only after the run passes; the commit is then tagged or noted in [[Verified in Engine]] (D54 item 15).
6. **Record.** One line per behaviour that actually ran goes into [[Verified in Engine]]: date, route, place version, what was checked, result. A failed run is recorded too.
7. **Tell the owner.** Each chunk ends with a short note in plain language: what it does, what to look for, and what could not be verified.

Studio and MCP are used to run, observe and screenshot. They are never used to hand-edit the place.

## Sources
- Roblox's documentation, local copy (commit of 2026-12-12): the Open Cloud spec (`reference/cloud/openapi.json`), `cloud/guides/usage-place-publishing.md`, `cloud/auth/api-keys.md`, `cloud/reference/rate-limits.md`, `cloud/guides/play-sessions.md`, `cloud/guides/error-reporting/index.md`, `cloud/guides/analytics/index.md`, `projects/file-based-workflows.md`, `projects/update-games.md`, `studio/mcp.md`, `studio/mcp-open-cloud.md`, `studio/cli.md`, `studio/testing-modes.md`, `studio/device-simulator.md`, `ai/coding-harness.md`, `production/publishing/publish-games-and-places.md`, and the engine reference for `RunService`, `StudioTestService` and `StudioDeviceSimulatorService`.
- The same guidance as published: [Build with a coding harness](https://create.roblox.com/docs/ai/coding-harness), [Device Simulator](https://create.roblox.com/docs/studio/device-simulator), [How to start coding with AI on Roblox (MCP) (Roblox Creators, 2026-06-11)](https://www.youtube.com/watch?v=v8r1d80DxOY), [Assistant, MCP server, and more: Roblox staff Q&A (2026-03-31 webinar)](https://www.youtube.com/watch?v=4jd-Yo-hFow). All four are in [[Research Sources (Dec 2026)]].
- Why this replaced the old approach: [[Game-Building Research (Dec 2026)]], [[Plan Critiques (Dec 2026)]], [[Replan (Dec 2026)]].
