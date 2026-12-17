#!/usr/bin/env bash
#
# Pulls the generated HTML docs from SdWa5/dsp. The upstream repository is
# public and needs no deploy key. A push deployment would require the VPS SSH
# key that TODO.md item 1 is blocked on, so this job pulls over HTTPS.
#
# Runs every five minutes from /etc/cron.d/docs-deploy. This script takes the
# lock so scheduled and manual runs cannot update the same checkout together.

set -uo pipefail

# shellcheck source-path=SCRIPTDIR
# shellcheck source=lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

load_env
export GIT_TERMINAL_PROMPT=0

SRC_DIR="${DOCS_SRC_DIR:-/opt/docker/docs-src/dsp}"
LOCK_FILE="${DOCS_DEPLOY_LOCK:-/run/lock/docs-deploy.lock}"
FETCH_GRACE="${DOCS_FETCH_GRACE:-900}"
REMOTE_STATE="$STATE_DIR/docs-deploy-remote"
LOCAL_STATE="$STATE_DIR/docs-deploy-local"
REPOSITORY=SdWa5/dsp
REMOTE_URL="https://github.com/$REPOSITORY.git"
BRANCH=main
MAIL_PREFIX="[sdwa5] Docs deploy"

usage() {
    cat <<'USAGE'
docs-deploy.sh              clone or update the public SdWa5/dsp documentation
docs-deploy.sh --dry-run    report what would happen without fetching or writing
docs-deploy.sh --help       show this help
USAGE
}

local_fault() {
    local kind="$1" detail="$2"
    remote_fault "$LOCAL_STATE" "$kind" 0 "$MAIL_PREFIX: $kind" \
        "$SRC_DIR on $(hostname): $detail" 0
}

clone_docs() (
    local parent staging output
    parent="$(dirname "$SRC_DIR")"
    umask 077
    if ! mkdir -p "$parent" || ! staging="$(mktemp -d "$parent/.dsp.XXXXXXXX")"; then
        local_fault "checkout setup failed" "Cannot create a staging directory under $parent."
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
            git -C "$staging/checkout" sparse-checkout set --no-cone '/docs/' &&
                git -C "$staging/checkout" checkout --quiet "$BRANCH"
        } 2>&1
    )" || ! mv -T -- "$staging/checkout" "$SRC_DIR"; then
        local_fault "checkout setup failed" "Cannot prepare the sparse checkout. ${output:-See the job log.}"
        return 1
    fi

    remote_ok "$REMOTE_STATE" "$BRANCH" "$SRC_DIR" "$MAIL_PREFIX" "git clone $REMOTE_URL"
    log "Cloned $REPOSITORY into $SRC_DIR"
)

main() {
    case "${1:-}" in
        --help|-h) usage; return 0 ;;
        --dry-run)
            printf 'Checkout:       %s\nBranch:         %s\n' "$SRC_DIR" "$BRANCH"
            if [[ -d "$SRC_DIR/.git" ]]; then
                printf 'Local commit:   %s\n' "$(git -C "$SRC_DIR" rev-parse HEAD 2>/dev/null || echo unknown)"
                printf 'Would run:      git fetch, then compare against origin/%s\n' "$BRANCH"
            elif [[ -e "$SRC_DIR" || -L "$SRC_DIR" ]]; then
                printf 'Checkout path exists without a Git checkout.\n' >&2
                return 1
            else
                printf 'Would clone:    %s (sparse checkout of docs/)\n' "$REMOTE_URL"
            fi
            return 0
            ;;
        "") ;;
        *) printf 'Unknown option: %s\n' "$1" >&2; usage >&2; return 2 ;;
    esac

    exec 9>"$LOCK_FILE" || return 1
    flock -n 9 || return 0

    if [[ ! -d "$SRC_DIR/.git" ]]; then
        if [[ -e "$SRC_DIR" || -L "$SRC_DIR" ]]; then
            local_fault "invalid checkout" "Checkout path exists without a Git checkout."
            return 1
        fi
        clone_docs || return 1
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

main "$@"
