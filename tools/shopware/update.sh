#!/usr/bin/env bash
#
# Update the sdwa5.org shop: Shopware, its plugins and both base images
# (docs/shopware/image.md#updates). Two steps, and only the second one touches
# the live shop.
#
# prepare   works in a worktree of its own on origin/main. It takes the newest
#           versions that composer.json and the tags of the FROM lines allow,
#           raises the image tag, runs the repository's checks, builds the image
#           and rehearses it on the mirror: a copy of the shop's data as it is
#           at that moment, the storefront suite and a test order. With nothing
#           newer it stops and leaves nothing behind.
#           --rebuild goes on with nothing newer, for a merged change of the
#           theme or the configuration.
# live      takes what prepare rehearsed. It raises the package version, writes
#           the changelog, commits, builds again from the commit and requires
#           the same layers. Then it merges into main, ships the image, runs
#           deploy.sh on the host and opens the shop from outside. At the end it
#           removes the worktree, the old images and the mirror with its
#           customer data. It can be repeated after a failed upload or deploy.
#
# A new major version of Shopware or a plugin is never taken, since it needs a
# new constraint in composer.json. prepare lists the ones that wait.
#
# Usage:
#   tools/shopware/update.sh prepare [--rebuild]
#   tools/shopware/update.sh live
#   tools/shopware/update.sh --help
#
# Environment:
#   SDWA5_SHOPWARE_UPDATE_DIR   the worktree, default ~/.cache/sdwa5-shopware-update
#   SDWA5_SHOPWARE_SSH          production host, default root@sdwa5.org
#   SDWA5_SHOPWARE_URL          the live shop, default https://sdwa5.org

set -euo pipefail

SOURCE="${SDWA5_REPO_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
# image.sh reads it too, and there it has to be the worktree.
unset SDWA5_REPO_ROOT
# The worktree, whose docker-compose.yml compose_image reads.
REPO_ROOT="${SDWA5_SHOPWARE_UPDATE_DIR:-$HOME/.cache/sdwa5-shopware-update}"
# shellcheck source=tools/shopware/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

HOST="${SDWA5_SHOPWARE_SSH:-root@sdwa5.org}"
URL="${SDWA5_SHOPWARE_URL:-https://sdwa5.org}"
JSON=shopware-html-data/composer.json
LOCK=shopware-html-data/composer.lock

discard() {
    git -C "$SOURCE" worktree remove --force "$REPO_ROOT" 2>/dev/null || true
    git -C "$SOURCE" worktree prune
}

# The marks of a run live in the worktree's git directory: `rehearsed` holds the
# layers that passed the rehearsal, `merged` means that main names an image the
# live shop may not run yet.
mark() {
    printf '%s/%s' "$(git -C "$REPO_ROOT" rev-parse --absolute-git-dir)" "$1"
}

layers() {
    docker image inspect -f '{{json .RootFS.Layers}}' "$(compose_image shopware)"
}

base_images() {
    awk 'toupper($1) == "FROM" { print $2 }' shopware/Dockerfile
}

refresh_base_images() {
    local image images digest
    mapfile -t images < <(base_images)
    for image in "${images[@]}"; do
        digest="$(docker buildx imagetools inspect --format '{{.Manifest.Digest}}' "${image%@*}")"
        [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]] || die "the registry names no digest for ${image%@*}."
        sed -i "s#$image#${image%@*}@$digest#" shopware/Dockerfile
    done
}

# Removes the base images of earlier builds, about 2.5 GB each time. They were
# pulled by digest and carry no tag, so a tagged one belongs to somebody else.
prune_base_images() {
    local image images
    mapfile -t images < <(base_images)
    for image in "${images[@]}"; do
        docker image ls --digests --format '{{.Tag}} {{.Repository}}@{{.Digest}}' "${image%%[:@]*}" \
            | awk -v current="${image##*@}" '$1 == "<none>" && index($2, current) == 0 { print $2 }' \
            | xargs -r docker image rm
    done
}

