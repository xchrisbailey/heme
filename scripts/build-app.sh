#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-0.1.0}"
BUNDLE_ID="${BUNDLE_ID:-com.xchrisbailey.vein}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

BUILD_DIR="$ROOT/build"
DIST_DIR="$ROOT/dist"
APP_DIR="$DIST_DIR/Vein.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

mkdir -p "$BUILD_DIR" "$DIST_DIR"

echo "==> Building release binary (vein.main)"
(cd "$ROOT" && blood build vein.main --release -o build/vein)

echo "==> Assembling $APP_DIR"
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BUILD_DIR/vein" "$MACOS_DIR/vein"
chmod +x "$MACOS_DIR/vein"

sed -e "s/@VERSION@/${VERSION}/g" -e "s/@BUNDLE_ID@/${BUNDLE_ID}/g" \
    "$ROOT/packaging/Info.plist.in" > "$CONTENTS_DIR/Info.plist"

if [[ -f "$ROOT/packaging/Vein.icns" ]]; then
    cp "$ROOT/packaging/Vein.icns" "$RESOURCES_DIR/Vein.icns"
else
    echo "==> Generating minimalist Vein.icns"
    TMP_ICON_DIR="$(mktemp -d)"
    trap 'rm -rf "$TMP_ICON_DIR"' EXIT
    BASE_PNG="$TMP_ICON_DIR/icon_1024.png"
    ICONSET_DIR="$TMP_ICON_DIR/Vein.iconset"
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

# Minimalist 'V' strokes
lx, ly = 305.0, 315.0
mx, my = 512.0, 742.0
rx, ry = 719.0, 315.0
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

        # Crimson-accent left-to-silver-right minimalist 'V' mark
        d1 = dist_to_segment(nx, ny, lx, ly, mx, my) - stroke_r
        d2 = dist_to_segment(nx, ny, mx, my, rx, ry) - stroke_r
        v_d = min(d1, d2)
        v_a = clamp(0.5 - v_d)
        if v_a > 0.0:
            t = clamp((nx - lx) / (rx - lx))
            vr = 240.0 * (1.0 - t) + 245.0 * t
            vg = 92.0 * (1.0 - t) + 245.0 * t
            vb = 104.0 * (1.0 - t) + 252.0 * t
            r = r * (1.0 - v_a) + vr * v_a
            g = g * (1.0 - v_a) + vg * v_a
            b = b * (1.0 - v_a) + vb * v_a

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
    iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/Vein.icns"
fi

echo "==> Signing $APP_DIR (identity: $SIGN_IDENTITY)"
codesign --force --options runtime --sign "$SIGN_IDENTITY" "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"

echo "==> Built and verified $APP_DIR"
