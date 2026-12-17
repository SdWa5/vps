#!/usr/bin/env bats

load test_helper

setup() {
    common_setup

    export DOCS_SRC_DIR="$BATS_TEST_TMPDIR/docs-src/dsp"
    export DOCS_DEPLOY_LOCK="$BATS_TEST_TMPDIR/docs-deploy.lock"
    export STUB_GIT_LOCAL=1111111111111111111111111111111111111111
    export STUB_GIT_REMOTE="$STUB_GIT_LOCAL"

    # Extend the shared Git stub with only the initial checkout commands.
    local stub_dir="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$stub_dir"
    cat > "$stub_dir/git" <<'STUB'
#!/usr/bin/env bash
case "$1" in
    clone)
        printf '%s\n' "$*" >> "$STUB_GIT_LOG"
        if [[ "${STUB_CLONE_FAIL:-0}" == 1 ]]; then
            echo "Could not resolve host: github.com" >&2
            exit 128
        fi
        mkdir -p "${!#}/.git"
        ;;
    -C)
        case "$3" in
            sparse-checkout|checkout)
                printf '%s\n' "$*" >> "$STUB_GIT_LOG"
                exit 0
                ;;
            *) exec "$REPO_ROOT/tests/stubs/git" "$@" ;;
        esac
        ;;
    *) exec "$REPO_ROOT/tests/stubs/git" "$@" ;;
esac
STUB
    chmod +x "$stub_dir/git"
    export PATH="$stub_dir:$PATH"
}

docs_deploy() {
    run "$REPO_ROOT/monitoring/docs-deploy.sh" "$@"
}

@test "missing checkout clones only the public main branch and selects docs" {
    docs_deploy
    [ "$status" -eq 0 ]
    [ -d "$DOCS_SRC_DIR/.git" ]
    grep -q '^clone --quiet --filter=blob:none --single-branch --branch main --no-checkout https://github.com/SdWa5/dsp.git ' "$STUB_GIT_LOG"
    grep -q 'sparse-checkout set --no-cone /docs/$' "$STUB_GIT_LOG"
    grep -q 'checkout --quiet main$' "$STUB_GIT_LOG"
    [ "$(mail_count)" -eq 0 ]
}

@test "equal commits fetch but leave checkout alone and stay silent" {
    mkdir -p "$DOCS_SRC_DIR/.git"
    docs_deploy
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    grep -q 'fetch --quiet --prune origin main$' "$STUB_GIT_LOG"
    ! grep -q 'reset --hard' "$STUB_GIT_LOG" || false
    [ "$(mail_count)" -eq 0 ]
}

@test "a different commit resets to the fetched revision" {
    mkdir -p "$DOCS_SRC_DIR/.git"
    export STUB_GIT_REMOTE=2222222222222222222222222222222222222222
    docs_deploy
    [ "$status" -eq 0 ]
    grep -q "reset --hard $STUB_GIT_REMOTE$" "$STUB_GIT_LOG"
    [ "$(mail_count)" -eq 0 ]
}

@test "a repeated reset failure mails once and a successful run clears it" {
    mkdir -p "$DOCS_SRC_DIR/.git"
    export STUB_GIT_REMOTE=2222222222222222222222222222222222222222
    FAKE_NOW=1000000 STUB_GIT_RESET_RC=1 docs_deploy
    [ "$status" -eq 1 ]
    FAKE_NOW=1086400 STUB_GIT_RESET_RC=1 docs_deploy
    [ "$status" -eq 1 ]
    [ "$(mail_count)" -eq 1 ]
    [[ "$(mail_body)" == *"Docs deploy: reset failed"* ]]

    docs_deploy
    [ "$status" -eq 0 ]
    STUB_GIT_RESET_RC=1 docs_deploy
    [ "$status" -eq 1 ]
    [ "$(mail_count)" -eq 2 ]
}

@test "fetch failures wait for grace and back off between alerts" {
    mkdir -p "$DOCS_SRC_DIR/.git"
    export STUB_GIT_FETCH_RC=1 STUB_GIT_FETCH_ERR="Connection timed out"

    FAKE_NOW=1000000 docs_deploy
    [ "$status" -eq 1 ]
    [ "$(mail_count)" -eq 0 ]
    FAKE_NOW=1000900 docs_deploy
    [ "$status" -eq 1 ]
    [ "$(mail_count)" -eq 1 ]
    [[ "$(mail_body)" == *"Connection timed out"* ]]
    FAKE_NOW=1087299 docs_deploy
    [ "$(mail_count)" -eq 1 ]
    FAKE_NOW=1087300 docs_deploy
    [ "$(mail_count)" -eq 2 ]
    ! grep -q 'reset --hard' "$STUB_GIT_LOG" || false
}

@test "an unreachable remote leaves no partial checkout and clone can retry" {
    FAKE_NOW=1000000 STUB_CLONE_FAIL=1 docs_deploy
    [ "$status" -eq 1 ]
    [ ! -e "$DOCS_SRC_DIR" ]
    [ -z "$(ls -A "$(dirname "$DOCS_SRC_DIR")")" ]
    [ "$(mail_count)" -eq 0 ]
    FAKE_NOW=1000900 STUB_CLONE_FAIL=1 docs_deploy
    [ "$status" -eq 1 ]
    [ "$(mail_count)" -eq 1 ]
    FAKE_NOW=1001200 docs_deploy
    [ "$status" -eq 0 ]
    [ -d "$DOCS_SRC_DIR/.git" ]
    [ "$(mail_count)" -eq 2 ]
    [[ "$(mail_body)" == *"remote reachable again"* ]]
}

@test "dry run on an absent checkout does not call Git or write" {
    docs_deploy --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"Would clone:"* ]]
    [ ! -s "$STUB_GIT_LOG" ]
    [ ! -e "$(dirname "$DOCS_SRC_DIR")" ]
    [ ! -e "$DOCS_DEPLOY_LOCK" ]
    [ "$(mail_count)" -eq 0 ]
}
