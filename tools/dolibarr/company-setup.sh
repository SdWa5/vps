#!/usr/bin/env bash
#
# Lists or changes the organisation record (Home -> Setup -> Company/Organization) through the
# setup page an administrator uses, because /setup/company of the REST API is GET only.
#
# That page saves its whole form at once and empties every field a request leaves out. The script
# therefore reads the form, sends every field back as it stands and changes only the named ones.
# It compares a fresh GET afterwards, so a field that changed without being named is an error.
#
# Only text can be changed, because a wrong entry of a list would be stored without a complaint.
# Dry run by default, --apply writes.
#
# Usage:
#   company-setup.sh                             list the fields and their values
#   company-setup.sh [--apply] FIELD=VALUE ...   change fields, such as mail=info@example.org
#   company-setup.sh --help
#
# Environment: see tools/dolibarr/lib.sh

set -uo pipefail
umask 077

TOOLS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=tools/dolibarr/lib.sh
source "$TOOLS_DIR/lib.sh"

usage() { sed -n '3,18p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

SETUP_PAGE=admin/company.php

# The form as Dolibarr shows it now, as JSON in FILE.
read_form() {
    page "$SETUP_PAGE" || return 1
    python3 -I "$TOOLS_DIR/form-fields.py" form_index < "$WORK/page.html" > "$1"
}

list_fields() {
    jq -r '.[] | select(.type | IN("hidden", "file") | not) | "\(.name) = \(.value | tojson)"' "$1"
}

# The form in FILE with the FIELD=VALUE arguments applied.
with_changes() {
    local file="$1"
    shift
    jq --args '
        [$ARGS.positional[] | index("=") as $at | {key: .[:$at], value: .[$at + 1:]}] as $changes
        | [.[] | select(.type | IN("checkbox", "file", "hidden", "radio", "select") | not) | .name] as $texts
        | ([$changes[].key] - $texts) as $refused
        | if $refused == [] then . else error("no text field of the form: \($refused | join(", "))") end
        | ($changes | from_entries) as $new
        | map(.name as $name | if $new | has($name) then .value = $new[$name] else . end)
    ' "$@" < "$file"
}

# One line per field that differs between the forms in two files. The CSRF token is a hidden field.
differences() {
    jq -r --slurpfile other "$2" '
        def values: map(select(.type != "hidden") | {key: .name, value}) | from_entries;
        values as $old
        | ($other[0] | values) as $new
        | ($old + $new | keys[])
        | select($old[.] != $new[.])
        | "  \(.): \($old[.] | tojson) -> \($new[.] | tojson)"
    ' "$1"
}

# Posts the form in FILE. The values travel in a curl config file, so none reaches the process
# list, and an unused file field is sent without a file, as a browser does.
save_form() {
    jq -r '.[]
        | if .type == "file"
          then "form = " + ("\(.name)=@/dev/null;filename=" | tojson)
          else "form-string = " + ("\(.name)=\(.value)" | tojson)
          end
    ' "$1" > "$WORK/form.curl" || return 1
    page "$SETUP_PAGE" --config "$WORK/form.curl" --form-string save=1
}

main() {
    local apply=0 argument changes
    case "${1:-}" in
        -h|--help) usage; return 0 ;;
        --apply) apply=1; shift ;;
    esac
    (( ! apply || $# )) || { usage >&2; return 2; }
    for argument in "$@"; do
        [[ "$argument" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] || { usage >&2; return 2; }
    done

    ui_start || return 1
    login || return 1
    read_form "$WORK/before.json" || return 1
    if (( ! $# )); then
        list_fields "$WORK/before.json"
        return
    fi

    with_changes "$WORK/before.json" "$@" > "$WORK/wanted.json" || return 1
    changes="$(differences "$WORK/before.json" "$WORK/wanted.json")" || return 1
    if [[ -z "$changes" ]]; then
        printf 'Nothing to change at %s.\n' "$DOLIBARR_URL"
        return 0
    fi
    printf 'Organisation record at %s:\n%s\n' "$DOLIBARR_URL" "$changes"
    if (( ! apply )); then
        printf 'Dry run, nothing written. --apply writes.\n'
        return 0
    fi

    save_form "$WORK/wanted.json" || return 1
    read_form "$WORK/after.json" || return 1
    changes="$(differences "$WORK/wanted.json" "$WORK/after.json")" || return 1
    [[ -z "$changes" ]] || { fail "The stored record differs from what was sent:"$'\n'"$changes"; return 1; }
    printf 'Saved, and a fresh read shows it.\n'
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
