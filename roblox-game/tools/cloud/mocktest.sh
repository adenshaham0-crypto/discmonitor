#!/usr/bin/env bash
# Exercises publish.sh, task.sh, specs.sh and session.sh against tools/cloud/mock_cloud.luau, a stand-in that runs on
# this machine. Run it after changing any of the .sh files:   tools/cloud/mocktest.sh
#
# IT TALKS TO NOTHING BUT 127.0.0.1 AND PROVES NOTHING ABOUT ROBLOX. It proves that the scripts send what
# they claim to send, follow the polling loops, wait out a 429, page through a log, put the game build back
# after a spec run, and exit with the documented codes when things go wrong. Takes about two minutes.
# Everything it writes goes to build/cloud/mock/.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1

PORT="${MOCK_PORT:-18089}"
OUT="build/cloud/mock"
mkdir -p "$OUT"
export ROBLOX_API_BASE="http://127.0.0.1:$PORT"
export ROBLOX_UNIVERSE_ID=1111 ROBLOX_PLACE_ID=2222
export ROBLOX_SPECS_PLACE_ID=""
export ROBLOX_ENV_FILE="$OUT/no-such.env"
# A made-up value that must never show up in any output or file.
export ROBLOX_API_KEY="MOCKTEST-NOT-A-REAL-KEY-0123456789"

MOCK_PID=""
FAILURES=0

stop_mock() {
	if [ -n "$MOCK_PID" ]; then
		kill "$MOCK_PID" 2>/dev/null
		wait "$MOCK_PID" 2>/dev/null
		MOCK_PID=""
	fi
}
trap stop_mock EXIT

start_mock() {
	stop_mock
	lune run tools/cloud/mock_cloud.luau "$PORT" "$1" >"$OUT/mock.$1.log" 2>&1 &
	MOCK_PID=$!
	local tries=0
	until grep -q "listening" "$OUT/mock.$1.log" 2>/dev/null; do
		tries=$((tries + 1))
		if [ "$tries" -gt 100 ] || ! kill -0 "$MOCK_PID" 2>/dev/null; then
			echo "mocktest: the stand-in did not start (is port $PORT in use? set MOCK_PORT)"
			cat "$OUT/mock.$1.log"
			exit 1
		fi
		sleep 0.1
	done
}

# expect <exit code> <label> <command...>: stdout goes to $OUT/stdout, stderr to $OUT/stderr.
expect() {
	local want="$1" label="$2"
	shift 2
	"$@" >"$OUT/stdout" 2>"$OUT/stderr"
	local got=$?
	if [ "$got" = "$want" ]; then
		echo "ok    $label (exit $got)"
	else
		echo "FAIL  $label: exit $got, expected $want"
		tail -n 15 "$OUT/stderr" | sed 's/^/        /'
		FAILURES=$((FAILURES + 1))
	fi
}

check() {
	local label="$1"
	shift
	if "$@" >/dev/null; then
		echo "ok    $label"
	else
		echo "FAIL  $label"
		FAILURES=$((FAILURES + 1))
	fi
}

echo "== build what the tasks need"
tools/verify.sh >"$OUT/verify.log" 2>&1 || {
	echo "mocktest: tools/verify.sh failed, see $OUT/verify.log"
	exit 1
}
lune run tools/cloud/selftest.luau --full >"$OUT/selftest.log" 2>&1 || {
	echo "mocktest: the selftest failed, see $OUT/selftest.log"
	exit 1
}

