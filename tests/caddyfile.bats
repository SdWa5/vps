#!/usr/bin/env bats

load test_helper

setup() {
    common_setup
}

# The lines of one top-level site block of the Caddyfile.
site_block() {
    awk -v site="$1" '$0 == site " {" { s = 1 } s { print } s && /^}$/ { exit }' "$REPO_ROOT/Caddyfile"
}

@test "sdwa5.org enforces the storefront CSP and leaves the APIs out" {
    local block
    block="$(site_block https://sdwa5.org)"
    grep -q '@storefront not path /api /api/\* /store-api /store-api/\* /csp-report$' <<<"$block"
    grep -q "header @storefront Content-Security-Policy \"default-src 'self';.*frame-src 'self' https://w.soundcloud.com;.*object-src 'none';.*report-uri /csp-report\"" <<<"$block"
    ! grep -q 'Content-Security-Policy-Report-Only' <<<"$block" || false
}

@test "the administration of Shopware answers under its own host name only" {
    local block
    block="$(site_block https://sdwa5.org)"
    grep -qxF '    @admin path /admin /admin/*' <<<"$block"
    grep -qxF '    redir @admin https://admin.sdwa5.org/admin' <<<"$block"

    block="$(site_block admin.sdwa5.org)"
    grep -qxF '    redir / /admin' <<<"$block"
    grep -qxF '    reverse_proxy 127.0.0.1:8001 {' <<<"$block"
    ! grep -qE 'import docs|file_server' <<<"$block" || false
}

@test "only sdwa5.org and 3d.sdwa5.org carry a CSP, so the other sites keep their upstream behaviour" {
    [ "$(grep -cE '^[[:space:]]*header .*Content-Security-Policy' "$REPO_ROOT/Caddyfile")" -eq 2 ]
    # The search of the docs is WebAssembly.
    site_block https://sdwa5.org | grep -q "script-src 'self' 'unsafe-inline' 'wasm-unsafe-eval';"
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
    for pair in https://sdwa5.org:sdwa5.org admin.sdwa5.org:admin.sdwa5.org \
        vault.sdwa5.org:vault.sdwa5.org erp.sdwa5.org:erp.sdwa5.org \
        paper.sdwa5.org:paper.sdwa5.org paper.ripper.sdwa5.org:paper.ripper.sdwa5.org \
        chimodiazz.sdwa5.org:chimodiazz.sdwa5.org docs.sdwa5.org:docs.sdwa5.org \
        www.sdwa5.org:www.sdwa5.org 3d.sdwa5.org:3d.sdwa5.org; do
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

# The rules of the docs below sdwa5.org/docs/, which the shop's block imports.
docs_rules() {
    awk '$0 == "(docs) {" { s = 1 } s { print } s && /^}$/ { exit }' "$REPO_ROOT/Caddyfile"
}

@test "docs.sdwa5.org sends every address to the same page below sdwa5.org/docs/" {
    local block
    block="$(site_block docs.sdwa5.org)"
    grep -qE '^    redir https://sdwa5\.org/docs\{uri\} 301$' <<<"$block"
    ! grep -qE 'file_server|reverse_proxy' <<<"$block" || false
    site_block https://sdwa5.org | grep -qx '    import docs'
}

@test "www.sdwa5.org sends every address to the same one at sdwa5.org" {
    local block
    block="$(site_block www.sdwa5.org)"
    grep -qE '^    redir https://sdwa5\.org\{uri\} 301$' <<<"$block"
    ! grep -qE 'file_server|reverse_proxy' <<<"$block" || false
}

@test "the docs come from the shop, and from disk while it is away" {
    local block
    block="$(docs_rules | sed -n '/^    handle @docs_page {/,/^    }/p')"
    grep -qE '^\s+reverse_proxy 127\.0\.0\.1:8001 \{$' <<<"$block"
    grep -qE '^\s+@docs_away status 3xx 5xx$' <<<"$block"
    grep -qE '^\s+error 503$' <<<"$block"

    block="$(docs_rules | sed -n '/^    handle_errors 5xx {/,/^    }/p')"
    grep -qE '^\s+handle @docs_page \{$' <<<"$block"
    grep -qE '^\s+root \* /opt/docker/docs-src/web/public$' <<<"$block"
    grep -qE '^\s+status 200$' <<<"$block"
}

@test "the docs send Markdown and links that leave docs/ to GitHub, and two manuals to their pages" {
    local block
    block="$(docs_rules)"
    grep -qF 'redir @docs_dsp {re.1}/overview.html 302' <<<"$block"
    grep -qF '@docs_repository path /files/* /tools/*' <<<"$block"
    grep -qF 'redir @docs_repository https://github.com/SdWa5/dsp/blob/main{path} 302' <<<"$block"
    grep -qF 'redir @docs_text https://github.com/SdWa5/dsp/blob/main/docs/{re.1} 302' <<<"$block"
    grep -qF 'redir /dsp/automation.md /docs/software/dsp-editor/auto-eq/ 301' <<<"$block"
    grep -qF 'redir /dsp/protocol.md /docs/software/dsp-editor/protocol/ 301' <<<"$block"
}

@test "3d.sdwa5.org is served from its built pages and loads nothing from elsewhere" {
    local block
    block="$(site_block 3d.sdwa5.org)"
    grep -qE '^\s+header Cache-Control no-cache$' <<<"$block"
    grep -qE '^\s+header X-Content-Type-Options nosniff$' <<<"$block"
    grep -qFx "    header Content-Security-Policy \"default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self'; img-src 'self' blob:; connect-src 'self' blob:; worker-src 'self'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'\"" <<<"$block"
    ! grep -q 'https\?:' <<<"$block" || false
    grep -qE '^\s+root \* /opt/docker/docs-src/3d/public$' <<<"$block"
    [ "$(grep -A1 'handle /live {' <<<"$block" | tail -n 1 | tr -s ' ')" = ' reverse_proxy 127.0.0.1:8009' ]
}
