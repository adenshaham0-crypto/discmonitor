#!/usr/bin/env bash
# Uploads a place file to the DEV place through Open Cloud and prints the new version number.
#
#   tools/cloud/publish.sh                 verify, build, publish build/game.rbxl, wait, print the version
#   tools/cloud/publish.sh --dry-run       print the exact requests, send nothing, build nothing
#
# Options:
#   --saved             save a new version without publishing it (the live game does not change)
#   --place-file FILE   upload FILE as it is, instead of building build/game.rbxl
#   --place-id ID       upload to this place instead of ROBLOX_PLACE_ID
#   --as-game           the --place-file is a copy of the game build (specs.sh uses this to put the game back),
#                       so a publish of it is recorded as the live game build
#   --no-verify         skip tools/verify.sh (specs.sh uses this after it has verified once)
#   --legacy            use the older publish endpoint (see below) if the Assets one is refused
#   --wait SECONDS      how long to wait for Roblox to finish the upload (default 300)
#
# Output: progress goes to stderr. The only thing on stdout is the version number, so
#   N=$(tools/cloud/publish.sh)   works. Exit codes are in tools/cloud/lib.sh; 5 means Roblox refused the
#   upload or did not accept it, so nothing new is on the place.
# It also writes build/cloud/last-upload.json, and tools/cloud/live.json (committed) when the game build was
# published. The file is copied once, right after the verify, and only that copy is hashed and uploaded, so a
# build by another session in the meantime cannot change what is sent.
#
# Requests (openapi.json operationId, scope, documented limit, stability):
#   PATCH /assets/v1/assets/{placeId}           Assets_UpdateAsset    universe:publish, or universe-places:write
#                                               for --saved           120/min   BETA
#   GET   /assets/v1/operations/{operationId}   Assets_GetOperation   same scopes   300/min   BETA
#   --legacy: POST /universes/v1/{universeId}/places/{placeId}/versions?versionType=Published|Saved
#                                               Places_CreatePlaceVersionApiKey   universe-places:write   30/min   BETA
# The form fields are the ones in cloud/guides/usage-place-publishing.md ("Publish a place").
#
# Used against Roblox on 2026-12-15: place version 5 was published with it (vault note "Verified in Engine").
# The snapshot, --as-game, exit code 5 and the committed live record came afterwards and have only been run
# against tools/cloud/mock_cloud.luau.
set -euo pipefail
cd "$(dirname "$0")/../.."
# shellcheck source=tools/cloud/lib.sh
source tools/cloud/lib.sh

PLACE_FILE=""
PLACE_ID_OVERRIDE=""
PUBLISHED=true
VERIFY=1
LEGACY=0
AS_GAME=0
WAIT_SECONDS=300

while [ "$#" -gt 0 ]; do
	case "$1" in
		--dry-run) CLOUD_DRY_RUN=1 ;;
		--saved) PUBLISHED=false ;;
		--no-verify) VERIFY=0 ;;
		--legacy) LEGACY=1 ;;
		--as-game) AS_GAME=1 ;;
		--place-file)
			PLACE_FILE="${2:-}"
			shift
			;;
		--place-id)
			PLACE_ID_OVERRIDE="${2:-}"
			shift
			;;
		--wait)
			WAIT_SECONDS="${2:-}"
			shift
			;;
		-h | --help)
			awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
			exit 0
			;;
		*) die "$CLOUD_EXIT_USAGE" "unknown argument \"$1\" (try --help)" ;;
	esac
	shift
done
case "$WAIT_SECONDS" in '' | *[!0-9]*) die "$CLOUD_EXIT_USAGE" "--wait needs a number of seconds" ;; esac

cloud_init
cloud_load_config
# A record from an earlier run must never be mistaken for this one.
rm -f "$CLOUD_OUT/last-operation.json"
if [ -n "$PLACE_ID_OVERRIDE" ]; then
	ROBLOX_PLACE_ID="$PLACE_ID_OVERRIDE"
fi
cloud_need_id ROBLOX_PLACE_ID
if [ "$LEGACY" = 1 ]; then
	cloud_need_id ROBLOX_UNIVERSE_ID
fi

# 1. Verify and build ---------------------------------------------------------------------------------------
GAME_FILE="build/game.rbxl"
if [ "$CLOUD_DRY_RUN" = 1 ]; then
	log "[dry-run] would run tools/verify.sh and build $GAME_FILE first (skipped in a dry run)"
