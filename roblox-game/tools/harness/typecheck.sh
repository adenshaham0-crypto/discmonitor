#!/usr/bin/env bash
# Strict type-check of the headless runtime and its scenarios (Lune code, so no Roblox definitions), plus the
# fixture game (Roblox code, checked against the Roblox API definitions like src/).
#
# The runtime is checked with the classic Luau solver. It is reflective code that passes `any` values around by
# design, and the new solver shipped with luau-lsp 1.71 mis-refines `any` (`if f then f() end` is reported as
# "cannot call a value of type ~(false?)"), which would bury real findings under false positives.
# Usage: tools/harness/typecheck.sh
set -euo pipefail
cd "$(dirname "$0")/../.."

LUNE_VERSION="$(lune --version | awk '{print $2}')"
if [ ! -d "$HOME/.lune/.typedefs/$LUNE_VERSION" ]; then
	# `lune setup` writes the @lune/* type definitions to ~/.lune and a .luaurc to the current directory.
	scratch="$(mktemp -d)"
	(cd "$scratch" && lune setup >/dev/null)
	rm -rf "$scratch"
fi

DEFS="${ROBLOX_DEFS:-tools/.cache/globalTypes.d.luau}"
LOG="$(mktemp)"
trap 'rm -f "$LOG" "$LOG.map"' EXIT

echo "== harness runtime + scenarios (strict, classic solver)"
luau-lsp analyze --platform=standard --flag:LuauSolverV2=false \
	--ignore="tools/harness/fixtures/**" \
	tools/harness tests/integration 2>&1 | grep -v -E '^\[(INFO|WARN)\]' | tee "$LOG" || true
if [ -s "$LOG" ]; then
	echo "typecheck FAILED"
	exit 1
fi

echo "== fixture game (strict, Roblox API definitions)"
for project in tools/harness/fixtures/*/default.project.json; do
	root="$(dirname "$project")"
	rojo sourcemap "$project" -o "$LOG.map" >/dev/null
	luau-lsp analyze --definitions="@roblox=$DEFS" --sourcemap="$LOG.map" --base-luaurc=.luaurc "$root/src" 2>&1 \
		| grep -v -E '^\[(INFO|WARN)\]' | tee "$LOG" || true
	if [ -s "$LOG" ]; then
		echo "typecheck FAILED"
		exit 1
	fi
done

echo "TYPECHECK PASSED"