echo "== everything answers normally"
start_mock ok
# The real publish record, as committed, before any stand-in run (compared again further down).
LIVE_BEFORE="$(sha256sum tools/cloud/live.json | cut -d' ' -f1)"
expect 0 "check_access reads the experience and the place" tools/cloud/check_access.sh
check "it prints both as JSON" jq -e '.universe.visibility == "PRIVATE" and .place.serverSize == 8' "$OUT/stdout"
expect 0 "publish the game build" tools/cloud/publish.sh --no-verify
check "publish prints the version and nothing else" test "$(cat "$OUT/stdout")" = "7"
check "live.json records version 7" test "$(jq -r '.version' "$OUT/live.json")" = "7"
expect 0 "SMOKE-1 on the recorded version" tools/cloud/task.sh tools/cloud/tasks/smoke1.luau
check "the returned table is on stdout as JSON" jq -e '.check == "SMOKE-1" and .ok == true' "$OUT/stdout"
check "both log pages were read" test "$(jq 'length' "$OUT/smoke1.v7.logs.json")" = "2"
expect 0 "CHUNK-1 on version 7" tools/cloud/task.sh tools/cloud/tasks/chunk1.luau 7
expect 0 "CHUNK-2 on version 7" tools/cloud/task.sh tools/cloud/tasks/chunk2.luau 7
check "its returned table is on stdout as JSON" jq -e '.check == "CHUNK-2" and .ok == true and (.steps | length) == 12' "$OUT/stdout"
check "compare.luau judged it as chunk2" grep -q "compare: chunk2 is the same as Lune" "$OUT/stderr"
expect 0 "CHUNK-3 on version 7" tools/cloud/task.sh tools/cloud/tasks/chunk3.luau 7
check "its returned table is on stdout as JSON" jq -e '.check == "CHUNK-3" and .ok == true and (.steps | length) == 7 and (.steps[5].layout | contains("c2@3,4"))' "$OUT/stdout"
check "compare.luau judged it as chunk3" grep -q "compare: chunk3 is the same as Lune" "$OUT/stderr"
expect 0 "a saved, unpublished upload" tools/cloud/publish.sh --no-verify --saved
check "a saved upload does not move live.json" test "$(jq -r '.askedToPublish' "$OUT/live.json")" = "true"
expect 0 "the older publish endpoint (--legacy)" tools/cloud/publish.sh --no-verify --legacy
check "it prints the version too" test "$(cat "$OUT/stdout")" = "7"
check "the upload record names the bytes that were sent" test "$(jq -r '.sha256' "$OUT/last-upload.json")" = "$(sha256sum build/game.rbxl | cut -d' ' -f1)"
check "the committed live record was not touched by a stand-in run" test "$(sha256sum tools/cloud/live.json | cut -d' ' -f1)" = "$LIVE_BEFORE"
expect 0 "restart the servers" tools/cloud/session.sh restart
expect 0 "read the boot lines of the recorded version" tools/cloud/session.sh logs
check "both BOOT-OK lines are shown" sh -c "grep -q 'BOOT-OK side=server' '$OUT/stderr' && grep -q 'BOOT-OK side=client' '$OUT/stderr'"
check "the server log was read over two pages" jq -e 'length == 11 and .[0].message == "mock: server starting" and (.[1].message | startswith("[Glowyard] BOOT-OK side=server"))' "$OUT/session.v7.server-logs.json"
check "the client pivot is reported" grep -q "sees the plot pivot the server set" "$OUT/stderr"
check "the stage and chunk come from golden.json" grep -q "looking for the stage $(jq -r '.boot.stage' build/cloud/golden.json) chunk $(jq -r '.boot.chunk' build/cloud/golden.json) boot lines" "$OUT/stderr"
check "the ANSWERS line is shown" grep -q "the client's ANSWERS line: visible=false" "$OUT/stderr"
check "the ACT lines are counted and shown" sh -c "grep -q '== 3 ACT lines in the server log' '$OUT/stderr' && grep -q 'ACT plot=1 type=flip x=3 y=3 ok=true' '$OUT/stderr'"
check "the TAPMS lines are shown with their median" sh -c "grep -q '== 3 TAPMS lines in the client logs' '$OUT/stderr' && grep -q 'tap to redraw: median ms=120.5 release=1.2 frame=9.1 down=119.3 over 3 taps' '$OUT/stderr'"
check "the SCENE lines are counted and shown" sh -c "grep -q '== 2 SCENE lines in the client logs (1 why=initial;' '$OUT/stderr' && grep -q '   \[Glowyard\] SCENE tier=low why=governor fps=27.4 scenery=36 lighting=Realistic/true$' '$OUT/stderr'"
check "lighting=Realistic/true gets no note" sh -c "! grep -q '^note: ' '$OUT/stderr'"
check "each round is summed up with its seconds to Bronze" grep -q "round on board 1001: 1000 points, sun, ended by done, seconds to Bronze 12.5$" "$OUT/stderr"
check "each return home is checked against rate x away" grep -q "home: away 130 s, paid 149.500 at rate 1.1500, Glow 160.000$" "$OUT/stderr"
expect 1 "session logs --chunk 1 when the boot lines say another chunk" tools/cloud/session.sh logs --chunk 1
check "it names the chunk it looked for" grep -q "no server line \"\[Glowyard\] BOOT-OK side=server stage=$(jq -r '.boot.stage' build/cloud/golden.json) chunk=1\"" "$OUT/stderr"
expect 2 "session logs --chunk with a character a chunk name cannot have" tools/cloud/session.sh logs --chunk "R 0"

