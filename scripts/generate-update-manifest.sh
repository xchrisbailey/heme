#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-0.3.10}"
BUILD_VERSION="${BUILD_VERSION:-$VERSION}"
ARCHIVE_PATH="${ARCHIVE_PATH:-$ROOT/dist/Heme-${VERSION}-arm64.zip}"
MIN_SYSTEM_VERSION="${MIN_SYSTEM_VERSION:-15.0}"
OUTPUT_PATH="${OUTPUT_PATH:-$ROOT/dist/update.json}"
RELEASE_NOTES_URL="${RELEASE_NOTES_URL:-https://github.com/xchrisbailey/heme/releases/tag/v${VERSION}}"
BSPARKLE_PUBLIC_KEY="${BSPARKLE_PUBLIC_KEY:-${SPARKLE_PUBLIC_ED_KEY:-nflK5tEyFGjT8CPH3mqEsdBCHDhWu/w5sI0cyslu+QM=}}"

if [[ ! -f "$ARCHIVE_PATH" ]]; then
    echo "error: archive not found at $ARCHIVE_PATH" >&2
    exit 1
fi

ARCHIVE_NAME="$(basename "$ARCHIVE_PATH")"
DOWNLOAD_URL="${DOWNLOAD_URL:-https://github.com/xchrisbailey/heme/releases/download/v${VERSION}/${ARCHIVE_NAME}}"
PUB_DATE="$(LC_ALL=C date -u '+%Y-%m-%dT%H:%M:%SZ')"

SIGN_ARGS=(
    sign
    --version "$VERSION"
    --build "$BUILD_VERSION"
    --min-macos "$MIN_SYSTEM_VERSION"
    --target "darwin-arm64"
    --pub-date "$PUB_DATE"
    --file "$ARCHIVE_PATH"
    --url "$DOWNLOAD_URL"
    --notes-url "$RELEASE_NOTES_URL"
    --out "$OUTPUT_PATH"
)

if [[ -n "${BSPARKLE_PRIVATE_KEY:-}" ]]; then
    SIGN_ARGS+=(--key-env BSPARKLE_PRIVATE_KEY)
elif [[ -n "${SPARKLE_ED_PRIVATE_KEY:-}" ]]; then
    SIGN_ARGS+=(--key-env SPARKLE_ED_PRIVATE_KEY)
elif [[ -n "${BSPARKLE_KEY_FILE:-}" ]]; then
    SIGN_ARGS+=(--key-file "$BSPARKLE_KEY_FILE")
elif [[ -n "${SPARKLE_ED_KEY_FILE:-}" ]]; then
    SIGN_ARGS+=(--key-file "$SPARKLE_ED_KEY_FILE")
else
    echo "error: set BSPARKLE_PRIVATE_KEY (or SPARKLE_ED_PRIVATE_KEY / BSPARKLE_KEY_FILE) to sign update.json" >&2
    exit 1
fi

echo "==> Signing update manifest with bsparkle Ed25519 ($ARCHIVE_NAME)"
(cd "$ROOT" && blood run heme.sign_update.main -- "${SIGN_ARGS[@]}")
(cd "$ROOT" && blood run heme.sign_update.main -- verify --manifest "$OUTPUT_PATH" --pubkey "$BSPARKLE_PUBLIC_KEY")
