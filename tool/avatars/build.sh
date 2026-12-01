#!/bin/sh
# Rebuilds the avatar collection from its specs.
#   ./tool/avatars/build.sh          -> assets/avatars/*.svg + tool/avatars/catalog.json
#   ./tool/avatars/build.sh --png    -> also tool/avatars/png/*.png (512x512, transparent)
# Run from anywhere; requires python3 (and macOS `sips` for --png).
set -e
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
cd "$here"
python3 build_catalog.py >/dev/null           # specs.json (80 avatars, uniqueness-checked)
tmp="$(mktemp -d)"
python3 gen.py specs.json "$tmp"
cp "$tmp"/male_*.svg "$tmp"/female_*.svg "$root/assets/avatars/"
python3 describe.py specs.json catalog.json
if [ "$1" = "--png" ]; then
  mkdir -p png
  for f in "$root"/assets/avatars/*.svg; do
    sips -s format png "$f" --out "png/$(basename "${f%.svg}").png" >/dev/null
  done
fi
rm -rf "$tmp"
echo "avatars rebuilt"