echo "== the spec run on a saved version, game build put back afterwards"
start_mock ok
expect 0 "specs.sh" tools/cloud/specs.sh
check "two uploads were made: the spec place, then the game build" test "$(grep -c '^mock: PATCH' "$OUT/mock.ok.log")" = "2"
check "the last upload is the game build, saved" jq -e '.file == "build/game.rbxl" and .askedToPublish == false' "$OUT/last-upload.json"

echo "== every first request is rate limited (429 with retry-after: 1)"
start_mock rate-limited
expect 0 "publish waits and retries" tools/cloud/publish.sh --no-verify
expect 0 "task waits and retries" tools/cloud/task.sh tools/cloud/tasks/smoke1.luau 7

echo "== SCENE lines that pass (polish spec 12.2 R7)"
start_mock scene-r1
expect 0 "session logs --chunk R1 of a build before polish pass 1, with no SCENE line" tools/cloud/session.sh logs --chunk R1 7
check "it shows no SCENE line and asks for none" sh -c "grep -q '== 0 SCENE lines in the client logs (0 why=initial;' '$OUT/stderr' && ! grep -q 'no SCENE why=initial line' '$OUT/stderr'"
start_mock scene-lighting
expect 0 "session logs when the SCENE lines say lighting=Soft/false (a note, not a failure)" tools/cloud/session.sh logs 7
check "the note names the lighting" grep -q "^note: the client's SCENE lines say lighting=Soft/false, not lighting=Realistic/true" "$OUT/stderr"
start_mock scene-old-form
expect 0 "session logs when the SCENE lines have no lighting field (before the 12.2 hardening)" tools/cloud/session.sh logs 7
check "no lighting field gets no note" sh -c "grep -q 'SCENE tier=medium why=initial fps=0 scenery=64$' '$OUT/stderr' && ! grep -q '^note: ' '$OUT/stderr'"

