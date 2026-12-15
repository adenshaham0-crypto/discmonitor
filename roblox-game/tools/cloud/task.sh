#!/usr/bin/env bash
# Runs one Luau script inside a version of the place on Roblox's servers (a Luau Execution task), waits
# for it, and prints what it returned and what it logged.
#
#   tools/cloud/task.sh tools/cloud/tasks/smoke1.luau          on the version recorded in tools/cloud/live.json
#   tools/cloud/task.sh tools/cloud/tasks/smoke1.luau 12       on version 12
#   tools/cloud/task.sh --dry-run tools/cloud/tasks/smoke1.luau   print the exact requests, send nothing
#
# Options:
#   --timeout 90s     how long Roblox lets the script run (default: the script's "--@timeout" line, else 120s;
#                     Roblox's own ceiling is 5 minutes)
#   --wait SECONDS    how long to wait here for the task to finish (default: the timeout plus 240 s of queue)
#   --place-id ID     the place to run in, instead of ROBLOX_PLACE_ID (specs.sh uses this)
#   --raw             send the file exactly as it is: no kit, no expected values
#   --no-check        do not run compare.luau on the result
#
# Before sending, the script is bundled (tools/cloud/bundle.luau) with the kit and with expected values
# freshly computed under Lune (tools/cloud/make_golden.luau). A script with a "--@check NAME" line has
# its result judged a second time on the build machine by tools/cloud/compare.luau.
#
# Output: progress and the task's log lines go to stderr. The returned table goes to stdout as JSON.
# Saved under build/cloud/: <name>.v<version>.task.json (the task as Roblox reports it) and .logs.json.
# Exit code 0 only if the task is COMPLETE, its result does not say ok = false, and compare agrees.
# 1: FAILED or CANCELLED, or a result that reports failure. 3: gave up waiting. 4: request refused.
#
# Requests (openapi.json operationId, scope, documented limit; all STABLE):
#   POST /cloud/v2/universes/{u}/places/{p}/versions/{v}/luau-execution-session-tasks
#        Cloud_CreateLuauExecutionSessionTask__Using_Universes_Places
#        universe.place.luau-execution-session:write   5/min; 429 while ten tasks on the place are unfinished
#   GET  /cloud/v2/{task.path}                 Cloud_GetLuauExecutionSessionTask        :read or :write   200/min
#   GET  /cloud/v2/{task.path}/logs?view=STRUCTURED&maxPageSize=10000[&pageToken=...]
#                                              Cloud_ListLuauExecutionSessionTaskLogs   :read or :write   45/min
# The body is LuauExecutionSessionTask: { "script": <text, up to 4 MB>, "timeout": "<seconds>s" }.
#
# Used against Roblox on 2026-12-15: SMOKE-1 and SMOKE-2 passed on place version 5 (vault note "Verified in
# Engine"). The warning about changed files now also covers a version with no record; that change has only
# been run against tools/cloud/mock_cloud.luau.
set -euo pipefail
cd "$(dirname "$0")/../.."
# shellcheck source=tools/cloud/lib.sh
source tools/cloud/lib.sh

SCRIPT=""
VERSION=""
TIMEOUT=""
WAIT_SECONDS=""
PLACE_ID_OVERRIDE=""
RAW=0
CHECK=1

while [ "$#" -gt 0 ]; do
	case "$1" in
		--dry-run) CLOUD_DRY_RUN=1 ;;
		--raw) RAW=1 ;;
		--no-check) CHECK=0 ;;
		--timeout)
			TIMEOUT="${2:-}"
			shift
			;;
		--wait)
			WAIT_SECONDS="${2:-}"
			shift
			;;
		--place-id)
			PLACE_ID_OVERRIDE="${2:-}"
			shift
			;;
		-h | --help)
			awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
			exit 0
			;;
		-*) die "$CLOUD_EXIT_USAGE" "unknown option \"$1\" (try --help)" ;;
		*)
			if [ -z "$SCRIPT" ]; then
				SCRIPT="$1"
			elif [ -z "$VERSION" ]; then
				VERSION="$1"
			else
				die "$CLOUD_EXIT_USAGE" "unexpected argument \"$1\" (try --help)"
			fi
			;;
	esac
	shift
