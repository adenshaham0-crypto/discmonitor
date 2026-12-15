#!/usr/bin/env bash
# The first thing to run once the ids and the key exist: two read-only calls that show whether Roblox
# accepts the key and whether the two ids point at the DEV experience. It changes nothing on Roblox.
#
#   tools/cloud/check_access.sh              read the experience and the place, print what they are
#   tools/cloud/check_access.sh --diagnose   when the key is refused: try the same read three ways and say
#                                            which one Roblox accepts
#   tools/cloud/check_access.sh --dry-run    print the exact requests, send nothing
#
# Requests (openapi.json operationId; both STABLE, 100/min, no scope listed beyond a valid key):
#   GET /cloud/v2/universes/{universeId}                    Cloud_GetUniverse
#   GET /cloud/v2/universes/{universeId}/places/{placeId}   Cloud_GetPlace
#
# The two reads it makes answered 200 from Roblox on 2026-12-15 (vault note "Verified in Engine"). --diagnose
# has only been run against tools/cloud/mock_cloud.luau.
set -euo pipefail
cd "$(dirname "$0")/../.."
# shellcheck source=tools/cloud/lib.sh
source tools/cloud/lib.sh

DIAGNOSE=0
while [ "$#" -gt 0 ]; do
	case "$1" in
		--dry-run) CLOUD_DRY_RUN=1 ;;
		--diagnose) DIAGNOSE=1 ;;
		-h | --help)
			awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
			exit 0
			;;
		*) die "$CLOUD_EXIT_USAGE" "unknown argument \"$1\" (try --help)" ;;
	esac
	shift
done

cloud_init
cloud_load_config
cloud_need_id ROBLOX_UNIVERSE_ID
cloud_need_id ROBLOX_PLACE_ID
UNIVERSE_URL="$CLOUD_API/cloud/v2/universes/$ROBLOX_UNIVERSE_ID"
PLACE_URL="$UNIVERSE_URL/places/$ROBLOX_PLACE_ID"

if [ "$DIAGNOSE" = 1 ]; then
	# The same harmless read, sent three ways. Only the status and Roblox's own message are printed.
	CLOUD_SOFT=1
	CLOUD_MAX_RETRIES=2
	try() {
		local label="$1" mode="$2"
		CLOUD_KEY_MODE="$mode"
		local outcome="accepted"
		cloud_request 30 GET "$UNIVERSE_URL" || outcome="refused"
		[ "$CLOUD_DRY_RUN" = 0 ] || return 0
		log "$label: HTTP $CLOUD_STATUS, $outcome. $(head -c 300 "$CLOUD_BODY" | tr '\n' ' ')"
		printf -v "RESULT_$mode" '%s' "$CLOUD_STATUS"
	}
	RESULT_none="" RESULT_placeholder="" RESULT_auto="skipped"
	log "== the same read of universe $ROBLOX_UNIVERSE_ID, three ways"
	try "1. no x-api-key header sent from here       " none
	try "2. a placeholder in the x-api-key header     " placeholder
	if [ -n "${ROBLOX_API_KEY:-}" ] && [ "$CLOUD_MOCK" = 0 ]; then
		try "3. the key from ROBLOX_API_KEY in the header " auto
	else
		log "3. the key from ROBLOX_API_KEY: skipped, the variable is not set here"
	fi
	[ "$CLOUD_DRY_RUN" = 0 ] || exit 0
	log "== reading it"
	if [ "$RESULT_none" = 200 ] || [ "$RESULT_placeholder" = 200 ]; then
		log "The network proxy adds a key that Roblox accepts. Use the scripts as they are, and leave ROBLOX_API_KEY unset."
		[ "$RESULT_auto" = 200 ] || [ "$RESULT_auto" = skipped ] || log "With ROBLOX_API_KEY set it is refused, so that variable holds a different, bad key: unset it."
		exit 0
	elif [ "$RESULT_auto" = 200 ]; then
		log "Roblox accepts the key in ROBLOX_API_KEY. The proxy adds nothing useful. Keep the variable set when running the scripts."
		exit 0
	fi
	log "Roblox accepted none of them. What that leaves, most likely first:"
	log " - the key itself: copied incompletely, disabled, expired (an unused key expires after 60 days), or"
	log "   created with 'Restrict IP addresses' on, which shuts out this machine;"
	log " - a key saved in the secure form under the wrong header. It must be host apis.roblox.com, header"
	log "   x-api-key, no word in front of the key. A form saved as 'Authorization: Bearer' sends the key"
	log "   where Roblox does not read it, on top of whatever these scripts send;"
	log " - a key that belongs to a group, or to a different account than the experience."
	log "The owner can check the first and third on Creator Dashboard > API Keys. I cannot see the key."
	exit "$CLOUD_EXIT_HTTP"
fi

log "== read universe $ROBLOX_UNIVERSE_ID"
cloud_request 30 GET "$UNIVERSE_URL"
UNIVERSE_BODY="$CLOUD_BODY"
log "== read place $ROBLOX_PLACE_ID"
cloud_request 30 GET "$PLACE_URL"
[ "$CLOUD_DRY_RUN" = 0 ] || exit 0

jq -n --slurpfile universe "$UNIVERSE_BODY" --slurpfile place "$CLOUD_BODY" \
	'{universe: ($universe[0] | {path, displayName, visibility, rootPlace}), place: ($place[0] | {path, displayName, serverSize})}'
log "== access OK: the key is accepted and both ids exist"
if [ "$(jq -r '.visibility // ""' "$UNIVERSE_BODY")" != "PRIVATE" ]; then
	log "WARNING: this experience is not PRIVATE. The DEV experience should be."
fi
if [ "$(jq -r '.rootPlace // ""' "$UNIVERSE_BODY")" != "universes/$ROBLOX_UNIVERSE_ID/places/$ROBLOX_PLACE_ID" ]; then
	log "NOTE: ROBLOX_PLACE_ID is not the start place of this experience. A phone opens the start place."
fi
