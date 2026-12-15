#!/usr/bin/env bash
# Restarts the DEV experience's servers, and reads what a real boot printed: the game server's log and the
# log of each player's client session on one place version. This is how the Stage 0 gate's "one real boot
# shows both BOOT-OK lines and no error" (Yard Toy Contract 3.5) is read without Studio.
#
#   tools/cloud/session.sh restart           ask Roblox to restart the servers, so the next join gets the
#                                            newest published version (run it right after publish.sh)
#   tools/cloud/session.sh logs [version]    after someone has joined and played a minute: print every
#                                            "[Glowyard]" line and every error from the server and client logs
#                                            of that version (default: the version in tools/cloud/live.json)
#   add --dry-run to either: print the exact requests, send nothing
#
# `logs` exits 0 only if it finds one server line "[Glowyard] BOOT-OK side=server", one client line
# "[Glowyard] BOOT-OK side=client ... parts=<the SMOKE-2 part count>" and no entry of severity Error.
# It also prints the pivot the client reported, if any (expected 0,0,0; see Yard Toy Contract 2.6).
# Saved under build/cloud/: session.v<version>.server-logs.json and session.v<version>.client-logs.json.
#
# Requests (openapi.json operationId, scope, documented limit, stability):
#   POST /cloud/v2/universes/{u}:restartServers                Cloud_RestartUniverseServers
#        universe:write   30/min   STABLE. Body {}: restart if a new version has been published.
#   GET  /server-management/v1/universes/{u}/places/{p}/versions/{v}/game-servers
#        GameServers_ListGameServers      universe:read   100/min   BETA
#   GET  .../versions/{v}/game-servers/{jobId}/logs          GameServers_ListGameServerLogs   universe:read   BETA
#   POST /universe-session-metadata-service/v1/universes/{u}/play-sessions/query
#        PlaySession_QueryPlaySessions    universe:read   50/min   EXPERIMENTAL
#   GET  /server-management/v1/universes/{u}/places/{p}/game-servers/{jobId}/client-sessions/{sessionId}/logs
#        GameServers_ListClientLogs       universe:read   100/min   BETA
# The key has neither universe:read nor universe:write today: each is one owner request (D54 item 17).
#
# NOT YET RUN AGAINST ROBLOX (only against tools/cloud/mock_cloud.luau). If Roblox refuses these calls for
# a private one-player experience, the fallback is a Studio console (Route B in "Real Engine Testing").
set -euo pipefail
cd "$(dirname "$0")/../.."
# shellcheck source=tools/cloud/lib.sh
source tools/cloud/lib.sh

COMMAND=""
VERSION=""
while [ "$#" -gt 0 ]; do
	case "$1" in
		--dry-run) CLOUD_DRY_RUN=1 ;;
		-h | --help)
			awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
			exit 0
			;;
		-*) die "$CLOUD_EXIT_USAGE" "unknown option \"$1\" (try --help)" ;;
		*)
			if [ -z "$COMMAND" ]; then
				COMMAND="$1"
			elif [ -z "$VERSION" ]; then
				VERSION="$1"
			else
				die "$CLOUD_EXIT_USAGE" "unexpected argument \"$1\" (try --help)"
			fi
			;;
	esac
	shift
done
case "$COMMAND" in
	restart | logs) ;;
	*) die "$CLOUD_EXIT_USAGE" "usage: tools/cloud/session.sh [--dry-run] restart | logs [version]" ;;
esac

cloud_init
cloud_load_config
cloud_need_id ROBLOX_UNIVERSE_ID
cloud_need_id ROBLOX_PLACE_ID

# restart ---------------------------------------------------------------------------------------------------
if [ "$COMMAND" = restart ]; then
	CLOUD_SCOPE_HINT="universe:write"
	printf '{}' >"$CLOUD_TMP/restart.json"
	log "== restart the servers of universe $ROBLOX_UNIVERSE_ID (only if a new version has been published)"
	cloud_request 60 POST "$CLOUD_API/cloud/v2/universes/$ROBLOX_UNIVERSE_ID:restartServers" \
		--header "Content-Type: application/json" \
		--data-binary "@$CLOUD_TMP/restart.json"
	[ "$CLOUD_DRY_RUN" = 1 ] || log "== Roblox accepted the restart. The next player to join gets a new server."
	exit 0
fi

