#!/usr/bin/env bash
# Shared by publish.sh, task.sh and specs.sh. Source it; it does nothing when run on its own.
#
# What lives here: reading the two ids, the API key header, and one function that sends a request with
# curl, prints it instead when --dry-run is on, waits out HTTP 429, and stops with a clear sentence on
# anything else. Endpoints, field names, scopes and limits were taken from the Open Cloud description
# (creator-docs, reference/cloud/openapi.json, commit of 2026-12-12) and are quoted next to each call.
#
# Used against Roblox on 2026-12-15 (publish of place version 5, SMOKE-1, SMOKE-2; vault note "Verified in
# Engine"). Changed since then; the changes are checked only against tools/cloud/mock_cloud.luau.

# jq for Windows writes CRLF line ends, and "$(jq -r ...)" then keeps a carriage return on every value (an id
# "job-1" arrives as "job-1\r"). --binary turns that off; it exists for exactly this case. Only where cygpath
# exists (Git Bash, Cygwin), so other machines run jq unchanged.
if command -v cygpath >/dev/null 2>&1; then
	jq() { command jq --binary "$@"; }
fi

CLOUD_API="https://apis.roblox.com" # openapi.json: servers[0].url
CLOUD_DIR="tools/cloud"
CLOUD_OUT="build/cloud"

# Exit codes used by every script in this folder.
# shellcheck disable=SC2034  # the scripts that source this file use them
CLOUD_EXIT_FAILED=1  # Roblox ran it and the answer is "no": a failed publish, a FAILED task, a result that is not ok
CLOUD_EXIT_USAGE=2   # a missing id, a missing file, a bad argument
CLOUD_EXIT_TIMEOUT=3 # gave up waiting
CLOUD_EXIT_HTTP=4    # the request could not be made or was refused (network, 401, 403, 404, 5xx)
# shellcheck disable=SC2034  # used by publish.sh and specs.sh
CLOUD_EXIT_NOT_UPLOADED=5 # publish.sh only: Roblox refused the upload or did not accept it, so nothing new is on the place

CLOUD_DRY_RUN="${CLOUD_DRY_RUN:-0}"
CLOUD_MAX_RETRIES="${CLOUD_MAX_RETRIES:-6}" # per request, for 429 and for 5xx on requests that are safe to repeat
CLOUD_STATUS=""
CLOUD_BODY=""
CLOUD_SCOPE_HINT=""
CLOUD_TMP=""
# "auto": the key from ROBLOX_API_KEY when it is set, else a placeholder for the proxy to replace.
# "placeholder": always the placeholder. "none": no x-api-key header at all. check_access.sh uses the last two.
CLOUD_KEY_MODE="auto"
# 1: a refused request (4xx, or 5xx after the retries) makes cloud_request return 1 instead of ending the script.
CLOUD_SOFT=0
# The exit code for a request Roblox answered with a refusal (4xx other than 429). publish.sh sets it to
# CLOUD_EXIT_NOT_UPLOADED for the upload itself, so that specs.sh knows nothing reached the place.
CLOUD_REFUSED_EXIT=""
# The record of the last game build published to the DEV place: {placeId, version, sha256, bytes, at, ...}.
# It is committed (ids, a version number and a hash are not secrets) so that every session can see which
# files are live. task.sh uses it to warn when the files have changed since that version.
CLOUD_LIVE_RECORD="tools/cloud/live.json"

log() { printf '%s\n' "$*" >&2; }

die() {
	local code="$1"
	shift
	log "error: $*"
	exit "$code"
}

CLOUD_PROTO="=https"
CLOUD_MOCK=0

cloud_cleanup() {
	[ -z "$CLOUD_TMP" ] || rm -rf "$CLOUD_TMP"
}

