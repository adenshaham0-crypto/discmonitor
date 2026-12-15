# tools/cloud: publish the place and run code inside real Roblox

These are the tools for Route A in the vault note "Real Engine Testing": I upload the place file that Rojo builds to the private DEV experience through Roblox's Open Cloud, ask Roblox to run a Luau script inside that exact version, and read the answer back. Nothing in this folder is part of the game. It is never shipped.

**Status on 2026-12-15: none of this has run against Roblox.** I wrote it without access to Roblox. What I could check, I checked on the build machine, and the last section lists what that does and does not cover. A different session tried a first access check the same day and Roblox refused the key (HTTP 403, recorded in the vault note "Verified in Engine"). That is why there is a script whose only job is to find out how the key is being refused.

## What the owner provides, once

| What | Secret? | Where it goes |
|---|---|---|
| Universe ID of "DEV - Glowyard" | no | `tools/cloud/dev.env`, line `ROBLOX_UNIVERSE_ID=` |
| Place ID of its start place | no | `tools/cloud/dev.env`, line `ROBLOX_PLACE_ID=` |
| The API key | **yes** | Only the secure form (host `apis.roblox.com`, header `x-api-key`). Never a file, never chat |
| Optional: Place ID of a second place for the spec run | no | `tools/cloud/dev.env`, line `ROBLOX_SPECS_PLACE_ID=` |

Where to find the two numbers is written as comments in `dev.env`. The steps for the owner are O3 and O4 in the vault note "Owner Track".

The key needs these permissions, granted for the DEV experience only: `universe:publish` (publish a place), `universe-places:write` (save a version without publishing), `universe.place.luau-execution-session:write` and `:read` (run a script and read its result). It must be a key of the owner's own account, not of a group: Roblox's guide says a group key cannot be given the publish permission.

## How the key reaches Roblox

The key is never written to disk by these scripts and never printed.

- **Normal case, in this build environment:** the owner pastes the key into the secure form. The network proxy then adds the `x-api-key` header to every request to `apis.roblox.com`. The scripts send the placeholder text `PLACEHOLDER_THE_NETWORK_PROXY_ADDS_THE_KEY` in that header, and the proxy replaces it. I never see the key.
- **Other case:** if the variable `ROBLOX_API_KEY` is set in the environment, the scripts send its value instead of the placeholder. The value is handed to curl through a pipe, so it is not on a command line either. A dry run shows it as `********`.
- The scripts stop if they find a key in `dev.env`.
- The scripts do not follow redirects, so the key header cannot be carried to another address.

### If Roblox refuses the key

Run `tools/cloud/check_access.sh --diagnose`. It sends one harmless read three ways (no key header, the placeholder, and `ROBLOX_API_KEY` if it is set) and prints Roblox's status and message for each, then says what that pattern means. What was seen on 2026-12-15 from another session: no header gave 401 "Invalid Token Scheme"; a real key and a made-up key both gave 403 "Invalid authentication data provided". So Roblox answers 403 for a key it does not accept, not only for a missing permission. The likely causes are listed by the script. The ones only the owner can check: the key is disabled or expired (an unused key expires after 60 days), "Restrict IP addresses" is on, or the secure form was saved under a header other than `x-api-key`.

## The first real run, in order

Run from `/home/user/discmonitor/roblox-game`. Each step stops with a clear sentence if it fails. Adding `--dry-run` to any of them prints the exact requests and sends nothing.

```
# 0. Once: put the two ids into tools/cloud/dev.env.

# 1. Is the key accepted, and do the ids point at the DEV experience? Changes nothing on Roblox.
tools/cloud/check_access.sh

# 2. Verify, build, publish build/game.rbxl, wait. Prints the new version number.
N=$(tools/cloud/publish.sh)

# 3. SMOKE-1: the pure modules load in Roblox and compute what Lune computes.
tools/cloud/task.sh tools/cloud/tasks/smoke1.luau "$N"

# 4. SMOKE-2: the Stage 0 yard is built, and only once.
tools/cloud/task.sh tools/cloud/tasks/smoke2.luau "$N"

# 5. The spec run. Does not change the published game (see "The spec run" below).
tools/cloud/specs.sh
```

After step 4 passes, version N is the one for the owner's phone test (SMOKE-4 in the Yard Toy Contract). Restarting the servers and reading the phone session's logs are not in this folder yet.

Later, not part of Stage 0: `tools/cloud/task.sh tools/cloud/tasks/smoke3.luau "$N"` for a DataStore round trip.

## What each file is