done
[ -n "$SCRIPT" ] || die "$CLOUD_EXIT_USAGE" "usage: tools/cloud/task.sh [--dry-run] <script.luau> [version]"
[ -f "$SCRIPT" ] || die "$CLOUD_EXIT_USAGE" "$SCRIPT does not exist"

cloud_init
cloud_load_config
if [ -n "$PLACE_ID_OVERRIDE" ]; then
	ROBLOX_PLACE_ID="$PLACE_ID_OVERRIDE"
fi
cloud_need_id ROBLOX_UNIVERSE_ID
cloud_need_id ROBLOX_PLACE_ID

NAME="$(basename "$SCRIPT")"
NAME="${NAME%.luau}"

# Which version. Always a named one: what the unversioned endpoint runs is not documented.
LIVE="$CLOUD_LIVE_RECORD"
if [ -z "$VERSION" ]; then
	if [ -f "$LIVE" ] && [ "$(jq -r '.placeId' "$LIVE")" = "$ROBLOX_PLACE_ID" ]; then
		VERSION="$(jq -r '.version' "$LIVE")"
		log "== no version given: using $VERSION, the game build recorded in $LIVE"
	elif [ "$CLOUD_DRY_RUN" = 1 ]; then
		VERSION="{version}"
	else
		die "$CLOUD_EXIT_USAGE" "give a version number: tools/cloud/task.sh $SCRIPT <version>. (None is recorded in $LIVE for place $ROBLOX_PLACE_ID.)"
	fi
fi
if [ "$VERSION" != "{version}" ] || [ "$CLOUD_DRY_RUN" = 0 ]; then
	case "$VERSION" in '' | *[!0-9]*) die "$CLOUD_EXIT_USAGE" "the version must be a number, got \"$VERSION\"" ;; esac
fi

# How long the script may run. "--@timeout 60s" in the script is the default for that script.
if [ -z "$TIMEOUT" ]; then
	TIMEOUT="$(sed -n 's/^--@timeout[[:space:]]\{1,\}\([0-9]\{1,\}s\)[[:space:]]*$/\1/p' "$SCRIPT" | head -n 1)"
	[ -n "$TIMEOUT" ] || TIMEOUT="120s"
fi
case "$TIMEOUT" in
	*[!0-9s]* | *s*s* | s | '') die "$CLOUD_EXIT_USAGE" "--timeout looks like 90s, got \"$TIMEOUT\"" ;;
	*s) ;;
	*) die "$CLOUD_EXIT_USAGE" "--timeout looks like 90s, got \"$TIMEOUT\"" ;;
esac
TIMEOUT_SECONDS="${TIMEOUT%s}"
[ "$TIMEOUT_SECONDS" -ge 1 ] && [ "$TIMEOUT_SECONDS" -le 300 ] || die "$CLOUD_EXIT_USAGE" "the timeout must be between 1s and 300s (a task runs for at most 5 minutes)"
[ -n "$WAIT_SECONDS" ] || WAIT_SECONDS=$((TIMEOUT_SECONDS + 240))
case "$WAIT_SECONDS" in *[!0-9]*) die "$CLOUD_EXIT_USAGE" "--wait needs a number of seconds" ;; esac
CHECK_KIND="$(sed -n 's/^--@check[[:space:]]\{1,\}\([a-z0-9]\{1,\}\)[[:space:]]*$/\1/p' "$SCRIPT" | head -n 1)"

