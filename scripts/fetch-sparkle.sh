#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SPARKLE_VERSION="${SPARKLE_VERSION:-2.11.1}"
SPARKLE_SHA256="${SPARKLE_SHA256:-d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98}"
SPARKLE_URL="https://github.com/sparkle-project/Sparkle/releases/download/${SPARKLE_VERSION}/Sparkle-${SPARKLE_VERSION}.tar.xz"

CACHE_BASE="${XDG_CACHE_HOME:-$HOME/.cache}/heme"
CACHE_DIR="${SPARKLE_CACHE_DIR:-$CACHE_BASE/sparkle-${SPARKLE_VERSION}}"

if [[ -d "$CACHE_DIR/Sparkle.framework" && -x "$CACHE_DIR/bin/sign_update" ]]; then
    echo "$CACHE_DIR"
    exit 0
fi

mkdir -p "$(dirname "$CACHE_DIR")"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

ARCHIVE="$TMP_DIR/Sparkle-${SPARKLE_VERSION}.tar.xz"
echo "==> Downloading Sparkle ${SPARKLE_VERSION}" >&2
curl -fsSL "$SPARKLE_URL" -o "$ARCHIVE"

ACTUAL_SHA="$(shasum -a 256 "$ARCHIVE" | awk '{print $1}')"
if [[ "$ACTUAL_SHA" != "$SPARKLE_SHA256" ]]; then
    echo "error: Sparkle ${SPARKLE_VERSION} SHA-256 mismatch" >&2
    echo "  expected: $SPARKLE_SHA256" >&2
    echo "  actual:   $ACTUAL_SHA" >&2
    exit 1
fi

EXTRACT_DIR="$TMP_DIR/extract"
mkdir -p "$EXTRACT_DIR"
echo "==> Extracting Sparkle ${SPARKLE_VERSION}" >&2
tar -xJf "$ARCHIVE" -C "$EXTRACT_DIR"

if [[ ! -d "$EXTRACT_DIR/Sparkle.framework" || ! -x "$EXTRACT_DIR/bin/sign_update" ]]; then
    echo "error: unexpected Sparkle ${SPARKLE_VERSION} archive layout" >&2
    exit 1
fi

STAGE_DIR="$(dirname "$CACHE_DIR")/.sparkle-${SPARKLE_VERSION}.tmp.$$"
rm -rf "$STAGE_DIR" "$CACHE_DIR"
mkdir -p "$STAGE_DIR"
ditto "$EXTRACT_DIR/Sparkle.framework" "$STAGE_DIR/Sparkle.framework"
ditto "$EXTRACT_DIR/bin" "$STAGE_DIR/bin"
mv "$STAGE_DIR" "$CACHE_DIR"

echo "$CACHE_DIR"