cloud_init() {
	CLOUD_TMP="$(mktemp -d "${TMPDIR:-/tmp}/glowyard-cloud.XXXXXX")"
	trap cloud_cleanup EXIT
	local tool
	for tool in curl jq sha256sum; do
		command -v "$tool" >/dev/null 2>&1 || die "$CLOUD_EXIT_USAGE" "$tool is not installed"
	done
	# For testing these scripts against tools/cloud/mock_cloud.luau, a stand-in on this machine. Nothing
	# else is accepted, the real key is never sent to it, and its records are kept apart from real ones.
	if [ -n "${ROBLOX_API_BASE:-}" ]; then
		if [[ "$ROBLOX_API_BASE" =~ ^http://127\.0\.0\.1:[0-9]{2,5}$ ]]; then
			CLOUD_API="$ROBLOX_API_BASE"
			CLOUD_PROTO="=http"
			CLOUD_MOCK=1
			CLOUD_OUT="build/cloud/mock"
			# shellcheck disable=SC2034  # used by publish.sh and task.sh
			CLOUD_LIVE_RECORD="$CLOUD_OUT/live.json"
			log "NOTE: talking to a local stand-in at $CLOUD_API, not to Roblox. Records go to $CLOUD_OUT."
		else
			die "$CLOUD_EXIT_USAGE" "ROBLOX_API_BASE may only be http://127.0.0.1:<port>, the local stand-in used to test these scripts"
		fi
	fi
	mkdir -p "$CLOUD_OUT"
}

# Reads ROBLOX_UNIVERSE_ID, ROBLOX_PLACE_ID and ROBLOX_SPECS_PLACE_ID from tools/cloud/dev.env unless
# they are already in the environment. The file is parsed, never executed.
cloud_load_config() {
	local file="${ROBLOX_ENV_FILE:-$CLOUD_DIR/dev.env}"
	local line key value
	[ -f "$file" ] || return 0
	while IFS= read -r line || [ -n "$line" ]; do
		line="${line%%#*}"
		case "$line" in *=*) ;; *) continue ;; esac
		key="${line%%=*}"
		key="${key#"${key%%[![:space:]]*}"}" # leading blanks
		key="${key#export }"                 # "export NAME=value" is read as "NAME=value"
		key="$(printf '%s' "$key" | tr -d '[:space:]')"
		value="$(printf '%s' "${line#*=}" | tr -d '[:space:]"'"'")"
		case "$key" in
			ROBLOX_UNIVERSE_ID | ROBLOX_PLACE_ID | ROBLOX_SPECS_PLACE_ID)
				if [ -z "${!key:-}" ]; then
					printf -v "$key" '%s' "$value"
				fi
				;;
			ROBLOX_API_KEY)
				[ -z "$value" ] || die "$CLOUD_EXIT_USAGE" "$file holds an API key. Remove it now: a key must never be in a file. See tools/cloud/README.md."
				;;
			*)
				# Only the name is printed, never the value: an unknown line might be a key under another name.
				die "$CLOUD_EXIT_USAGE" "$file has a line this tool does not know (${key:-an empty name}). Only ROBLOX_UNIVERSE_ID, ROBLOX_PLACE_ID and ROBLOX_SPECS_PLACE_ID belong there. A key must never be in a file."
				;;
		esac
	done <"$file"
}

# cloud_need_id NAME: the variable must hold digits. In a dry run a missing id becomes a visible placeholder.
cloud_need_id() {
	local name="$1"
	local value="${!name:-}"
	if [ -z "$value" ]; then
		if [ "$CLOUD_DRY_RUN" = 1 ]; then
			printf -v "$name" '%s' "{$name}"
			return 0
		fi
		die "$CLOUD_EXIT_USAGE" "$name is not set. Put it in $CLOUD_DIR/dev.env (it is not a secret) or in the environment. See tools/cloud/README.md."
	fi
	case "$value" in
		*[!0-9]*) die "$CLOUD_EXIT_USAGE" "$name must be a number, got \"$value\"" ;;
	esac
}

# The key never appears in a file, on a command line or in output. In this container the network proxy
# adds the real x-api-key header for apis.roblox.com, so a placeholder is sent unless ROBLOX_API_KEY is set.
cloud_key_from_env() {
	[ "$CLOUD_KEY_MODE" = auto ] && [ -n "${ROBLOX_API_KEY:-}" ] && [ "$CLOUD_MOCK" = 0 ]
}

# Piped into curl's standard input (--header @-), so the key is not on curl's command line either. Not a
# process substitution (--header @<(...)): curl for Windows cannot open the /proc/.../fd path Git Bash gives it.
cloud_key_header() {
	if [ "$CLOUD_KEY_MODE" = none ]; then
		return 0
	elif cloud_key_from_env; then
		printf 'x-api-key: %s\n' "$ROBLOX_API_KEY"
	else
		printf 'x-api-key: PLACEHOLDER_THE_NETWORK_PROXY_ADDS_THE_KEY\n'
	fi
}

cloud_key_description() {
	if [ "$CLOUD_KEY_MODE" = none ]; then
		printf '(no x-api-key header is sent)'
	elif cloud_key_from_env; then
		printf 'x-api-key: ******** (from ROBLOX_API_KEY in the environment, %s characters, not shown)' "${#ROBLOX_API_KEY}"
	else
		printf 'x-api-key: PLACEHOLDER_THE_NETWORK_PROXY_ADDS_THE_KEY (no key is sent from here)'
	fi
}

