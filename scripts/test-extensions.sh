#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BLOOD="${BLOOD:-blood}"
cd "$ROOT"

if [[ -z "${HEME_BIN:-}" ]]; then
  mkdir -p build
  "$BLOOD" build heme.main --release -o build/heme
  HEME_BIN="$ROOT/build/heme"
fi
if [[ ! -x "$HEME_BIN" ]]; then
  echo "HEME_BIN is not executable: $HEME_BIN" >&2
  exit 1
fi
export HEME_BIN

"$BLOOD" test -k "through ExtensionSession"
