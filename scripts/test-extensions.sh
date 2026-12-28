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
export HEME_ROOT="$ROOT"

mkdir -p examples/blood-units/bin
(
  cd examples/blood-units
  "$BLOOD" build blood_units.main --release -o bin/heme-units
)

# Two families: sessions Heme runs itself, and shipped Lua extensions run by the built program.
FILTERS=(-k "through ExtensionSession" -k "through heme --extension-host")
if [[ -n "${EXTENSION_TEST_FILTER:-}" ]]; then FILTERS=(-k "$EXTENSION_TEST_FILTER"); fi
log="$(mktemp "${TMPDIR:-/tmp}/heme-ext-tests.XXXXXX")"
trap 'rm -f "$log"' EXIT
set +e
"$BLOOD" test "${FILTERS[@]}" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}
set -e

summary="$(grep -E 'listed=[0-9]+ picked=[0-9]+' "$log" | tail -n 1 || true)"
picked="$(sed -nE 's/.* picked=([0-9]+).*/\1/p' <<<"$summary")"
skipped="$(sed -nE 's/.* skipped=([0-9]+).*/\1/p' <<<"$summary")"
if [[ -z "$summary" ]]; then
  echo "error: could not find a blood test summary line" >&2
  exit 1
fi
if [[ "${picked:-0}" -eq 0 ]]; then
  echo "error: no tests matched filter '${FILTERS[*]}'" >&2
  exit 1
fi
if [[ "${skipped:-0}" -ge "${picked:-0}" ]]; then
  echo "error: every test matched by '${FILTERS[*]}' was skipped" >&2
  exit 1
fi
if [[ "$status" -ne 0 ]]; then
  exit "$status"
fi