| File | What it does |
|---|---|
| `dev.env` | The two ids (three with the optional one). Not secret. Empty until the owner sends them |
| `lib.sh` | Shared by the scripts: reads the ids, builds the key header, sends one request with curl, waits out HTTP 429, prints the request in a dry run |
| `check_access.sh` | Two read-only calls: is the key accepted, are the ids right. `--diagnose` for a refused key |
| `publish.sh` | Runs `tools/verify.sh`, uploads `build/game.rbxl`, waits for Roblox to process it, prints the version number. `--saved` saves without publishing. `--legacy` uses the older endpoint if the first is refused |
| `task.sh <script.luau> [version]` | Bundles the script, creates a Luau Execution task on that version, waits, prints the returned table (stdout, JSON) and the log lines (stderr), then has `compare.luau` judge the result |
| `specs.sh` | Uploads the spec place, runs every spec in it, compares with Lune, puts the game build back |
| `tasks/kit.luau` | The code both sides share: the probe that computes the golden values, the comparison, and the pass rules. It runs under Lune and is pasted into every task |
| `tasks/smoke1.luau` | SMOKE-1. Requires the 25 pure modules by instance path, runs the probe, reports the environment |
| `tasks/smoke2.luau` | SMOKE-2. Calls `ToyWorld.buildStage0()` twice, returns the facts, the instances by class, the top of the tree, the Lighting values |
| `tasks/smoke3.luau` | SMOKE-3. One DataStore key set, read, removed and read again in a throwaway store. Belongs to chunk 6 |
| `tasks/run_specs.luau` | Runs the spec modules of the spec place with TestKit and returns counts and failure messages per spec |
| `make_golden.luau` | Lune. Computes every expected value from the real modules and writes `build/cloud/golden.json` |
| `bundle.luau` | Lune. Pastes the kit and the expected values into a task script, and checks that the result compiles |
| `compare.luau` | Lune. Applies the pass rules on the build machine to what Roblox returned |
| `selftest.luau` | Lune. Runs the task scripts against the built place file with stand-ins. `tools/verify.sh` runs it. Not an engine run |
| `mock_cloud.luau`, `mocktest.sh` | A stand-in for the Open Cloud calls that listens on this machine only, and a test that drives the shell scripts against it. Run `tools/cloud/mocktest.sh` after changing a `.sh` file. Not Roblox |

The spec place is described by `specs.project.json` in the repository root and built to `build/specs.rbxl`.

## Settings

| Variable | Meaning |
|---|---|
| `ROBLOX_UNIVERSE_ID`, `ROBLOX_PLACE_ID` | The DEV experience and its start place. From `dev.env`, or from the environment, which wins |
| `ROBLOX_SPECS_PLACE_ID` | Optional second place for the spec run |
| `ROBLOX_API_KEY` | Optional. Only when the proxy does not add the key. Never in a file |
| `ROBLOX_ENV_FILE` | Another file to read the ids from instead of `dev.env` |
| `ROBLOX_API_BASE` | Only `http://127.0.0.1:<port>` is accepted. Points the scripts at `mock_cloud.luau`. The real key is never sent there, and results go to `build/cloud/mock/` |
| `CLOUD_MAX_RETRIES` | Tries per request for 429 and 503 (default 6) |

Exit codes of every script: 0 passed. 1 Roblox ran it and the answer is no (rejected file, FAILED task, a result that is not ok, a difference from Lune). 2 something is missing here (an id, a file, a failed verify). 3 gave up waiting. 4 the request was refused or could not be sent.

Everything a run produces is under `build/cloud/`, which Git ignores: `golden.json`, the bundled scripts, `<name>.v<version>.task.json` (the task as Roblox reported it), `<name>.v<version>.logs.json`, `last-upload.json`, and `live.json` (the last game build published from here, which `task.sh` uses when no version is given).

## How a check is judged

1. `make_golden.luau` computes the expected values under Lune from the files as they are now. Nothing is typed in: the probe values come from the real modules, the list of modules and the spec list come from the trees Rojo builds, the Stage 0 facts come from the same blueprint calls `ToyWorld` makes, the Lighting values come from `default.project.json`.
2. `bundle.luau` pastes those values and `tasks/kit.luau` into the task script. A task can only require what is inside the place, so everything else has to travel with it.
3. Inside Roblox the task gathers facts, applies the pass rules, prints one line (`SMOKE-1 OK ...` or `SMOKE-1 FAIL ...` followed by the reasons) and returns one table with `ok` and `problems`.
4. Back here, `compare.luau` applies the same rules to the returned facts. So the verdict does not rest on the line the engine printed.

`task.sh` warns if the source files have changed since the version was published, because then a difference could be an edit and not Roblox.

**What a task is, and what the scripts avoid.** A task is not a running game: no Script has run, there is no player, and `RunService:IsRunning()` is false. Nobody has confirmed that a waiting call is ever resumed there. So SMOKE-1, SMOKE-2 and the spec run do not wait for anything: no `task.wait`, no `WaitForChild`, no DataStore call. SMOKE-3 has to wait, because DataStore calls do. Its guard is the task's own time limit (90 seconds, the `--@timeout` line in the script): if a call never comes back, Roblox ends the task and the log shows the last step reached.

## The spec run

`specs.project.json` builds a place that holds a folder `ReplicatedStorage.Repo` with `src` and `tests` side by side, laid out as on disk:

```
ReplicatedStorage.Repo
├── src
│   ├── shared        (src/shared)
│   └── server
│       └── Logic     (src/server/Logic)
└── tests
    ├── lib           (tests/lib)
    └── specs         (tests/specs; Rng.spec.luau becomes a ModuleScript named "Rng.spec")
```

