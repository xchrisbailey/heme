#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-0.1.0}"
DIST_DIR="$ROOT/dist"
APP_DIR="$DIST_DIR/Vein.app"
ZIP_PATH="$DIST_DIR/Vein-${VERSION}-arm64.zip"
DMG_PATH="$DIST_DIR/Vein-${VERSION}-arm64.dmg"

"$ROOT/scripts/build-app.sh"

echo "==> Creating $ZIP_PATH"
rm -f "$ZIP_PATH"
ditto -c -k --keepParent "$APP_DIR" "$ZIP_PATH"

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    echo "==> Submitting for notarization (profile: $NOTARY_PROFILE)"
    xcrun notarytool submit "$ZIP_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$APP_DIR"
    rm -f "$ZIP_PATH"
    ditto -c -k --keepParent "$APP_DIR" "$ZIP_PATH"
fi

echo "==> Creating $DMG_PATH"
STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGE_DIR"' EXIT
cp -R "$APP_DIR" "$STAGE_DIR/Vein.app"
ln -s /Applications "$STAGE_DIR/Applications"
rm -f "$DMG_PATH"
hdiutil create -volname "Vein" -srcfolder "$STAGE_DIR" -ov -format UDZO "$DMG_PATH" >/dev/null

echo "==> SHA-256 checksums"
shasum -a 256 "$ZIP_PATH" "$DMG_PATH"
