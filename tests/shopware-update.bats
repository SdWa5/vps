#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

# The script runs against a throwaway origin and its clone (SDWA5_REPO_ROOT).
# The scripts it calls in its worktree are stubs on that origin's main. They and
# the stubs for docker, ssh and curl log every call.

DIGEST_A="sha256:$(printf 'a%.0s' {1..64})"
DIGEST_B="sha256:$(printf 'b%.0s' {1..64})"

setup() {
    export UPDATE_SCRIPT="$BATS_TEST_DIRNAME/../tools/shopware/update.sh"
    export SDWA5_REPO_ROOT="$BATS_TEST_TMPDIR/clone"
    export SDWA5_SHOPWARE_UPDATE_DIR="$BATS_TEST_TMPDIR/cache/update"
    export SDWA5_SHOPWARE_SSH='root@host.test'
    export SDWA5_SHOPWARE_URL='https://shop.test'
    export CALLS="$BATS_TEST_TMPDIR/calls.log" ORIGIN="$BATS_TEST_TMPDIR/origin.git"
    export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
    export DIGEST="$DIGEST_A"
    unset NEW_CORE CHECKS_FAIL STOREFRONT_FAIL SHIP_FAIL DEPLOY_EXIT CURL_EXIT LAYERS_AFTER_COMMIT
    mkdir "$BATS_TEST_TMPDIR/bin"
    export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
    : > "$CALLS"
    repository
    stubs
}

# lock CORE FROSH_TOOLS MAILER: a composer.lock with four packages.
lock() {
    printf '{"packages": [{"name": "frosh/tools", "version": "%s"}, {"name": "shopware/core", "version": "v%s"},' "$2" "$1"
    printf ' {"name": "shopware/storefront", "version": "v%s"}, {"name": "symfony/mailer", "version": "%s"}]}\n' "$1" "$3"
}

repository() {
    local seed="$BATS_TEST_TMPDIR/seed"
    git init -q --bare -b main "$ORIGIN"
    git clone -q "$ORIGIN" "$seed" 2>/dev/null
    mkdir -p "$seed"/{shopware,shopware-html-data,tools/shopware,tests/storefront}
    printf 'services:\n  shopware:\n    image: localhost/sdwa5-shopware:6.7.17.1-1\n' > "$seed/docker-compose.yml"
    printf 'FROM registry.test/cli:latest-php-8.5@%s AS build\nFROM registry.test/base:8.5-frankenphp@%s\n' \
        "$DIGEST_A" "$DIGEST_A" > "$seed/shopware/Dockerfile"
    printf '{"require": {"frosh/tools": "^3.18", "shopware/core": "~6.7.0", "shopware/storefront": "*"}}\n' \
        > "$seed/shopware-html-data/composer.json"
    lock 6.7.17.1 3.18.0 v7.4.1 > "$seed/shopware-html-data/composer.lock"
    printf '{\n  "name": "sdwa5/test",\n  "version": "1.2.3"\n}\n' > "$seed/composer.json"
    printf '# Changelog\n\n## [Unreleased]\n\n- open\n\n## [1.2.3] - 2026-12-01\n\n### Added\n\n- old\n' > "$seed/CHANGELOG.md"

    cat > "$seed/tools/shopware/image.sh" << 'STUB'
#!/bin/bash
printf 'image.sh %s\n' "$*" >> "$CALLS"
[[ -z "${SDWA5_REPO_ROOT:-}" ]] || { echo 'image.sh would work in the checkout' >&2; exit 1; }
case "$*" in
    'composer update '*) [[ -z "${NEW_CORE:-}" ]] || cp "$BATS_TEST_TMPDIR/new.lock" shopware-html-data/composer.lock ;;
    build)
        git diff --quiet HEAD && touch "$BATS_TEST_TMPDIR/built-from-commit"
        [[ -z "${SECOND_RUN:-}" ]] || bash "$UPDATE_SCRIPT" prepare 2>&1
        grep 'image:' docker-compose.yml >> "$CALLS" ;;
    ship) exit "${SHIP_FAIL:-0}" ;;
