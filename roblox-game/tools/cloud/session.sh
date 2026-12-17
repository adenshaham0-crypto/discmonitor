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
#   add --chunk C to `logs`: look for the BOOT-OK lines of chunk C (3, R0, P1, ...) instead of the chunk the boot files name
#
# Roblox keeps only Warning and Error entries in these logs, so every line the game writes for this reader is a
# warn (Yard Toy Contract 4.6). `logs` exits 0 only if it finds one server line
# "[Glowyard] BOOT-OK side=server stage=<S> chunk=<C>", one client line
# "[Glowyard] BOOT-OK side=client stage=<S> chunk=<C> ... pieces=<P> beam=<B>", and no failure entry: none of
# severity Error, and no "[Signal] handler error", "[Net] handler", "[Glowyard] BOOT-FAIL" or
# "[Glowyard] MIRROR-FAIL" warning. S and C are the stage and chunk both Main files print (`local STAGE = "round"`,
# `local CHUNK = "R0"`), and P and B the part counts the client draws for the starter state; make_golden.luau
# writes all four to golden.json (`boot`), so they are written down once, in the boot files. From stage "round"
# on it also needs the client's "[Glowyard] ANSWERS side=client visible=false" line (Round Toy Contract R0).
# It also prints what the client's "[Glowyard] PIVOT ... match=" line says, if any (Yard Toy Contract 2.6), and
# every "[Glowyard] ACT" line of the server log (one per action from chunk 2, contract 4.6), with their count, and
# every "[Glowyard] TAPMS" line of the client logs (chunk 3: tap to redraw in milliseconds) with their median.
# SCENE (polish pass 1, build/polish/spec.md 8 step 7 and 12.2 R7): it prints every client
# "[Glowyard] SCENE tier=<t> why=<w> fps=<f> scenery=<n> lighting=<style>/<hq>" line (lighting= is missing before the
# 12.2 hardening). Every play session whose client BOOT-OK line names a P chunk (P1 or later; R0, R1, 3 and the rest are
# earlier) needs its own "[Glowyard] SCENE tier=<letters> why=initial" line, one per client BOOT-OK line in it (one
# device's line does not cover another's): SceneController swallows a scenery build failure, so a missing initial line
# is the only trace of it on a device. Any SCENE line with scenery=0 fails too, on any chunk. A lighting field other than
# Realistic/true gets a "note:" line, not a failure.
# Round Toy R1 on: one summary per round from the server's "[Glowyard] ROUND" lines (Round Toy Contract 3.11): its board,
# points, medal, how it ended, and its seconds to Bronze (the `t` of the first act line whose best reaches the board's
# Bronze line, which golden.json lists under round1.bronze). It fails if a round's END points differ from the highest
# best of its act lines, or a HOME line's paid differs from its rate times away by more than 0.01.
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
CHUNK=""
while [ "$#" -gt 0 ]; do
	case "$1" in
		--dry-run) CLOUD_DRY_RUN=1 ;;
		--chunk)
			CHUNK="${2:-}"
			shift
			case "$CHUNK" in '' | *[!A-Za-z0-9]*) die "$CLOUD_EXIT_USAGE" "--chunk needs a chunk name such as 3 or R0" ;; esac
			;;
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
	*) die "$CLOUD_EXIT_USAGE" "usage: tools/cloud/session.sh [--dry-run] restart | logs [--chunk N] [version]" ;;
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

