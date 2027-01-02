#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-0.3.10}"
BUILD_VERSION="${BUILD_VERSION:-$VERSION}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
CACHE_BASE="${XDG_CACHE_HOME:-$HOME/.cache}/heme"
APP_OUT_DIR="${APP_OUT_DIR:-$CACHE_BASE/dist}"
DIST_DIR="$ROOT/dist"
APP_DIR="$APP_OUT_DIR/Heme.app"
ZIP_PATH="$DIST_DIR/Heme-${VERSION}-arm64.zip"
DMG_PATH="$DIST_DIR/Heme-${VERSION}-arm64.dmg"
SUMS_PATH="$DIST_DIR/SHA256SUMS.txt"

has_notary_auth() {
    if [[ -n "${NOTARY_PROFILE:-}" ]]; then
        return 0
    fi
    if [[ -n "${ASC_API_KEY_PATH:-}" && -n "${ASC_API_KEY_ID:-}" && -n "${ASC_API_ISSUER_ID:-}" ]]; then
        return 0
    fi
    if [[ -n "${APPLE_ID:-}" && -n "${APPLE_APP_PASSWORD:-}" && -n "${APPLE_TEAM_ID:-}" ]]; then
        return 0
    fi
    return 1
}

notary_submit() {
    local target="$1"
    if [[ -n "${NOTARY_PROFILE:-}" ]]; then
        echo "==> Submitting $target for notarization (profile: $NOTARY_PROFILE)"
        xcrun notarytool submit "$target" --keychain-profile "$NOTARY_PROFILE" --wait
    elif [[ -n "${ASC_API_KEY_PATH:-}" && -n "${ASC_API_KEY_ID:-}" && -n "${ASC_API_ISSUER_ID:-}" ]]; then
        echo "==> Submitting $target for notarization (App Store Connect API key: $ASC_API_KEY_ID)"
        xcrun notarytool submit "$target" \
            --key "$ASC_API_KEY_PATH" \
            --key-id "$ASC_API_KEY_ID" \
            --issuer "$ASC_API_ISSUER_ID" \
            --wait
    else
        echo "==> Submitting $target for notarization (Apple ID: $APPLE_ID)"
        xcrun notarytool submit "$target" \
            --apple-id "$APPLE_ID" \
            --password "$APPLE_APP_PASSWORD" \
            --team-id "$APPLE_TEAM_ID" \
            --wait
    fi
}

NOTARIZE=0
if has_notary_auth; then
    if [[ "$SIGN_IDENTITY" == "-" ]]; then
        echo "error: notarization requires a Developer ID SIGN_IDENTITY (cannot notarize ad-hoc builds)" >&2
        exit 1
    fi
    NOTARIZE=1
fi

APP_OUT_DIR="$APP_OUT_DIR" VERSION="$VERSION" BUILD_VERSION="$BUILD_VERSION" SIGN_IDENTITY="$SIGN_IDENTITY" "$ROOT/scripts/build-app.sh"

mkdir -p "$DIST_DIR"
echo "==> Creating $ZIP_PATH"
rm -f "$ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_PATH"

if [[ "$NOTARIZE" == "1" ]]; then
    notary_submit "$ZIP_PATH"
    echo "==> Stapling and verifying $APP_DIR"
    xcrun stapler staple "$APP_DIR"
    rm -f "$ZIP_PATH"
    ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_PATH"
    spctl --assess --type execute --verbose=4 "$APP_DIR"
fi

echo "==> Creating $DMG_PATH"
STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGE_DIR"' EXIT
ditto "$APP_DIR" "$STAGE_DIR/Heme.app"
ln -s /Applications "$STAGE_DIR/Applications"
rm -f "$DMG_PATH"
hdiutil create -volname "Heme" -srcfolder "$STAGE_DIR" -ov -format UDZO "$DMG_PATH" >/dev/null

if [[ "$SIGN_IDENTITY" != "-" ]]; then
    echo "==> Signing $DMG_PATH"
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG_PATH"
fi

if [[ "$NOTARIZE" == "1" ]]; then
    notary_submit "$DMG_PATH"
    echo "==> Stapling $DMG_PATH"
    xcrun stapler staple "$DMG_PATH"
fi

if [[ -n "${BSPARKLE_PRIVATE_KEY:-}" || -n "${SPARKLE_ED_PRIVATE_KEY:-}" || -n "${BSPARKLE_KEY_FILE:-}" || -n "${SPARKLE_ED_KEY_FILE:-}" || "${GENERATE_MANIFEST:-0}" == "1" ]]; then
    VERSION="$VERSION" BUILD_VERSION="$BUILD_VERSION" ARCHIVE_PATH="$ZIP_PATH" \
        "$ROOT/scripts/generate-update-manifest.sh"
fi

echo "==> Writing SHA-256 checksums to $SUMS_PATH"
(cd "$DIST_DIR" && shasum -a 256 "$(basename "$ZIP_PATH")" "$(basename "$DMG_PATH")" > "$(basename "$SUMS_PATH")")
cat "$SUMS_PATH"
