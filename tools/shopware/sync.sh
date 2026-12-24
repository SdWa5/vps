#!/usr/bin/env bash
#
# Write records into the live Shopware shop from a JSON file.
#
# The file is the body of Shopware's own sync API: a list of operations, each
# with entity, action "upsert" and payload, the records with their ids.
# Translations are keyed by locale (en-GB, de-DE). An id the shop does not know
# creates the record. Shopware writes the whole file in one transaction.
#
# The script is idempotent. It reads every record first and names each field
# that would change with its old and new value. It writes to production, so it
# is **dry-run by default** and a human starts it.
#
# Usage:
#   tools/shopware/sync.sh FILE.json           show what would change
#   tools/shopware/sync.sh FILE.json --apply   write it
#   tools/shopware/sync.sh --help
#
# tools/shopware/sync/docs-and-search.json is the worked example.
#
# Environment:
#   SHOPWARE_MCP_CONFIG   json holding the api credentials,
#                         default ~/.claude.json
#   SW_API_URL, SW_API_CLIENT_ID, SW_API_CLIENT_SECRET
#                         override the config file entirely

set -euo pipefail

# shellcheck source=tools/shopware/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

APPLY=0
FILE=""
for arg in "$@"; do
    case "$arg" in
        --apply) APPLY=1 ;;
        -h|--help) sw_usage; exit 0 ;;
        -*) die "unknown option: ${arg}. Try --help." ;;
        *) [[ -z "$FILE" ]] || die "only one file, got $FILE and $arg"; FILE="$arg" ;;
    esac
done
[[ -n "$FILE" ]] || die "no file. Try --help."
jq -e 'all(.[]; .action == "upsert" and all(.payload[]; has("id")))' "$FILE" >/dev/null 2>&1 \
    || die "$FILE is no list of upserts whose records all have an id"

# Reads a search answer on standard input, too long for an argument, and prints
# "id field: old -> new" for every field of OPERATION that differs from it.
# Shopware answers translations as rows, the file names them by locale.
differences() {
    jq -r --argjson operation "$1" --argjson locales "$LOCALES" '
        def keyed: walk(if type == "object" and (.translations | type) == "array"
            then .translations |= (map({($locales[.languageId]): .}) | add) else . end);
        .data as $rows
        | $operation.payload[] as $want
        | (first($rows[] | select(.id == $want.id)) // {} | keyed) as $have
        | $want
        | paths(type != "object" and type != "array") as $path
        | select(($have | getpath($path)) != getpath($path))
        | "\($want.id[0:8]) \($path | join(".")): \($have | getpath($path) | tojson) -> \(getpath($path) | tojson)"'
}

sw_auth
printf 'Shopware at %s\n' "$SW_API_URL"
(( APPLY )) || printf 'Dry run. Nothing is written. Pass --apply to write.\n'

LOCALES="$(sw_api POST /search/language '{"associations":{"locale":{}}}' \
    | jq -c '[.data[] | {(.id): .locale.code}] | add')"

CHANGED=0
while IFS= read -r operation; do
    entity="$(jq -r .entity <<<"$operation")"
    query="$(jq -c '{ids: [.payload[].id]} + (if any(.payload[]; has("translations"))
        then {associations: {translations: {}}} else {} end)' <<<"$operation")"
    answer="$(sw_api POST "/search/${entity//_/-}" "$query")"
    jq -e '.data' <<<"$answer" >/dev/null 2>&1 || die "reading $entity failed: $answer"
    # Captured first, because a failure inside < <(…) would pass unnoticed.
    changes="$(differences "$operation" <<<"$answer")"
    [[ -n "$changes" ]] || continue
    while IFS= read -r change; do
        sw_report set "$entity $change"
        CHANGED=$((CHANGED + 1))
    done <<<"$changes"
done < <(jq -c '.[]' "$FILE")

if (( APPLY && CHANGED )); then
    sw_write_ok "$(sw_api POST /_action/sync "$(jq -c . "$FILE")")" "$FILE"
    sw_write_ok "$(sw_api DELETE /_action/cache)" "cache clear"
fi
printf '%d fields %s.\n' "$CHANGED" "$( (( APPLY )) && echo written || echo "to change")"
