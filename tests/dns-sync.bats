#!/usr/bin/env bats
# Tests for tools/dns/sync.sh and the records in tools/dns/. tests/run.sh validates dnsconfig.js itself.

load test_helper

setup() {
    common_setup
    export DESEC_TOKEN_FILE="$BATS_TEST_TMPDIR/token"
    export DOCKER_CALLS="$BATS_TEST_TMPDIR/docker.log"
    printf 'invented-token\n' > "$DESEC_TOKEN_FILE"
    : > "$DOCKER_CALLS"

    # Records its arguments and the token it would hand to the container.
    mkdir -p "$BATS_TEST_TMPDIR/bin"
    cat > "$BATS_TEST_TMPDIR/bin/docker" <<'EOF'
#!/usr/bin/env bash
printf 'arguments: %s\n' "$*" >> "$DOCKER_CALLS"
printf 'token: %s\n' "${DESEC_TOKEN:-}" >> "$DOCKER_CALLS"
exit "${STUB_DOCKER_EXIT:-0}"
EOF
    chmod +x "$BATS_TEST_TMPDIR/bin/docker"
    export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

sync() {
    run "$REPO_ROOT/tools/dns/sync.sh" "$@"
}

@test "without an option it only previews" {
    sync
    [ "$status" -eq 0 ]
    grep -q '^arguments: .* preview$' "$DOCKER_CALLS"
    [[ "$output" == *"nothing was written"* ]]
}

@test "--apply pushes and does not claim a dry run" {
    sync --apply
    [ "$status" -eq 0 ]
    grep -q '^arguments: .* push$' "$DOCKER_CALLS"
    [[ "$output" != *"nothing was written"* ]]
}

@test "the token reaches the container through the environment only" {
    sync --apply
    grep -qx 'token: invented-token' "$DOCKER_CALLS"
    grep -q '^arguments: .*--env DESEC_TOKEN ' "$DOCKER_CALLS"
    run grep '^arguments: .*invented-token' "$DOCKER_CALLS"
    [ "$status" -ne 0 ]
}

@test "a missing or empty token file stops before docker" {
    : > "$DESEC_TOKEN_FILE"
    sync
    [ "$status" -eq 1 ]
    [[ "$output" == *"no API token"* ]]

    rm "$DESEC_TOKEN_FILE"
    sync --apply
    [ "$status" -eq 1 ]
    [ ! -s "$DOCKER_CALLS" ]
}

@test "--check needs neither token nor network" {
    rm "$DESEC_TOKEN_FILE"
    sync --check
    [ "$status" -eq 0 ]
    grep -q '^arguments: .*--network none .* check$' "$DOCKER_CALLS"
}

@test "an unknown option stops before docker" {
    sync --aply
    [ "$status" -eq 1 ]
    [ ! -s "$DOCKER_CALLS" ]
}

@test "a failed run is reported as failed" {
    export STUB_DOCKER_EXIT=7
    sync
    [ "$status" -eq 7 ]
    [[ "$output" != *"nothing was written"* ]]
}

@test "--help shows usage and environment" {
    sync --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"--apply"* ]]
    [[ "$output" == *"DESEC_TOKEN_FILE"* ]]
}

@test "the credentials file names the variable and holds no token" {
    run jq -r '.desec["auth-token"]' "$REPO_ROOT/tools/dns/creds.json"
    [ "$output" = '$DESEC_TOKEN' ]
}

@test "the Google Workspace mail records stay in the zone" {
    config="$REPO_ROOT/tools/dns/dnsconfig.js"
    grep -qF 'MX("@", 1, "smtp.google.com.")' "$config"
    grep -qF 'v=spf1 include:_spf.google.com ~all' "$config"
    grep -qF '"google._domainkey"' "$config"
}
