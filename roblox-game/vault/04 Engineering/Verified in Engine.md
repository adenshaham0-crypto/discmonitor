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
| | | | | |

Nothing has run in Roblox yet, as of 2026-12-15. No owner step has been done, so no route is open. The first line is expected to come from SMOKE-1 in [[Real Engine Testing]].
