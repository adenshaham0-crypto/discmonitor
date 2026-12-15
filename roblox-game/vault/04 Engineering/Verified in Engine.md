---
tags: [glowyard, engineering, testing, log]
status: living
updated: 2026-12-15
---
# Verified in Engine

The list of things that have actually run inside real Roblox. D46 in [[Decisions]] asks for this note so that plans are never mistaken for facts.

## The rule
- One line per behaviour that has run in real Roblox: the date, the route, the place version, what was checked, and the result.
- A line is written only after the run. Passing `tools/verify.sh`, a Lune spec, a simulation or a PNG preview does not earn a line here ([[Testing Without Studio]]).
- Failed runs are written down too, with what failed. A later pass gets its own line; the failed line stays.
- "Route" is one of the routes in [[Real Engine Testing]]: A (cloud task), C1 (owner's phone), B (Studio through MCP), C2 (Studio command line).
- "Place version" is the version number Roblox gave the published build, so a result can be tied to the exact code that ran. For a local file opened in Studio, the Git commit is written instead.
- Design notes say what is intended. This note says what happened. If the two disagree, this note is right about today.

## Log
| Date | Route | Place version | What was checked | Result |
|---|---|---|---|---|
| 2026-12-15 | A | 4 (owner's baseplate, not our build) | Access check, then a trivial Luau Execution task (`print`, return `game.PlaceVersion` and child count) | **PASS** after the owner fixed the key and re-allowed the host: universe GET 200 (`DEV - Glowyard`, `PRIVATE`, 13+), place GET 200. Task `COMPLETE` in about 1 s, result `{v=4, children=88}`, log line captured with `messageType OUTPUT`. So the Luau Execution permission works. The unversioned endpoint ran version 4. |
| 2026-12-15 | A | 5 | Publish `build/game.rbxl` (118,054 bytes) with `published:true`, then poll the operation | **PASS** after the owner added `universe:publish` and closed Studio. Operation `done`, `revisionId` 5, `isPublished` true, moderation Approved. A Rojo-built place is accepted over the baseplate. |
| 2026-12-15 (later) | A | 6 | Publish the post-review build (118,690 bytes, sha256 ba0d7774...) | **PASS on the older route only.** The Assets `PATCH` got 403 `PERMISSION_DENIED` (needs `universe:publish`); a saved, unpublished upload was accepted; `POST /universes/v1/.../versions?versionType=Published` (`--legacy`) published version 6. Recorded in `tools/cloud/live.json`. |
| 2026-12-15 (later) | A | 6 | SMOKE-1 and SMOKE-2 as Luau Execution tasks | **NOT RUN, HTTP 403** `Scope not authorized.` (needs `universe.place.luau-execution-session:write`). The key now in `ROBLOX_API_KEY` reads the experience and can publish by the older route, but cannot publish by the Assets route or create tasks, both of which worked on version 5. Owner asked to check the key's permissions. |
| 2026-12-15 | A | 5 | SMOKE-1 (`tools/cloud/task.sh tools/cloud/tasks/smoke1.luau 5`): require every pure module, compare probe values with Lune | **PASS.** 25 of 25 modules loaded, none failed, none missing; probe values within 0.000001 of Lune (Format, Rng, beam, costs). **Relative string requires (`require("./X")`, `require("../Util/Rng")`) resolve between ModuleScripts in the real engine.** Environment: `isServer` true, `isClient` false, `isStudio` false, `isRunning` false, `placeVersion` 5, streaming off, `Players` service exists with 0 players, `HttpService:JSONEncode` works, `Server/Main` is a Script and `Client/Main` a LocalScript. |
| 2026-12-15 | A | 5 | SMOKE-2: build the Stage 0 starter yard inside a task (called twice) | **PASS.** `SMOKE-2 OK`: 45 parts (39 base, 4 pieces, 1 beam, 1 spawn), 25 tiles, layout `c1@3,5`, no unanchored parts, no problems. Created `Workspace.Glowyard.Plots.Plot1` with Base and Beam models. The second call built nothing. Same as Lune. |
| 2026-12-15 | C1 | 5 | SMOKE-4: owner opens the private place on an iPhone 16 in the Roblox app and presses Play | **PASS, as expected.** The owner reported the world looks exactly as predicted: a character spawns on a plain world, the small lit starter yard is visible with its beam. First time any client ran this game. Nothing was tapped (no input exists yet). Only a verbal report: no screenshot, no frame-rate or memory numbers yet. |
| 2026-12-15 | A | none | Publish `build/game.rbxl` (118,054 bytes): `PATCH /assets/v1/assets/{placeId}` with `published:true` | **FAILED, HTTP 403** `PERMISSION_DENIED`: "Publishing place 92833530086514 requires the universe:publish scope for experience 10788007621". The key lacks `universe:publish`. |
| 2026-12-15 | A | none | Save without publishing: same Assets call with `published:false`, and `POST /universes/v1/{u}/places/{p}/versions?versionType=Saved` | **FAILED.** Both accepted the key but the save failed with "Server is busy and unable to process your upload request"; the Assets operation gives reason `PlaceOngoingTeamCreateSession`. The place is open in a Team Create session (Studio open on it, probably). Three retries over 90 s on the legacy route gave the same answer. |
| 2026-12-15 | A | none (no publish happened) | Access check: GET universe 10788007621 and place 92833530086514 with header `x-api-key` from the environment variable | **FAILED, HTTP 403** `{"errors":[{"code":0,"message":"Invalid authentication data provided"}]}` on both. Roblox's own gateway answered (header `Server: public-gateway`), so the network is open. A request with no key got 401 "Invalid Token Scheme"; a made-up key got the same 403 as the real one. The publish `PATCH /assets/v1/assets/{placeId}` got the same 403. Nothing reached the experience. |

As of 2026-12-15 the pure modules, the starter yard build and the real boot of `Main.server` have run in real Roblox (place version 5), and the owner has seen the yard and beam on an iPhone 16 (Stage 0 gate, see [[Roadmap]]). Still unverified: touch input, the Yard View camera, any UI, frame rate and memory on the phone, DataStores (SMOKE-3), the in-engine spec run, and multiple players. The failed lines above stay as history: they were the key, permission and Team Create problems that were fixed on the same day.

**Since version 5 nothing has run in Roblox.** The files have changed after it: the D28 refit of the prices in `Balance`, the tunnel price put back to 360K, the pivot added to the client boot line, and review fixes to the cloud scripts plus a new `tools/cloud/session.sh`. None of that has run there, so the build in the repository today (118,690 bytes) is not what version 5 holds (118,054 bytes). Neither `BOOT-OK` line has been read from a real session's log; the SMOKE-4 line above rests on the owner's words. The record of version 5 in `tools/cloud/live.json` was rebuilt afterwards from commit 71da360 (same size as the upload), not written by the publish itself.
