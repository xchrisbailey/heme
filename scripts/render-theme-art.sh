#!/usr/bin/env bash
# Re-renders packaging/themes/<slug>/<layer>.png from scripts/theme-art/art.html with headless Chrome.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
PROFILE="$(mktemp -d)"
trap 'rm -rf "$PROFILE"' EXIT

for slug in blood-rush neon-ronin spirit-grove pixel-dungeon; do
    out="$ROOT/packaging/themes/$slug"
    mkdir -p "$out"
    for layer in backdrop:640,826 hero:640,56 footer:640,96 row:624,48; do
        name="${layer%%:*}"
        # Full-height 2x backdrops add megabytes for soft texture; only pixel art needs the exact grid.
        scale=2
        if [[ "$name" == backdrop && "$slug" != pixel-dungeon ]]; then scale=1; fi
        "$CHROME" --headless --user-data-dir="$PROFILE" --hide-scrollbars \
            --allow-file-access-from-files --default-background-color=00000000 \
            --force-device-scale-factor="$scale" --virtual-time-budget=4000 \
            --window-size="${layer##*:}" --screenshot="$out/$name.png" \
            "file://$ROOT/scripts/theme-art/art.html?t=$slug&l=$name" 2>/dev/null
        test -s "$out/$name.png"
    done
done