# 1. Bundle -------------------------------------------------------------------------------------------------
SEND="$SCRIPT"
if [ "$RAW" = 0 ]; then
	log "== expected values (make_golden.luau) and bundle"
	lune run tools/cloud/make_golden.luau >&2 || die "$CLOUD_EXIT_USAGE" "make_golden.luau failed. Nothing was sent."
	SEND="$CLOUD_OUT/$NAME.bundle.luau"
	lune run tools/cloud/bundle.luau "$SCRIPT" "$SEND" >&2 || die "$CLOUD_EXIT_USAGE" "bundle.luau failed. Nothing was sent."

	# The expected values come from the files as they are now. If the game build is no longer the one
	# that was published as this version, a difference might be an edit and not Roblox.
	if [ -n "$PLACE_ID_OVERRIDE" ]; then
		: # another place (the spec run): specs.sh uploaded it from these files a moment ago
	elif [ -f "$LIVE" ] && [ "$(jq -r '.version' "$LIVE")" = "$VERSION" ] && [ "$(jq -r '.placeId' "$LIVE")" = "$ROBLOX_PLACE_ID" ]; then
		rojo build default.project.json -o "$CLOUD_TMP/now.rbxl" >/dev/null 2>&1 || true
		if [ -f "$CLOUD_TMP/now.rbxl" ] && [ "$(cloud_sha256 "$CLOUD_TMP/now.rbxl")" != "$(jq -r '.sha256' "$LIVE")" ]; then
			log "WARNING: the source files have changed since version $VERSION was published."
			log "WARNING: expected values are computed from the files as they are now. Publish again before trusting a difference."
		fi
	elif [ "$NAME" != "run_specs" ]; then
		log "WARNING: no record that version $VERSION was published from these files ($LIVE names another version or is missing)."
		log "WARNING: expected values come from the files as they are now; a difference may be an edit, not Roblox."
	fi
fi
SCRIPT_BYTES="$(wc -c <"$SEND" | tr -d ' ')"
[ "$SCRIPT_BYTES" -le 4000000 ] || die "$CLOUD_EXIT_USAGE" "$SEND is $SCRIPT_BYTES bytes: a task script can be at most 4 MB"

REQUEST="$CLOUD_OUT/$NAME.request.json"
jq -n --rawfile script "$SEND" --arg timeout "$TIMEOUT" '{script: $script, timeout: $timeout}' >"$REQUEST"

# 2. Create the task ----------------------------------------------------------------------------------------
BASE="$CLOUD_API/cloud/v2"
log "== create task: $NAME on universe $ROBLOX_UNIVERSE_ID, place $ROBLOX_PLACE_ID, version $VERSION (timeout $TIMEOUT, $SCRIPT_BYTES bytes)"
CLOUD_SCOPE_HINT="universe.place.luau-execution-session:write"
cloud_request 60 POST "$BASE/universes/$ROBLOX_UNIVERSE_ID/places/$ROBLOX_PLACE_ID/versions/$VERSION/luau-execution-session-tasks" \
	--header "Content-Type: application/json" \
	--data-binary "@$REQUEST"

if [ "$CLOUD_DRY_RUN" = 1 ]; then
	TASK_PATH="universes/$ROBLOX_UNIVERSE_ID/places/$ROBLOX_PLACE_ID/versions/$VERSION/luau-execution-sessions/{sessionId}/tasks/{taskId}"
	log "[dry-run] the answer would be the task, with \"path\": \"$TASK_PATH\" and \"state\": \"QUEUED\"."
	log "[dry-run] Then, every 3 s for up to $WAIT_SECONDS s, until state is COMPLETE, FAILED or CANCELLED:"
	CLOUD_SCOPE_HINT="universe.place.luau-execution-session:read"
	cloud_request 60 GET "$BASE/$TASK_PATH"
	log "[dry-run] Then the log, one page at a time while the answer has a nextPageToken:"
	cloud_request 60 GET "$BASE/$TASK_PATH/logs?view=STRUCTURED&maxPageSize=10000"
	[ -z "$CHECK_KIND" ] || [ "$CHECK" = 0 ] || [ "$RAW" = 1 ] || log "[dry-run] Then: lune run tools/cloud/compare.luau $CHECK_KIND $CLOUD_OUT/$NAME.v$VERSION.task.json --version $VERSION"
	exit 0
fi

TASK_PATH="$(jq -r '.path // empty' "$CLOUD_BODY")"
# The path goes back into a URL, so it has to look like one of ours.
if [[ ! "$TASK_PATH" =~ ^universes/$ROBLOX_UNIVERSE_ID/places/$ROBLOX_PLACE_ID/[A-Za-z0-9/_-]+$ ]]; then
	die "$CLOUD_EXIT_HTTP" "the task was created but its path is not usable: $(head -c 600 "$CLOUD_BODY")"
fi
log "   created: $TASK_PATH"

