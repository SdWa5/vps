#!/usr/bin/env bash
#
# Shared helpers for the scripts in tools/shopware/. Sourced, not executable on
# its own. Two groups:
#   - the admin API helpers of the scripts that write to the live shop. The
#     sourcing script sets APPLY (0 for a dry run, 1 to write) before calling
#     sw_report, and calls sw_auth once before the first sw_api;
#   - the image helpers of image.sh, deploy.sh, update.sh and dev-instance.sh
#     (docs/shopware/image.md). Their callers set REPO_ROOT, the directory that
#     holds docker-compose.yml, before calling them.
#
# Environment:
#   SHOPWARE_MCP_CONFIG   json holding the api credentials,
#                         default ~/.claude.json
#   SW_API_URL, SW_API_CLIENT_ID, SW_API_CLIENT_SECRET
#                         override the config file entirely

SW_SCRIPT="${SW_SCRIPT:-$(basename "$0")}"

die() { printf '%s: %s\n' "$SW_SCRIPT" "$*" >&2; exit 1; }

# Prints the comment block at the top of the calling script as its help text.
# The block runs from line 3 to the first line that is not a comment.
sw_usage() {
    sed -n '3,/^[^#]/{/^#/p}' "$0" | sed 's/^# \{0,1\}//'
}

# --- authentication --------------------------------------------------------
#
# The client secret goes from the config file straight into the request body
# without passing through a variable that anything later prints.

sw_token_payload() {
    if [[ -n "${SW_API_CLIENT_ID:-}" && -n "${SW_API_CLIENT_SECRET:-}" ]]; then
        jq -c -n --arg i "$SW_API_CLIENT_ID" --arg s "$SW_API_CLIENT_SECRET" \
            '{grant_type:"client_credentials",client_id:$i,client_secret:$s}'
    else
        jq -c '{grant_type:"client_credentials",
                client_id:     .mcpServers["shopware-admin-mcp"].env.SHOPWARE_API_CLIENT_ID,
                client_secret: .mcpServers["shopware-admin-mcp"].env.SHOPWARE_API_CLIENT_SECRET}' \
            "$SW_CONFIG"
    fi
}

# Sets SW_API_URL and SW_TOKEN, or dies with an instruction.
sw_auth() {
    command -v jq >/dev/null 2>&1 || die "jq is required"

    SW_CONFIG="${SHOPWARE_MCP_CONFIG:-$HOME/.claude.json}"

    if [[ -z "${SW_API_URL:-}" ]]; then
        [[ -r "$SW_CONFIG" ]] || die "no credentials: set SW_API_URL and friends, or provide $SW_CONFIG"
        SW_API_URL="$(jq -r '.mcpServers["shopware-admin-mcp"].env.SHOPWARE_API_URL // empty' "$SW_CONFIG")"
    fi
    [[ -n "${SW_API_URL:-}" ]] || die "no Shopware URL found"
    SW_API_URL="${SW_API_URL%/}"

    SW_TOKEN="$(sw_token_payload | curl -s --max-time 30 -X POST "$SW_API_URL/api/oauth/token" \
        -H 'Content-Type: application/json' -H 'Accept: application/json' --data @- \
        | jq -r '.access_token // empty')"
    [[ -n "$SW_TOKEN" ]] || die "could not obtain an access token from $SW_API_URL"
}

# sw_api METHOD PATH [BODY] [EXTRA_HEADER]
sw_api() {
    local method="$1" path="$2" body="${3:-}" extra="${4:-}"
    local args=(-s --max-time 60 -X "$method" "$SW_API_URL/api$path"
        -H "Authorization: Bearer $SW_TOKEN"
        -H 'Content-Type: application/json' -H 'Accept: application/json')
    [[ -n "$extra" ]] && args+=(-H "$extra")
    [[ -n "$body" ]] && args+=(--data "$body")
    curl "${args[@]}"
}

# A successful Shopware write answers 204 with an empty body. `jq -e` on empty
# input exits 4, so an empty response has to be recognised as success before jq
# ever sees it. Getting this wrong made every successful write look like a
# failure.
sw_write_ok() {
    local response="$1" what="$2"
    [[ -z "${response//[[:space:]]/}" ]] && return 0
    printf '%s' "$response" | jq -e 'has("errors") | not' >/dev/null 2>&1 \
        || die "writing $what failed: $response"
}