esac
STUB
    cat > "$seed/tools/shopware/dev-instance.sh" << 'STUB'
#!/bin/bash
printf 'dev-instance.sh %s\n' "$*" >> "$CALLS"
# Like the shared connection that ssh leaves behind.
if [[ "$1" == fetch && -n "${KEEP_CONNECTION:-}" ]]; then sleep 20 > /dev/null 2>&1 3>&- & fi
STUB
    cat > "$seed/tests/storefront/run.sh" << 'STUB'
#!/bin/bash
printf 'storefront %s\n' "$SDWA5_STOREFRONT_URL" >> "$CALLS"
exit "${STOREFRONT_FAIL:-0}"
STUB
    cat > "$seed/tests/run.sh" << 'STUB'
#!/bin/bash
printf 'tests %s\n' "$*" >> "$CALLS"
exit "${CHECKS_FAIL:-0}"
STUB
    chmod +x "$seed"/tools/shopware/*.sh "$seed/tests/run.sh" "$seed/tests/storefront/run.sh"
    git -C "$seed" add -A
    git -C "$seed" commit -qm init
    git -C "$seed" push -q origin HEAD:main
    git clone -q "$ORIGIN" "$SDWA5_REPO_ROOT"
}

# DIGEST is what the registry names for every tag. LAYERS_AFTER_COMMIT replaces
# the layers of an image that was built from a clean checkout.
stubs() {
    cat > "$BATS_TEST_TMPDIR/bin/docker" << 'STUB'
#!/bin/bash
printf 'docker %s\n' "$*" >> "$CALLS"
case "$*" in
    'buildx imagetools inspect '*) printf '%s\n' "$DIGEST" ;;
    *'.RootFS.Layers'*)
        if [[ -e "$BATS_TEST_TMPDIR/built-from-commit" ]]; then echo "${LAYERS_AFTER_COMMIT:-layers}"; else echo layers; fi ;;
    'image ls --digests '*' registry.test/cli')
        printf '%s registry.test/cli@%s\n' '<none>' "$DIGEST" '<none>' sha256:old latest sha256:tagged ;;
    'image ls '*' localhost/sdwa5-shopware')
        printf 'localhost/sdwa5-shopware:%s\n' 6.7.17.1-1 6.7.9.0-1 6.7.18.0-1 6.7.10.0-2 ;;
esac
STUB
    cat > "$BATS_TEST_TMPDIR/bin/ssh" << 'STUB'
#!/bin/bash
printf 'ssh %s\n' "$*" >> "$CALLS"
cat > "$BATS_TEST_TMPDIR/remote.sh"
exit "${DEPLOY_EXIT:-0}"
STUB
    cat > "$BATS_TEST_TMPDIR/bin/curl" << 'STUB'
#!/bin/bash
printf 'curl %s\n' "${@: -1}" >> "$CALLS"
exit "${CURL_EXIT:-0}"
STUB
    chmod +x "$BATS_TEST_TMPDIR"/bin/*
}

update() { bash "$UPDATE_SCRIPT" "$@"; }

# prepared: a finished `prepare` for Shopware 6.7.18.0.
prepared() {
    lock 6.7.18.0 3.18.1 v7.4.2 > "$BATS_TEST_TMPDIR/new.lock"
    NEW_CORE=1 update prepare > /dev/null 2>&1
    : > "$CALLS"
}

# other_change FILE: somebody else's commit on main.
other_change() {
    local other="$BATS_TEST_TMPDIR/other"
    git clone -q "$ORIGIN" "$other"
    printf '# other\n' >> "$other/$1"
    git -C "$other" add -A
    git -C "$other" commit -qm other
    git -C "$other" push -q origin HEAD:main
}

on_main() { git -C "$ORIGIN" show "main:$1"; }

@test "--help exits 0 and anything unknown exits 2" {
    run update --help
    [ "$status" -eq 0 ]
    [[ "$output" == *'Update the sdwa5.org shop'* ]]
    for arguments in '' deploy 'live now' 'prepare --force'; do
        # shellcheck disable=SC2086
        run update $arguments
        [ "$status" -eq 2 ]
    done
    [ ! -s "$CALLS" ]
}

@test "prepare with nothing newer builds nothing and leaves nothing behind" {
    run update prepare
    [ "$status" -eq 0 ]
    [[ "$output" == *'Nothing newer.'* ]]
    run ! grep -qE 'image.sh build|dev-instance.sh|storefront' "$CALLS"
    [ ! -e "$SDWA5_SHOPWARE_UPDATE_DIR" ]
    [ "$(git -C "$SDWA5_REPO_ROOT" worktree list | wc -l)" -eq 1 ]
}

@test "prepare asks Composer for updates without installing or running anything" {
    run update prepare
    grep -qx 'image.sh composer update --with-all-dependencies --no-install --no-scripts --no-plugins --no-interaction --no-progress' "$CALLS"
    grep -qx 'image.sh composer outdated --direct --locked --major-only --no-interaction' "$CALLS"
}

@test "prepare builds and rehearses a new Shopware version, and commits and pushes nothing" {
    before="$(git -C "$ORIGIN" rev-parse main)"
    lock 6.7.18.0 3.18.1 v7.4.2 > "$BATS_TEST_TMPDIR/new.lock"
    NEW_CORE=1 run update prepare
    [ "$status" -eq 0 ]
    [[ "$output" == *'Rehearsed: localhost/sdwa5-shopware:6.7.18.0-1'* ]]
    [[ "$output" == *'`frosh/tools` 3.18.1, `shopware/core` 6.7.18.0, 2 more packages'* ]]
    run grep -nE 'image: |image.sh build|dev-instance.sh|storefront|^tests|^ssh' "$CALLS"
    [ "$(cut -d: -f2- <<< "$output")" = 'tests tests/compose.bats tests/shopware-plugins.bats
image.sh build
    image: localhost/sdwa5-shopware:6.7.18.0-1
ssh -n -o BatchMode=yes root@host.test DATABASE_BACKUP_CONTAINERS=shopware_db /opt/docker/monitoring/database-backup.sh
dev-instance.sh fetch
dev-instance.sh restore
storefront http://localhost:8090' ]
    [ "$(git -C "$SDWA5_SHOPWARE_UPDATE_DIR" rev-parse HEAD)" = "$before" ]
    [ "$(git -C "$ORIGIN" rev-parse main)" = "$before" ]
    run ! grep -q 'image.sh ship' "$CALLS"
}

@test "prepare rehearses no older data when the backup on the host fails" {
    DEPLOY_EXIT=1 run update prepare --rebuild
    [ "$status" -eq 1 ]
    [[ "$output" == *'the backup of shopware_db on root@host.test failed.'* ]]
    run ! grep -qE 'dev-instance.sh|storefront' "$CALLS"
}

@test "a new base image alone raises the build number and pins both digests" {
    DIGEST="$DIGEST_B" run update prepare
    [ "$status" -eq 0 ]
    [[ "$output" == *'Rehearsed: localhost/sdwa5-shopware:6.7.17.1-2'* ]]
    [[ "$output" == *'new base images'* ]]
    [ "$(cat "$SDWA5_SHOPWARE_UPDATE_DIR/shopware/Dockerfile")" = "FROM registry.test/cli:latest-php-8.5@$DIGEST_B AS build
FROM registry.test/base:8.5-frankenphp@$DIGEST_B" ]
    grep -qx 'docker buildx imagetools inspect --format {{.Manifest.Digest}} registry.test/cli:latest-php-8.5' "$CALLS"
}

@test "prepare stops when the registry names no digest" {
    DIGEST='' run update prepare
    [ "$status" -eq 1 ]
    [[ "$output" == *'names no digest for registry.test/cli:latest-php-8.5'* ]]
    run ! grep -q 'image.sh' "$CALLS"
}

@test "prepare --rebuild goes on with nothing newer" {
    run update prepare --rebuild
    [ "$status" -eq 0 ]
    [[ "$output" == *'Rehearsed: localhost/sdwa5-shopware:6.7.17.1-2'* ]]
    [[ "$output" == *'rebuilt from the merged files'* ]]
}

@test "prepare starts over from main when an earlier run is left" {
    prepared
    printf 'left over\n' > "$SDWA5_SHOPWARE_UPDATE_DIR/left-over"
    run update prepare
    [ "$status" -eq 0 ]
    [[ "$output" == *'Nothing newer.'* ]]
    [ ! -e "$SDWA5_SHOPWARE_UPDATE_DIR" ]
}

@test "prepare builds nothing when the repository's checks fail" {
    CHECKS_FAIL=1 run update prepare --rebuild
    [ "$status" -eq 1 ]
    run ! grep -qE 'image.sh build|dev-instance.sh|storefront' "$CALLS"
}

@test "live refuses without a rehearsal and after a failed one" {
    run update live
    [ "$status" -eq 1 ]
    [[ "$output" == *'Run prepare first'* ]]
    STOREFRONT_FAIL=1 run update prepare --rebuild
    [ "$status" -eq 1 ]
    run update live
    [ "$status" -eq 1 ]
    [[ "$output" == *'Run prepare again'* ]]
    run ! grep -qE '^ssh .* bash -s|image.sh ship' "$CALLS"
}

@test "live commits, merges, ships, deploys, checks and cleans up" {
    prepared
    run update live
    [ "$status" -eq 0 ]
    [[ "$output" == *'Live: localhost/sdwa5-shopware:6.7.18.0-1'* ]]

    [ "$(git -C "$ORIGIN" log -1 --format=%s main)" = 'Merge feature/shopware-6.7.18.0-1 into main' ]
    [ "$(git -C "$ORIGIN" log -1 --format=%B main^2)" = '
feature/shopware-6.7.18.0-1
sdwa5/test 1.3.0

### Changed

- shop image 6.7.18.0-1: `frosh/tools` 3.18.1, `shopware/core` 6.7.18.0, 2 more packages' ]
    [ "$(on_main composer.json | jq -r .version)" = 1.3.0 ]
    on_main docker-compose.yml | grep -qx '    image: localhost/sdwa5-shopware:6.7.18.0-1'
    [ "$(on_main CHANGELOG.md)" = "# Changelog

## [Unreleased]

- open

## [1.3.0] - $(date +%F)

### Changed

- shop image 6.7.18.0-1: \`frosh/tools\` 3.18.1, \`shopware/core\` 6.7.18.0, 2 more packages

## [1.2.3] - 2026-12-01

### Added

- old" ]

    ship="$(grep -n 'image.sh ship' "$CALLS" | cut -d: -f1)"
    deploy="$(grep -n '^ssh -o BatchMode=yes root@host.test bash -s -- localhost/sdwa5-shopware:6.7.18.0-1' "$CALLS" | cut -d: -f1)"
    check="$(grep -n 'curl https://shop.test/admin' "$CALLS" | cut -d: -f1)"
    purge="$(grep -n 'dev-instance.sh purge' "$CALLS" | cut -d: -f1)"
    [ "$ship" -lt "$deploy" ] && [ "$deploy" -lt "$check" ] && [ "$check" -lt "$purge" ]
    [ ! -e "$SDWA5_SHOPWARE_UPDATE_DIR" ]
}

@test "the host pulls, checks the image name and deploys as a systemd unit" {
    prepared
    run update live
    bash -n "$BATS_TEST_TMPDIR/remote.sh"
    pull="$(grep -n 'git pull --quiet --ff-only' "$BATS_TEST_TMPDIR/remote.sh" | cut -d: -f1)"
    name="$(grep -n 'grep -qxF "    image: \$1" docker-compose.yml' "$BATS_TEST_TMPDIR/remote.sh" | cut -d: -f1)"
    unit="$(grep -n 'systemd-run .*--wait .*tools/shopware/deploy.sh' "$BATS_TEST_TMPDIR/remote.sh" | cut -d: -f1)"
    [ "$pull" -lt "$name" ] && [ "$name" -lt "$unit" ]
}

@test "live keeps the two newest shop images" {
    prepared
    run update live
    grep -qx 'docker image rm localhost/sdwa5-shopware:6.7.9.0-1 localhost/sdwa5-shopware:6.7.10.0-2' "$CALLS"
}

@test "live removes the untagged base images of earlier builds" {
    prepared
    run update live
    [ "$status" -eq 0 ]
    [ "$(grep -c '^docker image rm registry.test' "$CALLS")" -eq 1 ]
    grep -qx 'docker image rm registry.test/cli@sha256:old' "$CALLS"
}

@test "live stops before the merge when the commit builds another image" {
    prepared
    before="$(git -C "$ORIGIN" rev-parse main)"
    LAYERS_AFTER_COMMIT=other run update live
    [ "$status" -eq 1 ]
    [[ "$output" == *'another image than the rehearsed one'* ]]
    [ "$(git -C "$ORIGIN" rev-parse main)" = "$before" ]
    run update live
    [ "$status" -eq 1 ]
    [[ "$output" == *'Run prepare again'* ]]
    run ! grep -qE '^ssh|image.sh ship' "$CALLS"
}

@test "live can be repeated after a commit that failed" {
    prepared
    hook="$SDWA5_REPO_ROOT/.git/hooks/pre-commit"
    printf '#!/bin/sh\nexit 1\n' > "$hook"
    chmod +x "$hook"
    run update live
    [ "$status" -eq 1 ]
    run ! grep -qE '^ssh|image.sh' "$CALLS"
    rm "$hook"
    run update live
    [ "$status" -eq 0 ]
    [ "$(on_main CHANGELOG.md | grep -c '^## \[1.3.0\]')" -eq 1 ]
    [ "$(on_main composer.json | jq -r .version)" = 1.3.0 ]
}

@test "live can be repeated after a failed upload, and prepare waits for it" {
    prepared
    SHIP_FAIL=1 run update live
    [ "$status" -eq 1 ]
    merged="$(git -C "$ORIGIN" rev-parse main)"
    run update prepare
    [ "$status" -eq 1 ]
    [[ "$output" == *'merged but not live yet'* ]]
    run update live
    [ "$status" -eq 0 ]
    [ "$(git -C "$ORIGIN" rev-parse main)" = "$merged" ]
    [ "$(grep -c '^ssh' "$CALLS")" -eq 1 ]
}

@test "a failed deploy or a page that does not answer names the way back" {
    prepared
    DEPLOY_EXIT=1 run update live
    [ "$status" -eq 1 ]
    [[ "$output" == *'the deploy failed'*'#rollback'* ]]
    CURL_EXIT=22 run update live
    [ "$status" -eq 1 ]
    [[ "$output" == *'https://shop.test/ does not answer'*'#rollback'* ]]
    run ! grep -q 'dev-instance.sh purge' "$CALLS"
}

@test "live takes over other commits on main" {
    prepared
    other_change README.md
    run update live
    [ "$status" -eq 0 ]
    [ "$(on_main README.md)" = '# other' ]
    on_main docker-compose.yml | grep -qx '    image: localhost/sdwa5-shopware:6.7.18.0-1'
}

@test "live refuses when main has changed a file of the update" {
    prepared
    other_change docker-compose.yml
    run update live
    [ "$status" -eq 1 ]
    [[ "$output" == *'main has changed the same files since'* ]]
    run ! grep -qE '^ssh|image.sh' "$CALLS"
}

@test "a process that a run leaves behind does not keep the lock" {
    KEEP_CONNECTION=1 run update prepare --rebuild
    [ "$status" -eq 0 ]
    pgrep -f 'sleep 20' > /dev/null
    run update live
    [ "$status" -eq 0 ]
}

@test "a second run at the same time refuses" {
    SECOND_RUN=1 run update prepare --rebuild
    [ "$status" -eq 0 ]
    [[ "$output" == *'another run is active'* ]]
    [ "$(grep -c '^image.sh composer update' "$CALLS")" -eq 1 ]
}
