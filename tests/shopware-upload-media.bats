#!/usr/bin/env bats
# Tests for tools/shopware/upload-media.sh

load test_helper

setup() {
    common_setup
    sw_setup
    printf 'webp-a' > "$BATS_TEST_TMPDIR/ex-a.webp"
    printf 'jpg-b' > "$BATS_TEST_TMPDIR/ex-b.jpg"
    printf '{"data":[{"id":"folder1","name":"CMS Media"}],"total":1}' > "$STUB_SW_DIR/_api_search_media-folder"
}

upload_media() {
    run "$REPO_ROOT/tools/shopware/upload-media.sh" "$@"
}

count() {
    grep -c "$1" "$STUB_SW_LOG" || true
}

@test "help needs no credentials and names the switch" {
    unset SW_API_URL
    export SHOPWARE_MCP_CONFIG=/nonexistent
    upload_media --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"--apply"* ]]
}

@test "an unknown option, no picture and a missing picture stop before any request" {
    upload_media "CMS Media" "$BATS_TEST_TMPDIR/ex-a.webp" --frobnicate
    [ "$status" -ne 0 ]
    [[ "$output" == *"frobnicate"* ]]
    upload_media "CMS Media" --apply
    [ "$status" -ne 0 ]
    [[ "$output" == *"at least one picture"* ]]
    upload_media "CMS Media" "$BATS_TEST_TMPDIR/ex-a.webp" "$BATS_TEST_TMPDIR/ex-c.webp" --apply
    [ "$status" -ne 0 ]
    [[ "$output" == *"cannot read"*"ex-c.webp"* ]]
    [ ! -s "$STUB_SW_LOG" ]
}

@test "a dry run names a new picture and writes nothing" {
    upload_media "CMS Media" "$BATS_TEST_TMPDIR/ex-a.webp"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Dry run"* ]]
    [[ "$output" == *"new ex-a.webp"* ]]
    [ "$(count '^POST /api/media ')" -eq 0 ]
    [ "$(count '^POST /api/_action/media/')" -eq 0 ]
}

@test "apply uploads every picture into the folder and prints its id" {
    upload_media "CMS Media" "$BATS_TEST_TMPDIR/ex-a.webp" "$BATS_TEST_TMPDIR/ex-b.jpg" --apply
    [ "$status" -eq 0 ]
    [ "$(count '^POST /api/media ')" -eq 2 ]
    [ "$(count '^POST /api/_action/media/.*/upload?extension=webp&fileName=ex-a')" -eq 1 ]
    [ "$(count '^POST /api/_action/media/.*/upload?extension=jpg&fileName=ex-b')" -eq 1 ]
    body="$(grep '^POST /api/media ' "$STUB_SW_LOG" | head -n 1 | sed 's|^POST /api/media ||')"
    [ "$(jq -r .mediaFolderId <<<"$body")" = folder1 ]
    [[ "$output" == *"$(jq -r .id <<<"$body") ex-a.webp"* ]]
}

@test "a picture whose name the library holds is not uploaded again" {
    printf '{"data":[{"id":"m-existing"}],"total":1}' > "$STUB_SW_DIR/_api_search_media"
    upload_media "CMS Media" "$BATS_TEST_TMPDIR/ex-a.webp" --apply
    [ "$status" -eq 0 ]
    [[ "$output" == *"m-existing ex-a.webp"* ]]
    [ "$(count '^POST /api/media ')" -eq 0 ]
}

@test "an unknown folder stops the run before it writes" {
    printf '{"data":[],"total":0}' > "$STUB_SW_DIR/_api_search_media-folder"
    upload_media "Nowhere" "$BATS_TEST_TMPDIR/ex-a.webp" --apply
    [ "$status" -ne 0 ]
    [[ "$output" == *'no folder "Nowhere"'* ]]
    [ "$(count '^POST /api/media ')" -eq 0 ]
}

@test "a refused upload stops the run and names the picture" {
    printf '{"errors":[{"code":"CONTENT__MEDIA_INVALID_FILE"}]}' > "$STUB_SW_DIR/_api_media"
    upload_media "CMS Media" "$BATS_TEST_TMPDIR/ex-a.webp" --apply
    [ "$status" -ne 0 ]
    [[ "$output" == *"media ex-a.webp failed"* ]]
}
