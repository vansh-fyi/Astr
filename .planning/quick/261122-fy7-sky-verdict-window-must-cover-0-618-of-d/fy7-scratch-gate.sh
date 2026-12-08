#!/usr/bin/env bash
# Scratch-copy website gate for quick task 261122-fy7 (reused by plan B). Adapted from steps 6 to 9 of the kji gate.
#   bash .planning/quick/261122-fy7-sky-verdict-window-must-cover-0-618-of-d/fy7-scratch-gate.sh
#
# Builds website/ in a scratch copy (webpack, then turbopack), then runs `check --http prod` on port 3107 there.
# It never builds into website/.next and never signals the owner's dev server on port 3001. A step that cannot run
# prints NOT RUN and the script exits 1.
#
# Environment:
#   GATE_DIR          scratch folder (default ${TMPDIR:-/tmp}/astr-fy7-gate); name must start with astr-fy7-gate
#   FY7_MIN_FREE_GIB  free-space floor in GiB; never below 8
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"
T=".planning/quick/261122-fy7-sky-verdict-window-must-cover-0-618-of-d"
LOCK="$ROOT/$T/website-build.lock"

notrun() { echo "NOT RUN: $1"; exit 1; }

GATE_RAW="${GATE_DIR:-${TMPDIR:-/tmp}/astr-fy7-gate}"
GATE_RAW="${GATE_RAW%/}"
GATE_PARENT_RAW="$(dirname "$GATE_RAW")"
[ -d "$GATE_PARENT_RAW" ] || notrun "scratch folder parent does not exist: $GATE_PARENT_RAW"
GATE_REAL="$(cd "$GATE_PARENT_RAW" && pwd -P)/$(basename "$GATE_RAW")"
ROOT_REAL="$(cd "$ROOT" && pwd -P)"
HOME_REAL="$(cd "$HOME" && pwd -P)"
case "$(basename "$GATE_REAL")" in
  astr-fy7-gate*) ;;
  *) notrun "the scratch folder name must start with astr-fy7-gate: $GATE_REAL" ;;
esac
[ "$GATE_REAL" != "/" ] && [ "$GATE_REAL" != "$HOME_REAL" ] || notrun "the scratch folder is the filesystem root or the home folder"
case "$GATE_REAL/" in
  "$ROOT_REAL"/*) notrun "the scratch folder is inside the repository: $GATE_REAL" ;;
esac
case "$ROOT_REAL/" in
  "$GATE_REAL"/*) notrun "the scratch folder is a parent of the repository: $GATE_REAL" ;;
esac
SCRATCH="$GATE_REAL/website"

MIN_GIB="${FY7_MIN_FREE_GIB:-8}"
case "$MIN_GIB" in ''|*[!0-9]*) notrun "FY7_MIN_FREE_GIB is not a whole number" ;; esac
[ "$MIN_GIB" -ge 8 ] || MIN_GIB=8
FREE_KIB="$(df -Pk "$GATE_PARENT_RAW" | awk 'NR==2{print $4}')"
if [ "$FREE_KIB" -lt $(( MIN_GIB * 1024 * 1024 )) ]; then
  echo "free space: $(( FREE_KIB / 1024 )) MiB, floor $MIN_GIB GiB"
  notrun "free disk space below $MIN_GIB GiB"
fi
echo "-- guard: scratch folder $GATE_REAL, free space $(( FREE_KIB / 1024 / 1024 )) GiB (floor ${MIN_GIB} GiB)"
if [ -n "$(lsof -tiTCP:3107 -sTCP:LISTEN 2>/dev/null || true)" ]; then notrun "port 3107 is busy"; fi

DEV_PID_START="$(lsof -tiTCP:3001 -sTCP:LISTEN 2>/dev/null | head -1 || true)"
echo "-- owner dev server on port 3001 at start: ${DEV_PID_START:-none}"
export NEXT_TELEMETRY_DISABLED=1

LOCK_HELD=0
cleanup() {
  if [ -n "${SCRATCH:-}" ] && [ "$SCRATCH" = "$GATE_REAL/website" ] && [ -d "$SCRATCH/.next" ]; then
    kib="$(du -sk "$SCRATCH/.next" 2>/dev/null | cut -f1 || echo 0)"
    rm -rf "$SCRATCH/.next"
    echo "-- scratch build output deleted (freed about $(( kib / 1024 )) MiB)"
  fi
  if [ "$LOCK_HELD" -eq 1 ]; then rmdir "$LOCK" 2>/dev/null || true; LOCK_HELD=0; fi
}
trap cleanup EXIT

waited=0
while ! mkdir "$LOCK" 2>/dev/null; do
  if [ -n "$(find "$LOCK" -maxdepth 0 -mmin +60 2>/dev/null)" ]; then rmdir "$LOCK" 2>/dev/null || true; continue; fi
  [ "$waited" -lt 1800 ] || notrun "the scratch copy is locked by another run ($LOCK)"
  echo "   waiting for the scratch-copy lock..."; sleep 15; waited=$(( waited + 15 ))
done
LOCK_HELD=1

echo "== 1/4 refresh scratch copy of website/ in $SCRATCH"
mkdir -p "$SCRATCH"
rsync -a --delete --exclude=node_modules --exclude=.next --exclude=tsconfig.tsbuildinfo "$ROOT/website/" "$SCRATCH/"
LOCK_SHA="$(shasum -a 256 website/package-lock.json | cut -d' ' -f1)"
STORED="$(cat "$GATE_REAL/node_modules.lock.sha256" 2>/dev/null || true)"
if [ ! -d "$SCRATCH/node_modules" ] || [ "$STORED" != "$LOCK_SHA" ]; then
  [ "$SCRATCH" = "$GATE_REAL/website" ] && rm -rf "$SCRATCH/node_modules"
  if ! cp -cR "$ROOT/website/node_modules" "$SCRATCH/node_modules" 2>/dev/null; then
    echo "   copy-on-write clone refused; falling back to a plain copy"
    rm -rf "$SCRATCH/node_modules"
    cp -R "$ROOT/website/node_modules" "$SCRATCH/node_modules"
  fi
  echo "$LOCK_SHA" > "$GATE_REAL/node_modules.lock.sha256"
  echo "   node_modules cloned into the scratch copy"
else
  echo "   node_modules in the scratch copy is current"
fi
rm -rf "$SCRATCH/.next"

echo "== 2/4 build (webpack, in the scratch copy)"
( cd "$SCRATCH" && npm run build )

echo "== 3/4 build:turbo (in the scratch copy)"
rm -rf "$SCRATCH/.next"
( cd "$SCRATCH" && npm run build:turbo )

echo "== 4/4 check --http prod (next start on port 3107, in the scratch copy)"
if [ -n "$(lsof -tiTCP:3107 -sTCP:LISTEN 2>/dev/null || true)" ]; then notrun "port 3107 is busy"; fi
( cd "$SCRATCH" && npm run check -- --http prod )

cleanup

DEV_PID_END="$(lsof -tiTCP:3001 -sTCP:LISTEN 2>/dev/null | head -1 || true)"
if [ -n "$DEV_PID_START" ] && [ "$DEV_PID_END" != "$DEV_PID_START" ]; then
  echo "FAIL: the process listening on 3001 changed from $DEV_PID_START to ${DEV_PID_END:-none}"; exit 1
fi
echo "RESULT: scratch website gates passed (build, build:turbo, check --http prod); the owner's .next and dev server were not touched."
