#!/usr/bin/env bash
# The in-engine spec run: uploads the spec place (build/specs.rbxl), runs tools/cloud/tasks/run_specs.luau
# in it, compares the pass counts with Lune, and puts the game build back.
#
#   tools/cloud/specs.sh                      on the DEV place, as a saved version that is never published
#   tools/cloud/specs.sh --publish-over-dev   REFUSED from Round Toy R0 on (src/server/Data exists): see mode 3
#   tools/cloud/specs.sh --dry-run            print the exact requests, send nothing
#   ROBLOX_SPECS_PLACE_ID=<id> tools/cloud/specs.sh   on a second place of the DEV experience
#
# Where the spec place goes, and what it means for someone opening the game on a phone:
#   1. A second place (ROBLOX_SPECS_PLACE_ID set). The DEV place is never touched, so the game the owner
#      opens is never affected. Costs one owner step: add a place to the DEV experience in Studio.
#   2. Default: a SAVED, unpublished version of the DEV place. The published version, which is what a
#      phone gets, does not change. Afterwards the game build is saved again (also unpublished) so the
#      newest saved version is the game and not the spec place. (I believe the newest saved version is
#      what Studio opens. That is from memory, not from the documentation I have.)
#      UNCONFIRMED: whether Roblox lets a task run on a version that was saved but never published. If it
#      does not, this script stops and says so, and nothing has changed for players.
#   3. --publish-over-dev: the spec place is PUBLISHED over the DEV place for the length of the run
#      (a few minutes), then the game build is published again. During that window anyone who opens the
#      game gets an empty place. The game comes back as a NEW version number, so SMOKE-1 and CHUNK-1 have
#      to be run again on that number before the phone test. Never use this while someone is testing.
#      From Round Toy R0 on this mode is refused while src/server/Data exists: the spec place carries the board
#      answers under ReplicatedStorage, and a published spec place would hand them to anyone who joins
#      (Round Toy Contract 3.5). The second place must not be open to the public either.
# In modes 2 and 3 the game build is put back even when the run fails.
#
# Both place files are copied right after the verify and only the copies are uploaded, because other
# sessions rebuild build/game.rbxl and build/specs.rbxl whenever they run tools/verify.sh.
#
# Output: as task.sh (log lines on stderr, the report as JSON on stdout). Exit codes are in lib.sh.
# NOT YET RUN AGAINST ROBLOX (only against tools/cloud/mock_cloud.luau).
set -euo pipefail
cd "$(dirname "$0")/../.."
# shellcheck source=tools/cloud/lib.sh
source tools/cloud/lib.sh

MODE="saved"
PASS=()
while [ "$#" -gt 0 ]; do
	case "$1" in
		--dry-run)
			CLOUD_DRY_RUN=1
			PASS+=(--dry-run)
			;;
		--publish-over-dev) MODE="published" ;;
		-h | --help)
			awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
			exit 0
			;;
		*) die "$CLOUD_EXIT_USAGE" "unknown argument \"$1\" (try --help)" ;;
	esac
	shift
done

# Round Toy Contract 3.5: the spec place puts everything under ReplicatedStorage.Repo, which clients can read, and
# from R0 on that includes the board answers (src/server/Data). It must never be published where a player can join.
if [ "$MODE" = published ] && [ -d src/server/Data ]; then
	die "$CLOUD_EXIT_USAGE" "--publish-over-dev is refused: the spec place carries src/server/Data (the board answers) under ReplicatedStorage, where any player who joins could read them (Round Toy Contract 3.5). Use the default mode (a saved, unpublished version) or a second place that is not open to the public (ROBLOX_SPECS_PLACE_ID)."
fi

cloud_init
cloud_load_config
cloud_need_id ROBLOX_UNIVERSE_ID
cloud_need_id ROBLOX_PLACE_ID
if [ -n "${ROBLOX_SPECS_PLACE_ID:-}" ]; then
	cloud_need_id ROBLOX_SPECS_PLACE_ID
	[ "$ROBLOX_SPECS_PLACE_ID" != "$ROBLOX_PLACE_ID" ] || die "$CLOUD_EXIT_USAGE" "ROBLOX_SPECS_PLACE_ID is the DEV place itself. Leave it empty to use the DEV place."
	MODE="second-place"
fi

SPEC_FILE="build/specs.rbxl"
GAME_FILE="build/game.rbxl"
SPEC_COPY="$SPEC_FILE"
GAME_COPY="$GAME_FILE"
UPLOADED=0
RESTORED=0

