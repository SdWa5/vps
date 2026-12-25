#!/usr/bin/env bash
#
# Write records into the live Shopware shop from a JSON file.
#
# The file is the body of Shopware's own sync API: a list of operations, each
# with entity, action "upsert" or "delete" and payload, the records with their
# ids. Translations are keyed by locale (en-GB, de-DE). An id the shop does not
# know creates the record. Shopware writes the whole file in one transaction.
#
# The script is idempotent. It reads every record first and names each field
# that would change with its old and new value. It writes to production, so it
# is **dry-run by default** and a human starts it.
#
# Usage:
#   tools/shopware/sync.sh FILE.json           show what would change
#   tools/shopware/sync.sh FILE.json --apply   write it
#   tools/shopware/sync.sh FILE.json --undo OLD.json
#                                              also save what the shop holds now, as a
#                                              file for this script that takes FILE back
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
UNDO=""
while (( $# )); do
    case "$1" in
        --apply) APPLY=1 ;;
        --undo) UNDO="${2:-}"; [[ -n "$UNDO" ]] || die "--undo needs a file name"; shift ;;
        -h|--help) sw_usage; exit 0 ;;
        -*) die "unknown option: ${1}. Try --help." ;;
        *) [[ -z "$FILE" ]] || die "only one file, got $FILE and $1"; FILE="$1" ;;
    esac
    shift
done
[[ -n "$FILE" ]] || die "no file. Try --help."
jq -e 'all(.[]; (.action | IN("upsert", "delete")) and all(.payload[]; has("id")))' "$FILE" >/dev/null 2>&1 \
    || die "$FILE is no list of upserts and deletes whose records all have an id"
if [[ -n "$UNDO" ]]; then
    # After the write the shop holds the new values, so a second run would save those.
    [[ ! -e "$UNDO" ]] || die "$UNDO exists, and it may be the only copy of the old values"
    jq -e 'all(.[]; .action == "upsert")' "$FILE" >/dev/null || die "a delete cannot be taken back"
fi

# Reads a search answer on standard input, too long for an argument, and prints
# {id, path, old, new} for every field that OPERATION names, one per line. The
# old id of a record the shop does not know is null. Shopware answers
# translations as rows, the file names them by locale.
fields_of() {
    jq -c --argjson operation "$1" --argjson locales "$LOCALES" '
        def keyed: walk(if type == "object" and (.translations | type) == "array"
            then .translations |= (map({($locales[.languageId]): .}) | add) else . end);
        .data as $rows
        | $operation.payload[] as $want
        | (first($rows[] | select(.id == $want.id)) // {} | keyed) as $have
        | if $operation.action == "delete"
          then $have | select(.id) | {id, path: ["id"], old: .id, new: null}
          else $want
              | paths(type != "object" and type != "array") as $path
              | {id, path: $path, old: ($have | getpath($path)), new: getpath($path)}
          end'
}

# Turns those lines into operations that restore ENTITY: the old values of a
# record that was there, and the removal of one that was not. It takes unchanged
# fields too, because Shopware replaces a JSON field such as config as a whole.
undo_of() {
    jq -cs --arg entity "$1" '
        group_by(.id)
        | map(reduce .[] as $field ({id: .[0].id}; setpath(["old"] + $field.path; $field.old)))
        | {entity: $entity, action: "upsert", payload: map(.old | select(.id))},
          {entity: $entity, action: "delete", payload: map(select(.old.id | not) | {id})}
        | select(.payload != [])'
}

sw_auth
printf 'Shopware at %s\n' "$SW_API_URL"
(( APPLY )) || printf 'Dry run. Nothing is written. Pass --apply to write.\n'

LOCALES="$(sw_api POST /search/language '{"associations":{"locale":{}}}' \
    | jq -c '[.data[] | {(.id): .locale.code}] | add')"

CHANGED=0
RESTORE=""
while IFS= read -r operation; do
    entity="$(jq -r .entity <<<"$operation")"
    query="$(jq -c '{ids: [.payload[].id]} + (if any(.payload[]; has("translations"))
        then {associations: {translations: {}}} else {} end)' <<<"$operation")"
    answer="$(sw_api POST "/search/${entity//_/-}" "$query")"
    jq -e '.data' <<<"$answer" >/dev/null 2>&1 || die "reading $entity failed: $answer"
    # Captured first, because a failure inside < <(…) would pass unnoticed.
    fields="$(fields_of "$operation" <<<"$answer")"
    RESTORE+="$(undo_of "$entity" <<<"$fields")"$'\n'
    changes="$(jq -r 'select(.old != .new)
        | "\(.id[0:8]) \(.path | join(".")): \(.old | tojson) -> \(.new | tojson)"' <<<"$fields")"
    [[ -n "$changes" ]] || continue
    while IFS= read -r change; do
        sw_report set "$entity $change"
        CHANGED=$((CHANGED + 1))
    done <<<"$changes"
done < <(jq -c '.[]' "$FILE")

if [[ -n "$UNDO" ]]; then
    # Values first, because a restored record may still point at one that goes.
    jq -s 'sort_by(.action) | reverse' <<<"$RESTORE" > "$UNDO"
    printf 'What takes this back is in %s.\n' "$UNDO"
fi

if (( APPLY && CHANGED )); then
    sw_write_ok "$(sw_api POST /_action/sync "$(jq -c . "$FILE")")" "$FILE"
    sw_write_ok "$(sw_api DELETE /_action/cache)" "cache clear"
fi
printf '%d fields %s.\n' "$CHANGED" "$( (( APPLY )) && echo written || echo "to change")"
