#!/usr/bin/env bats
# Tests for monitoring/page-counts.py

load test_helper

setup() {
    common_setup
    export TZ=Europe/Berlin
    export PAGE_COUNTS_LOGS="$BATS_TEST_TMPDIR/logs"
    export PAGE_COUNTS_FILE="$BATS_TEST_TMPDIR/kept/pages.tsv"
    export PAGE_COUNTS_TODAY=2026-12-04
    mkdir -p "$PAGE_COUNTS_LOGS"
    # Every site has a log that begins on the first day, which is never complete.
    request 3d.sdwa5.org '2026-12-01 23:00' /
    request sdwa5.org '2026-12-01 23:00' /
}

# request SITE TIME PATH [STATUS] [KIND] [METHOD] [FILE], in the form Caddy writes.
request() {
    local kind="${5-text/html; charset=utf-8}" headers='{}'
    [ -z "$kind" ] || headers="{\"Content-Type\":[\"$kind\"]}"
    printf '{"level":"info","ts":%s.5,"request":{"client_ip":"192.0.2.7","method":"%s","uri":"%s","headers":{"User-Agent":["%s"]}},"status":%s,"resp_headers":%s}\n' \
        "$(date -d "$2" +%s)" "${6:-GET}" "$3" "${BROWSER:-Secret Browser}" "${4:-200}" "$headers" >> "$PAGE_COUNTS_LOGS/${7:-access-$1.log}"
}

counts() { run "$REPO_ROOT/monitoring/page-counts.py"; }

line() { awk -v day="$1" -v site="$2" '$1 == day && $2 == site { print $3, $4 }' "$PAGE_COUNTS_FILE"; }

@test "pages and pages that ran in a browser are counted per day and site" {
    request 3d.sdwa5.org '2026-12-02 00:00' /
    request 3d.sdwa5.org '2026-12-02 10:00' '/?rig=everything'
    request 3d.sdwa5.org '2026-12-02 10:00' /php/php.wasm 200 application/wasm
    request 3d.sdwa5.org '2026-12-02 23:59' / 304 ''
    request 3d.sdwa5.org '2026-12-02 23:59' /php/php.wasm 304 ''
    request 3d.sdwa5.org '2026-12-03 00:00' /
    request sdwa5.org '2026-12-02 12:00' /de/Hardware/
    request sdwa5.org '2026-12-02 12:00' /de/widgets/checkout/info 204 ''
    counts
    [ "$status" -eq 0 ]
    [ "$(line 2026-12-02 3d.sdwa5.org)" = '3 2' ]
    [ "$(line 2026-12-03 3d.sdwa5.org)" = '1 0' ]
    [ "$(line 2026-12-02 sdwa5.org)" = '1 1' ]
    [ "$(line 2026-12-03 sdwa5.org)" = '0 0' ]
}

@test "files, fragments, refusals, redirects and other methods are no page" {
    request sdwa5.org '2026-12-02 12:00' /theme/all.css 200 text/css
    request sdwa5.org '2026-12-02 12:00' /theme/all.css 304 ''
    request sdwa5.org '2026-12-02 12:00' /widgets/menu/offcanvas
    request sdwa5.org '2026-12-02 12:00' /gone 404
    request sdwa5.org '2026-12-02 12:00' /docs 301 ''
    request sdwa5.org '2026-12-02 12:00' / 200 'text/html' HEAD
    request sdwa5.org '2026-12-02 12:00' /widgets/checkout/info 403 ''
    counts
    [ "$(line 2026-12-02 sdwa5.org)" = '0 0' ]
}

@test "the browsers of our own tests are left out" {
    BROWSER='HeadlessChrome/150.0' request 3d.sdwa5.org '2026-12-02 10:00' /
    BROWSER='HeadlessChrome/150.0' request 3d.sdwa5.org '2026-12-02 10:00' /php/php.wasm 200 application/wasm
    counts
    [ "$(line 2026-12-02 3d.sdwa5.org)" = '0 0' ]
}

