#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-0.1.0}"
BUILD_VERSION="${BUILD_VERSION:-$VERSION}"
BUNDLE_ID="${BUNDLE_ID:-com.xchrisbailey.heme}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
SU_FEED_URL="${SU_FEED_URL:-https://github.com/xchrisbailey/heme/releases/latest/download/appcast.xml}"
SPARKLE_PUBLIC_ED_KEY="${SPARKLE_PUBLIC_ED_KEY:-nflK5tEyFGjT8CPH3mqEsdBCHDhWu/w5sI0cyslu+QM=}"
INCLUDE_SPARKLE="${INCLUDE_SPARKLE:-1}"
SPARKLE_FRAMEWORK_PATH="${SPARKLE_FRAMEWORK_PATH:-}"

BUILD_DIR="$ROOT/build"
CACHE_BASE="${XDG_CACHE_HOME:-$HOME/.cache}/heme"
APP_OUT_DIR="${APP_OUT_DIR:-$CACHE_BASE/dist}"
APP_DIR="$APP_OUT_DIR/Heme.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
FRAMEWORKS_DIR="$CONTENTS_DIR/Frameworks"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

mkdir -p "$BUILD_DIR" "$APP_OUT_DIR"

echo "==> Building release binary (heme.main)"
(cd "$ROOT" && blood build heme.main --release -o build/heme)

echo "==> Assembling $APP_DIR"
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BUILD_DIR/heme" "$MACOS_DIR/heme"
chmod +x "$MACOS_DIR/heme"

python3 - "$ROOT/packaging/Info.plist.in" "$CONTENTS_DIR/Info.plist" \
    "$VERSION" "$BUILD_VERSION" "$BUNDLE_ID" "$SU_FEED_URL" "$SPARKLE_PUBLIC_ED_KEY" <<'PYEOF'
import sys

src, dst, version, build_version, bundle_id, feed_url, ed_key = sys.argv[1:8]
with open(src, "r", encoding="utf-8") as f:
    text = f.read()

text = (
    text.replace("@VERSION@", version)
        .replace("@BUILD_VERSION@", build_version)
        .replace("@BUNDLE_ID@", bundle_id)
        .replace("@SU_FEED_URL@", feed_url)
        .replace("@SU_PUBLIC_ED_KEY@", ed_key)
)

with open(dst, "w", encoding="utf-8") as f:
    f.write(text)
PYEOF
plutil -lint "$CONTENTS_DIR/Info.plist" >/dev/null

if [[ "$INCLUDE_SPARKLE" == "1" ]]; then
    if [[ -n "$SPARKLE_FRAMEWORK_PATH" ]]; then
        SPARKLE_SRC="$SPARKLE_FRAMEWORK_PATH"
    else
        SPARKLE_CACHE="$("$ROOT/scripts/fetch-sparkle.sh")"
        SPARKLE_SRC="$SPARKLE_CACHE/Sparkle.framework"
    fi
    if [[ ! -d "$SPARKLE_SRC" ]]; then
        echo "error: Sparkle.framework not found at $SPARKLE_SRC" >&2
        exit 1
    fi
    echo "==> Embedding Sparkle.framework from $SPARKLE_SRC"
    mkdir -p "$FRAMEWORKS_DIR"
    ditto "$SPARKLE_SRC" "$FRAMEWORKS_DIR/Sparkle.framework"
fi

if [[ -f "$ROOT/packaging/Heme.icns" ]]; then
    cp "$ROOT/packaging/Heme.icns" "$RESOURCES_DIR/Heme.icns"
else
    echo "==> Generating minimalist Heme.icns"
    TMP_ICON_DIR="$(mktemp -d)"
    trap 'rm -rf "$TMP_ICON_DIR"' EXIT
    BASE_PNG="$TMP_ICON_DIR/icon_1024.png"
    ICONSET_DIR="$TMP_ICON_DIR/Heme.iconset"
    mkdir -p "$ICONSET_DIR"

    python3 - "$BASE_PNG" <<'PYEOF'
import math, struct, sys, zlib

SIZE = 1024

def chunk(ctype: bytes, data: bytes) -> bytes:
    return struct.pack(">I", len(data)) + ctype + data + struct.pack(">I", zlib.crc32(ctype + data) & 0xFFFFFFFF)

def dist_to_segment(px, py, ax, ay, bx, by):
    vx, vy = bx - ax, by - ay
    wx, wy = px - ax, py - ay
    c1 = vx * wx + vy * wy
    if c1 <= 0.0:
        return math.hypot(px - ax, py - ay)
    c2 = vx * vx + vy * vy
    if c2 <= c1:
        return math.hypot(px - bx, py - by)
    t = c1 / c2
    return math.hypot(px - (ax + t * vx), py - (ay + t * vy))

def clamp(x, lo=0.0, hi=1.0):
    return lo if x < lo else (hi if x > hi else x)

rows = bytearray()
half = SIZE * 0.5
pad = 92.0
box = half - pad
radius = 185.0
rim_w = 6.0

# Minimalist 'H' strokes
lx, rx = 330.0, 694.0
top_y, mid_y, bot_y = 300.0, 512.0, 724.0
stroke_r = 46.0

