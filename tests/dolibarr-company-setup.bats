#!/usr/bin/env bats

setup() {
    export COMPANY_SCRIPT="$BATS_TEST_DIRNAME/../tools/dolibarr/company-setup.sh"
    export FORM_FIELDS="$BATS_TEST_DIRNAME/../tools/dolibarr/form-fields.py"
    export BATS_TEST_TMPDIR
    mkdir "$BATS_TEST_TMPDIR/bin"
    export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
    export DOLIBARR_ADMIN_PASSWORD_FILE="$BATS_TEST_TMPDIR/password"
    printf 'secret' > "$DOLIBARR_ADMIN_PASSWORD_FILE"
    export STORED="$BATS_TEST_TMPDIR/stored.json"
    printf '%s' '{"name": "Verein & Co", "address": "Weg 1\r\nStiege 2", "mail": "old@example.org", "web": ""}' > "$STORED"
    dolibarr_curl
}

# A curl that plays Dolibarr: a logged-in index page, and the organisation page with the fields in
# $STORED. A posted form replaces them, and a field it leaves out is emptied, as Dolibarr does.
# SIDE_EFFECT changes another field on the way, SAVE_IGNORED keeps everything as it was.
dolibarr_curl() {
    cat > "$BATS_TEST_TMPDIR/bin/curl" <<'SH'
#!/usr/bin/env bash
out="" form="" url=""
while (( $# )); do
    case "$1" in
        -o) out="$2"; shift ;;
        --config) form="$2"; shift ;;
        -w|-b|-c|--data-urlencode|--form-string) shift ;;
        http*) url="$1" ;;
    esac
    shift