A spec's `require("../../src/shared/Util/Rng")` and `require("../lib/TestKit")` are meant to resolve there exactly as they do on disk.

**Skipped specs.** `make_golden.luau` reads each spec and everything it requires. A spec that needs something that is not in the spec place is skipped with the reason, and is never loaded. Today that is `Pacing` (requires `tools/lab/Bot`, which is deliberately not mirrored) and `Signal` (requires `@lune/fs`, which only exists under Lune). 20 specs run in the engine. The exact number of cases is computed at run time and printed by `make_golden.luau`, since other work keeps adding cases.

**Where the spec place is uploaded, and what it means for the phone.** `specs.sh` has three ways:

1. **Default: a saved, unpublished version of the DEV place.** The published version, which is what a phone gets, does not change. Afterwards the game build is saved again, so the newest saved version is the game. Not confirmed: whether Roblox lets a task run on a version that was saved but never published. If it does not, the script stops and says so, and nothing has changed for players.
2. **A second place** (set `ROBLOX_SPECS_PLACE_ID`). The DEV place is never touched. It costs the owner one step: in Studio, File > Publish to Roblox As, pick DEV - Glowyard, "Add as a new place". The same key covers it.
3. **`--publish-over-dev`.** The spec place is published over the DEV place for a few minutes, then the game is published again. Anyone opening the game in that window gets an empty place. The game comes back under a new version number, so SMOKE-1 and SMOKE-2 must be run again on that number before the phone test. Never while someone is testing.

In ways 1 and 3 the game build is put back even when the run fails. If putting it back fails too, the script prints a boxed warning with the one command that fixes it.

## Do Lune and Roblox agree on relative requires?

I could not confirm it. The local copy of Roblox's documentation (commit of 2026-12-12) has no reference page for `require`, and the only mention of string requires is one line in the Studio command line page. So this is the first thing SMOKE-1 answers, and the spec run answers it a second time for `../../` paths.

What I can say for certain is the Lune side: under Lune, `./X` is a file next to the requiring file and `../X` is one folder up, and all specs pass that way. What I expect of Roblox, from memory and not from the documentation I have: `./X` is a sibling of the requiring script, `../X` a child of the folder above, and `@self` is the script itself. If that is right, the two agree for this repository, because it has no `init.luau` files. An `init.luau` is where they could differ (Rojo turns it into the folder itself, and `./` then means something different), so none should be added before this is settled.

If the requires do not resolve, SMOKE-1 lists every module under `failed` with the engine's own error message, and every spec reports "failed to load spec".

## Differences from the Yard Toy Contract, section 3

The contract was written the same day by the architect and names files slightly differently. Same jobs, different names:

| Contract | Here |
|---|---|
| `run_task.sh <place> <task> [--saved]` | `publish.sh` and `task.sh`, with `specs.sh` for the spec run |
| `probe.luau` | `Kit.probe` in `tasks/kit.luau` |
| `golden.luau` | `make_golden.luau` |
| `smoke1.task.luau`, `smoke2.task.luau`, `specs.task.luau` | `tasks/smoke1.luau`, `tasks/smoke2.luau`, `tasks/run_specs.luau` |
| `tests.project.json` | `specs.project.json` (same tree) |
| `tests/lib/SpecRunner.luau`, used by the task | Not used. `run_specs.luau` carries the same loop and returns the same report shape, so it does not depend on a file that does not exist yet |
| "A task only returns facts" | A task returns the facts and also judges them itself, so its log line is meaningful. The build machine judges them again |

## What is and is not verified

Checked on the build machine:
- The shell scripts pass `bash -n` and ShellCheck 0.11.
- The task scripts pass the strict type check against Roblox's API definitions, bundle, and compile.
- `selftest.luau`: SMOKE-1, SMOKE-2 and the spec run execute under Lune against the place files Rojo built, report OK, and report FAIL when one expected value is changed. SMOKE-2 runs against a stand-in for `ToyWorld`, because the real one needs the engine.
- `mocktest.sh`: the shell scripts, driven against a stand-in on this machine, send the upload as the guide describes it, follow the polling, wait out a 429, read a two-page log, put the game back after a spec run, and exit with the documented codes on a rejected file, a refused key, a failed task and a task that never finishes.
- Every endpoint, field name, permission and limit was taken from Roblox's Open Cloud description and publishing guide. The operation names are quoted at the top of each script.

Not verified, because nothing has reached Roblox:
- That Roblox accepts the upload as these scripts send it, and that the answers look the way the description says.
- That the key is accepted, by either route.
- That a task receives the bundled script as written, and that `game.PlaceVersion` inside a task equals the version it was created on.
- That relative string requires resolve in Roblox as they do under Lune.
- That a task can run on a saved, unpublished version.
- That DataStore calls work and return inside a task (SMOKE-3), and whether any experience setting must be on for them.
- That the newest saved version is what Studio opens. That is from memory.
- `selftest.luau` and `mocktest.sh` are stand-ins I wrote. They prove the scripts are consistent with my reading of the documentation, not that the reading is right.