elif [ "$VERIFY" = 1 ]; then
	log "== verify (tools/verify.sh)"
	tools/verify.sh >&2 || die "$CLOUD_EXIT_USAGE" "tools/verify.sh failed. Nothing was uploaded."
elif [ -z "$PLACE_FILE" ]; then
	mkdir -p build
	rojo build default.project.json -o "$GAME_FILE" >&2
fi
[ -n "$PLACE_FILE" ] || PLACE_FILE="$GAME_FILE"
case "$PLACE_FILE" in
	*\"* | *\\* | *\;* | *,*) die "$CLOUD_EXIT_USAGE" "the place file path may not contain quotes, backslashes, commas or semicolons" ;;
esac
if [ "$CLOUD_DRY_RUN" = 0 ] && [ ! -s "$PLACE_FILE" ]; then
	die "$CLOUD_EXIT_USAGE" "$PLACE_FILE does not exist or is empty"
fi
# Other sessions rebuild build/game.rbxl whenever they run tools/verify.sh. Take a private copy now and use
# only the copy from here on: what is hashed is exactly what is sent.
UPLOAD_FILE="$PLACE_FILE"
SHA="unknown"
BYTES=0
if [ -f "$PLACE_FILE" ]; then
	UPLOAD_FILE="$CLOUD_TMP/upload.rbxl"
	cp "$PLACE_FILE" "$UPLOAD_FILE"
	SHA="$(cloud_sha256 "$UPLOAD_FILE")"
	BYTES="$(wc -c <"$UPLOAD_FILE" | tr -d ' ')"
fi
if [ "$PUBLISHED" = true ]; then
	log "== publish $PLACE_FILE ($BYTES bytes, sha256 $SHA) to place $ROBLOX_PLACE_ID"
else
	log "== save $PLACE_FILE ($BYTES bytes, sha256 $SHA) as an unpublished version of place $ROBLOX_PLACE_ID"
fi

# 2. Upload -------------------------------------------------------------------------------------------------
VERSION=""
IS_PUBLISHED=""
OPERATION=""
if [ "$LEGACY" = 1 ]; then
	# Places_CreatePlaceVersionApiKey: the body is the file, the answer is {"versionNumber": n} at once.
	VERSION_TYPE="Published"
	[ "$PUBLISHED" = true ] || VERSION_TYPE="Saved"
	CLOUD_SCOPE_HINT="universe-places:write"
	CLOUD_REFUSED_EXIT="$CLOUD_EXIT_NOT_UPLOADED"
	cloud_request 300 POST "$CLOUD_API/universes/v1/$ROBLOX_UNIVERSE_ID/places/$ROBLOX_PLACE_ID/versions?versionType=$VERSION_TYPE" \
		--header "Content-Type: application/octet-stream" \
		--data-binary "@$UPLOAD_FILE"
	CLOUD_REFUSED_EXIT=""
	if [ "$CLOUD_DRY_RUN" = 1 ]; then
		log "[dry-run] the answer would be {\"versionNumber\": N}"
		exit 0
	fi
	VERSION="$(jq -r '.versionNumber // empty' "$CLOUD_BODY")"
	IS_PUBLISHED="$PUBLISHED"
