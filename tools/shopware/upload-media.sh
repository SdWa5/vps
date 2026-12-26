#!/usr/bin/env bash
#
# Upload pictures into the media library of the live Shopware shop and print
# their ids, for the texts and records that show them.
#
# A picture whose file name exists in the library is not uploaded again, so a
# changed picture needs a new name. The names are unique across the whole shop
# and therefore carry a prefix such as sdwa5-hardware-.
#
# It writes to production, so it is **dry-run by default** and a human starts it.
#
# Usage:
#   tools/shopware/upload-media.sh FOLDER PICTURE...            show what is missing
#   tools/shopware/upload-media.sh FOLDER PICTURE... --apply    upload it
#   tools/shopware/upload-media.sh --help
#
# FOLDER is the name of a folder in the library, such as "CMS Media". How a text
# names a picture stands in docs/shopware/content-cms.md.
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
NAMES=()
for arg in "$@"; do
    case "$arg" in
        --apply) APPLY=1 ;;
        -h|--help) sw_usage; exit 0 ;;
        -*) die "unknown option: ${arg}. Try --help." ;;
        *) NAMES+=("$arg") ;;
    esac
done
(( ${#NAMES[@]} > 1 )) || die "a folder and at least one picture are needed. Try --help."
FOLDER="${NAMES[0]}"
PICTURES=("${NAMES[@]:1}")

for picture in "${PICTURES[@]}"; do
    [[ -r "$picture" ]] || die "cannot read $picture"
done

sw_auth
printf 'Shopware at %s\n' "$SW_API_URL"
(( APPLY )) || printf 'Dry run. Nothing is written. Pass --apply to write.\n'

FOLDER_ID="$(sw_api POST /search/media-folder "$(jq -cn --arg n "$FOLDER" \
    '{filter: [{type: "equals", field: "name", value: $n}]}')" \
    | jq -r 'if (.data | length) == 1 then .data[0].id else empty end')"
[[ -n "$FOLDER_ID" ]] || die "the library has no folder \"$FOLDER\", or more than one"

for picture in "${PICTURES[@]}"; do
    id="$(sw_media_for "$picture" "$FOLDER_ID")"
    printf '%s %s\n' "$id" "$(basename "$picture")"
done
