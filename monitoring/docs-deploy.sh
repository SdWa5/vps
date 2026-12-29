#!/usr/bin/env bash
#
# Pulls the pages of sdwa5.org/docs/ and 3d.sdwa5.org from public repositories, which
# need no deploy key. A push deployment would require the VPS SSH key that TODO.md
# item 1 is blocked on, so this job pulls over HTTPS.
#
# Runs every five minutes from /etc/cron.d/docs-deploy. This script takes the
# lock so scheduled and manual runs cannot update the same checkout together.

set -uo pipefail

# shellcheck source-path=SCRIPTDIR
# shellcheck source=lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

load_env
export GIT_TERMINAL_PROMPT=0

# The checkout under docs-src/, its repository and branch, and the one folder it needs.
SOURCES=(
    "dsp SdWa5/dsp main docs"
    "web SdWa5/docs web public"
    "3d SdWa5/3d web public"
)
SRC_ROOT="${DOCS_SRC_ROOT:-/opt/docker/docs-src}"
LOCK_FILE="${DOCS_DEPLOY_LOCK:-/run/lock/docs-deploy.lock}"
FETCH_GRACE="${DOCS_FETCH_GRACE:-900}"

usage() {
    cat <<'USAGE'
docs-deploy.sh              clone or update the public repositories behind sdwa5.org/docs/ and 3d.sdwa5.org
docs-deploy.sh --dry-run    report what would happen without fetching or writing
docs-deploy.sh --help       show this help
USAGE
}

# Points the functions below at one line of SOURCES.
use_source() {
    read -r NAME REPOSITORY BRANCH FOLDER <<<"$1"
    SRC_DIR="$SRC_ROOT/$NAME"
    REMOTE_URL="https://github.com/$REPOSITORY.git"
    REMOTE_STATE="$STATE_DIR/docs-deploy-remote-$NAME"
    LOCAL_STATE="$STATE_DIR/docs-deploy-local-$NAME"
    MAIL_PREFIX="[sdwa5] Docs deploy of $REPOSITORY"
}

local_fault() {
    local kind="$1" detail="$2"
    remote_fault "$LOCAL_STATE" "$kind" 0 "$MAIL_PREFIX: $kind" \
        "$SRC_DIR on $(hostname): $detail" 0
}

clone_source() (
    local staging output
    umask 077
    if ! mkdir -p "$SRC_ROOT" || ! staging="$(mktemp -d "$SRC_ROOT/.$NAME.XXXXXXXX")"; then
        local_fault "checkout setup failed" "Cannot create a staging directory under $SRC_ROOT."
        return 1
    fi
    trap 'rm -rf -- "$staging"' EXIT

    # Caddy reads the files through the group-protected parent directory.
    umask 022
    if ! output="$(git clone --quiet --filter=blob:none --single-branch --branch "$BRANCH" \
        --no-checkout "$REMOTE_URL" "$staging/checkout" 2>&1)"; then
        remote_fault "$REMOTE_STATE" "clone failure" "$FETCH_GRACE" "$MAIL_PREFIX: clone failed" \
            "git clone $REMOTE_URL has failed for at least ${FETCH_GRACE}s on $(hostname).

git said:
${output:-(nothing)}"
        return 1
    fi
    if ! output="$(
        {
            git -C "$staging/checkout" sparse-checkout set --no-cone "/$FOLDER/" &&
                git -C "$staging/checkout" checkout --quiet "$BRANCH"
        } 2>&1
    )" || ! mv -T -- "$staging/checkout" "$SRC_DIR"; then
        local_fault "checkout setup failed" "Cannot prepare the sparse checkout. ${output:-See the job log.}"
        return 1
    fi

    remote_ok "$REMOTE_STATE" "$BRANCH" "$SRC_DIR" "$MAIL_PREFIX" "git clone $REMOTE_URL"
    log "Cloned $REPOSITORY into $SRC_DIR"
)

show_source() {
    printf 'Checkout:       %s\nBranch:         %s\n' "$SRC_DIR" "$BRANCH"
    if [[ -d "$SRC_DIR/.git" ]]; then
        printf 'Local commit:   %s\n' "$(git -C "$SRC_DIR" rev-parse HEAD 2>/dev/null || echo unknown)"
        printf 'Would run:      git fetch, then compare against origin/%s\n' "$BRANCH"
    elif [[ -e "$SRC_DIR" || -L "$SRC_DIR" ]]; then
        printf 'Checkout path exists without a Git checkout.\n' >&2
        return 1
    else
        printf 'Would clone:    %s (sparse checkout of %s/)\n' "$REMOTE_URL" "$FOLDER"
    fi
}

update_source() {
    if [[ ! -d "$SRC_DIR/.git" ]]; then
        if [[ -e "$SRC_DIR" || -L "$SRC_DIR" ]]; then
            local_fault "invalid checkout" "Checkout path exists without a Git checkout."
            return 1
        fi
        clone_source || return 1
        rm -f -- "$LOCAL_STATE"
        return
    fi

    local before after
    if ! before="$(git -C "$SRC_DIR" rev-parse HEAD 2>/dev/null)"; then
        local_fault "invalid checkout" "Cannot read HEAD."
        return 1
    fi
    pull_deploy_fetch "$SRC_DIR" "$BRANCH" "$REMOTE_STATE" "$FETCH_GRACE" \
        "$MAIL_PREFIX" "$REPOSITORY" "$before" after || return 1

    pull_deploy_reset "$SRC_DIR" "$before" "$after"
    case $? in
        0) log "Updated $REPOSITORY from $before to $after" ;;
        1)
            local_fault "reset failed" "git reset --hard $after failed."
            return 1
            ;;
    esac
    rm -f -- "$LOCAL_STATE"
}

main() {
    local action=update_source source failed=0
    case "${1:-}" in
        --help|-h) usage; return 0 ;;
        --dry-run) action=show_source ;;
        "")
            exec 9>"$LOCK_FILE" || return 1
            flock -n 9 || return 0
            ;;
        *) printf 'Unknown option: %s\n' "$1" >&2; usage >&2; return 2 ;;
    esac

    # A source that fails does not keep the next one from being updated.
    for source in "${SOURCES[@]}"; do
        use_source "$source"
        "$action" || failed=1
    done
    return "$failed"
}

main "$@"