# 3. Wait for a final state ---------------------------------------------------------------------------------
CLOUD_SCOPE_HINT="universe.place.luau-execution-session:read"
DEADLINE=$(($(date +%s) + WAIT_SECONDS))
STATE="$(jq -r '.state // "UNKNOWN"' "$CLOUD_BODY")"
LAST_STATE=""
while :; do
	if [ "$STATE" != "$LAST_STATE" ]; then
		log "   state: $STATE"
		LAST_STATE="$STATE"
	fi
	case "$STATE" in COMPLETE | FAILED | CANCELLED) break ;; esac
	cloud_wait_or_timeout "$DEADLINE" 3 "task $TASK_PATH to finish (waited $WAIT_SECONDS s, last state $STATE). Task results are kept for 24 hours."
	cloud_request 60 GET "$BASE/$TASK_PATH"
	STATE="$(jq -r '.state // "UNKNOWN"' "$CLOUD_BODY")"
done
TASK_FILE="$CLOUD_OUT/$NAME.v$VERSION.task.json"
jq '.' "$CLOUD_BODY" >"$TASK_FILE"

# 4. The log ------------------------------------------------------------------------------------------------
# In a subshell: if the log cannot be read, the result below is still printed.
LOG_FILE="$CLOUD_OUT/$NAME.v$VERSION.logs.json"
printf '[]' >"$LOG_FILE"
(
	PAGE_TOKEN=""
	PAGES=0
	while :; do
		URL="$BASE/$TASK_PATH/logs?view=STRUCTURED&maxPageSize=10000"
		[ -z "$PAGE_TOKEN" ] || URL="$URL&pageToken=$(printf '%s' "$PAGE_TOKEN" | jq -sRr '@uri')"
		cloud_request 60 GET "$URL"
		jq -s '.[0] + [.[1].luauExecutionSessionTaskLogs[]? | .structuredMessages[]?]' "$LOG_FILE" "$CLOUD_BODY" >"$CLOUD_TMP/logs.next"
		mv "$CLOUD_TMP/logs.next" "$LOG_FILE"
		PAGE_TOKEN="$(jq -r '.nextPageToken // empty' "$CLOUD_BODY")"
		PAGES=$((PAGES + 1))
		[ -n "$PAGE_TOKEN" ] && [ "$PAGES" -lt 50 ] || break
	done
) || log "WARNING: the task's log could not be read (see the error above). The result below does not depend on it."
log "== log ($(jq 'length' "$LOG_FILE") messages, saved to $LOG_FILE)"
jq -r '.[] | "   [\(.messageType // "OUTPUT")] \(.message // "")"' "$LOG_FILE" >&2

# 5. The result ---------------------------------------------------------------------------------------------
log "== result (saved to $TASK_FILE)"
if [ "$STATE" != "COMPLETE" ]; then
	jq '.error // {}' "$TASK_FILE"
	die "$CLOUD_EXIT_FAILED" "task $NAME ended $STATE on version $VERSION: $(jq -r '.error | "\(.code // "no code"): \(.message // "no message")"' "$TASK_FILE")"
fi
jq '.output.results[0]' "$TASK_FILE"

STATUS=0
if [ "$(jq -r '.output.results[0] | if type == "object" and .ok == false then "no" else "yes" end' "$TASK_FILE")" = "no" ]; then
	log "error: task $NAME is COMPLETE but its result says ok = false ($(jq -r '.output.results[0].problems | length' "$TASK_FILE") problems, listed in the result above)"
	STATUS="$CLOUD_EXIT_FAILED"
fi
if [ -n "$CHECK_KIND" ] && [ "$CHECK" = 1 ] && [ "$RAW" = 0 ]; then
	log "== compare with Lune on the build machine (compare.luau $CHECK_KIND)"
	lune run tools/cloud/compare.luau "$CHECK_KIND" "$TASK_FILE" --version "$VERSION" >&2 || STATUS="$CLOUD_EXIT_FAILED"
fi
if [ "$STATUS" = 0 ]; then
	log "== $NAME passed on version $VERSION"
else
	log "== $NAME did NOT pass on version $VERSION"
fi
exit "$STATUS"
