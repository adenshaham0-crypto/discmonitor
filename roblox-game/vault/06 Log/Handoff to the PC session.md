---
tags: [glowyard, log, handoff]
updated: 2026-12-17
---
# Handoff to the PC session

Written by the cloud session that built Stages 0 to 1-chunk-2. The owner started a Claude Code session on their own Windows PC so the game can be run and tested there (Roblox Studio, a simulated phone, Chrome) without asking the owner each time.

## Rule while both sessions are alive
- Branch: `claude/gifted-ride-i3jf6d` of `adenshaham0-crypto/discmonitor`. Never force-push. Pull before you start, merge (do not rebase) if a push is refused.
- **Chunk 3 is done and published as DEV version 11 (2026-12-16; Route A passes; the owner's phone check is pending).** The cloud session no longer edits code. ~~The cloud session is still building chunk 3~~ (Glow counter, buy a crystal, upgrade, first HUD). Until a commit titled "Yard Toy chunk 3: ..." (not "WIP") is on the branch, do not edit files under `roblox-game/src`, `roblox-game/tests` or `roblox-game/tools/cloud`. Setting up tools on the PC is fine.
- After that commit, the PC session takes over building. The cloud session stops editing code.

## Next build (D56, 2026-12-16)
The owner chose competitive Rounds with the yard as home. Build the **Round Toy**, chunks R0 to R3, in order, from [[Competitive Rounds Proposal]] section 11 and the **Round Toy Contract** (being written by the cloud session in `04 Engineering/Round Toy Contract.md`; wait for a commit titled "Vault: Round Toy Contract" before starting R0). Yard Toy chunks 4 and 5 are paused.
- **R0 was built by the PC session (2026-12-16).** Route A passes on version 14 (ROUND-0 plus the chunk 1-3 regressions) and the in-engine spec run passes (see [[Verified in Engine]], [[Build Log]]). Left: the owner's phone check of R0 (below in the Build Log entry). The R0 claim is released once the R0 commit is on the branch; **R1 is not claimed yet**: whichever session starts R1 first adds a claim line here and pushes it before touching `src`, `tests` or `tools`.
- **R1 was built by the PC session (2026-12-16)** and its claim is released with the R1 commit. Route A passes on version 17 (ROUND-1 plus the SMOKE-1, chunk 1-3 and ROUND-0 regressions) and the in-engine spec run passes (see [[Verified in Engine]], [[Build Log]]). Left: the owner's three-round phone check (in the Build Log R1 entry). **R2 is not claimed yet**: whichever session starts R2 first adds a claim line here and pushes it before touching `src`, `tests` or `tools`. Before R3 the owner adds data store permissions (read, list, create, update, delete) to the "DEV - Glowyard" API key.
- **The publish-ready pass is claimed by the PC session (2026-12-16)**: the owner played R1 and found it "way too barren ... nowhere near publish ready". The PC session is reworking the look, feel, onboarding and content toward a first public release (this includes R2 and R3 work as needed). Nobody else touches `src`, `tests` or `tools` until the PC session releases this claim here. The "DEV - Glowyard" key already has every data store permission (checked 2026-12-16), so the owner's R3 to-do is done.
- **Polish pass 1 is built and published as DEV version 20 (2026-12-17).** Route A passes (SMOKE-1, chunks 1-3, ROUND-0, ROUND-1, the in-engine spec run) and a Studio playtest of the same build passes; see [[Build Log]] and [[Verified in Engine]]. Left: the owner's pass-1 phone check (in the Build Log entry). **The publish-ready claim stays with the PC session:** saving, the board surface, teaching and round rewards come next, before any public release.
- **Pass 2 (D59) is being built by the PC session from 2026-12-17** on branch `claude/gifted-ride-i3jf6d`, from build/pass2/spec.md (snapshot: [[Pass 2 Spec]]). **The publish-ready claim stays with the PC session.** Until pass 2 lands, other sessions must not edit `src/`, `tools/` or the vault notes pass 2 amends ([[Decisions]], [[Round Toy Contract]], [[Yard Toy Contract]], [[First Playable Contract]], [[Owner Track]], [[Competitive Rounds Proposal]]).
- PC toolchain: Lune must be **0.10.4** (0.11 breaks `dryrun_chunk2`); the repo needs `core.autocrlf=false` on Windows. `tools/cloud/lib.sh` has Git Bash fixes (key header through stdin, `@file` paths through `cygpath -m`, `jq --binary`); they do nothing on Linux.

## What to set up on the PC first
1. Clone the repo, check out the branch, open `roblox-game/`.
2. Toolchain (pinned versions are in `roblox-game/rokit.toml` or `aftman.toml` if present, otherwise use current releases): Rojo 7.7, Lune, StyLua, luau-lsp. `tools/verify.sh` and everything in `tools/cloud/` are **bash** scripts: use Git Bash or WSL on Windows, with `jq` and `curl` installed.
3. Run `tools/verify.sh` from `roblox-game/`. It must end with `ALL CHECKS PASSED`.
4. Roblox Studio is installed. Turn on Studio's built-in MCP server (Studio: Assistant / MCP settings) and connect it to the Claude session, so the session can start a playtest, read the Output, run Luau in the running game and use the Device Simulator. Details in [[Real Engine Testing]] (Route B).
5. The Open Cloud key: the owner sets it as the environment variable `ROBLOX_API_KEY` on the PC (System settings, Environment Variables). It must never be pasted in chat, written to a file or committed. The scripts refuse to run if they find a key in `tools/cloud/dev.env`.
6. Close Studio's Team Create on the DEV place before publishing (an open session makes the upload fail with exit 5).

## Where things stand
- Plan and rules: [[Home]], [[Roadmap]], [[Yard Toy Contract]] (the build spec, chunk by chunk), [[Decisions]] (D1 to D55).
- Proven in real Roblox: [[Verified in Engine]]. DEV place version 10 holds chunk 2. Ids in `tools/cloud/dev.env` (not secret).
- Every chunk is done only when its Route A task passes (`tools/cloud/task.sh tools/cloud/tasks/chunkN.luau <version>`) **and** a route with a client passes: Studio playtest (Route B) or the owner's iPhone (C1). Chunks 2 and 6 need the real phone; for the others Route B is enough.
- Log lines a check reads must use `warn`, not `print`: Roblox keeps only Warning and Error lines in the server and client logs.
- Owner feedback still open: taps feel "not instant but not slow" (chunk 3 adds a `TAPMS` log line to measure it).

## Commands
```
cd roblox-game
tools/verify.sh
tools/cloud/check_access.sh
N=$(tools/cloud/publish.sh)          # add --legacy if the Assets route is refused
tools/cloud/task.sh tools/cloud/tasks/smoke1.luau "$N"
tools/cloud/task.sh tools/cloud/tasks/chunk1.luau "$N"
tools/cloud/task.sh tools/cloud/tasks/chunk2.luau "$N"
tools/cloud/specs.sh                 # the whole test suite inside Roblox
tools/cloud/session.sh restart
tools/cloud/session.sh logs "$N"     # after someone has played that version
```
