---
tags: [glowyard, engineering, testing]
status: living
---
# Testing Without Studio

This project is built in an environment with no Roblox Studio. That shapes the whole architecture ([[Architecture]]): rules live in pure modules so they can be proven here, and the Roblox-facing code is kept thin.

## What can be proven here
| Check | Tool | What it catches |
|---|---|---|
| Formatting | `stylua` | style drift |
| Strict type-check against the real Roblox API | `luau-lsp analyze` with generated API definitions and the Rojo sourcemap | misspelled members, wrong argument types, bad instance paths |
| Unit tests of pure modules | `lune run tests/run.luau` | wrong rules, wrong math, edge cases |
| Place build | `rojo build` | broken project structure |
| World preview | `lune run tools/preview.luau <scene> <out.png>` | wrong layout, scale, palette |

All of the above except the preview run from `tools/verify.sh`.

## What cannot be proven here
- Anything about feel: camera, touch, timing, how it looks under Roblox lighting.
- Real DataStore, purchase and policy behaviour on live servers.
- Performance on phones.

Those need a person with Studio and, later, a private test server. See [[Publishing Checklist]].

## Planned: headless runtime
Lune ships real Roblox instance and datatype implementations (assigning an unknown property or a wrong type raises, as in Roblox) but no events, services or scheduler. `tools/harness/` is meant to add those: a virtual-time scheduler, mocked services (DataStores that survive a simulated restart, a marketplace that redelivers unacknowledged receipts, remotes that copy arguments like the network does), and separate server and client contexts. With it the actual `Main.server` and `Main.client` could be booted and driven by scripted scenarios. It is partly written and does not run yet ([[Systems Map]]).

## Planned: solver and economy bot
- **Layout solver:** search for the best layout of a yard using `BeamSim` as the score, to confirm no single pattern dominates ([[Beam Rules]]).
- **Economy bot:** a greedy player that buys the best-value upgrade each step on the pure economy, with assertions on the pacing targets in [[Economy and Balance]], so a tuning change that breaks pacing fails a test.