# The stage and chunk the boot lines must show and the part counts the client line must show are the ones the files
# give: the `local CHUNK` line of the boot files and Lune's counts for the starter state (golden.json `boot`).
PIECES=""
BEAM=""
STAGE=""
if [ "$CLOUD_DRY_RUN" = 0 ]; then
	lune run tools/cloud/make_golden.luau >/dev/null 2>&1 || die "$CLOUD_EXIT_USAGE" "make_golden.luau failed (run it on its own to see why)"
	PIECES="$(jq -r '.boot.pieces' build/cloud/golden.json)"
	BEAM="$(jq -r '.boot.beam' build/cloud/golden.json)"
	STAGE="$(jq -r '.boot.stage' build/cloud/golden.json)"
	[ -n "$CHUNK" ] || CHUNK="$(jq -r '.boot.chunk' build/cloud/golden.json)"
	case "$PIECES$BEAM" in '' | *[!0-9]*) die "$CLOUD_EXIT_USAGE" "golden.json has no client part counts" ;; esac
	case "$STAGE" in '' | null | *[!A-Za-z0-9]*) die "$CLOUD_EXIT_USAGE" "golden.json has no boot stage" ;; esac
	case "$CHUNK" in '' | null | *[!A-Za-z0-9]*) die "$CLOUD_EXIT_USAGE" "golden.json has no boot chunk" ;; esac
	log "== looking for the stage $STAGE chunk $CHUNK boot lines"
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
	cloud_request 60 GET "$SM/versions/$VERSION/game-servers/{jobId}/logs?MaxPageSize=100"
	log "[dry-run] then the play sessions of this version:"
	printf '{"placeIds": [%s], "placeVersions": [%s]}' "$ROBLOX_PLACE_ID" "$VERSION" >"$CLOUD_TMP/query.json"
	cloud_request 60 POST "$CLOUD_API/universe-session-metadata-service/v1/universes/$ROBLOX_UNIVERSE_ID/play-sessions/query" \
		--header "Content-Type: application/json" --data-binary "@$CLOUD_TMP/query.json"
	log "[dry-run] then, for each session (playSessionId and its jobId):"
	cloud_request 60 GET "$SM/game-servers/{jobId}/client-sessions/{playSessionId}/logs?MaxPageSize=100"
	exit 0
fi

JOBS=()
mapfile -t JOBS < <(jq -r '.[].jobId // empty' "$CLOUD_TMP/servers.json")
log "   ${#JOBS[@]} server(s)"
printf '[]' >"$SERVER_LOGS"
for job in "${JOBS[@]}"; do
	case "$job" in *[!A-Za-z0-9-]*) die "$CLOUD_EXIT_HTTP" "a server id does not look like one: $job" ;; esac
	get_pages "$SM/versions/$VERSION/game-servers/$job/logs?MaxPageSize=100" gameServerLogs "$CLOUD_TMP/one.json"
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
# Scene (polish pass 1, spec 12.2 R7), judged per play session: each client run prints one BOOT-OK line and at most one
# SCENE why=initial line, so one device's initial line must not cover another device's failed scenery build. A session
# is due when its client BOOT-OK line names a P chunk (P1 or later; R0, R1, 3 and the rest are earlier).
P_BOOT_RE='\[Glowyard\] BOOT-OK side=client .*chunk=P[A-Za-z0-9]*( |$)'
SCENE_INITIAL_RE='\[Glowyard\] SCENE tier=[A-Za-z]+ why=initial( |$)'
SCENE_DUE_SESSIONS=0
SCENE_MISSING_SESSIONS=0
SCENE_MISSING_IDS=""
for pair in "${SESSIONS[@]}"; do
	job="${pair%% *}"
	session="${pair#* }"
	if [ -z "$job" ] || [ -z "$session" ]; then
		log "   skipped a play session without a server or session id: \"$pair\""
		continue
	fi
	case "$job$session" in *[!A-Za-z0-9-]*) die "$CLOUD_EXIT_HTTP" "a play session id does not look like one: $pair" ;; esac
	get_pages "$SM/game-servers/$job/client-sessions/$session/logs?MaxPageSize=100" clientLogs "$CLOUD_TMP/one.json"
	scene_counts="$(jq -r --arg boot "$P_BOOT_RE" --arg initial "$SCENE_INITIAL_RE" '[.[] | (.message // "")] as $m
		| "\([$m[] | select(test($boot))] | length) \([$m[] | select(test($initial))] | length)"' "$CLOUD_TMP/one.json")"
	scene_boots="${scene_counts%% *}"
	scene_initial="${scene_counts#* }"
	if [ "$scene_boots" -gt 0 ]; then
		SCENE_DUE_SESSIONS=$((SCENE_DUE_SESSIONS + 1))
		if [ "$scene_initial" -lt "$scene_boots" ]; then
			SCENE_MISSING_SESSIONS=$((SCENE_MISSING_SESSIONS + 1))
			SCENE_MISSING_IDS="$SCENE_MISSING_IDS $session"
		fi
	fi
	jq -s '.[0] + .[1]' "$CLIENT_LOGS" "$CLOUD_TMP/one.json" >"$CLOUD_TMP/all.json"
	mv "$CLOUD_TMP/all.json" "$CLIENT_LOGS"
done

