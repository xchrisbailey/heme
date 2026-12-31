#!/usr/bin/env bash
# Tests the native clipboard code on private pasteboards, never the user's clipboard.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out="$(mktemp -d "${TMPDIR:-/tmp}/heme-native-tests.XXXXXX")"
trap 'rm -rf "$out"' EXIT

frameworks=()
for name in AppKit ApplicationServices Carbon Foundation CoreServices CoreGraphics EventKit ImageIO ServiceManagement; do
  frameworks+=(-framework "$name")
done
clang -fobjc-arc -Wall -DHEME_CLIPBOARD_TESTS -I "$ROOT/native" \
  "$ROOT/native/clipboard_tests.m" "$ROOT/native/heme_mac.m" "${frameworks[@]}" -o "$out/clipboard-tests"
"$out/clipboard-tests"
