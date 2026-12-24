#!/usr/bin/env bats
# Tests for tools/shopware/footer-link.sh

load test_helper

setup() {
    common_setup
    sw_setup
    jq -n '{data: [{footerCategoryId: "footer"}, {footerCategoryId: null}, {footerCategoryId: "footer"}]}' \
        > "$STUB_SW_DIR/_api_search_sales-channel"
    # The second link comes first in the answer, because the API does not sort by position.
    jq -n '{data: [
        {id: "follow", parentId: "footer", afterCategoryId: null, translated: {name: "Follow Us"}},
        {id: "admin", parentId: "footer", afterCategoryId: "follow", translated: {name: "Admin"}},
        {id: "erp", parentId: "admin", afterCategoryId: "vault", translated: {name: "ERP", externalLink: "https://erp.example"}},
        {id: "vault", parentId: "admin", afterCategoryId: null, translated: {name: "Vault", externalLink: "https://vault.example"}},
        {id: "video", parentId: "follow", afterCategoryId: null, translated: {name: "Video", externalLink: "https://docs.example"}}
    ]}' > "$STUB_SW_DIR/_api_search_category"
}

footer_link() {
    run "$REPO_ROOT/tools/shopware/footer-link.sh" "$@"
}

written() {
    grep -E '^(POST /api/category |DELETE )' "$STUB_SW_LOG" || true
}

@test "help needs no credentials and names the switch" {
    unset SW_API_URL
    export SHOPWARE_MCP_CONFIG=/nonexistent
    footer_link --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"--apply"* ]]
}

@test "missing words, an unknown option and a plain address are rejected before any request" {
    footer_link Admin Docs
    [ "$status" -ne 0 ]
    footer_link Admin Docs https://docs.example --frobnicate
    [ "$status" -ne 0 ]
    footer_link Admin Docs http://docs.example
    [ "$status" -ne 0 ]
    [ ! -s "$STUB_SW_LOG" ]
}

@test "a dry run names the link and writes nothing" {
    footer_link Admin Docs https://docs.example
    [ "$status" -eq 0 ]
    [[ "$output" == *"Dry run"* ]]
    [[ "$output" == *"Docs in Admin, opens https://docs.example"* ]]
    [ -z "$(written)" ]
}

@test "apply adds the link after the column's last one and clears the cache" {
    footer_link Admin Docs https://docs.example --apply
    [ "$status" -eq 0 ]
    [ "$(written | sed -n 's|^POST /api/category ||p' | jq -cS .)" = \
        '{"active":true,"afterCategoryId":"erp","externalLink":"https://docs.example","linkNewTab":true,"linkType":"external","name":"Docs","parentId":"admin","type":"link","visible":true}' ]
    written | grep -q '^DELETE /api/_action/cache'
}

@test "in a column without a stored order the link goes after the last one of the answer" {
    jq '(.data[] | select(.id == "erp") | .afterCategoryId) = null' "$STUB_SW_DIR/_api_search_category" \
        > "$BATS_TEST_TMPDIR/unordered"
    mv "$BATS_TEST_TMPDIR/unordered" "$STUB_SW_DIR/_api_search_category"
    footer_link Admin Docs https://docs.example --apply
    [ "$status" -eq 0 ]
    [ "$(written | sed -n 's|^POST /api/category ||p' | jq -r .afterCategoryId)" = vault ]
}

@test "an address the column already links is left alone" {
    footer_link Admin Accounts https://erp.example --apply
    [ "$status" -eq 0 ]
    [[ "$output" == *"already links"* ]]
    [ -z "$(written)" ]
}

@test "an unknown column writes nothing" {
    footer_link Projects Docs https://docs.example --apply
    [ "$status" -ne 0 ]
    [[ "$output" == *"no column Projects"* ]]
    [ -z "$(written)" ]
}

@test "a failed write is reported and leaves the cache alone" {
    printf '{"errors":[{"detail":"no"}]}' > "$STUB_SW_DIR/_api_category"
    footer_link Admin Docs https://docs.example --apply
    [ "$status" -ne 0 ]
    [[ "$output" == *"writing the link Docs failed"* ]]
    ! grep -q '^DELETE ' "$STUB_SW_LOG" || false
}
