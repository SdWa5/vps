#!/usr/bin/env bash
# Shared helpers for the SdWa5 VPS monitoring scripts.
#
# Sourced by vps-health.sh, vaultwarden-autoupdate.sh, sandbox-check.sh and
# tools/sandbox/sandbox.sh. Provides configuration loading, mail delivery and the
# sandbox helpers. Not executable on its own.

# Directory this library lives in, so callers can be invoked from anywhere.
MONITORING_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Compose project root. The live deployment is /opt/docker, which is also a git
# checkout of this repository, so monitoring/ sits directly inside it.
COMPOSE_DIR="${COMPOSE_DIR:-$(dirname "$MONITORING_DIR")}"

# DOCKER_COMPOSE: `docker compose` where the v2 plugin exists, else `docker-compose`.
# shellcheck source=tools/compose.sh
. "$MONITORING_DIR/../tools/compose.sh"

# State shared between the two scripts. vps-health.sh touches last-run on every
# run; vaultwarden-autoupdate.sh reads it to detect that health checks stopped.
STATE_DIR="${STATE_DIR:-/var/lib/vps-health}"
# Read by both sourcing scripts, not by this library.
# shellcheck disable=SC2034
LAST_RUN_FILE="$STATE_DIR/last-run"

# Current time as a unix timestamp. Overridable so tests can drive the backoff
# schedule without waiting days.
now() {
    echo "${FAKE_NOW:-$(date +%s)}"
}

# Seconds to wait before reminder number N+1, given N reminders already sent.
# 1, 2, 4, 8, 16 days, then capped at 30. Shared by vps-health.sh and
# chimodiazz-deploy.sh, so both back off on the same schedule.
backoff_seconds() {
    local sent="$1" days=1 i
    for (( i = 1; i < sent; i++ )); do
        days=$(( days * 2 ))
        (( days >= 30 )) && { days=30; break; }
    done
    echo $(( days * 86400 ))
}

# Log to stderr with a timestamp. stdout stays reserved for check results.
log() {
    printf '[%s] %s\n' "$(date -u '+%Y-%m-%d %H:%M:%S')" "$*" >&2
}