# What a reader looks for --------------------------------------------------------------------------------------
IS_ERROR='(.severity == 3 or .severity == "3" or .severity == "Error" or .severity == "error")'
# Signal and Net catch a failing handler and report it with warn (Warning severity, no [Glowyard] prefix), and the
# boot scripts report their own failures with warn too. Those count as failures, the same as an Error entry.
IS_CAUGHT='((.message // "") | (contains("[Signal] handler error") or contains("[Net] handler") or contains("[Glowyard] BOOT-FAIL") or contains("[Glowyard] MIRROR-FAIL")))'
IS_FAIL="($IS_ERROR or $IS_CAUGHT)"
show() {
	jq -r "map(select(((.message // \"\") | contains(\"[Glowyard]\")) or $IS_FAIL))
		| .[] | \"   [\(.severity)] \(.message // \"\")\(if $IS_ERROR and (.stackTrace // \"\") != \"\" then \"\n      \" + .stackTrace else \"\" end)\"" "$1" >&2
}
log "== server log ($(jq 'length' "$SERVER_LOGS") entries, saved to $SERVER_LOGS): [Glowyard] lines and failures"
show "$SERVER_LOGS"
log "== client logs ($(jq 'length' "$CLIENT_LOGS") entries, saved to $CLIENT_LOGS): [Glowyard] lines and failures"
show "$CLIENT_LOGS"

STATUS=0
SERVER_OK="$(jq --arg stage "$STAGE" --arg chunk "$CHUNK" '[.[] | select((.message // "") | test("\\[Glowyard\\] BOOT-OK side=server stage=" + $stage + " chunk=" + $chunk + " "))] | length' "$SERVER_LOGS")"
CLIENT_OK="$(jq --arg stage "$STAGE" --arg chunk "$CHUNK" --arg pieces "$PIECES" --arg beam "$BEAM" '[.[] | select((.message // "") | test("\\[Glowyard\\] BOOT-OK side=client stage=" + $stage + " chunk=" + $chunk + " .*pieces=" + $pieces + " beam=" + $beam + "( |$)"))] | length' "$CLIENT_LOGS")"
# Round Toy R0: the client's smoke check that the board answers did not reach the device.
ANSWERS="$(jq -r '[.[] | (.message // "") | capture("\\[Glowyard\\] ANSWERS side=client (?<a>visible=.*)")? | .a] | join(" | ")' "$CLIENT_LOGS")"
ERRORS="$(jq -s "[.[][] | select($IS_FAIL)] | length" "$SERVER_LOGS" "$CLIENT_LOGS")"
PIVOT="$(jq -r '[.[] | (.message // "") | capture("\\[Glowyard\\] PIVOT (?<p>.*match=[a-z]+)")? | .p] | first // empty' "$CLIENT_LOGS")"
ACT_LINES="$CLOUD_TMP/act-lines.txt"
jq -r '.[] | (.message // "") | select(contains("[Glowyard] ACT "))' "$SERVER_LOGS" >"$ACT_LINES"
log "== $(wc -l <"$ACT_LINES" | tr -d ' ') ACT lines in the server log (one per action a player sent):"
sed 's/^/   /' "$ACT_LINES" >&2
# Tap speed (chunk 3): one client line per tap that redrew the yard before the server answered.
# ms = InputBegan to the end of the redraw (includes how long the finger was down); release = InputEnded to the
# end of the redraw (the code alone); frame = InputEnded to the start of the next frame (the first frame that
# shows the new yard); down = how long the finger was held. All in milliseconds, from os.clock() on the phone.
TAPMS_LINES="$CLOUD_TMP/tapms-lines.txt"
jq -r '.[] | (.message // "") | select(contains("[Glowyard] TAPMS "))' "$CLIENT_LOGS" >"$TAPMS_LINES"
log "== $(wc -l <"$TAPMS_LINES" | tr -d ' ') TAPMS lines in the client logs (one per tap drawn before the server answered):"
sed 's/^/   /' "$TAPMS_LINES" >&2
if [ -s "$TAPMS_LINES" ]; then
	TAPMS_MEDIAN="$(jq -R -s -r '
		def median: sort | if length == 0 then "-" elif length % 2 == 1 then .[length / 2 | floor]
			else (.[length / 2 - 1] + .[length / 2]) / 2 end;
		split("\n") | map(select(length > 0)) as $lines
		| [$lines[] | capture(" ms=(?<v>[0-9.]+)")? | .v | tonumber] as $ms
		| [$lines[] | capture(" release=(?<v>[0-9.]+)")? | .v | tonumber] as $release
		| [$lines[] | capture(" frame=(?<v>[0-9.]+)")? | .v | tonumber] as $frame
		| [$lines[] | capture(" down=(?<v>[0-9.]+)")? | .v | tonumber] as $down
		| "median ms=\($ms | median) release=\($release | median) frame=\($frame | median) down=\($down | median) over \($ms | length) taps"' "$TAPMS_LINES")"
	log "== tap to redraw: $TAPMS_MEDIAN"
