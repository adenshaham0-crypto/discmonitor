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
| 2026-12-15 | A | 5 | SMOKE-1 (`tools/cloud/task.sh tools/cloud/tasks/smoke1.luau 5`): require every pure module, compare probe values with Lune | **PASS.** 25 of 25 modules loaded, none failed, none missing; probe values within 0.000001 of Lune (Format, Rng, beam, costs). **Relative string requires (`require("./X")`, `require("../Util/Rng")`) resolve between ModuleScripts in the real engine.** Environment: `isServer` true, `isClient` false, `isStudio` false, `isRunning` false, `placeVersion` 5, streaming off, `Players` service exists with 0 players, `HttpService:JSONEncode` works, `Server/Main` is a Script and `Client/Main` a LocalScript. |
| 2026-12-15 | A | 5 | SMOKE-2: build the Stage 0 starter yard inside a task (called twice) | **PASS.** `SMOKE-2 OK`: 45 parts (39 base, 4 pieces, 1 beam, 1 spawn), 25 tiles, layout `c1@3,5`, no unanchored parts, no problems. Created `Workspace.Glowyard.Plots.Plot1` with Base and Beam models. The second call built nothing. Same as Lune. |
| 2026-12-15 | A | none | Publish `build/game.rbxl` (118,054 bytes): `PATCH /assets/v1/assets/{placeId}` with `published:true` | **FAILED, HTTP 403** `PERMISSION_DENIED`: "Publishing place 92833530086514 requires the universe:publish scope for experience 10788007621". The key lacks `universe:publish`. |
| 2026-12-15 | A | none | Save without publishing: same Assets call with `published:false`, and `POST /universes/v1/{u}/places/{p}/versions?versionType=Saved` | **FAILED.** Both accepted the key but the save failed with "Server is busy and unable to process your upload request"; the Assets operation gives reason `PlaceOngoingTeamCreateSession`. The place is open in a Team Create session (Studio open on it, probably). Three retries over 90 s on the legacy route gave the same answer. |
| 2026-12-15 | A | none (no publish happened) | Access check: GET universe 10788007621 and place 92833530086514 with header `x-api-key` from the environment variable | **FAILED, HTTP 403** `{"errors":[{"code":0,"message":"Invalid authentication data provided"}]}` on both. Roblox's own gateway answered (header `Server: public-gateway`), so the network is open. A request with no key got 401 "Invalid Token Scheme"; a made-up key got the same 403 as the real one. The publish `PATCH /assets/v1/assets/{placeId}` got the same 403. Nothing reached the experience. |

As of 2026-12-15 the pure modules and the starter yard build have run in real Roblox (version 5, server side only). Still unverified: any client (LocalScript, UI, camera, touch, rendering), the real boot of `Main.server`/`Main.client`, DataStores (SMOKE-3), and the yard being visible on screen. The earlier failed lines stay as history. The one line above is a failed access check: the key in the environment is rejected. The key is 964 characters, valid base64, decoding to 722 mostly printable bytes, so it is not obviously truncated. Roblox gives no reason beyond "Invalid authentication data provided". Likely causes, not yet told apart: the key was revoked, expired or copied wrongly; it has an IP allow-list that excludes this build machine; or the environment's proxy replaces the `x-api-key` header with the saved (wrong-header) network secret for `apis.roblox.com`. SMOKE-1 in [[Real Engine Testing]] has not been sent. Because the key was never accepted, the publish, the Luau Execution permission and the relative-require question are all still untested.