# sw_report VERB WHAT prints one line of the plan, as "would" in a dry run.
sw_report() {
    local verb="$1" what="$2"
    if (( APPLY )); then
        printf '  %-8s %s\n' "$verb" "$what"
    else
        printf '  %-8s %s\n' "would" "$what"
    fi
}

sw_skip() {
    printf '  %-8s %s\n' "skip" "$1"
}

uuid() { tr -d '-' < /proc/sys/kernel/random/uuid; }

# sw_media_for FILE FOLDER_ID prints the id of the media entity for FILE,
# uploading it into the folder first when no media with that file name exists.
# In a dry run a new file prints "new".
sw_media_for() {
    local file="$1" folder="$2" base ext name id mime response
    base="$(basename "$file")"; ext="${base##*.}"; name="${base%.*}"
    id="$(sw_api POST /search/media "$(jq -cn --arg n "$name" --arg e "$ext" \
        '{limit:1,filter:[{type:"equals",field:"fileName",value:$n},{type:"equals",field:"fileExtension",value:$e}]}')" \
        | jq -r '.data[0].id // empty')"
    if [[ -n "$id" ]]; then printf '%s' "$id"; return; fi
    if (( ! APPLY )); then printf 'new'; return; fi

    case "$ext" in
        jpg|jpeg) mime=image/jpeg ;;
        png) mime=image/png ;;
        webp) mime=image/webp ;;
        *) die "unsupported image $base" ;;
    esac
    id="$(uuid)"
    sw_write_ok "$(sw_api POST /media "$(jq -cn --arg i "$id" --arg f "$folder" '{id:$i,mediaFolderId:$f}')")" "media $base"
    # sw_api sends text bodies only, so the binary upload calls curl itself.
    response="$(curl -s --max-time 120 -X POST \
        "$SW_API_URL/api/_action/media/$id/upload?extension=$ext&fileName=$(jq -rn --arg n "$name" '$n|@uri')" \
        -H "Authorization: Bearer $SW_TOKEN" -H "Content-Type: $mime" -H 'Accept: application/json' \
        --data-binary "@$file")"
    sw_write_ok "$response" "upload $base"
    printf '%s' "$id"
}

# --- image ------------------------------------------------------------------

# The image a service of docker-compose.yml pins, so the scripts follow every
# production bump without a second place to edit.
compose_image() {
    awk -v service="  $1:" '
        $0 == service { found = 1; next }
        found && /^  [a-z_]+:$/ { exit }
        found && /^ +image:/ { print $2; exit }' "$REPO_ROOT/docker-compose.yml"
}

# Removes every shop image but the two newest: the one in use and the one for a rollback.
prune_shop_images() {
    docker image ls --format '{{.Repository}}:{{.Tag}}' localhost/sdwa5-shopware | sort -V | head -n -2 \
        | xargs -r docker image rm
}

# deployment_helper PREFIX...: Shopware's deployment helper for a prebuilt image, run
# through PREFIX in a one-off container of the image before its web container serves,
# such as `docker compose run --rm --no-deps -T --name shopware-deploy shopware`.
# deploy.sh and dev-instance.sh share it, so the mirror rehearses what production runs.
# The image carries public/bundles, so nothing installs assets (docs/shopware/image.md#deploy).
deployment_helper() {
    "$@" vendor/bin/shopware-deployment-helper run --skip-assets-install
}

# system_check PREFIX...: Shopware's readiness check, run through PREFIX like
# deployment_helper. It fails unless every check that ran is healthy. The command's exit
# code cannot be used for that: 6.7.17 also exits 1 for a check it only skipped, and the
# correction planned for 6.7.18.0 exits 0 when a check crashed
# (https://github.com/shopware/shopware/pull/24127).
system_check() {
    { "$@" php bin/console system:check --context=pre_rollout --format=json --no-interaction || true; } | awk '
        /^ +"name": /    { name = $2; gsub(/[",]/, "", name) }
        /^ +"healthy": / { healthy = ($2 == "true,") }
        /^ +"status": /  { status = $2; gsub(/[",]/, "", status) }
        /^ +"message": / {
            sub(/^ +"message": "/, "")
            sub(/",$/, "")
            printf "  %-8s %s: %s\n", status, name, $0
            if (status == "SKIPPED") next
            ran++
            if (!healthy) unhealthy++
        }
        END { exit !(ran && !unhealthy) }'
}