fi
# Scene (polish pass 1): one client line for the first scenery build (why=initial) and one per tier change (why=governor,
# or why=check from a check). Whether each play session printed its initial line was counted when its logs were read.
SCENE_LINES="$CLOUD_TMP/scene-lines.txt"
jq -r '.[] | (.message // "") | select(contains("[Glowyard] SCENE "))' "$CLIENT_LOGS" >"$SCENE_LINES"
SCENE_INITIAL="$(jq --arg initial "$SCENE_INITIAL_RE" '[.[] | select((.message // "") | test($initial))] | length' "$CLIENT_LOGS")"
SCENE_EMPTY="$(jq '[.[] | (.message // "") | select(contains("[Glowyard] SCENE ")) | capture(" scenery=(?<n>[0-9]+)( |$)")? | select((.n | tonumber) == 0)] | length' "$CLIENT_LOGS")"
SCENE_LIGHTING="$(jq -r '[.[] | (.message // "") | select(contains("[Glowyard] SCENE ")) | capture(" lighting=(?<l>[^ ]*)")? | .l
	| select(. != "Realistic/true")] | unique | map("lighting=" + .) | join(", ")' "$CLIENT_LOGS")"
log "== $(wc -l <"$SCENE_LINES" | tr -d ' ') SCENE lines in the client logs ($SCENE_INITIAL why=initial; the tier, the governor's fps, the scenery parts, the lighting):"
sed 's/^/   /' "$SCENE_LINES" >&2
# Round Toy R1: one summary per round from the ROUND lines, per plot, in log order.
ROUND_BAD=0
if jq -e '.round1.bronze' build/cloud/golden.json >/dev/null 2>&1; then
	BRONZE="$(jq -c '.round1.bronze' build/cloud/golden.json)"
	ROUND_SUMMARY="$(jq -r --argjson bronze "$BRONZE" '
		[.[] | (.message // "") | select(contains("[Glowyard] ROUND event="))]
		| reduce .[] as $line ({cur: {}, out: []};
			($line | capture("event=(?<e>[a-z]+) plot=(?<p>[0-9]+)")) as $h
			| if $h.e == "start" then
				.cur[$h.p] = { board: ($line | capture(" board=(?<b>[0-9]+)").b), best: 0, bronzeAt: null }
			elif $h.e == "act" and .cur[$h.p] != null then
				($line | capture(" t=(?<t>[^ ]+) .* best=(?<b>[0-9]+)$")) as $a
				| ($a.b | tonumber) as $best
				| .cur[$h.p].best = ([.cur[$h.p].best, $best] | max)
				| if .cur[$h.p].bronzeAt == null and $best >= ($bronze[.cur[$h.p].board] // 1e9)
					then .cur[$h.p].bronzeAt = $a.t else . end
			elif $h.e == "end" and .cur[$h.p] != null then
				($line | capture(" points=(?<p>[0-9]+) medal=(?<m>[a-z]+) .* by=(?<by>[a-z]+) ")) as $e
				| .out += [.cur[$h.p] + { points: ($e.p | tonumber), medal: $e.m, by: $e.by }]
				| .cur[$h.p] = null
			elif $h.e == "home" then
				($line | capture(" away=(?<a>[0-9]+) paid=(?<pd>[^ ]+) glow=(?<g>[^ ]+) rate=(?<r>[^ ]+)")) as $o
				| .out += [{ home: true, away: ($o.a | tonumber), paid: ($o.pd | tonumber), rate: ($o.r | tonumber), glow: $o.g }]
			else . end)
		| .out[]
		| if .home then
			"home: away \(.away) s, paid \(.paid) at rate \(.rate), Glow \(.glow)"
				+ (if ((.paid - .rate * .away) | fabs) > 0.01 then "  MISMATCH: paid is not rate x away" else "" end)
		else
			"round on board \(.board): \(.points) points, \(.medal), ended by \(.by), seconds to Bronze \(.bronzeAt // "never")"
				+ (if .best != .points then "  MISMATCH: the act lines best \(.best)" else "" end)
		end' "$SERVER_LOGS")"
	if [ -n "$ROUND_SUMMARY" ]; then
		log "== rounds in the server log:"
		printf '%s\n' "$ROUND_SUMMARY" | sed 's/^/   /' >&2
		case "$ROUND_SUMMARY" in *MISMATCH*) ROUND_BAD=1 ;; esac
	fi
fi
if [ "$ROUND_BAD" = 1 ]; then
	log "error: a round's END points or a HOME line's pay does not agree with the other ROUND lines (listed above)"
	STATUS="$CLOUD_EXIT_FAILED"
fi
if [ "$SERVER_OK" -lt 1 ]; then
	log "error: no server line \"[Glowyard] BOOT-OK side=server stage=$STAGE chunk=$CHUNK\" in the logs of version $VERSION"
	STATUS="$CLOUD_EXIT_FAILED"
fi
if [ "$CLIENT_OK" -lt 1 ]; then
	log "error: no client line \"[Glowyard] BOOT-OK side=client stage=$STAGE chunk=$CHUNK ... pieces=$PIECES beam=$BEAM\" in the logs of version $VERSION. Has someone joined this version since the restart?"
	STATUS="$CLOUD_EXIT_FAILED"
fi
if [ "$ERRORS" -gt 0 ]; then
	log "error: $ERRORS failure entries: severity Error, a caught handler failure, BOOT-FAIL or MIRROR-FAIL (listed above)"
	STATUS="$CLOUD_EXIT_FAILED"
fi
case "$ANSWERS" in
	'')
		if [ "$STAGE" = round ]; then
			log "error: no client line \"[Glowyard] ANSWERS side=client visible=...\" in the logs of version $VERSION (Round Toy Contract R0)"
			STATUS="$CLOUD_EXIT_FAILED"
		fi
		;;
	*visible=true* | *visible=unknown*)
		log "error: the client's ANSWERS line says $ANSWERS: the board answers may be visible on the device (Round Toy Contract R0)"
		STATUS="$CLOUD_EXIT_FAILED"
		;;
	*) log "== the client's ANSWERS line: $ANSWERS" ;;
