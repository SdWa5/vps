#!/usr/bin/env bats

load test_helper

setup() {
    common_setup
}

# The lines of one top-level site block of the Caddyfile.
site_block() {
    awk -v site="$1" '$0 == site " {" { s = 1 } s { print } s && /^}$/ { exit }' "$REPO_ROOT/Caddyfile"
}

@test "sdwa5.org enforces the storefront CSP and leaves the admin and the APIs out" {
    local block
    block="$(site_block https://sdwa5.org)"
    grep -q '@storefront not path /admin /admin/\* /api /api/\* /store-api /store-api/\* /csp-report$' <<<"$block"
    grep -q "header @storefront Content-Security-Policy \"default-src 'self';.*frame-src 'self' https://w.soundcloud.com;.*object-src 'none';.*report-uri /csp-report\"" <<<"$block"
    ! grep -q 'Content-Security-Policy-Report-Only' <<<"$block" || false
}

@test "only sdwa5.org and the static docs.sdwa5.org carry a CSP, so the other sites keep their upstream behaviour" {
    local site
    [ "$(grep -cE '^[[:space:]]*header .*Content-Security-Policy' "$REPO_ROOT/Caddyfile")" -eq 2 ]
    for site in https://sdwa5.org docs.sdwa5.org; do
        [ "$(site_block "$site" | grep -cE '^[[:space:]]*header .*Content-Security-Policy')" -eq 1 ]
    done
}

@test "csp reports are answered by Caddy and logged without the client address" {
    local block
    block="$(site_block https://sdwa5.org)"
    grep -q 'respond 204' <<<"$block"
    grep -q 'log_name csp_report$' <<<"$block"
    grep -q 'log csp_report {$' <<<"$block"
    grep -q 'no_hostname$' <<<"$block"
    grep -q 'request>remote_ip delete' <<<"$block"
    grep -q 'request>client_ip delete' <<<"$block"
    grep -q 'request>headers>Cookie delete' <<<"$block"
}

@test "erp.sdwa5.org answers the API explorer and the cron URL with a flat 404 before the proxy" {
    local block
    block="$(site_block erp.sdwa5.org)"
    grep -q '@blocked path /api/index.php/explorer /api/index.php/explorer/\* /public/cron /public/cron/\*$' <<<"$block"
    [ "$(grep -A1 'handle @blocked {' <<<"$block" | tail -n 1 | tr -s ' ')" = ' respond "Not Found" 404' ]
    [ "$(grep -n 'handle @blocked' <<<"$block" | cut -d: -f1)" -lt "$(grep -n 'reverse_proxy' <<<"$block" | cut -d: -f1)" ]
}

@test "every site imports the access log under its own name" {
    local pair block
    for pair in https://sdwa5.org:sdwa5.org vault.sdwa5.org:vault.sdwa5.org erp.sdwa5.org:erp.sdwa5.org \
        paper.sdwa5.org:paper.sdwa5.org paper.ripper.sdwa5.org:paper.ripper.sdwa5.org \
        chimodiazz.sdwa5.org:chimodiazz.sdwa5.org docs.sdwa5.org:docs.sdwa5.org; do
        block="$(site_block "${pair%:*}")"
        grep -q "import access_log ${pair##*:}\$" <<<"$block" || { echo "no access log in ${pair%:*}"; return 1; }
    done
}

@test "the access log drops credentials and the referrer and redacts token values" {
    local field
    for field in 'request>headers>Cookie' 'request>headers>Authorization' 'request>headers>Proxy-Authorization' \
        'request>headers>Referer' 'request>headers>Dolapikey' 'request>headers>Sw-Context-Token' 'resp_headers>Set-Cookie'; do
        grep -qF "$field delete" "$REPO_ROOT/Caddyfile" || { echo "$field not deleted"; return 1; }
    done
    [ "$(grep -cF '"${1}${2}REDACTED"' "$REPO_ROOT/Caddyfile")" -eq 2 ]
    grep -q 'request>uri regexp ' "$REPO_ROOT/Caddyfile"
    grep -q 'resp_headers>Location regexp ' "$REPO_ROOT/Caddyfile"
}

