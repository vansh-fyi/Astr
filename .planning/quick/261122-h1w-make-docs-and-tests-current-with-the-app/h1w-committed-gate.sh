#!/usr/bin/env bash
# check-docs on a clean export of HEAD (quick task 261122-h1w, plan C).
#   bash .planning/quick/261122-h1w-make-docs-and-tests-current-with-the-app/h1w-committed-gate.sh
# Exports the committed state into ${TMPDIR:-/tmp}/astr-h1w-committed, runs check-docs there and removes the folder.
# The exit code is check-docs's.
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"
SCR_RAW="${TMPDIR:-/tmp}/astr-h1w-committed"
SCR_RAW="${SCR_RAW//\/\//\/}"
PARENT="$(dirname "$SCR_RAW")"
[ -d "$PARENT" ] || { echo "NOT RUN: scratch parent missing: $PARENT"; exit 1; }
SCR="$(cd "$PARENT" && pwd -P)/$(basename "$SCR_RAW")"
ROOT_REAL="$(cd "$ROOT" && pwd -P)"
HOME_REAL="$(cd "$HOME" && pwd -P)"
case "$(basename "$SCR")" in
  astr-h1w-committed*) ;;
  *) echo "NOT RUN: scratch folder name must start with astr-h1w-committed: $SCR"; exit 1 ;;
esac
[ "$SCR" != "/" ] && [ "$SCR" != "$HOME_REAL" ] || { echo "NOT RUN: scratch is / or home"; exit 1; }
case "$SCR/" in
  "$ROOT_REAL"/*) echo "NOT RUN: scratch is inside the repository: $SCR"; exit 1 ;;
esac

cleanup() { [ "$(basename "$SCR")" = "astr-h1w-committed" ] && rm -rf "$SCR"; }
trap cleanup EXIT
rm -rf "$SCR"
mkdir -p "$SCR"
git archive HEAD website lib docs scripts cloudflare test/fixtures | tar -x -C "$SCR"
echo "-- exported HEAD $(git rev-parse --short HEAD) into $SCR"
set +e
( cd "$SCR" && node website/scripts/check-docs.mjs )
rc=$?
set -e
echo "-- check-docs on the clean export of HEAD exited $rc"
exit $rc