# logs ------------------------------------------------------------------------------------------------------
if [ -z "$VERSION" ]; then
	if [ -f "$CLOUD_LIVE_RECORD" ] && [ "$(jq -r '.placeId' "$CLOUD_LIVE_RECORD")" = "$ROBLOX_PLACE_ID" ]; then
		VERSION="$(jq -r '.version' "$CLOUD_LIVE_RECORD")"
		log "== no version given: using $VERSION, the version in $CLOUD_LIVE_RECORD"
	elif [ "$CLOUD_DRY_RUN" = 1 ]; then
		VERSION="{version}"
	else
		die "$CLOUD_EXIT_USAGE" "give a version number: tools/cloud/session.sh logs <version>"
	fi
fi
if [ "$VERSION" != "{version}" ]; then
	case "$VERSION" in '' | *[!0-9]*) die "$CLOUD_EXIT_USAGE" "the version must be a number, got \"$VERSION\"" ;; esac
fi

# The part count the client line must show is the one SMOKE-2 expects, computed from the files.
PARTS=""
if [ "$CLOUD_DRY_RUN" = 0 ]; then
	lune run tools/cloud/make_golden.luau >/dev/null 2>&1 || die "$CLOUD_EXIT_USAGE" "make_golden.luau failed (run it on its own to see why)"
	PARTS="$(jq -r '.smoke2.facts.parts' build/cloud/golden.json)"
	case "$PARTS" in '' | *[!0-9]*) die "$CLOUD_EXIT_USAGE" "golden.json has no SMOKE-2 part count" ;; esac
fi

SM="$CLOUD_API/server-management/v1/universes/$ROBLOX_UNIVERSE_ID/places/$ROBLOX_PLACE_ID"
CLOUD_SCOPE_HINT="universe:read"
uri() { printf '%s' "$1" | jq -sRr '@uri'; }

# get_pages <url> <array field> <output file>: every page of a list, up to 20 pages, appended as one array.
get_pages() {
	local url="$1" field="$2" out="$3" token="" pages=0 next
	printf '[]' >"$out"
	while :; do
		next="$url"
		[ -z "$token" ] || next="$url&PageToken=$(uri "$token")"
		cloud_request 60 GET "$next"
		jq -s --arg f "$field" '.[0] + (.[1][$f] // [])' "$out" "$CLOUD_BODY" >"$CLOUD_TMP/pages.next"
		mv "$CLOUD_TMP/pages.next" "$out"
		token="$(jq -r '.nextPageToken // empty' "$CLOUD_BODY")"
		pages=$((pages + 1))
		[ -n "$token" ] && [ "$pages" -lt 20 ] || break
	done
}

# Servers of this version, and their logs.
SERVER_LOGS="$CLOUD_OUT/session.v$VERSION.server-logs.json"
CLIENT_LOGS="$CLOUD_OUT/session.v$VERSION.client-logs.json"
log "== game servers of place $ROBLOX_PLACE_ID version $VERSION"
get_pages "$SM/versions/$VERSION/game-servers?MaxPageSize=100" gameServers "$CLOUD_TMP/servers.json"
if [ "$CLOUD_DRY_RUN" = 1 ]; then
	log "[dry-run] then, for each server's jobId:"
	cloud_request 60 GET "$SM/versions/$VERSION/game-servers/{jobId}/logs?MaxPageSize=1000"
	log "[dry-run] then the play sessions of this version:"
	printf '{"placeIds": [%s], "placeVersions": [%s]}' "$ROBLOX_PLACE_ID" "$VERSION" >"$CLOUD_TMP/query.json"
	cloud_request 60 POST "$CLOUD_API/universe-session-metadata-service/v1/universes/$ROBLOX_UNIVERSE_ID/play-sessions/query" \
		--header "Content-Type: application/json" --data-binary "@$CLOUD_TMP/query.json"
	log "[dry-run] then, for each session (playSessionId and its jobId):"
	cloud_request 60 GET "$SM/game-servers/{jobId}/client-sessions/{playSessionId}/logs?MaxPageSize=1000"
	exit 0
fi

JOBS=()
mapfile -t JOBS < <(jq -r '.[].jobId // empty' "$CLOUD_TMP/servers.json")
log "   ${#JOBS[@]} server(s)"
printf '[]' >"$SERVER_LOGS"
for job in "${JOBS[@]}"; do
	case "$job" in *[!A-Za-z0-9-]*) die "$CLOUD_EXIT_HTTP" "a server id does not look like one: $job" ;; esac
	get_pages "$SM/versions/$VERSION/game-servers/$job/logs?MaxPageSize=1000" gameServerLogs "$CLOUD_TMP/one.json"
	jq -s '.[0] + .[1]' "$SERVER_LOGS" "$CLOUD_TMP/one.json" >"$CLOUD_TMP/all.json"
	mv "$CLOUD_TMP/all.json" "$SERVER_LOGS"
done