else
	# Assets_UpdateAsset. `published` must be true to publish; with false the upload is only saved.
	# The request field is text, so it goes through --form-string: curl must not read "@" or ";" in it.
	REQUEST_FIELD="$(jq -c -n --argjson id "$(printf '%s' "$ROBLOX_PLACE_ID" | jq -R 'tonumber? // .')" --argjson published "$PUBLISHED" \
		'{assetId: $id, assetType: "Place", published: $published}')"
	CLOUD_SCOPE_HINT="universe:publish"
	[ "$PUBLISHED" = true ] || CLOUD_SCOPE_HINT="universe-places:write"
	CLOUD_REFUSED_EXIT="$CLOUD_EXIT_NOT_UPLOADED"
	cloud_request 300 PATCH "$CLOUD_API/assets/v1/assets/$ROBLOX_PLACE_ID" \
		--form-string "request=$REQUEST_FIELD" \
		--form "fileContent=@\"$UPLOAD_FILE\";type=application/octet-stream"
	CLOUD_REFUSED_EXIT=""

	if [ "$CLOUD_DRY_RUN" = 1 ]; then
		log "[dry-run] the answer would be {\"path\": \"operations/{operationId}\"}, then, every 2 s for up to $WAIT_SECONDS s:"
		cloud_request 60 GET "$CLOUD_API/assets/v1/operations/{operationId}"
		log "[dry-run] until \"done\" is true; response.revisionId is the new version number"
		exit 0
	fi

	OPERATION="$(jq -r '(.path // "") | sub("^operations/"; "")' "$CLOUD_BODY")"
	[ -n "$OPERATION" ] || OPERATION="$(jq -r '.operationId // empty' "$CLOUD_BODY")"
	case "$OPERATION" in
		'' | *[!A-Za-z0-9._~=+:@%-]*) die "$CLOUD_EXIT_HTTP" "the upload was accepted but the answer names no usable operation: $(head -c 600 "$CLOUD_BODY")" ;;
	esac
	log "   accepted, operation $OPERATION. Waiting for Roblox to process it."

	# 3. Wait for the operation ---------------------------------------------------------------------------
	DEADLINE=$(($(date +%s) + WAIT_SECONDS))
	while [ "$(jq -r '.done // false' "$CLOUD_BODY")" != "true" ]; do
		cloud_wait_or_timeout "$DEADLINE" 2 "the upload to finish (operation $OPERATION, waited $WAIT_SECONDS s). It may still finish: check the place's version history."
		cloud_request 60 GET "$CLOUD_API/assets/v1/operations/$OPERATION"
	done
	cp "$CLOUD_BODY" "$CLOUD_OUT/last-operation.json"
	if [ "$(jq -r 'has("error")' "$CLOUD_BODY")" = "true" ]; then
		log "$(jq -c '.error' "$CLOUD_BODY")"
		if grep -q -i -E 'TeamCreate|Server is busy' "$CLOUD_BODY"; then
			log "Close Roblox Studio on this place (a Team Create session is open on it) and run again."
		fi
		die "$CLOUD_EXIT_NOT_UPLOADED" "Roblox did not accept the upload, so no new version exists: $(jq -r '.error | "\(.code // "no code"): \(.message // "no message")"' "$CLOUD_BODY")"
	fi
	VERSION="$(jq -r '.response.revisionId // empty' "$CLOUD_BODY")"
	IS_PUBLISHED="$(jq -r '.response.isPublished // false' "$CLOUD_BODY")"
fi

case "$VERSION" in
	'' | *[!0-9]*) die "$CLOUD_EXIT_FAILED" "the upload finished but no version number came back: $(head -c 600 "$CLOUD_BODY")" ;;
esac

# 4. Record and report --------------------------------------------------------------------------------------
RECORD_FILE="$PLACE_FILE"
[ "$AS_GAME" = 0 ] || RECORD_FILE="$GAME_FILE"
HEAD_COMMIT="$(git rev-parse --short HEAD 2>/dev/null || printf 'unknown')"
jq -n --arg place "$ROBLOX_PLACE_ID" --arg universe "${ROBLOX_UNIVERSE_ID:-}" --arg version "$VERSION" \
	--arg file "$RECORD_FILE" --arg sha "$SHA" --arg bytes "$BYTES" --arg operation "$OPERATION" \
	--argjson asked "$PUBLISHED" --arg published "$IS_PUBLISHED" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
	--arg head "$HEAD_COMMIT" \
	'{placeId: $place, universeId: $universe, version: ($version | tonumber), askedToPublish: $asked,
	  isPublished: ($published == "true"), file: $file, sha256: $sha, bytes: ($bytes | tonumber),
	  operation: $operation, at: $at, headCommit: $head,
	  note: "headCommit is the commit checked out when this was uploaded; the files may have held uncommitted changes. sha256 identifies the bytes."}' \
	>"$CLOUD_OUT/last-upload.json"

if [ "$PUBLISHED" = true ] && [ "$IS_PUBLISHED" != "true" ]; then
	die "$CLOUD_EXIT_FAILED" "version $VERSION was saved but Roblox reports it is NOT published (isPublished is $IS_PUBLISHED). The live game did not change."
fi
if [ "$PUBLISHED" = true ] && { [ "$PLACE_FILE" = "$GAME_FILE" ] || [ "$AS_GAME" = 1 ]; }; then
	cp "$CLOUD_OUT/last-upload.json" "$CLOUD_LIVE_RECORD"
	log "== version $VERSION is published. Recorded in $CLOUD_LIVE_RECORD (commit it); task.sh uses it by default."
elif [ "$PUBLISHED" = true ]; then
	log "== version $VERSION is published, and it is NOT the game build ($PLACE_FILE)."
else
	log "== version $VERSION is saved and not published. The live game did not change."
fi
printf '%s\n' "$VERSION"