cloud_sha256() { sha256sum "$1" | cut -d' ' -f1; }

cloud_file_summary() {
	local file="$1"
	if [ -f "$file" ]; then
		printf '%s bytes, sha256 %s' "$(wc -c <"$file" | tr -d ' ')" "$(cloud_sha256 "$file")"
	else
		printf 'not built yet'
	fi
}

# Prints one request the way it would be sent. The lines come from the same argument list curl would get.
cloud_print_request() {
	local method="$1" url="$2"
	shift 2
	log "[dry-run] $method $url"
	log "[dry-run]   header  $(cloud_key_description)"
	local file
	while [ "$#" -gt 0 ]; do
		case "$1" in
			--header)
				log "[dry-run]   header  $2"
				shift 2
				;;
			--form-string)
				log "[dry-run]   form    $2   (text field)"
				shift 2
				;;
			--form)
				file="${2#*=@\"}"
				file="${file%%\"*}"
				log "[dry-run]   form    $2   (file: $(cloud_file_summary "$file"))"
				shift 2
				;;
			--data-binary)
				file="${2#@}"
				if [ -f "$file" ] && jq -e 'type == "object"' "$file" >/dev/null 2>&1; then
					# Long strings (the script) are replaced by their length so the summary stays readable.
					log "[dry-run]   body    $(jq -c 'with_entries(if (.value | type) == "string" and (.value | length) > 120 then .value = "<\(.value | length) characters, starts: \(.value[0:60] | tojson)>" else . end)' "$file")"
				else
					log "[dry-run]   body    the bytes of $file ($(cloud_file_summary "$file"))"
				fi
				shift 2
				;;
			*)
				log "[dry-run]   curl    $1"
				shift
				;;
		esac
	done
	[ -z "$CLOUD_SCOPE_HINT" ] || log "[dry-run]   needs   $CLOUD_SCOPE_HINT"
}

# Seconds to wait after a 429: the retry-after header when it is a number, else 5, 10, 20, 40, 60, 60.
cloud_retry_delay() {
	local headers="$1" attempt="$2"
	local after
	after="$(tr -d '\r' <"$headers" | awk -F': *' 'tolower($1) == "retry-after" { print $2; exit }')"
	case "$after" in
		'' | *[!0-9]*) after=$((5 * (1 << (attempt - 1)))) ;;
	esac
	[ "$after" -ge 1 ] || after=1
	[ "$after" -le 60 ] || after=60
	printf '%s' "$after"
}