@test "only sums are kept, no address, browser or path" {
    request sdwa5.org '2026-12-02 12:00' /Hardware/
    counts
    [ "$(head -n 1 "$PAGE_COUNTS_FILE")" = "$(printf 'day\tsite\topened\tin_browser')" ]
    [ -z "$(tail -n +2 "$PAGE_COUNTS_FILE" | tr '\t' ' ' | grep -vE '^[0-9]{4}-[0-9]{2}-[0-9]{2} [a-z0-9.]+ [0-9]+ [0-9]+$')" ]
}

@test "the running day and the first one in the logs wait or are left out" {
    request 3d.sdwa5.org '2026-12-04 08:00' /
    counts
    [ -z "$(line 2026-12-01 3d.sdwa5.org)" ]
    [ -z "$(line 2026-12-04 3d.sdwa5.org)" ]
}

@test "a second run adds nothing, and a missed night is made up for" {
    counts
    cp "$PAGE_COUNTS_FILE" "$BATS_TEST_TMPDIR/before"
    counts
    [[ "$output" == '0 new lines'* ]]
    cmp "$PAGE_COUNTS_FILE" "$BATS_TEST_TMPDIR/before"
    request 3d.sdwa5.org '2026-12-05 08:00' /
    PAGE_COUNTS_TODAY=2026-12-07 counts
    [ "$(cut -f 1 "$PAGE_COUNTS_FILE" | grep -c 2026-12-0)" -eq 10 ]
    [ "$(line 2026-12-05 3d.sdwa5.org)" = '1 0' ]
}

@test "days that the logs no longer hold are not written as empty" {
    counts
    rm "$PAGE_COUNTS_LOGS"/*
    request 3d.sdwa5.org '2026-12-20 08:00' /
    request sdwa5.org '2026-12-20 08:00' /
    PAGE_COUNTS_TODAY=2026-12-22 counts
    [ "$(tail -n 1 "$PAGE_COUNTS_FILE" | cut -f 1)" = 2026-12-21 ]
    [ -z "$(line 2026-12-10 3d.sdwa5.org)" ]
    [ -z "$(line 2026-12-20 3d.sdwa5.org)" ]
}

@test "packed logs count, and a file that is just being packed counts once" {
    local rolled=access-3d.sdwa5.org-2026-12-02T20-00-00.000-time.log
    request 3d.sdwa5.org '2026-12-02 10:00' / 200 text/html GET "$rolled"
    gzip -k "$PAGE_COUNTS_LOGS/$rolled"
    counts
    [ "$(line 2026-12-02 3d.sdwa5.org)" = '1 0' ]
    rm "$PAGE_COUNTS_FILE" "$PAGE_COUNTS_LOGS/$rolled"
    counts
    [ "$(line 2026-12-02 3d.sdwa5.org)" = '1 0' ]
}

@test "a broken line and a site without a log do not stop the others" {
    printf '{"level":"info","ts":17' >> "$PAGE_COUNTS_LOGS/access-3d.sdwa5.org.log"
    rm "$PAGE_COUNTS_LOGS/access-sdwa5.org.log"
    counts
    [ "$status" -eq 0 ]
    [[ "$output" == *'no log of sdwa5.org'* ]]
    [ "$(line 2026-12-02 3d.sdwa5.org)" = '0 0' ]
}

@test "the logs of one site are not taken for those of another" {
    request docs.sdwa5.org '2026-12-02 10:00' /
    request 3d.sdwa5.org '2026-12-02 10:00' /
    counts
    [ "$(line 2026-12-02 sdwa5.org)" = '0 0' ]
}

@test "the cron file runs it every night as root" {
    grep -qE '^25 0 \* \* \* root nice /opt/docker/monitoring/page-counts\.py ' "$REPO_ROOT/monitoring/cron.d/page-counts"
}
