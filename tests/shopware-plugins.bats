#!/usr/bin/env bats
# Tests for how the Shopware plugins on sdwa5.org are recorded, see
# docs/shopware/plugins.md. Every plugin has to come from composer.lock, so a
# fresh checkout plus auth.json reproduces the whole set. The shop's own theme
# is locked as a path into custom/static-plugins/, which is tracked here.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    COMPOSER_JSON="$REPO_ROOT/shopware-html-data/composer.json"
    COMPOSER_LOCK="$REPO_ROOT/shopware-html-data/composer.lock"
}

@test "no third-party plugin in composer.lock is installed from a path" {
    # A path dist points into custom/plugins/, which is not in the repository,
    # so composer install on a fresh checkout cannot rebuild it. The shop's own
    # theme is the one exception, see the next test.
    run jq -r '(.packages + ."packages-dev")[]
        | select(.type == "shopware-platform-plugin" and .dist.type == "path")
        | select(.dist.url | startswith("custom/static-plugins/") | not)
        | .name' "$COMPOSER_LOCK"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "a path plugin from custom/static-plugins is in the repository" {
    # Such a lock entry is reproducible only because the directory it points at
    # is tracked here. A path to a directory that is not would rebuild nothing.
    for url in $(jq -r '(.packages + ."packages-dev")[]
            | select(.type == "shopware-platform-plugin" and .dist.type == "path")
            | .dist.url' "$COMPOSER_LOCK"); do
        [ -f "$REPO_ROOT/shopware-html-data/$url/composer.json" ] || {
            echo "$url has no composer.json in the repository"
            return 1
        }
        grep -qxF "!shopware-html-data/$url/" "$REPO_ROOT/.gitignore" || {
            echo "$url is not lifted out of .gitignore"
            return 1
        }
    done
}

@test "all twelve live plugins are locked" {
    run jq -r '(.packages + ."packages-dev")[]
        | select(.type == "shopware-platform-plugin") | .name' "$COMPOSER_LOCK"
    [ "$status" -eq 0 ]
    [ "$(echo "$output" | wc -l)" -eq 12 ]
}

@test "every locked plugin is a direct require that stays in its major version" {
    # composer.lock pins the exact version. The range decides what
    # tools/shopware/update.sh may take, and a new major version needs a person.
    for name in $(jq -r '(.packages + ."packages-dev")[]
            | select(.type == "shopware-platform-plugin") | .name' "$COMPOSER_LOCK"); do
        constraint="$(jq -r --arg n "$name" '.require[$n] // "missing"' "$COMPOSER_JSON")"
        [[ "$constraint" =~ ^\^?[0-9]+(\.[0-9]+)+$ ]] || {
            echo "$name has constraint $constraint"
            return 1
        }
    done
}

@test "Shopware stays in its major version" {
    # The second number is the major one, such as 6.7 to 6.8.
    [[ "$(jq -r '.require["shopware/core"]' "$COMPOSER_JSON")" =~ ^~6\.[0-9]+\.0$ ]]
}

@test "packages.shopware.com is a composer repository" {
    run jq -r '.repositories[] | select(.type == "composer") | .url' "$COMPOSER_JSON"
    [ "$status" -eq 0 ]
    [ "$output" = "https://packages.shopware.com" ]
}

@test ".gitignore lifts nothing under custom/plugins back out" {
    run grep -E '^!shopware-html-data/custom/plugins' "$REPO_ROOT/.gitignore"
    [ "$status" -eq 1 ]
}

@test ".gitignore lifts only the theme out of custom/" {
    run grep -E '^!shopware-html-data/custom' "$REPO_ROOT/.gitignore"
    [ "$status" -eq 0 ]
    [ "$output" = "!shopware-html-data/custom/
!shopware-html-data/custom/static-plugins/
!shopware-html-data/custom/static-plugins/SdWa5Theme/" ]
}