done
echo "$url${form:+ post}" >> "$BATS_TEST_TMPDIR/curl.log"
case "$url" in
    */index.php) echo '<input name="token" value="ab12"><a href="/user/logout.php">out</a>' > "$out" ;;
    */admin/company.php)
        if [[ -n "$form" ]]; then
            cp "$form" "$BATS_TEST_TMPDIR/posted.curl"
            sed -n 's/^form-string = //p' "$form" \
                | jq -s 'map(index("=") as $at | {key: .[:$at], value: .[$at + 1:]}) | from_entries' > "$BATS_TEST_TMPDIR/posted.json"
            if [[ -z "${SAVE_IGNORED:-}" ]]; then
                jq --slurpfile posted "$BATS_TEST_TMPDIR/posted.json" --arg web "${SIDE_EFFECT:-}" '
                    with_entries(.value = ($posted[0][.key] // ""))
                    | if $web == "" then . else .web = $web end
                ' "$STORED" > "$STORED.new"
                mv "$STORED.new" "$STORED"
            fi
        fi
        jq -r '
            "<form name=\"search\"><input name=\"mail\" value=\"not this one\"></form>",
            "<form name=\"form_index\"><input type=\"hidden\" name=\"token\" value=\"cd34\">",
            (to_entries[] | if .key == "address"
                then "<textarea name=\"address\">\(.value)</textarea>"
                else "<input name=\"\(.key)\" value=\"\(.value | @html)\">" end),
            "<select name=\"country_id\"><option value=\"\">none</option><option value=\"41\" selected>AT</option></select>",
            "<input type=\"file\" name=\"logo\"><input type=\"submit\" name=\"save\" value=\"Save\"></form>"
        ' "$STORED" > "$out" ;;
esac
printf 200
SH
    chmod +x "$BATS_TEST_TMPDIR/bin/curl"
}

stored() { jq -r --arg name "$1" '.[$name]' "$STORED"; }

parse() { printf '%s' "$1" | python3 -I "$FORM_FIELDS" form_index; }

@test "--help prints the usage and touches nothing" {
    run bash "$COMPANY_SCRIPT" --help
    [ "$status" -eq 0 ]
    [[ "$output" == *'organisation record'* ]]
    [[ "$output" == *'Environment: see'* ]]
    [ ! -e "$BATS_TEST_TMPDIR/curl.log" ]
}

@test "an unknown option, a word without a value and --apply alone fail before any request" {
    for arguments in '--force' 'mail' '--apply'; do
        run bash "$COMPANY_SCRIPT" "$arguments"
        [ "$status" -eq 2 ]
    done
    [ ! -e "$BATS_TEST_TMPDIR/curl.log" ]
}

@test "without arguments the fields are listed, without the token and the file" {
    run bash "$COMPANY_SCRIPT"
    [ "$status" -eq 0 ]
    [[ "$output" == *'mail = "old@example.org"'* ]]
    [[ "$output" == *'country_id = "41"'* ]]
    [[ "$output" != *'token'* ]]
    [[ "$output" != *'logo'* ]]
}

@test "a dry run shows the change and posts nothing" {
    run bash "$COMPANY_SCRIPT" mail=new@example.org
    [ "$status" -eq 0 ]
    [[ "$output" == *'mail: "old@example.org" -> "new@example.org"'* ]]
    [[ "$output" == *'Dry run'* ]]
    ! grep -q post "$BATS_TEST_TMPDIR/curl.log"
}

@test "--apply sends the whole form back and changes only the named field" {
    before="$(jq -S 'del(.mail)' "$STORED")"
    run bash "$COMPANY_SCRIPT" --apply mail=new@example.org
    [ "$status" -eq 0 ]
    [[ "$output" == *'a fresh read shows it'* ]]
    [ "$(stored mail)" = 'new@example.org' ]
    [ "$(jq -S 'del(.mail)' "$STORED")" = "$before" ]
    [ "$(jq -r '.token + " " + .country_id' "$BATS_TEST_TMPDIR/posted.json")" = 'cd34 41' ]
    grep -qxF 'form = "logo=@/dev/null;filename="' "$BATS_TEST_TMPDIR/posted.curl"
    [ "$(grep -c post "$BATS_TEST_TMPDIR/curl.log")" -eq 1 ]
}

@test "a value with quotes, a line break, an equals sign and a leading @ arrives as typed" {
    value=$'@Weg "1" = \\n\nStiege 2'
    run bash "$COMPANY_SCRIPT" --apply "address=$value"
    [ "$status" -eq 0 ]
    [ "$(stored address)" = "$value" ]
}

@test "a value that is already stored is not posted again" {
    run bash "$COMPANY_SCRIPT" --apply mail=old@example.org
    [ "$status" -eq 0 ]
    [[ "$output" == *'Nothing to change'* ]]
    ! grep -q post "$BATS_TEST_TMPDIR/curl.log"
}

@test "a list, the token and an unknown field are refused before anything is posted" {
    for name in country_id token email; do
        run bash "$COMPANY_SCRIPT" --apply mail=new@example.org "$name=1"
        [ "$status" -eq 1 ]
        [[ "$output" == *"no text field of the form: $name"* ]]
    done
    ! grep -q post "$BATS_TEST_TMPDIR/curl.log"
}

@test "a field that changed without being named is reported" {
    export SIDE_EFFECT=https://example.org
    run bash "$COMPANY_SCRIPT" --apply mail=new@example.org
    [ "$status" -eq 1 ]
    [[ "$output" == *'differs from what was sent'* ]]
    [[ "$output" == *'web: "" -> "https://example.org"'* ]]
}

@test "a change that was not stored is reported" {
    export SAVE_IGNORED=1
    run bash "$COMPANY_SCRIPT" --apply mail=new@example.org
    [ "$status" -eq 1 ]
    [[ "$output" == *'mail: "new@example.org" -> "old@example.org"'* ]]
}

@test "the parser keeps what a browser sends and leaves out the rest" {
    run parse '<form name="form_index">
        <input name="text" value="a &amp; &quot;b&quot;"><input name="off" value="x" disabled>
        <input type="radio" name="vat" value="1"><input type="radio" name="vat" value="0" checked>
        <input type="checkbox" name="unchecked"><input type="checkbox" name="checked" checked>
        <select name="first"><option value="1">one</option><option value="2">two</option></select>
        <select name="by_text"><option>one</option><option selected> two </option></select>
        <input type="submit" name="save" value="Save"></form><input name="outside" value="x">'
    [ "$status" -eq 0 ]
    [ "$(jq -r '.[] | "\(.name)=\(.value)"' <<< "$output")" = 'text=a & "b"
vat=0
checked=on
first=1
by_text=two' ]
}

@test "markup in a text area is kept as it is or refused, depending on the Python version" {
    run parse '<form name="form_index"><textarea name="note">a <b>b</b></textarea></form>'
    if [ "$status" -eq 0 ]; then
        [ "$(jq -r '.[0].value' <<< "$output")" = 'a <b>b</b>' ]
    else
        [[ "$output" == *'the text area note holds markup'* ]]
    fi
}

@test "a page without the form is refused" {
    run parse '<p>Login</p>'
    [ "$status" -eq 1 ]
    [[ "$output" == *'no form called form_index'* ]]
}