# Puts the game build back on the DEV place. Runs on every exit once the spec place has been uploaded.
# shellcheck disable=SC2329  # called by the EXIT trap below
restore_game() {
	local status=$?
	if [ "$UPLOADED" != 0 ] && [ "$RESTORED" = 0 ] && [ "$MODE" != "second-place" ]; then
		RESTORED=1
		local flags=(--no-verify --as-game --place-file "$GAME_COPY")
		[ "$MODE" = "published" ] || flags+=(--saved)
		log "== put the game build back on the DEV place"
		local version
		if version="$(tools/cloud/publish.sh ${PASS[@]+"${PASS[@]}"} "${flags[@]}")"; then
			if [ "$MODE" = "published" ]; then
				log "== The game is live again as version $version. This is a NEW version number:"
				log "== run SMOKE-1 and CHUNK-1 (tasks/chunk1.luau) on $version before anyone opens the game for the phone test."
			else
				log "== The newest saved version ($version) is the game build again. The published version never changed."
			fi
		else
			log "############################################################################################"
			if [ "$UPLOADED" = 1 ]; then
				log "# THE GAME BUILD WAS NOT PUT BACK. The DEV place still holds the SPEC PLACE as its newest version."
			else
				log "# The upload of the spec place did not end cleanly, and putting the game build back failed too."
				log "# If the first error above was a refused request (HTTP 401, 403 or 404), nothing was uploaded and"
				log "# nothing needs fixing. If it was a timeout, the DEV place may hold the SPEC PLACE as its newest version."
			fi
			if [ "$MODE" = "published" ] && [ "$UPLOADED" = 1 ]; then
				log "# In this mode that version is PUBLISHED: anyone opening the game now gets an empty place."
			elif [ "$MODE" = "published" ]; then
				log "# If the spec place did get published, anyone opening the game now gets an empty place."
			fi
			log "# To fix it by hand:  tools/cloud/publish.sh --no-verify$([ "$MODE" = "published" ] || printf ' --saved')"
			log "############################################################################################"
			[ "$status" -ne 0 ] || status="$CLOUD_EXIT_FAILED"
		fi
	fi
	cloud_cleanup
	exit "$status"
}
trap restore_game EXIT

# 1. Everything that can be checked here, before anything is uploaded ---------------------------------------
if [ "$CLOUD_DRY_RUN" = 1 ]; then
	log "[dry-run] would run tools/verify.sh and \"lune run tools/cloud/selftest.luau --full\" first (skipped in a dry run)"
else
	log "== verify (tools/verify.sh builds $GAME_FILE and $SPEC_FILE)"
	tools/verify.sh >&2 || die "$CLOUD_EXIT_USAGE" "tools/verify.sh failed. Nothing was uploaded."
	log "== selftest of the spec run on the build machine"
	lune run tools/cloud/selftest.luau --full >&2 || die "$CLOUD_EXIT_USAGE" "the selftest failed. Nothing was uploaded."
fi
# The copies that are uploaded: what was just verified, whatever another session builds meanwhile.
if [ -f "$SPEC_FILE" ] && [ -f "$GAME_FILE" ]; then
	SPEC_COPY="$CLOUD_TMP/specs.rbxl"
	GAME_COPY="$CLOUD_TMP/game.rbxl"
	cp "$SPEC_FILE" "$SPEC_COPY"
	cp "$GAME_FILE" "$GAME_COPY"
fi

# 2. Upload the spec place ----------------------------------------------------------------------------------
TASK_FLAGS=()
case "$MODE" in
	second-place)
		log "== mode: second place $ROBLOX_SPECS_PLACE_ID. The DEV place is not touched."
		UPLOAD_FLAGS=(--place-id "$ROBLOX_SPECS_PLACE_ID")
		TASK_FLAGS=(--place-id "$ROBLOX_SPECS_PLACE_ID")
		;;
	saved)
		log "== mode: a saved, unpublished version of the DEV place. The published game does not change."
		UPLOAD_FLAGS=(--saved)
		;;
	published)
		log "== mode: PUBLISH OVER THE DEV PLACE. Until the game is put back, the game is an empty place."
		UPLOAD_FLAGS=()
		;;
esac
# "maybe" until publish.sh says how it went: a timeout can leave the spec place uploaded.
UPLOADED=maybe
if SPEC_VERSION="$(tools/cloud/publish.sh ${PASS[@]+"${PASS[@]}"} --no-verify --place-file "$SPEC_COPY" ${UPLOAD_FLAGS[@]+"${UPLOAD_FLAGS[@]}"})"; then
	UPLOADED=1
else
	UPLOAD_STATUS=$?
	# 2: stopped before sending. 5: Roblox refused the upload or did not accept it. Either way nothing new is
	# on the place, so there is nothing to put back.
	case "$UPLOAD_STATUS" in "$CLOUD_EXIT_USAGE" | "$CLOUD_EXIT_NOT_UPLOADED") UPLOADED=0 ;; esac
	exit "$UPLOAD_STATUS"
fi
[ "$CLOUD_DRY_RUN" = 0 ] || SPEC_VERSION="{version}"

# 3. Run the specs in it ------------------------------------------------------------------------------------
STATUS=0
if [ "$CLOUD_DRY_RUN" = 1 ]; then
	tools/cloud/task.sh --dry-run ${TASK_FLAGS[@]+"${TASK_FLAGS[@]}"} tools/cloud/tasks/run_specs.luau "$SPEC_VERSION"
else
	tools/cloud/task.sh ${TASK_FLAGS[@]+"${TASK_FLAGS[@]}"} tools/cloud/tasks/run_specs.luau "$SPEC_VERSION" || STATUS=$?
fi
if [ "$STATUS" = "$CLOUD_EXIT_HTTP" ] && [ "$MODE" = "saved" ]; then
	log "== The task could not be created or read on saved version $SPEC_VERSION (the error is above)."
	log "== This was the unconfirmed point: can a task run on a version that was saved but not published?"
	log "== If the error says the version does not exist or cannot be used, the answer is no. Then either"
	log "==   add a second place, not open to the public, and set ROBLOX_SPECS_PLACE_ID (the game is never"
	log "==   touched). --publish-over-dev is refused from R0 on: it would publish the board answers."
fi
exit "$STATUS"
