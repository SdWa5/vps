#!/usr/bin/env bats
# Tests for tools/dolibarr/set-password.sh

load test_helper

NEW_PASSWORD='only a test "quoted" \back'

setup() {
    common_setup
    doli_password_setup
}

@test "help works without a key file" {
    export DOLIBARR_TOKEN_FILE="$BATS_TEST_TMPDIR/does-not-exist"
    doli_set_password "" --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"--apply"* ]]
}

@test "a missing key file explains itself" {
    export DOLIBARR_TOKEN_FILE="$BATS_TEST_TMPDIR/does-not-exist"
    doli_set_password "" ada
    [ "$status" -eq 1 ]
    [[ "$output" == *"no API key at"* ]]
}

@test "a missing login and an unknown option are rejected" {
    doli_set_password ""
    [ "$status" -eq 1 ]
    [[ "$output" == *"no login given"* ]]
    doli_set_password "" --frobnicate ada
    [ "$status" -eq 1 ]
    [[ "$output" == *"frobnicate"* ]]
}

@test "a dry run names the user and writes nothing" {
    doli_set_password "" ada
    [ "$status" -eq 0 ]
    [[ "$output" == *"Dry run"* ]]
    [[ "$output" == *"ada (user 2)"* ]]
    [ "$(doli_put_count)" -eq 0 ]
}

@test "apply writes to the user with that login" {
    doli_set_password "$NEW_PASSWORD" --apply ada
    [ "$status" -eq 0 ]
    [ "$(doli_put_count)" -eq 1 ]
    run doli_requests
    [[ "$output" == *"PUT users/2 "* ]]
}

@test "the request carries exactly the password that came in" {
    doli_set_password "$NEW_PASSWORD" --apply ada
    [ "$status" -eq 0 ]
    sent="$(sed -n 's/^data = //p' "$STUB_DOLI_CONFIG" | jq -r 'fromjson | .pass')"
    [ "$sent" = "$NEW_PASSWORD" ]
}

@test "the password is neither an argument nor printed" {
    doli_set_password "$NEW_PASSWORD" --apply ada
    [ "$status" -eq 0 ]
    [[ "$output" != *"Invented"* ]]
    ! grep -q 'Invented' "$STUB_DOLI_ARGS"
    ! grep -q 'Invented' "$STUB_DOLI_LOG"
}

@test "an unknown login is refused" {
    doli_set_password "$NEW_PASSWORD" --apply grace
    [ "$status" -eq 1 ]
    [[ "$output" == *"no single user"* ]]
    [ "$(doli_put_count)" -eq 0 ]
}

@test "part of a login does not match" {
    doli_set_password "$NEW_PASSWORD" --apply ad
    [ "$status" -eq 1 ]
    [ "$(doli_put_count)" -eq 0 ]
}

@test "an empty, a short and a two-line password are refused" {
    for bad in '' 'Short1' $'Invented-Passw0rd\nsecond line'; do
        doli_set_password "$bad" --apply ada
        [ "$status" -eq 1 ]
    done
    [ "$(doli_put_count)" -eq 0 ]
}

@test "a refused request is a failure and names only the HTTP status" {
    export STUB_DOLI_CODE=403
    doli_set_password "" ada
    [ "$status" -eq 1 ]
    [[ "$output" == *"refused the user list, HTTP 403"* ]]
}

@test "an answer that is not the user's record is a failure and is not printed" {
    for answer in 2 '<html>Fatal</html>' '{"error":{"message":"Fatal"}}' '{"id":"1","login":"admin"}'; do
        export STUB_DOLI_PUT_BODY="$answer"
        doli_set_password "$NEW_PASSWORD" --apply ada
        [ "$status" -eq 1 ]
        [[ "$output" == *"did not confirm the change"* ]]
        [[ "$output" != *"Fatal"* ]]
    done
}
