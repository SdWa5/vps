#!/usr/bin/env bash
#
# Bring the DNS records of sdwa5.org at deSEC in line with tools/dns/dnsconfig.js.
#
# DNSControl reads the records at deSEC and lists each one it would create,
# change or delete. A record that is not in dnsconfig.js is deleted, including
# one entered by hand in deSEC's web interface.
#
# It writes to production, so it is **dry-run by default** and a human starts
# it, the same split tools/dolibarr/sync-pm.sh uses.
#
# Usage:
#   tools/dns/sync.sh            show what would change
#   tools/dns/sync.sh --apply    write it
#   tools/dns/sync.sh --check    validate dnsconfig.js, needs neither token nor network
#   tools/dns/sync.sh --help
#
# Environment:
#   DESEC_TOKEN_FILE   file holding the API token, default ~/.config/sdwa5-desec-token

set -uo pipefail

DNSCONTROL_IMAGE='ghcr.io/dnscontrol/dnscontrol:5.13.0@sha256:231b14457dd9b8c9b5ff8441cb2fe956dafa434568e63956b2c55e09b5afb8f1'
DESEC_TOKEN_FILE="${DESEC_TOKEN_FILE:-$HOME/.config/sdwa5-desec-token}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() { sed -n '3,19p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }
die() { printf 'sync.sh: %s\n' "$*" >&2; exit 1; }

case "${1:-}" in
    --apply) ACTION=push ;;
    --check) ACTION=check ;;
    -h|--help) usage; exit 0 ;;
    "") ACTION=preview ;;
    *) die "unknown option: ${1}. Try --help." ;;
esac

command -v docker >/dev/null 2>&1 || die "docker is required"

DOCKER_OPTIONS=(--rm --volume "$SCRIPT_DIR:/dns:ro")
if [[ "$ACTION" == check ]]; then
    DOCKER_OPTIONS+=(--network none)
else
    [[ -s "$DESEC_TOKEN_FILE" && -r "$DESEC_TOKEN_FILE" ]] \
        || die "no API token at $DESEC_TOKEN_FILE. See docs/dns.md."
    # Handed over by name, so the token stays out of the process list.
    DESEC_TOKEN="$(<"$DESEC_TOKEN_FILE")"
    export DESEC_TOKEN
    DOCKER_OPTIONS+=(--env DESEC_TOKEN)
fi

docker run "${DOCKER_OPTIONS[@]}" "$DNSCONTROL_IMAGE" "$ACTION" || exit $?

if [[ "$ACTION" == preview ]]; then
    echo 'Dry run, nothing was written. --apply writes it.'
fi
