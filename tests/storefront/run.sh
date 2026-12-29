#!/usr/bin/env bash
#
# Check the rendered storefront with Playwright, inside Docker.
#
# layout.spec.ts asserts what the theme's alignment fixes measured: the header
# settings, the offcanvas settings and donate link share one centre line, and
# the homepage tiles end at their padding. Two element screenshots cover what a
# box cannot, such as the dropdown caret. csp.spec.ts opens every page of the
# sitemaps and the SoundCloud player under the storefront policy of the
# Caddyfile, enforced, and fails on any Content-Security-Policy violation.
# theme-colours.spec.ts fails when the core CSS sets a brand colour as text
# colour and the theme has no readable override for that selector, when a text
# has too little contrast in one of the two modes, and when the core or the
# search window shows colours of its own in the dark mode.
# look.spec.ts fails when a drawing or the headline font of the theme does not arrive, and when the error page lacks
# the figure. https.spec.ts fails when the administration or robots.txt names the shop with
# http. share.spec.ts asks each kind of page for its share links and presses those that need a script. kick.spec.ts
# reads the rhythm of the 5 in the logo and follows links while the box beside it is open. checkout.spec.ts places one
# guest order with invented data, on the local mirror only.
#
# It needs a running Shopware, so it is not part of tests/run.sh and CI. A push
# would otherwise be judged by what is deployed rather than by what was pushed.
# Run it after a theme deploy, or against the local mirror before one. Against
# the live shop the requests are plain page loads, the same as any visitor makes.
#
# Usage:
#   tests/storefront/run.sh                       all projects against sdwa5.org
#   tests/storefront/run.sh --update-snapshots    rewrite the baselines after an intended design change
#   tests/storefront/run.sh --project csp         only the Content-Security-Policy check
#   tests/storefront/run.sh --project theme-colours   only the colours of the theme
#   tests/storefront/run.sh --project look        only the drawings and the headline font
#   tests/storefront/run.sh --project share       only the share links
#   tests/storefront/run.sh --project kick        only the kick drum and its box
#   tests/storefront/run.sh --project checkout    only the test order, on the mirror
#   tests/storefront/run.sh --project phone-dark  any other playwright test argument
#
# Environment:
#   SDWA5_STOREFRONT_URL   storefront to test, default https://sdwa5.org,
#                          http://localhost:8090 for tools/shopware/dev-instance.sh

set -euo pipefail

# The tag labels the version, the index digest fixes the image. It has to match
# @playwright/test in package.json, because the browsers come with the image.
IMAGE='mcr.microsoft.com/playwright:v1.63.0-noble@sha256:eff16c30e6f3f4af0a03fa4b706120d5e9b0891c344a27d64559aff5900a4a27'

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# csp.spec.ts tests the policy that the next deploy of the Caddyfile ships,
# not the one that is live.
SDWA5_CSP_POLICY="$(sed -n -E 's/^[[:space:]]*header @storefront Content-Security-Policy(-Report-Only)? "(.*)"$/\2/p' "$DIR/../../Caddyfile")"
[ -n "$SDWA5_CSP_POLICY" ] || { echo "run.sh: no storefront policy in the Caddyfile" >&2; exit 1; }
export SDWA5_CSP_POLICY

# Only the mirror on 127.0.0.1 needs the host's network. There every container
# that starts meanwhile makes Chromium drop its open requests with
# ERR_NETWORK_CHANGED, so any other address is asked from a network of its own.
NETWORK=bridge
case "${SDWA5_STOREFRONT_URL:-}" in
    http://localhost* | http://127.0.0.1*) NETWORK=host ;;
esac

# A run installs node_modules anew and clears test-results, so another one waits.
exec 9< "$DIR"
flock 9

# --ipc=host keeps Chromium from running out of shared memory, as Playwright's
# Docker guide asks.
docker run --rm --init --ipc=host --network "$NETWORK" \
    --user "$(id -u):$(id -g)" -e HOME=/tmp \
    -e SDWA5_STOREFRONT_URL -e SDWA5_CSP_POLICY \
    -v "$DIR:/work" -w /work \
    "$IMAGE" \
    sh -c 'npm ci --no-audit --no-fund --loglevel=error && npx playwright test "$@"' sh "$@"
