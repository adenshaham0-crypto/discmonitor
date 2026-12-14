#!/usr/bin/env bash
# One command that proves the project is healthy without Roblox Studio:
#   format check -> sourcemap -> strict type-check against the Roblox API -> unit tests -> place build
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

echo "== format"
stylua --check src tests tools

echo "== sourcemap"
rojo sourcemap default.project.json -o sourcemap.json >/dev/null

echo "== typecheck (strict, Roblox API definitions)"
luau-lsp analyze --definitions="@roblox=$DEFS" --sourcemap=sourcemap.json --base-luaurc=.luaurc src 2>&1 \
	| grep -v -E '^\[(INFO|WARN)\]' | tee /tmp/roblox-game-analyze.log || true
if [ -s /tmp/roblox-game-analyze.log ]; then
	echo "typecheck FAILED"
	exit 1
fi

echo "== unit tests (Lune)"
lune run tests/run.luau

echo "== build place file"
mkdir -p build
rojo build default.project.json -o build/game.rbxl >/dev/null
ls -la build/game.rbxl

echo "ALL CHECKS PASSED"
