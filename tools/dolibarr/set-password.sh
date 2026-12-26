#!/usr/bin/env bash
#
# Set the password of one Dolibarr user through the REST API.
#
# The new password comes in on stdin, so it reaches neither the process list nor
# the terminal, and it is never printed. Dolibarr hashes it with the algorithm in
# MAIN_SECURITY_HASH_ALGO, copies it to the linked member and ends the user's open
# sessions. It keeps the user's API key.
#
# It writes to production, so it is **dry-run by default**, the same split
# set-address.sh uses.
#
# Usage:
#   tools/dolibarr/set-password.sh LOGIN                    show whom it would change
#   ... | tools/dolibarr/set-password.sh --apply LOGIN      set it
#   tools/dolibarr/set-password.sh --help
#
# Examples:
#   bw get password ID | tools/dolibarr/set-password.sh --apply LOGIN
#   openssl rand -base64 33 | tools/dolibarr/set-password.sh --apply LOGIN
#
# Environment: the same DOLIBARR_URL and DOLIBARR_TOKEN_FILE that doli.sh reads.
#   The key has to belong to an administrator.

set -uo pipefail

DOLIBARR_URL="${DOLIBARR_URL:-https://erp.sdwa5.org}"
DOLIBARR_TOKEN_FILE="${DOLIBARR_TOKEN_FILE:-$HOME/.config/sdwa5-dolibarr-token}"
DOLI_CURL_TIMEOUT="${DOLI_CURL_TIMEOUT:-30}"
API_ROOT="$DOLIBARR_URL/api/index.php"
MIN_LENGTH=12

APPLY=0
LOGIN=""

usage() { sed -n '3,23p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }
die() { printf 'set-password.sh: %s\n' "$*" >&2; exit 1; }

while (( $# )); do
    case "$1" in
        --apply) APPLY=1 ;;
        -h|--help) usage; exit 0 ;;
        -*) die "unknown option: $1. Try --help." ;;
        *) [[ -z "$LOGIN" ]] || die "one login at a time."; LOGIN="$1" ;;
    esac
    shift
done

[[ -n "$LOGIN" ]] || die "no login given. Try --help."
command -v jq >/dev/null 2>&1 || die "jq is required"
[[ -r "$DOLIBARR_TOKEN_FILE" ]] || die "no API key at $DOLIBARR_TOKEN_FILE. See docs/dolibarr.md."

# api METHOD PATH [CONFIG_LINE]: the body, then the HTTP status on a line of its
# own.
#
# The key and the request body go to curl through a config file on stdin, never
# as an argument. curl's own messages are dropped, because they can quote it.
api() {
    local method="$1" path="$2" extra="${3:-}"
    {
        printf 'header = "DOLAPIKEY: %s"\n' "$(cat "$DOLIBARR_TOKEN_FILE")"
        printf '%s\n' "$extra"
    } | curl --silent --config - \
        --max-time "$DOLI_CURL_TIMEOUT" \
        -X "$method" \
        --header 'Accept: application/json' \
        --header 'Content-Type: application/json' \
        --write-out '\n%{http_code}' \
        --url "$API_ROOT/$path" 2>/dev/null
}

response="$(api GET 'users?limit=500&properties=id,login')" || die "the request for the user list failed."
http_status="${response##*$'\n'}"
[[ "$http_status" == 200 ]] || die "Dolibarr refused the user list, HTTP $http_status."
id="$(printf '%s' "${response%$'\n'*}" \
    | jq -r --arg login "$LOGIN" 'if type == "array" then .[] | select(.login == $login) | .id else empty end')"
[[ "$id" =~ ^[0-9]+$ ]] || die "no single user with the login \"$LOGIN\"."

printf 'Dolibarr at %s\n' "$DOLIBARR_URL"
if (( ! APPLY )); then
    printf 'Dry run. Would set the password of %s (user %s). Pass --apply to write.\n' "$LOGIN" "$id"
    exit 0
fi

[[ ! -t 0 ]] || die "pipe the new password in, it is not read from the terminal."
password="$(cat)"
(( ${#password} >= MIN_LENGTH )) || die "the new password has fewer than $MIN_LENGTH characters."
[[ "$password" != *$'\n'* ]] || die "the new password has more than one line."

# The first tojson builds the request body. The second one quotes it the way a
# curl config file expects a value.
body="$(printf '%s' "$password" | jq -Rsr '{pass: .} | tojson | "data = " + tojson')"
response="$(api PUT "users/$id" "$body")" || die "the request failed, the password may be unchanged."
http_status="${response##*$'\n'}"

# A success answers with the user record. No answer is printed, because it holds
# personal data.
[[ "$http_status" == 200 ]] || die "Dolibarr refused, HTTP $http_status."
printf '%s' "${response%$'\n'*}" | jq -e --arg login "$LOGIN" '.login == $login' >/dev/null 2>&1 \
    || die "Dolibarr did not confirm the change, the password may have changed."

printf 'Set the password of %s (user %s).\n' "$LOGIN" "$id"