# Read KEY=VALUE pairs from the compose .env without executing it. Only keys
# that are not already set in the environment are taken, so tests and manual
# runs can override anything.
#
# Secret-shaped keys (see env_key_is_secret) are skipped, because every key
# taken here is exported into the script and each child it starts, and none of
# the monitoring scripts needs the stack's passwords. MONITOR_* keys are this
# suite's own configuration and always load, MONITOR_SMTP_PASSWORD included. A
# caller that needs another secret names it in LOAD_ENV_SECRETS, separated by
# spaces.
load_env() {
    local env_file="${ENV_FILE:-$COMPOSE_DIR/.env}"
    [[ -r "$env_file" ]] || return 0

    local line key value
    while IFS= read -r line; do
        [[ "$line" =~ ^[[:space:]]*# ]] && continue
        [[ "$line" =~ ^[[:space:]]*$ ]] && continue
        [[ "$line" != *=* ]] && continue

        key="${line%%=*}"
        key="${key#"${key%%[![:space:]]*}"}"
        key="${key%"${key##*[![:space:]]}"}"
        [[ "$key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
        [[ -n "${!key:-}" ]] && continue
        if [[ "$key" != MONITOR_* && " ${LOAD_ENV_SECRETS:-} " != *" $key "* ]] \
            && env_key_is_secret "$key"; then
            continue
        fi

        value="${line#*=}"
        # Strip one layer of matching quotes, as docker-compose does.
        if [[ "$value" == \"*\" || "$value" == \'*\' ]]; then
            value="${value:1:${#value}-2}"
        fi
        printf -v "$key" '%s' "$value"
        export "${key?}"
    done < "$env_file"
}

# True for a variable name that by convention holds a credential. The same
# rule names the keys security-recheck.sh looks for in container environments.
env_key_is_secret() {
    [[ "$1" == *PASS* || "$1" == *TOKEN* || "$1" == *SECRET* || "$1" == *_KEY ]]
}

# Mail configuration. The default is the Workspace SMTP relay, which accepts
# mail from this host's addresses without a login and requires TLS.
mail_defaults() {
    MONITOR_SMTP_HOST="${MONITOR_SMTP_HOST:-smtp-relay.gmail.com}"
    MONITOR_SMTP_PORT="${MONITOR_SMTP_PORT:-587}"
    MONITOR_SMTP_USER="${MONITOR_SMTP_USER:-ripper@sdwa5.org}"
    MONITOR_SMTP_FROM="${MONITOR_SMTP_FROM:-$MONITOR_SMTP_USER}"
    MONITOR_MAIL_TO="${MONITOR_MAIL_TO:-ripper@sdwa5.org}"
    MONITOR_SMTP_PASSWORD="${MONITOR_SMTP_PASSWORD:-}"
}

# send_mail SUBJECT BODY
#
# Delivers one mail to every address in MONITOR_MAIL_TO. Returns non-zero if
# curl fails, so callers can fall back to logging.
#
# Port 465 uses implicit TLS, every other port STARTTLS, and both refuse to send
# unencrypted. A login is sent only when MONITOR_SMTP_PASSWORD is set. The
# password then travels to curl through a config file on stdin rather than as an
# argument, so it never appears in the process list.
send_mail() {
    local subject="$1" body="$2"

    mail_defaults

    local msg rcpt_args=()
    msg="$(mktemp)"
    # shellcheck disable=SC2064
    trap "rm -f '$msg'" RETURN

    local addr
    for addr in $MONITOR_MAIL_TO; do
        rcpt_args+=(--mail-rcpt "$addr")
    done

    {
        printf 'From: SdWa5 VPS Monitor <%s>\n' "$MONITOR_SMTP_FROM"
        printf 'To: %s\n' "${MONITOR_MAIL_TO// /, }"
        printf 'Subject: %s\n' "$subject"
        printf 'Date: %s\n' "$(date -R)"
        printf 'MIME-Version: 1.0\n'
        printf 'Content-Type: text/plain; charset=UTF-8\n'
        printf '\n%s\n' "$body"
    } > "$msg"

    local scheme=smtp
    [[ "$MONITOR_SMTP_PORT" == 465 ]] && scheme=smtps

    if [[ -n "$MONITOR_SMTP_PASSWORD" ]]; then
        printf 'user = "%s:%s"\n' "$MONITOR_SMTP_USER" "$MONITOR_SMTP_PASSWORD"
    fi | curl --silent --show-error --config - \
        --ssl-reqd \
        --max-time 60 \
        --url "${scheme}://${MONITOR_SMTP_HOST}:${MONITOR_SMTP_PORT}" \
        --mail-from "$MONITOR_SMTP_FROM" \
        "${rcpt_args[@]}" \
        --upload-file "$msg"
}

# Accounts in the sandbox group, separated by spaces, empty without group or
# members. A sandbox is a rootless Docker account, see docs/sandbox.md.
sandbox_members() {
    getent group "${SANDBOX_GROUP:-sandbox}" | cut -d: -f4 | tr ',' ' '
}

# as_sandbox USER COMMAND...
#
# Runs COMMAND as the sandbox account USER: its own groups, a reset environment,
# no inheritable capabilities, its runtime directory and rootless Docker socket,
# and its home as working directory. Root acts on a sandbox only through this, so
# the sandbox's daemon, ~/.docker config and code never run with root's rights.
# Stdin passes through. Returns 1 for an unknown account.
#
# Never add --no-new-privs here: newuidmap and newgidmap are setuid, and rootless
# Docker and nsenter into its user namespace need them.
as_sandbox() {
    local user="$1"
    local uid
    local home
    local run_dir
    shift
    uid="$(getent passwd "$user" | cut -d: -f3)"
    home="$(getent passwd "$user" | cut -d: -f6)"
    [[ "$uid" =~ ^[0-9]+$ && -n "$home" ]] || return 1
    run_dir="${SANDBOX_RUN_DIR:-/run/user}/$uid"
    setpriv --reuid="$user" --regid="$user" --init-groups --inh-caps=-all --reset-env -- \
        env -C "$home" XDG_RUNTIME_DIR="$run_dir" DOCKER_HOST="unix://$run_dir/docker.sock" "$@"
}

# Prints, one per line and relative to COMPOSE_DIR, every git-ignored path and
# .git that grants "other" any permission bit. These hold the stack's data and
# secrets, and a sandbox account must not read them. Git lists the ignored
# entries inside a tracked directory one by one and does not descend into an
# ignored directory, so a chmod o-rwx of each listed path closes everything below
# it. Symlinks are skipped, and so is sandbox/, whose homes are closed by their
# own mode 0700 and are never read here.
open_private_paths() (
    local path
    local mode
    cd "$COMPOSE_DIR" || return 1
    {
        printf '.git\0'
        git ls-files -z --others --ignored --exclude-standard --directory
    } | while IFS= read -r -d '' path; do
        path="${path%/}"
        [[ "$path" == sandbox ]] && continue
        [[ -L "$path" || ! -e "$path" ]] && continue
        mode="$(stat -c '%a' "$path")"
        if (( (8#$mode & 8#007) != 0 )); then
            printf '%s\n' "$path"
        fi
    done
)

# A remote that cannot be fetched. The first mail goes out once the condition
# has lasted <grace> seconds, the reminders back off like vps-health.sh's (1, 2,
# 4, 8, 16, then every 30 days), and a different kind of fault starts over.
# Every run in between logs, so the journal shows each failure and git's own
# words.
remote_fault() {
    local state="$1" kind="$2" grace="$3" subject="$4" body="$5"
    local remind="${6:-1}" ts prev="" first=0 last=0 count=0
    ts="$(now)"
    [[ -r "$state" ]] && IFS=$'\t' read -r prev first last count < "$state"
    if [[ "$prev" != "$kind" ]]; then
        first="$ts" last=0 count=0
    fi

    if (( ts - first < grace )); then
        log "$subject, no mail before it has lasted ${grace}s: $body"
    elif (( count == 0 || (remind && ts - last >= $(backoff_seconds "$count")) )); then
        (( count > 0 )) && body+="

Unchanged since $(date -d "@$first" '+%Y-%m-%d %H:%M'), reminder $(( count + 1 )). Reminders back off: 1, 2, 4, 8, 16, then every 30 days."
        send_mail "$subject" "$body" || log "$subject: $body"
        last="$ts"
        count=$(( count + 1 ))
    else
        log "$subject, unchanged since $(date -d "@$first" '+%Y-%m-%d %H:%M')"
    fi

    mkdir -p "$(dirname "$state")" 2>/dev/null
    printf '%s\t%s\t%s\t%s\n' "$kind" "$first" "$last" "$count" > "$state"
}

# The branch was fetched or cloned. A condition that was mailed gets its recovery mail,
# one that never got that far only a log line.
remote_ok() {
    local state="$1" branch="$2" checkout="$3" prefix="$4"
    [[ -r "$state" ]] || return 0
    local operation="${5:-git fetch origin $branch}" kind first last count
    IFS=$'\t' read -r kind first last count < "$state"
    rm -f "$state"
    if (( count > 0 )); then
        send_mail "$prefix: remote reachable again" \
"$operation works again in $checkout on $(hostname). The fault ($kind) lasted from $(date -d "@$first" '+%Y-%m-%d %H:%M') until now." \
            || log "remote reachable again after $kind"
    else
        log "remote reachable again, the $kind since $(date -d "@$first" '+%Y-%m-%d %H:%M') never lasted long enough to mail"
    fi
}

# Fetch the configured branch and write its revision to the caller's result
# variable. Keep the existing checkout in place on every remote fault.
pull_deploy_fetch() {
    local checkout="$1" branch="$2" state="$3" grace="$4" prefix="$5"
    local repository="$6" before="$7" result="$8" fetch_hint="${9:-}"
    # git names a branch that is gone from the remote only in a failed fetch of
    # that branch, so the failure has to be read rather than discarded. LC_ALL=C
    # because the host's git answered in German over SSH, and the match below is
    # on git's English text.
    local fetch_out revision
    if ! fetch_out="$(LC_ALL=C git -C "$checkout" fetch --quiet --prune origin "$branch" 2>&1)"; then
        if [[ "$fetch_out" == *"couldn't find remote ref"* ]]; then
            remote_fault "$state" "branch gone" 0 "$prefix: branch gone" \
"$branch no longer exists on the remote of $checkout on $(hostname). The branch was probably renamed, merged or deleted in $repository. The site is untouched and still serving $before. Switch the checkout to the branch that should be deployed.

git said:
$fetch_out"
        else
            remote_fault "$state" "fetch failure" "$grace" "$prefix: fetch failed" \
"git fetch origin $branch has failed in $checkout on $(hostname) for every run in at least ${grace}s. The site is untouched and still serving $before.

git said:
${fetch_out:-(nothing)}${fetch_hint:+$'\n\n'$fetch_hint}"
        fi
        return 1
    fi

    revision="$(git -C "$checkout" rev-parse "origin/$branch" 2>/dev/null)"
    if [[ -z "$revision" ]]; then
        remote_fault "$state" "branch gone" 0 "$prefix: branch gone" \
"origin/$branch does not exist in $checkout on $(hostname) after a successful fetch. The branch was probably renamed or deleted in $repository. The site is untouched and still serving $before."
        return 1
    fi
    remote_ok "$state" "$branch" "$checkout" "$prefix"
    printf -v "$result" '%s' "$revision"
}

# Return 2 if the checkout is already current and 1 if the reset fails.
pull_deploy_reset() {
    local checkout="$1" before="$2" after="$3" force="${4:-0}"
    if [[ "$before" == "$after" ]] && (( ! force )); then
        return 2
    fi

    git -C "$checkout" reset --hard "$after" >/dev/null 2>&1 || return 1
}