@test "sdwa5.org proxies plain HTTP to the shop and holds requests through a deploy" {
    local block
    block="$(site_block https://sdwa5.org)"
    grep -qE '^\s+reverse_proxy 127\.0\.0\.1:8001 \{$' <<<"$block"
    grep -qE '^\s+lb_try_duration 15s$' <<<"$block"
    ! grep -qE '8443|tls_insecure_skip_verify' <<<"$block" || false
}

# The ports of the upstreams in use, one per line.
upstream_ports() {
    grep -oE '^[^#]*(reverse_proxy|import paperless) [^ ]+:[0-9]+' "$REPO_ROOT/Caddyfile" | grep -oE '[0-9]+$'
}

# The ports a sandbox project publishes itself, one per line.
sandbox_ports() {
    grep -hoE '"127\.0\.0\.1:[0-9]+:' "$REPO_ROOT"/projects/*/docker-compose.yml | cut -d: -f2
}

# Succeeds when a sandbox account may not bind the port.
is_reserved() {
    local range
    for range in $(sed -n 's/^SocketBindDeny=tcp://p' "$REPO_ROOT/tools/sandbox/sandbox.sh"); do
        if (( $1 >= ${range%-*} && $1 <= ${range#*-} )); then
            return 0
        fi
    done
    return 1
}

@test "every upstream is named by its IPv4 loopback address" {
    [ "$(upstream_ports | wc -l)" -ge 5 ]
    ! grep -E '^[^#]*(reverse_proxy|import paperless) .*localhost' "$REPO_ROOT/Caddyfile" || false
}

@test "the upstream ports are reserved in a sandbox, and a sandbox's own ports are not" {
    local port own
    own="$(sandbox_ports)"
    [ -n "$own" ]
    for port in $(upstream_ports); do
        grep -qx "$port" <<<"$own" || is_reserved "$port" || { echo "$port is not reserved"; return 1; }
    done
    for port in $own; do
        ! is_reserved "$port" || { echo "$port is reserved but published by a sandbox"; return 1; }
    done
}

@test "docs.sdwa5.org leaves it to its pages which of them search engines may list" {
    local block
    block="$(site_block docs.sdwa5.org)"
    [ -n "$block" ]
    ! grep -qi 'X-Robots-Tag' <<<"$block" || false
}

@test "docs.sdwa5.org sends /dsp/ to the first page of SdWa5/dsp, which has no index page" {
    local block
    block="$(site_block docs.sdwa5.org)"
    grep -qF 'redir /dsp/ /dsp/overview.html 302' <<<"$block"
}

@test "docs.sdwa5.org serves the built pages, lets them load nothing from elsewhere and answers errors with the 404 page" {
    local block
    block="$(site_block docs.sdwa5.org | sed -n '/^    handle {/,/^    }/p')"
    grep -qF "header Content-Security-Policy \"default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; " <<<"$block"
    ! grep -q 'https\?:' <<<"$block" || false
    grep -qE '^\s+root \* /opt/docker/docs-src/web/public$' <<<"$block"

    block="$(site_block docs.sdwa5.org | sed -n '/^    handle_errors {/,/^    }/p')"
    grep -qE '^\s+root \* /opt/docker/docs-src/web/public$' <<<"$block"
    grep -qF 'rewrite * /404.html' <<<"$block"
}

@test "docs.sdwa5.org sends Markdown and links that leave docs/ to GitHub, and two manuals to their pages" {
    local block
    block="$(site_block docs.sdwa5.org)"
    grep -qF '@repository path /files/* /tools/*' <<<"$block"
    grep -qF 'redir @repository https://github.com/SdWa5/dsp/blob/main{path} 302' <<<"$block"
    grep -qF '@markdown path *.md' <<<"$block"
    grep -qF 'redir @markdown https://github.com/SdWa5/dsp/blob/main/docs{path} 302' <<<"$block"
    grep -qF 'redir /dsp/automation.md /software/dsp-editor/auto-eq/ 301' <<<"$block"
    grep -qF 'redir /dsp/protocol.md /software/dsp-editor/protocol/ 301' <<<"$block"
}