esac
if [ "$SCENE_MISSING_SESSIONS" -gt 0 ]; then
	log "error: no SCENE why=initial line in $SCENE_MISSING_SESSIONS of the $SCENE_DUE_SESSIONS play session(s) whose client booted a P chunk (session$SCENE_MISSING_IDS): the client never printed \"[Glowyard] SCENE tier=<tier> why=initial ...\", so the scenery was probably never built on that device (polish spec 12.2 R7)"
	STATUS="$CLOUD_EXIT_FAILED"
fi
if [ "$SCENE_EMPTY" -gt 0 ]; then
	log "error: $SCENE_EMPTY SCENE line(s) with scenery=0 (listed above): a scenery build failed on the device (polish spec 12.2 R7)"
	STATUS="$CLOUD_EXIT_FAILED"
fi
if [ -n "$SCENE_LIGHTING" ]; then
	log "note: the client's SCENE lines say $SCENE_LIGHTING, not lighting=Realistic/true (LightingStyle and PrioritizeLightingQuality, which default.project.json sets). Not a failure: judge the look on the device."
fi
if [ -n "$PIVOT" ]; then
	case "$PIVOT" in
	*match=true) log "== the client sees the plot pivot the server set ($PIVOT)" ;;
	*) log "NOTE: the client does not see the plot pivot the server set ($PIVOT). The drawing does not use it, but nothing on the client may use GetPivot (Yard Toy Contract 2.6)." ;;
	esac
fi
if [ "$STATUS" = 0 ]; then
	log "== a real boot of version $VERSION: server BOOT-OK stage=$STAGE chunk=$CHUNK, client BOOT-OK chunk=$CHUNK with pieces=$PIECES beam=$BEAM$([ "$SCENE_DUE_SESSIONS" = 0 ] || printf ', a SCENE why=initial line in each of the %s P chunk play session(s)' "$SCENE_DUE_SESSIONS"), no failures"
else
	log "== the boot of version $VERSION is NOT confirmed by the logs"
fi
exit "$STATUS"
