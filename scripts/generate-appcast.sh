#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-0.1.0}"
BUILD_VERSION="${BUILD_VERSION:-$VERSION}"
ARCHIVE_PATH="${ARCHIVE_PATH:-$ROOT/dist/Heme-${VERSION}-arm64.zip}"
MIN_SYSTEM_VERSION="${MIN_SYSTEM_VERSION:-15.0}"
OUTPUT_PATH="${OUTPUT_PATH:-$ROOT/dist/appcast.xml}"
RELEASE_NOTES_URL="${RELEASE_NOTES_URL:-https://github.com/xchrisbailey/heme/releases/tag/v${VERSION}}"

if [[ ! -f "$ARCHIVE_PATH" ]]; then
    echo "error: archive not found at $ARCHIVE_PATH" >&2
    exit 1
fi

ARCHIVE_NAME="$(basename "$ARCHIVE_PATH")"
DOWNLOAD_URL="${DOWNLOAD_URL:-https://github.com/xchrisbailey/heme/releases/download/v${VERSION}/${ARCHIVE_NAME}}"

if [[ -n "${SIGN_UPDATE_BIN:-}" ]]; then
    SIGN_BIN="$SIGN_UPDATE_BIN"
else
    SPARKLE_CACHE="$("$ROOT/scripts/fetch-sparkle.sh")"
    SIGN_BIN="$SPARKLE_CACHE/bin/sign_update"
fi

if [[ ! -x "$SIGN_BIN" ]]; then
    echo "error: sign_update not executable at $SIGN_BIN" >&2
    exit 1
fi

echo "==> Signing update archive with Sparkle EdDSA ($ARCHIVE_NAME)"
if [[ -n "${SPARKLE_ED_PRIVATE_KEY:-}" ]]; then
    ED_SIG="$(printf '%s\n' "$SPARKLE_ED_PRIVATE_KEY" | "$SIGN_BIN" --ed-key-file - -p "$ARCHIVE_PATH")"
elif [[ -n "${SPARKLE_ED_KEY_FILE:-}" ]]; then
    ED_SIG="$("$SIGN_BIN" --ed-key-file "$SPARKLE_ED_KEY_FILE" -p "$ARCHIVE_PATH")"
else
    ED_SIG="$("$SIGN_BIN" -p "$ARCHIVE_PATH")"
fi
ED_SIG="$(printf '%s' "$ED_SIG" | tr -d '[:space:]')"
if [[ -z "$ED_SIG" ]]; then
    echo "error: sign_update returned empty signature" >&2
    exit 1
fi

LENGTH="$(stat -f%z "$ARCHIVE_PATH")"
PUB_DATE="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"

mkdir -p "$(dirname "$OUTPUT_PATH")"
python3 - "$OUTPUT_PATH" "$VERSION" "$BUILD_VERSION" "$DOWNLOAD_URL" \
    "$ED_SIG" "$LENGTH" "$PUB_DATE" "$MIN_SYSTEM_VERSION" "$RELEASE_NOTES_URL" <<'PYEOF'
import sys
from xml.sax.saxutils import escape, quoteattr

(
    output_path,
    version,
    build_version,
    download_url,
    ed_sig,
    length,
    pub_date,
    min_sys,
    notes_url,
) = sys.argv[1:10]

xml = f"""<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" xmlns:dc="http://purl.org/dc/elements/1.1/">
  <channel>
    <title>Heme Updates</title>
    <link>{escape("https://github.com/xchrisbailey/heme")}</link>
    <description>Most recent changes with links to updates.</description>
    <language>en</language>
    <item>
      <title>{escape(f"Version {version}")}</title>
      <link>{escape(notes_url)}</link>
      <pubDate>{escape(pub_date)}</pubDate>
      <sparkle:version>{escape(build_version)}</sparkle:version>
      <sparkle:shortVersionString>{escape(version)}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>{escape(min_sys)}</sparkle:minimumSystemVersion>
      <enclosure url={quoteattr(download_url)} sparkle:edSignature={quoteattr(ed_sig)} length={quoteattr(length)} type="application/octet-stream" />
    </item>
  </channel>
</rss>
"""

with open(output_path, "w", encoding="utf-8") as f:
    f.write(xml)
PYEOF

xmllint --noout "$OUTPUT_PATH"
echo "==> Wrote and validated $OUTPUT_PATH"
