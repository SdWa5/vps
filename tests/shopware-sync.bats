#!/usr/bin/env bats
# Tests for tools/shopware/sync.sh

load test_helper

setup() {
    common_setup
    sw_setup
    jq -n '{data: [{id: "one", locale: {code: "en-GB"}}, {id: "two", locale: {code: "de-DE"}}]}' \
        > "$STUB_SW_DIR/_api_search_language"
    jq -n '{data: [{id: "about", active: true, translations: [
        {languageId: "one", metaTitle: "About"},
        {languageId: "two", metaTitle: null}
    ]}]}' > "$STUB_SW_DIR/_api_search_category"
    printf '{"data":{}}' > "$STUB_SW_DIR/_api__action_sync"

    SYNC_FILE="$BATS_TEST_TMPDIR/records.json"
    jq -n '[{entity: "category", action: "upsert", payload: [
        {id: "about", active: false, translations: {"en-GB": {metaTitle: "About"}, "de-DE": {metaTitle: "Über"}}},
        {id: "docs", type: "link"}
    ]}]' > "$SYNC_FILE"
}

sync() {
    run "$REPO_ROOT/tools/shopware/sync.sh" "$@"
}

written() {
    grep -E '^(POST /api/_action/|DELETE )' "$STUB_SW_LOG" || true
}

@test "help needs no credentials and names the switch" {
    unset SW_API_URL
    export SHOPWARE_MCP_CONFIG=/nonexistent
    sync --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"--apply"* ]]
}

@test "no file, an unknown option and anything but upserts with ids stop before any request" {
    sync
    [ "$status" -ne 0 ]
    sync "$SYNC_FILE" --frobnicate
    [ "$status" -ne 0 ]
    jq '.[0].action = "delete"' "$SYNC_FILE" > "$BATS_TEST_TMPDIR/delete.json"
    sync "$BATS_TEST_TMPDIR/delete.json" --apply
    [ "$status" -ne 0 ]
    jq 'del(.[0].payload[0].id)' "$SYNC_FILE" > "$BATS_TEST_TMPDIR/no-id.json"
    sync "$BATS_TEST_TMPDIR/no-id.json" --apply
    [ "$status" -ne 0 ]
    [ ! -s "$STUB_SW_LOG" ]
}

@test "a dry run names changed and new fields only and writes nothing" {
    sync "$SYNC_FILE"
    [ "$status" -eq 0 ]
    [[ "$output" == *'category about active: true -> false'* ]]
    [[ "$output" == *'category about translations.de-DE.metaTitle: null -> "Über"'* ]]
    [[ "$output" == *'category docs id: null -> "docs"'* ]]
    [[ "$output" != *'translations.en-GB'* ]]
    [[ "$output" == *"4 fields to change."* ]]
    [ -z "$(written)" ]
}

@test "apply sends the file once as it is and clears the cache" {
    sync "$SYNC_FILE" --apply
    [ "$status" -eq 0 ]
    [ "$(written | grep -c '^POST ')" -eq 1 ]
    [ "$(written | sed -n 's|^POST /api/_action/sync ||p' | jq -cS .)" = "$(jq -cS . "$SYNC_FILE")" ]
    written | grep -q '^DELETE /api/_action/cache'
}

@test "a file the shop already holds writes nothing" {
    jq '[.[0] | .payload = [.payload[0] | .active = true | del(.translations["de-DE"])]]' "$SYNC_FILE" \
        > "$BATS_TEST_TMPDIR/same.json"
    sync "$BATS_TEST_TMPDIR/same.json" --apply
    [ "$status" -eq 0 ]
    [[ "$output" == *"0 fields written."* ]]
    [ -z "$(written)" ]
}

@test "a failed read stops before the write" {
    printf '{"errors":[{"detail":"no"}]}' > "$STUB_SW_DIR/_api_search_category"
    sync "$SYNC_FILE" --apply
    [ "$status" -ne 0 ]
    [[ "$output" == *"reading category failed"* ]]
    [ -z "$(written)" ]
}

@test "a failed write is reported and leaves the cache alone" {
    printf '{"errors":[{"detail":"no"}]}' > "$STUB_SW_DIR/_api__action_sync"
    sync "$SYNC_FILE" --apply
    [ "$status" -ne 0 ]
    [[ "$output" == *"writing"*"failed"* ]]
    ! grep -q '^DELETE ' "$STUB_SW_LOG" || false
}

# A record that changes an existing text names only its id and the new value.
@test "every tracked file is a list of upserts with ids and creates each text in both languages" {
    for file in "$REPO_ROOT"/tools/shopware/sync/*.json; do
        jq -e 'all(.[]; .action == "upsert" and all(.payload[]; .id | test("^[0-9a-f]{32}$")))' "$file"
        jq -e '[.[] | select(.entity == "snippet") | .payload[] | select(has("translationKey"))]
            | group_by(.translationKey) | all(map(.setId) | unique | length == 2)' "$file"
    done
}

# The payment page has no entry in the navigation, only this link.
@test "the footer line on VAT keeps its link to the payment page" {
    jq -e '[.[] | select(.entity == "snippet") | .payload[] | select(.translationKey == "footer.includeVatTextPage")]
        | length == 2 and all(.value | contains("<a href=\"%url%\">"))' \
        "$REPO_ROOT/tools/shopware/sync/pickup-only.json"
}
