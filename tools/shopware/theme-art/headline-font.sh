#!/usr/bin/env bash
#
# Make the headline font of SdWa5Theme from Londrina Solid Black: Latin letters
# only, as woff2, under a name of its own. The licence reserves the name
# "Londrina Solid", and a shrunk file is a changed file, so it must not carry it.
#
# Downloads the font at a fixed commit, checks it and writes into the theme.
#
# Usage:
#   tools/shopware/theme-art/headline-font.sh

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FONTS="$HERE/../../../shopware-html-data/custom/static-plugins/SdWa5Theme/src/Resources/app/storefront/src/assets/fonts"
COMMIT="b4a9ed2f46ae90048d0add04081e363560c0630a"
SOURCE="https://raw.githubusercontent.com/google/fonts/$COMMIT/ofl/londrinasolid/LondrinaSolid-Black.ttf"
SHA256="8c63a15e3fa34e0b362abeb903944a2bd45e71b1efa122486c0a47e295eae06f"

if [ "$#" -gt 0 ]; then
    sed -n '3,/^[^#]/{/^#/p}' "$0" | sed 's/^# \{0,1\}//'
    exit 0
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

curl -fsS -o "$work/source.ttf" "$SOURCE"
echo "$SHA256  $work/source.ttf" | sha256sum --check --quiet
cp "$HERE/headline-font.py" "$work/"

docker run --rm -v "$work:/work" -w /work python:3.12-slim sh -c "
    pip install --quiet --no-cache-dir --root-user-action=ignore 'fonttools[woff]==4.57.0'
    python headline-font.py source.ttf sdwa5-headline.woff2
    chown $(id -u):$(id -g) sdwa5-headline.woff2
"

cp "$work/sdwa5-headline.woff2" "$FONTS/"
ls -l "$FONTS/sdwa5-headline.woff2"