for y in range(SIZE):
    rows.append(0)
    ny = y + 0.5
    grad = ny / SIZE
    for x in range(SIZE):
        nx = x + 0.5
        dx = abs(nx - half) - (box - radius)
        dy = abs(ny - half) - (box - radius)
        outside = math.hypot(max(dx, 0.0), max(dy, 0.0)) + min(max(dx, dy), 0.0) - radius
        alpha = clamp(0.5 - outside)
        if alpha <= 0.0:
            rows.extend((0, 0, 0, 0))
            continue

        # Deep graphite/obsidian glass gradient background
        r = 18.0 + 18.0 * (1.0 - grad)
        g = 19.0 + 16.0 * (1.0 - grad)
        b = 25.0 + 22.0 * (1.0 - grad)

        # Subtle inner radial glow near top center
        glow = math.exp(-(((nx - half) / 360.0) ** 2 + ((ny - 260.0) / 300.0) ** 2))
        r += 24.0 * glow
        g += 28.0 * glow
        b += 46.0 * glow

        # Crisp 1px-feel rim highlight
        rim = clamp(1.0 - abs(outside + rim_w * 0.5) / (rim_w * 0.55)) * 0.24
        r = r * (1.0 - rim) + 235.0 * rim
        g = g * (1.0 - rim) + 240.0 * rim
        b = b * (1.0 - rim) + 255.0 * rim

        # Crimson-accent left-to-silver-right minimalist 'H' mark
        d1 = dist_to_segment(nx, ny, lx, top_y, lx, bot_y) - stroke_r
        d2 = dist_to_segment(nx, ny, rx, top_y, rx, bot_y) - stroke_r
        d3 = dist_to_segment(nx, ny, lx, mid_y, rx, mid_y) - stroke_r
        h_d = min(d1, d2, d3)
        h_a = clamp(0.5 - h_d)
        if h_a > 0.0:
            t = clamp((nx - lx) / (rx - lx))
            hr = 240.0 * (1.0 - t) + 245.0 * t
            hg = 92.0 * (1.0 - t) + 245.0 * t
            hb = 104.0 * (1.0 - t) + 252.0 * t
            r = r * (1.0 - h_a) + hr * h_a
            g = g * (1.0 - h_a) + hg * h_a
            b = b * (1.0 - h_a) + hb * h_a

        rows.extend((
            int(clamp(r, 0.0, 255.0)),
            int(clamp(g, 0.0, 255.0)),
            int(clamp(b, 0.0, 255.0)),
            int(clamp(alpha * 255.0, 0.0, 255.0)),
        ))

ihdr = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0)
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(rows), 6)) + chunk(b"IEND", b"")
with open(sys.argv[1], "wb") as f:
    f.write(png)
PYEOF

    for sz in 16 32 128 256 512; do
        sips -z "$sz" "$sz" "$BASE_PNG" --out "$ICONSET_DIR/icon_${sz}x${sz}.png" >/dev/null
        sz2=$((sz * 2))
        sips -z "$sz2" "$sz2" "$BASE_PNG" --out "$ICONSET_DIR/icon_${sz}x${sz}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/Heme.icns"
fi

echo "==> Signing $APP_DIR (identity: $SIGN_IDENTITY)"
SIGN_ARGS=(--force --options runtime)
if [[ "$SIGN_IDENTITY" != "-" ]]; then
    SIGN_ARGS+=(--timestamp)
fi

SPARKLE_DST="$FRAMEWORKS_DIR/Sparkle.framework"
if [[ -d "$SPARKLE_DST" ]]; then
    if [[ -d "$SPARKLE_DST/Versions/B/XPCServices/Installer.xpc" ]]; then
        codesign "${SIGN_ARGS[@]}" --sign "$SIGN_IDENTITY" "$SPARKLE_DST/Versions/B/XPCServices/Installer.xpc"
    fi
    if [[ -d "$SPARKLE_DST/Versions/B/XPCServices/Downloader.xpc" ]]; then
        codesign "${SIGN_ARGS[@]}" --preserve-metadata=entitlements --sign "$SIGN_IDENTITY" "$SPARKLE_DST/Versions/B/XPCServices/Downloader.xpc"
    fi
    if [[ -e "$SPARKLE_DST/Versions/B/Autoupdate" ]]; then
        codesign "${SIGN_ARGS[@]}" --sign "$SIGN_IDENTITY" "$SPARKLE_DST/Versions/B/Autoupdate"
    fi
    if [[ -d "$SPARKLE_DST/Versions/B/Updater.app" ]]; then
        codesign "${SIGN_ARGS[@]}" --sign "$SIGN_IDENTITY" "$SPARKLE_DST/Versions/B/Updater.app"
    fi
    codesign "${SIGN_ARGS[@]}" --sign "$SIGN_IDENTITY" "$SPARKLE_DST"
fi

codesign "${SIGN_ARGS[@]}" --sign "$SIGN_IDENTITY" "$APP_DIR"
codesign --verify --deep --strict --verbose=2 "$APP_DIR"

echo "==> Built and verified $APP_DIR"
echo "==> Run: open \"$APP_DIR\""