# curl for Windows opens the file named after "@" itself, and Git Bash only translates a path that is a whole
# argument, so @/c/... or @/tmp/... inside --data-binary and --form would not open. Where cygpath exists (Git
# Bash, Cygwin) those paths become C:/... first; elsewhere the arguments pass through unchanged.
# Leaves the arguments in CLOUD_CURL_ARGS.
cloud_native_file_args() {
	CLOUD_CURL_ARGS=()
	local previous="" arg path rest
	for arg in "$@"; do
		if command -v cygpath >/dev/null 2>&1; then
			case "$previous:$arg" in
				--data-binary:@/*)
					arg="@$(cygpath -m "${arg#@}")"
					;;
				--form:*=@\"/*)
					path="${arg#*=@\"}"
					rest="${path#*\"}"
					path="${path%%\"*}"
					arg="${arg%%=@\"*}=@\"$(cygpath -m "$path")\"$rest"
					;;
			esac
		fi
		CLOUD_CURL_ARGS+=("$arg")
		previous="$arg"
	done
}

# cloud_request <max seconds> <METHOD> <url> [extra curl arguments that describe the body]
# Success (HTTP 2xx): returns 0, CLOUD_STATUS holds the status and CLOUD_BODY names a file with the body.
# In a dry run it prints the request and returns 0 with an empty JSON object as the body.
# Everything else ends the script: 429 is retried first, so is 503, and so are 5xx and network errors on GET.
# With CLOUD_SOFT=1 a refused request returns 1 instead, with CLOUD_STATUS and CLOUD_BODY set.
cloud_request() {
	local max_time="$1" method="$2" url="$3"
	shift 3
	CLOUD_BODY="$CLOUD_TMP/body.$RANDOM"
	local headers="$CLOUD_TMP/headers" errors="$CLOUD_TMP/curl-errors"

	if [ "$CLOUD_DRY_RUN" = 1 ]; then
		cloud_print_request "$method" "$url" "$@"
		printf '{}' >"$CLOUD_BODY"
		CLOUD_STATUS=200
		return 0
	fi

	cloud_native_file_args "$@"
	local attempt=1 curl_exit delay
	while :; do
		curl_exit=0
		# No --location: a redirect would carry the key header to another address. No --insecure, ever.
		CLOUD_STATUS="$(cloud_key_header | curl --silent --show-error --proto "$CLOUD_PROTO" --noproxy 127.0.0.1 \
			--connect-timeout 20 --max-time "$max_time" \
			--request "$method" --header @- \
			--dump-header "$headers" --output "$CLOUD_BODY" --write-out '%{http_code}' \
			"${CLOUD_CURL_ARGS[@]}" "$url" 2>"$errors")" || curl_exit=$?

		if [ "$curl_exit" -ne 0 ]; then
			if grep -q -i -E 'CONNECT tunnel failed|response 40[37]' "$errors"; then
				log "$(cat "$errors")"
				die "$CLOUD_EXIT_HTTP" "the network proxy refused the connection to apis.roblox.com. The host is probably not allowed for this environment yet (owner step: approve apis.roblox.com). Not retried."
			fi
			if [ "$method" = GET ] && [ "$attempt" -lt "$CLOUD_MAX_RETRIES" ]; then
				log "  network error on $method (curl exit $curl_exit), trying again in 5 s: $(head -c 300 "$errors")"
				sleep 5
				attempt=$((attempt + 1))
				continue
			fi
			log "$(cat "$errors")"
			[ "$curl_exit" -ne 28 ] || die "$CLOUD_EXIT_TIMEOUT" "$method $url did not finish within $max_time s"
			die "$CLOUD_EXIT_HTTP" "$method $url could not be sent (curl exit $curl_exit)"
		fi

		case "$CLOUD_STATUS" in
			2??) return 0 ;;
			429)
				[ "$attempt" -lt "$CLOUD_MAX_RETRIES" ] || die "$CLOUD_EXIT_HTTP" "$method $url is still rate limited (HTTP 429) after $attempt tries: $(head -c 600 "$CLOUD_BODY")"
				delay="$(cloud_retry_delay "$headers" "$attempt")"
				log "  HTTP 429 (rate limit, or ten unfinished tasks on the place). Waiting $delay s, try $attempt of $CLOUD_MAX_RETRIES."
				sleep "$delay"
				;;
			503 | 5??)
				if { [ "$CLOUD_STATUS" = 503 ] || [ "$method" = GET ]; } && [ "$attempt" -lt "$CLOUD_MAX_RETRIES" ]; then
					delay="$(cloud_retry_delay "$headers" "$attempt")"
					log "  HTTP $CLOUD_STATUS from Roblox. Waiting $delay s, try $attempt of $CLOUD_MAX_RETRIES."
					sleep "$delay"
				else
					[ "$CLOUD_SOFT" = 0 ] || return 1
					die "$CLOUD_EXIT_HTTP" "$method $url answered HTTP $CLOUD_STATUS: $(head -c 1000 "$CLOUD_BODY")"
				fi
				;;
			*)
				[ "$CLOUD_SOFT" = 0 ] || return 1
				log "Roblox answered: $(head -c 1000 "$CLOUD_BODY")"
				local refused="${CLOUD_REFUSED_EXIT:-$CLOUD_EXIT_HTTP}"
				case "$CLOUD_STATUS" in
					401) die "$refused" "HTTP 401 for $method $url: no usable credentials arrived at Roblox. Run tools/cloud/check_access.sh --diagnose. (README, \"If Roblox refuses the key\".)" ;;
					403) die "$refused" "HTTP 403 for $method $url. Roblox answers 403 both for a key it does not accept (\"Invalid authentication data provided\") and for a good key without the permission for this call (needed: ${CLOUD_SCOPE_HINT:-see the README}). Run tools/cloud/check_access.sh --diagnose. (README, \"If Roblox refuses the key\".)" ;;
					404) die "$refused" "HTTP 404 for $method $url: check the Universe ID, the Place ID and the version number." ;;
					*) die "$refused" "$method $url answered HTTP $CLOUD_STATUS." ;;
				esac
				;;
		esac
		attempt=$((attempt + 1))
	done
}

# cloud_wait_or_timeout <deadline as epoch seconds> <seconds to sleep> <what is being waited for>
cloud_wait_or_timeout() {
	local deadline="$1" pause="$2" what="$3"
	if [ "$(date +%s)" -ge "$deadline" ]; then
		die "$CLOUD_EXIT_TIMEOUT" "gave up waiting for $what"
	fi
	sleep "$pause"
}
