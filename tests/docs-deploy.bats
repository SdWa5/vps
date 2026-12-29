#!/usr/bin/env bats

load test_helper

setup() {
    common_setup

    export DOCS_SRC_ROOT="$BATS_TEST_TMPDIR/docs-src"
    export DOCS_DEPLOY_LOCK="$BATS_TEST_TMPDIR/docs-deploy.lock"
    export STUB_GIT_LOCAL=1111111111111111111111111111111111111111
    export STUB_GIT_REMOTE="$STUB_GIT_LOCAL"

    # Extend the shared Git stub with the initial checkout commands. A fault that a test asks for hits only the
    # checkout of SdWa5/dsp, which comes first, so every test also shows what the other sources do meanwhile.
    local stub_dir="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$stub_dir"
    cat > "$stub_dir/git" <<'STUB'
#!/usr/bin/env bash
if [[ "$*" != */dsp* ]]; then
    unset STUB_CLONE_FAIL STUB_GIT_FETCH_RC STUB_GIT_FETCH_ERR STUB_GIT_RESET_RC
fi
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

existing_checkouts() {
    mkdir -p "$DOCS_SRC_ROOT/dsp/.git" "$DOCS_SRC_ROOT/web/.git" "$DOCS_SRC_ROOT/3d/.git"
}

@test "missing checkouts clone one public branch each and select its folder" {
    docs_deploy
    [ "$status" -eq 0 ]
    local name repository branch folder
    while read -r name repository branch folder; do
        [ -d "$DOCS_SRC_ROOT/$name/.git" ]
        grep -q "^clone --quiet --filter=blob:none --single-branch --branch $branch --no-checkout https://github.com/SdWa5/$repository.git " "$STUB_GIT_LOG"
        grep -q "/\.$name\..*/checkout sparse-checkout set --no-cone /$folder/$" "$STUB_GIT_LOG"
        grep -q "/\.$name\..*/checkout checkout --quiet $branch$" "$STUB_GIT_LOG"
    done <<'SOURCES'
dsp dsp main docs
web docs web public
3d 3d web public
SOURCES
    [ "$(mail_count)" -eq 0 ]
}

@test "equal commits fetch but leave the checkouts alone and stay silent" {
    existing_checkouts
    docs_deploy
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    grep -q '/dsp fetch --quiet --prune origin main$' "$STUB_GIT_LOG"
    grep -q '/web fetch --quiet --prune origin web$' "$STUB_GIT_LOG"
    grep -q '/3d fetch --quiet --prune origin web$' "$STUB_GIT_LOG"
    ! grep -q 'reset --hard' "$STUB_GIT_LOG" || false
    [ "$(mail_count)" -eq 0 ]
}

@test "a different commit resets to the fetched revision" {
    existing_checkouts
    export STUB_GIT_REMOTE=2222222222222222222222222222222222222222
    docs_deploy
    [ "$status" -eq 0 ]
    grep -q "/dsp reset --hard $STUB_GIT_REMOTE$" "$STUB_GIT_LOG"
    grep -q "/web reset --hard $STUB_GIT_REMOTE$" "$STUB_GIT_LOG"
    [ "$(mail_count)" -eq 0 ]
}

@test "a source that fails is reported and does not keep the next one from being updated" {
    existing_checkouts
    export STUB_GIT_REMOTE=2222222222222222222222222222222222222222
    STUB_GIT_RESET_RC=1 docs_deploy
    [ "$status" -eq 1 ]
    grep -q "/web reset --hard $STUB_GIT_REMOTE$" "$STUB_GIT_LOG"
    [[ "$output" == *"Updated SdWa5/docs"* ]]
    [ "$(mail_count)" -eq 1 ]
    [[ "$(mail_body)" == *"Docs deploy of SdWa5/dsp: reset failed"* ]]
}

@test "a repeated reset failure mails once and a successful run clears it" {
    existing_checkouts
    export STUB_GIT_REMOTE=2222222222222222222222222222222222222222
    FAKE_NOW=1000000 STUB_GIT_RESET_RC=1 docs_deploy
    [ "$status" -eq 1 ]
    FAKE_NOW=1086400 STUB_GIT_RESET_RC=1 docs_deploy
    [ "$status" -eq 1 ]
    [ "$(mail_count)" -eq 1 ]

    docs_deploy
    [ "$status" -eq 0 ]
    STUB_GIT_RESET_RC=1 docs_deploy
    [ "$status" -eq 1 ]
    [ "$(mail_count)" -eq 2 ]
}

@test "fetch failures wait for grace and back off between alerts" {
    existing_checkouts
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
    [ "$(ls -A "$DOCS_SRC_ROOT")" = $'3d\nweb' ]
    [ "$(mail_count)" -eq 0 ]
    FAKE_NOW=1000900 STUB_CLONE_FAIL=1 docs_deploy
    [ "$status" -eq 1 ]
    [ "$(mail_count)" -eq 1 ]
    FAKE_NOW=1001200 docs_deploy
    [ "$status" -eq 0 ]
    [ -d "$DOCS_SRC_ROOT/dsp/.git" ]
    [ "$(mail_count)" -eq 2 ]
    [[ "$(mail_body)" == *"remote reachable again"* ]]
}

@test "dry run on absent checkouts does not call Git or write" {
    docs_deploy --dry-run
    [ "$status" -eq 0 ]
    [ "$(grep -c 'Would clone:' <<<"$output")" -eq 3 ]
    [ ! -s "$STUB_GIT_LOG" ]
    [ ! -e "$DOCS_SRC_ROOT" ]
    [ ! -e "$DOCS_DEPLOY_LOCK" ]
    [ "$(mail_count)" -eq 0 ]
}