# The build number starts at 1 for a new Shopware version and rises otherwise.
raise_tag() {
    local tag version build=1
    tag="$(compose_image shopware)"
    tag="${tag##*:}"
    version="$(jq -r '.packages[] | select(.name == "shopware/core") | .version | ltrimstr("v")' "$LOCK")"
    [[ "${tag%-*}" != "$version" ]] || build=$((${tag##*-} + 1))
    sed -i "s#image: localhost/sdwa5-shopware:.*#image: localhost/sdwa5-shopware:$version-$build#" docker-compose.yml
}

# What changed since HEAD, such as "`shopware/core` 6.7.18.0, `frosh/tools` 3.18.1,
# 41 more packages, new base images".
changes() {
    local text
    text="$(jq -nr --slurpfile json "$JSON" --slurpfile new "$LOCK" \
        --slurpfile old <(git show "HEAD:$LOCK") '
        def versions: [.packages[] | {(.name): (.version | ltrimstr("v"))}] | add;
        ($old[0] | versions) as $before
        | [$new[0] | versions | to_entries[] | select(.value != $before[.key])] as $changed
        | [$changed[] | select(($json[0].require[.key] // "*") != "*")] as $direct
        | (($changed | length) - ($direct | length)) as $others
        | [($direct[] | "`\(.key)` \(.value)"), (if $others > 0 then "\($others) more packages" else empty end)]
        | join(", ")')"
    git diff --quiet HEAD -- shopware/Dockerfile || text+="${text:+, }new base images"
    printf '%s' "${text:-rebuilt from the merged files}"
}

# Raises the package version, adds the changelog section and commits everything.
commit_release() {
    local tag="$1" version entry
    entry="$(printf -- '- shop image %s: %s' "$tag" "$(changes)" | fold -s -w 113 | sed 's/ $//; 2,$s/^/  /')"
    version="$(jq -r '.version | split(".") | "\(.[0]).\((.[1] | tonumber) + 1).0"' composer.json)"
    sed -i "s/^  \"version\": \"[^\"]*\"/  \"version\": \"$version\"/" composer.json
    HEADING="## [$version] - $(date +%F)" ENTRY="$entry" awk '
        /^## \[[0-9]/ && !done {
            printf "%s\n\n### Changed\n\n%s\n\n", ENVIRON["HEADING"], ENVIRON["ENTRY"]
            done = 1
        }
        { print }' CHANGELOG.md > CHANGELOG.md.new
    mv CHANGELOG.md.new CHANGELOG.md
    printf '\nfeature/shopware-%s\n%s %s\n\n### Changed\n\n%s\n' \
        "$tag" "$(jq -r .name composer.json)" "$version" "$entry" \
        | git commit --quiet --all --cleanup=verbatim --file=-
}

prepare() {
    local rebuild="$1"

    git -C "$SOURCE" fetch --quiet origin main
    [[ ! -e "$REPO_ROOT/.git" || ! -e "$(mark merged)" ]] \
        || die "the last update is merged but not live yet. Run live, or remove $REPO_ROOT after a rollback."
    discard
    git -C "$SOURCE" worktree add --quiet --detach "$REPO_ROOT" origin/main
    cd "$REPO_ROOT"

    refresh_base_images
    tools/shopware/image.sh composer update --with-all-dependencies \
        --no-install --no-scripts --no-plugins --no-interaction --no-progress
    printf '\nNew major versions, not taken:\n'
    tools/shopware/image.sh composer outdated --direct --locked --major-only --no-interaction

    if ((rebuild == 0)) && git diff --quiet; then
        cd "$SOURCE"
        discard
        printf '\nNothing newer.\n'
        return
    fi
    raise_tag

    # The two files that check the tag, the lock and the plugins.
    tests/run.sh tests/compose.bats tests/shopware-plugins.bats
    tools/shopware/image.sh build
    # The suite checks the menu and the texts of today, which the archive of the night may not have.
    ssh -n -o BatchMode=yes "$HOST" \
        'DATABASE_BACKUP_CONTAINERS=shopware_db /opt/docker/monitoring/database-backup.sh' \
        || die "the backup of shopware_db on $HOST failed."
    tools/shopware/dev-instance.sh fetch
    tools/shopware/dev-instance.sh restore
    SDWA5_STOREFRONT_URL=http://localhost:8090 tests/storefront/run.sh
    layers > "$(mark rehearsed)"

    printf '\nRehearsed: %s\n  %s\n' "$(compose_image shopware)" "$(changes)"
    printf 'Look at it:  http://localhost:8090/\nPut it live: tools/shopware/update.sh live\n'
}

merge_rehearsed() {
    local tag rehearsed commit

    # A commit that failed, such as one with a locked signing key, left these edited.
    git restore composer.json CHANGELOG.md
    git fetch --quiet origin main
    git switch --quiet --detach origin/main \
        || die "main has changed the same files since. Run prepare again."
    tag="$(compose_image shopware)"
    tag="${tag##*:}"
    commit_release "$tag"

    # Without this mark a failure from here on starts over with prepare.
    rehearsed="$(< "$(mark rehearsed)")"
    rm "$(mark rehearsed)"
    tools/shopware/image.sh build
    [[ "$(layers)" == "$rehearsed" ]] \
        || die "the commit builds another image than the rehearsed one. Run prepare again."

    commit="$(git rev-parse HEAD)"
    git switch --quiet --detach origin/main
    git merge --quiet --no-ff --message "Merge feature/shopware-$tag into main" "$commit"
    git push --quiet origin HEAD:main
    touch "$(mark merged)"
}

# deploy.sh runs as a systemd unit, so a lost connection does not stop it halfway.
deploy_on_host() {
    ssh -o BatchMode=yes "$HOST" bash -s -- "$1" << 'REMOTE'
set -euo pipefail
cd /opt/docker
before="$(git rev-parse HEAD)"
git pull --quiet --ff-only
printf 'New on the host:\n'
git log --first-parent --format='  %s' "$before..HEAD"
grep -qxF "    image: $1" docker-compose.yml || { echo "docker-compose.yml on the host does not name $1." >&2; exit 1; }
start="$(date '+%F %T')"
code=0
systemd-run --quiet --wait --collect --uid=root --unit=shopware-deploy "$PWD/tools/shopware/deploy.sh" || code=$?
journalctl --unit=shopware-deploy --since "$start" --output=cat --no-pager
exit "$code"
REMOTE
}

live() {
    local image page

    [[ -e "$REPO_ROOT/.git" ]] || die "nothing is prepared. Run prepare first."
    cd "$REPO_ROOT"
    [[ ! -e "$(mark rehearsed)" ]] || merge_rehearsed
    [[ -e "$(mark merged)" ]] || die "the last run did not finish. Run prepare again."

    image="$(compose_image shopware)"
    tools/shopware/image.sh ship
    printf 'Deploying on %s, the output follows at the end.\n' "$HOST"
    deploy_on_host "$image" || die "the deploy failed, see docs/shopware/image.md#rollback."
    for page in / /de/ /checkout/cart /account/login /admin; do
        curl --fail --silent --show-error --location --max-time 30 --output /dev/null "$URL$page" \
            || die "$URL$page does not answer, see docs/shopware/image.md#rollback."
    done

    tools/shopware/dev-instance.sh purge
    prune_shop_images
    prune_base_images
    cd "$SOURCE"
    discard
    printf '\nLive: %s\n' "$image"
}

main() {
    local rebuild=0
    case "$*" in
        prepare | live) ;;
        'prepare --rebuild') rebuild=1 ;;
        --help | -h) sw_usage; exit 0 ;;
        *) sw_usage >&2; exit 2 ;;
    esac
    mkdir -p "$(dirname "$REPO_ROOT")"
    exec 9> "$REPO_ROOT.lock"
    flock -n 9 || die "another run is active."
    # Closed for every child, because a shared ssh connection outlives the run
    # and would keep the lock.
    if [[ "$1" == live ]]; then live 9>&-; else prepare "$rebuild" 9>&-; fi
}

main "$@"