echo "== failures"
start_mock publish-rejected
expect 5 "a rejected place file (nothing new on the place)" tools/cloud/publish.sh --no-verify
check "the operation record is the one from this run" jq -e '.error != null' "$OUT/last-operation.json"
expect 2 "specs.sh --publish-over-dev once src/server/Data exists (Round Toy Contract 3.5)" tools/cloud/specs.sh --publish-over-dev
check "it says why: the spec place carries the answers" grep -q "the spec place carries src/server/Data (the board answers)" "$OUT/stderr"
check "nothing was uploaded for it" test "$(grep -c '^mock: PATCH' "$OUT/mock.publish-rejected.log")" = "1"
start_mock forbidden
expect 5 "a key without the permission (403 on the upload)" tools/cloud/publish.sh --no-verify
start_mock boot-error
expect 1 "session logs with no client line and an error" tools/cloud/session.sh logs 7
check "the error is shown" grep -q "attempt to index nil" "$OUT/stderr"
start_mock handler-warn
expect 1 "session logs with both BOOT-OK lines and a caught handler failure" tools/cloud/session.sh logs 7
check "the caught handler failure is shown" grep -q "\[Signal\] handler error" "$OUT/stderr"
start_mock round-mismatch
expect 1 "session logs when a round's END points are not its act lines' best" tools/cloud/session.sh logs 7
check "it says the round lines disagree" grep -q "a round's END points or a HOME line's pay does not agree" "$OUT/stderr"
start_mock answers-visible
expect 1 "session logs when the client's ANSWERS line says visible=true" tools/cloud/session.sh logs 7
check "it says the answers may be visible" grep -q "the board answers may be visible on the device" "$OUT/stderr"
start_mock scene-missing
expect 1 "session logs when a P chunk client printed no SCENE why=initial line" tools/cloud/session.sh logs 7
check "it says the SCENE line is missing" grep -q "^error: no SCENE why=initial line" "$OUT/stderr"
start_mock scene-empty
expect 1 "session logs when a SCENE line says scenery=0" tools/cloud/session.sh logs 7
check "it says a SCENE line has scenery=0 and shows it" sh -c "grep -q '^error: 1 SCENE line(s) with scenery=0' '$OUT/stderr' && grep -q '   \[Glowyard\] SCENE tier=low why=governor fps=27.4 scenery=0 ' '$OUT/stderr'"
start_mock scene-r1-empty
expect 1 "session logs --chunk R1 when a SCENE line says scenery=0 (fails on any chunk)" tools/cloud/session.sh logs --chunk R1 7
check "it fails on the scenery=0 line alone, not on the missing initial line an R1 client owes nobody" sh -c "grep -q '^error: 1 SCENE line(s) with scenery=0' '$OUT/stderr' && ! grep -q 'no SCENE why=initial line' '$OUT/stderr'"
start_mock scene-two-devices
expect 1 "session logs when one of two P chunk devices printed no SCENE why=initial line" tools/cloud/session.sh logs 7
check "it names the session without the line" grep -q "^error: no SCENE why=initial line in 1 of the 2 play session(s) whose client booted a P chunk (session ffffffff-bbbb-cccc-dddd-eeeeeeeeeeee)" "$OUT/stderr"
start_mock bad-key
expect 4 "a key Roblox does not accept (403)" tools/cloud/check_access.sh
expect 4 "check_access --diagnose when nothing is accepted" tools/cloud/check_access.sh --diagnose
check "it reports the no-header try as 401" grep -q "1\. no x-api-key header.*HTTP 401" "$OUT/stderr"
start_mock task-failed
expect 1 "a task that ends FAILED" tools/cloud/task.sh tools/cloud/tasks/smoke1.luau 7
check "the error is printed" grep -q "SCRIPT_ERROR" "$OUT/stderr"
start_mock task-stuck
expect 3 "a task that never finishes" tools/cloud/task.sh --wait 5 tools/cloud/tasks/smoke1.luau 7
start_mock task-failed
expect 1 "specs.sh when the task fails" tools/cloud/specs.sh
check "the game build is still put back" test "$(grep -c '^mock: PATCH' "$OUT/mock.task-failed.log")" = "2"
stop_mock
expect 4 "nothing is listening" tools/cloud/task.sh tools/cloud/tasks/smoke1.luau 7

echo "== a dry run sends nothing"
start_mock ok
expect 0 "publish --dry-run" tools/cloud/publish.sh --dry-run
expect 0 "task --dry-run" tools/cloud/task.sh --dry-run tools/cloud/tasks/smoke1.luau 7
expect 0 "specs --dry-run" tools/cloud/specs.sh --dry-run
expect 0 "session restart --dry-run" tools/cloud/session.sh --dry-run restart
expect 0 "session logs --dry-run" tools/cloud/session.sh --dry-run logs 7
check "the stand-in saw no request" test "$(grep -c '^mock: [A-Z]* /' "$OUT/mock.ok.log")" = "0"
stop_mock

echo "== the key"
check "the key value is in no output and no file" sh -c "! grep -r -q -F '$ROBLOX_API_KEY' '$OUT'"
( unset ROBLOX_API_BASE; tools/cloud/publish.sh --dry-run >"$OUT/stdout" 2>"$OUT/stderr" )
check "a real dry run masks the key" sh -c "grep -q 'x-api-key: \*\*\*\*' '$OUT/stderr' && ! grep -q -F '$ROBLOX_API_KEY' '$OUT/stderr'"

if [ "$FAILURES" -gt 0 ]; then
	echo "mocktest: $FAILURES checks FAILED"
	exit 1
fi
echo "mocktest: the scripts behave as documented against the stand-in. This is not an engine run."