# Client sessions of this version, and their logs.
jq -n --argjson place "$ROBLOX_PLACE_ID" --argjson version "$VERSION" '{placeIds: [$place], placeVersions: [$version]}' >"$CLOUD_TMP/query.json"
log "== play sessions of place $ROBLOX_PLACE_ID version $VERSION"
cloud_request 60 POST "$CLOUD_API/universe-session-metadata-service/v1/universes/$ROBLOX_UNIVERSE_ID/play-sessions/query" \
	--header "Content-Type: application/json" --data-binary "@$CLOUD_TMP/query.json"
SESSIONS=()
mapfile -t SESSIONS < <(jq -r '.playSessions[]? | "\(.jobId // "") \(.playSessionId // "")"' "$CLOUD_BODY")
log "   ${#SESSIONS[@]} session(s)"
printf '[]' >"$CLIENT_LOGS"
for pair in "${SESSIONS[@]}"; do
	job="${pair%% *}"
	session="${pair#* }"
	if [ -z "$job" ] || [ -z "$session" ]; then
		log "   skipped a play session without a server or session id: \"$pair\""
		continue
	fi
	case "$job$session" in *[!A-Za-z0-9-]*) die "$CLOUD_EXIT_HTTP" "a play session id does not look like one: $pair" ;; esac
	get_pages "$SM/game-servers/$job/client-sessions/$session/logs?MaxPageSize=1000" clientLogs "$CLOUD_TMP/one.json"
	jq -s '.[0] + .[1]' "$CLIENT_LOGS" "$CLOUD_TMP/one.json" >"$CLOUD_TMP/all.json"
	mv "$CLOUD_TMP/all.json" "$CLIENT_LOGS"
done

# What a reader looks for --------------------------------------------------------------------------------------
IS_ERROR='(.severity == 3 or .severity == "3" or .severity == "Error" or .severity == "error")'
show() {
	jq -r "map(select(((.message // \"\") | contains(\"[Glowyard]\")) or $IS_ERROR))
		| .[] | \"   [\(.severity)] \(.message // \"\")\(if $IS_ERROR and (.stackTrace // \"\") != \"\" then \"\n      \" + .stackTrace else \"\" end)\"" "$1" >&2
}
log "== server log ($(jq 'length' "$SERVER_LOGS") entries, saved to $SERVER_LOGS): [Glowyard] lines and errors"
show "$SERVER_LOGS"
log "== client logs ($(jq 'length' "$CLIENT_LOGS") entries, saved to $CLIENT_LOGS): [Glowyard] lines and errors"
show "$CLIENT_LOGS"

STATUS=0
SERVER_OK="$(jq '[.[] | select((.message // "") | test("\\[Glowyard\\] BOOT-OK side=server "))] | length' "$SERVER_LOGS")"
CLIENT_OK="$(jq --arg parts "$PARTS" '[.[] | select((.message // "") | test("\\[Glowyard\\] BOOT-OK side=client .*parts=" + $parts + "( |$)"))] | length' "$CLIENT_LOGS")"
ERRORS="$(jq -s "[.[][] | select($IS_ERROR)] | length" "$SERVER_LOGS" "$CLIENT_LOGS")"
PIVOT="$(jq -r '[.[] | (.message // "") | capture("\\[Glowyard\\] BOOT-OK side=client .*pivot=(?<p>[^ ]+)")? | .p] | first // empty' "$CLIENT_LOGS")"
if [ "$SERVER_OK" -lt 1 ]; then
	log "error: no server line \"[Glowyard] BOOT-OK side=server\" in the logs of version $VERSION"
	STATUS="$CLOUD_EXIT_FAILED"
fi
if [ "$CLIENT_OK" -lt 1 ]; then
	log "error: no client line \"[Glowyard] BOOT-OK side=client ... parts=$PARTS\" in the logs of version $VERSION. Has someone joined this version since the restart?"
	STATUS="$CLOUD_EXIT_FAILED"
fi
if [ "$ERRORS" -gt 0 ]; then
	log "error: $ERRORS log entries of severity Error (listed above)"
	STATUS="$CLOUD_EXIT_FAILED"
fi
if [ -n "$PIVOT" ]; then
	if [ "$PIVOT" = "0,0,0" ]; then
		log "== the client sees the plot pivot at 0,0,0, as the server set it"
	else
		log "NOTE: the client sees the plot pivot at $PIVOT, not 0,0,0. Chunk 2 must not use GetPivot on the client (Yard Toy Contract 2.6)."
	fi
fi
if [ "$STATUS" = 0 ]; then
	log "== a real boot of version $VERSION: server BOOT-OK, client BOOT-OK with parts=$PARTS, no errors"
else
	log "== the boot of version $VERSION is NOT confirmed by the logs"
fi
exit "$STATUS"
