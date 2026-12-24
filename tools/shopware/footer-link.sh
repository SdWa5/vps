#!/usr/bin/env bash
#
# Add an external link to a column of the live Shopware shop's footer.
#
# The footer's columns are the categories below the sales channel's footer
# category, and each link is a category of the type "link" below its column.
# The new link comes last in its column and opens in a new tab. An address the
# column already links is left alone, so a second run is a no-op.
#
# It writes to production, so it is **dry-run by default**. Claude Code's
# auto-mode classifier blocks production mutations unless the owner allows them.
#
# Usage:
#   tools/shopware/footer-link.sh COLUMN NAME URL           show what would change
#   tools/shopware/footer-link.sh COLUMN NAME URL --apply   write it
#   tools/shopware/footer-link.sh --help
#
# NAME is stored in the shop's default language, which the others fall back to.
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
WORDS=()
for arg in "$@"; do
    case "$arg" in
        --apply) APPLY=1 ;;
        -h|--help) sw_usage; exit 0 ;;
        -*) die "unknown option: ${arg}. Try --help." ;;
        *) WORDS+=("$arg") ;;
    esac
done
(( ${#WORDS[@]} == 3 )) || die "expected COLUMN NAME URL. Try --help."
COLUMN="${WORDS[0]}"
NAME="${WORDS[1]}"
URL="${WORDS[2]}"
[[ "$URL" == https://?* ]] || die "$URL is not an https address"

sw_auth
printf 'Shopware at %s\n' "$SW_API_URL"
(( APPLY )) || printf 'Dry run. Nothing is written. Pass --apply to write.\n'
printf '\n'

channels="$(sw_api POST /search/sales-channel '{"includes":{"sales_channel":["footerCategoryId"]}}')"
footer="$(jq -r '[.data[]?.footerCategoryId | values] | unique | if length == 1 then .[0] else empty end' <<<"$channels")"
[[ -n "$footer" ]] || die "expected one footer category in all sales channels: $channels"

found="$(sw_api POST /search/category "$(jq -nc --arg path "|$footer|" '{
    limit: 500,
    filter: [{type: "contains", field: "path", value: $path}],
    includes: {category: ["id", "parentId", "afterCategoryId", "translated"]}}')")"
jq -e '.data | type == "array"' <<<"$found" >/dev/null 2>&1 || die "category search failed: $found"

column="$(jq -r --arg footer "$footer" --arg name "$COLUMN" '[.data[]
    | select(.parentId == $footer and .translated.name == $name) | .id]
    | if length == 1 then .[0] else empty end' <<<"$found")"
[[ -n "$column" ]] || die "the footer has no column $COLUMN"

links="$(jq -c --arg column "$column" '[.data[] | select(.parentId == $column)]' <<<"$found")"
if jq -e --arg url "$URL" 'any(.[]; .translated.externalLink == $url)' <<<"$links" >/dev/null; then
    sw_skip "$COLUMN already links $URL"
    exit 0
fi

sw_report add "$NAME in $COLUMN, opens $URL"
if (( APPLY )); then
    # Each link names the one before it, so the last is one that no other names. Links without a
    # stored order all qualify, and the shop shows them in the order of the answer.
    sw_write_ok "$(sw_api POST /category "$(jq -c --arg column "$column" --arg name "$NAME" --arg url "$URL" '{
        parentId: $column, afterCategoryId: ([.[].id] - [.[].afterCategoryId])[-1], type: "link", name: $name,
        linkType: "external", externalLink: $url, linkNewTab: true, active: true, visible: true}' <<<"$links")")" \
        "the link $NAME"
    sw_write_ok "$(sw_api DELETE /_action/cache)" "cache clear"
fi
