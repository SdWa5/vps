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

@test "no file, an unknown option, another action and a record without id stop before any request" {
    sync
    [ "$status" -ne 0 ]
    sync "$SYNC_FILE" --frobnicate
    [ "$status" -ne 0 ]
    sync "$SYNC_FILE" --undo
    [ "$status" -ne 0 ]
    jq '.[0].action = "replace"' "$SYNC_FILE" > "$BATS_TEST_TMPDIR/action.json"
    sync "$BATS_TEST_TMPDIR/action.json" --apply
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

@test "undo saves the old values and the removal of new records" {
    sync "$SYNC_FILE" --undo "$BATS_TEST_TMPDIR/undo.json"
    [ "$status" -eq 0 ]
    [ -z "$(written)" ]
    [ "$(jq -cS . "$BATS_TEST_TMPDIR/undo.json")" = "$(jq -ncS '[
        {entity: "category", action: "upsert", payload: [
            {id: "about", active: true, translations: {"en-GB": {metaTitle: "About"}, "de-DE": {metaTitle: null}}}
        ]},
        {entity: "category", action: "delete", payload: [{id: "docs"}]}
    ]')" ]
}

@test "undo never replaces a file and refuses a delete" {
    printf '[]' > "$BATS_TEST_TMPDIR/undo.json"
    sync "$SYNC_FILE" --undo "$BATS_TEST_TMPDIR/undo.json" --apply
    [ "$status" -ne 0 ]
    [ "$(cat "$BATS_TEST_TMPDIR/undo.json")" = "[]" ]
    jq '.[0].action = "delete"' "$SYNC_FILE" > "$BATS_TEST_TMPDIR/delete.json"
    sync "$BATS_TEST_TMPDIR/delete.json" --undo "$BATS_TEST_TMPDIR/new.json"
    [ "$status" -ne 0 ]
    [ ! -s "$STUB_SW_LOG" ]
}

@test "a delete names only records the shop still holds" {
    jq '.[0].action = "delete"' "$SYNC_FILE" > "$BATS_TEST_TMPDIR/delete.json"
    sync "$BATS_TEST_TMPDIR/delete.json"
    [ "$status" -eq 0 ]
    [[ "$output" == *'category about id: "about" -> null'* ]]
    [[ "$output" == *"1 fields to change."* ]]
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

# Else a second run of one file would bring back what another one changed.
@test "no value stands in two tracked files" {
    run jq --raw-output --null-input '
        [inputs[] | .entity as $entity | .payload[] | .id as $id
            | del(.id) | paths(type != "object" and type != "array")
            | "\($entity) \($id) \(map(tostring) | join("."))"]
        | group_by(.)[] | select(length > 1) | first' "$REPO_ROOT"/tools/shopware/sync/*.json
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

# The readiness check of a deploy opens the first entry of the main menu whose layout is a product list. That is the
# default of a new category, and a link has no page to open.
@test "a link in the main menu names its layout" {
    run jq --raw-output '.[] | select(.entity == "category") | .payload[]
        | select(.type == "link" and .parentId == "019c36d7497172cfb7b2e3668d0bef8f" and (has("cmsPageId") | not))
        | .id' "$REPO_ROOT"/tools/shopware/sync/*.json
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

# Shopware sorts a level by these references. It appends an entry that names one twice or none that exists.
@test "the main menu is one chain" {
    jq -e '.[0].payload | map(select(has("parentId") | not)) as $entries
        | [limit($entries | length; {id: null} | recurse(.id as $last | $entries[] | select(.afterCategoryId == $last))
            | .id | values)] == ($entries | map(.id)) and ($entries | length) == 8' \
        "$REPO_ROOT/tools/shopware/sync/main-menu.json"
}

# The payment page has no entry in the navigation, only this link.
@test "the footer line on VAT keeps its link to the payment page" {
    jq -e '[.[] | select(.entity == "snippet") | .payload[] | select(.translationKey == "footer.includeVatTextPage")]
        | length == 2 and all(.value | contains("<a href=\"%url%\">"))' \
        "$REPO_ROOT/tools/shopware/sync/pickup-only.json"
}
