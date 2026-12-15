#!/usr/bin/env bash
# One command that proves the project is healthy without Roblox Studio:
#   format check -> sourcemap -> strict type-check against the Roblox API -> unit tests -> place build
#   -> the engine-test tools still build (tools/cloud)
# Usage: tools/verify.sh            (everything)
#        tools/verify.sh --fix      (auto-format first)
set -euo pipefail
cd "$(dirname "$0")/.."

DEFS="${ROBLOX_DEFS:-tools/.cache/globalTypes.d.luau}"
if [ ! -f "$DEFS" ]; then
	mkdir -p "$(dirname "$DEFS")"
	curl -fsSL -o "$DEFS" https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau
fi

if [ "${1:-}" = "--fix" ]; then
	stylua src tests tools
fi

# Private files for the type-check output: other agents may run this script at the same time.
ANALYZE_LOG="$(mktemp "${TMPDIR:-/tmp}/roblox-game-analyze.XXXXXX")"
ANALYZE_CLOUD_LOG="$(mktemp "${TMPDIR:-/tmp}/roblox-game-analyze-cloud.XXXXXX")"
trap 'rm -f "$ANALYZE_LOG" "$ANALYZE_CLOUD_LOG"' EXIT

echo "== format"
stylua --check src tests tools

echo "== sourcemap"
rojo sourcemap default.project.json -o sourcemap.json >/dev/null

echo "== typecheck (strict, Roblox API definitions)"
luau-lsp analyze --definitions="@roblox=$DEFS" --sourcemap=sourcemap.json --base-luaurc=.luaurc src 2>&1 \
	| grep -v -E '^\[(INFO|WARN)\]' | tee "$ANALYZE_LOG" || true
if [ -s "$ANALYZE_LOG" ]; then
	echo "typecheck FAILED"
	exit 1
fi

echo "== unit tests (Lune)"
lune run tests/run.luau

echo "== build place file"
mkdir -p build
rojo build default.project.json -o build/game.rbxl >/dev/null
ls -la build/game.rbxl

# The engine-test tools under tools/cloud are never shipped, but they must not rot: the spec place has to
# build, and the task scripts have to type-check, bundle, compile and pass their stand-in run.
# This talks to nothing. tools/cloud/README.md says what it does and does not prove.
echo "== cloud tools (spec place, task scripts)"
rojo build specs.project.json -o build/specs.rbxl >/dev/null
ls -la build/specs.rbxl
for script in tools/cloud/*.sh; do
	bash -n "$script"
done
luau-lsp analyze --definitions="@roblox=$DEFS" --base-luaurc=.luaurc tools/cloud/tasks 2>&1 \
	| grep -v -E '^\[(INFO|WARN)\]' | tee "$ANALYZE_CLOUD_LOG" || true
if [ -s "$ANALYZE_CLOUD_LOG" ]; then
	echo "typecheck of tools/cloud/tasks FAILED"
	exit 1
fi
lune run tools/cloud/selftest.luau

echo "ALL CHECKS PASSED"
