#!/usr/bin/env bash
# Website gate for quick task 261108-kji (D-04). Run from anywhere inside the checkout:
#   bash .planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de/261108-kji-verify-website.sh
#
# Ten numbered steps. Steps 1 to 5 run in the real tree and never touch any .next folder. Steps 6 to 9 run in a
# scratch copy of website/ (GATE_DIR/website), so the owner's `next dev` (port 3001) and the owner's website/.next are
# never built into, stopped or signalled. A step that cannot run prints NOT RUN and the script exits 1: nothing here
# passes silently (D-04). The success line is the last line and is printed only after all ten steps.
#
# Environment:
#   GATE_DIR           scratch folder (default ${TMPDIR:-/tmp}/astr-kji-gate); must be outside the repository and its
#                      folder name must start with astr-kji-gate (the sync into it uses rsync --delete)
#   KJI_MIN_FREE_GIB   free-space floor in GiB; never below 8, can only be raised
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"
T=".planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de"
LOCK="$ROOT/$T/website-build.lock"
BACKUP="$ROOT/$T/baseline/source-backup"

notrun() { echo "NOT RUN: $1"; exit 1; }

# ---------------------------------------------------------------- guard (not a numbered step)
GATE_RAW="${GATE_DIR:-${TMPDIR:-/tmp}/astr-kji-gate}"
GATE_RAW="${GATE_RAW%/}"
GATE_PARENT_RAW="$(dirname "$GATE_RAW")"
[ -d "$GATE_PARENT_RAW" ] || notrun "scratch folder parent does not exist: $GATE_PARENT_RAW"
GATE_REAL="$(cd "$GATE_PARENT_RAW" && pwd -P)/$(basename "$GATE_RAW")"
ROOT_REAL="$(cd "$ROOT" && pwd -P)"
HOME_REAL="$(cd "$HOME" && pwd -P)"
case "$(basename "$GATE_REAL")" in
  astr-kji-gate*) ;;
  *) notrun "the scratch folder name must start with astr-kji-gate: $GATE_REAL" ;;
esac
[ "$GATE_REAL" != "/" ] && [ "$GATE_REAL" != "$HOME_REAL" ] || notrun "the scratch folder is the filesystem root or the home folder"
case "$GATE_REAL/" in
  "$ROOT_REAL"/*) notrun "the scratch folder is inside the repository: $GATE_REAL" ;;
esac
case "$ROOT_REAL/" in
  "$GATE_REAL"/*) notrun "the scratch folder is a parent of the repository: $GATE_REAL" ;;
esac
SCRATCH="$GATE_REAL/website"

MIN_GIB="${KJI_MIN_FREE_GIB:-8}"
case "$MIN_GIB" in ''|*[!0-9]*) notrun "KJI_MIN_FREE_GIB is not a whole number" ;; esac
[ "$MIN_GIB" -ge 8 ] || MIN_GIB=8
FREE_KIB="$(df -Pk "$GATE_PARENT_RAW" | awk 'NR==2{print $4}')"
FREE_GIB=$(( FREE_KIB / 1024 / 1024 ))
if [ "$FREE_KIB" -lt $(( MIN_GIB * 1024 * 1024 )) ]; then
  echo "free space: $(( FREE_KIB / 1024 )) MiB, floor $MIN_GIB GiB"
  echo "NOT RUN: free disk space below $MIN_GIB GiB"
  exit 1
fi
echo "-- guard: scratch folder $GATE_REAL, free space ${FREE_GIB} GiB (floor ${MIN_GIB} GiB)"

DEV_PID_START="$(lsof -tiTCP:3001 -sTCP:LISTEN 2>/dev/null | head -1 || true)"
echo "-- owner dev server on port 3001 at start: ${DEV_PID_START:-none}"
export NEXT_TELEMETRY_DISABLED=1

# ---------------------------------------------------------------- cleanup (idempotent)
LOCK_HELD=0
cleanup() {
  # Only ever the scratch build output; never the cloned node_modules, never anything of the owner's.
  if [ -n "${SCRATCH:-}" ] && [ "$SCRATCH" = "$GATE_REAL/website" ] && [ -d "$SCRATCH/.next" ]; then
    local kib
    kib="$(du -sk "$SCRATCH/.next" 2>/dev/null | cut -f1 || echo 0)"
    rm -rf "$SCRATCH/.next"
    echo "-- scratch build output deleted (freed about $(( kib / 1024 )) MiB)"
  fi
  if [ "$LOCK_HELD" -eq 1 ]; then rmdir "$LOCK" 2>/dev/null || true; LOCK_HELD=0; fi
}
trap cleanup EXIT

# ---------------------------------------------------------------- steps 1 to 5: real tree, no .next
echo "== 1/10 tsc"
npm --prefix website exec -- tsc --noEmit -p website/tsconfig.json

echo "== 2/10 lint"
npm --prefix website run lint

echo "== 3/10 guarded source sync"
if node website/scripts/sync-source.mjs --check >/dev/null 2>&1; then
  echo "source copies already match; the sync wrote nothing"
else
  DIFF_LIST="$(node -e '
    import("./website/scripts/sync-source.mjs").then((m) => {
      const r = m.verify();
      for (const f of [...r.missing, ...r.differing]) console.log("website/content/source/" + f);
    });')"
  echo "copies that differ or are missing:"
  echo "$DIFF_LIST"
  DIRTY=""
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    if [ -n "$(git status --porcelain -- "$f")" ]; then DIRTY="$DIRTY $f"; fi
  done <<< "$DIFF_LIST"
  if [ -n "$DIRTY" ]; then
    echo "owner files in the way:$DIRTY"
    notrun "the sync would overwrite an owner file"
  fi
  # Every differing copy is tracked and clean. Back up the dirty and untracked files of the folder first, read only.
  rm -rf "$BACKUP"; mkdir -p "$BACKUP"
  git status --porcelain -uall -- website/content/source | sed -E 's/^.{3}//' | while IFS= read -r f; do
    [ -f "$f" ] && rsync -aR "$f" "$BACKUP/" || true
  done
  chmod -R a-w "$BACKUP" 2>/dev/null || true
  before="$(git status --porcelain -uall -- website/content/source | sed -E 's/^.{3}//' | while IFS= read -r f; do [ -f "$f" ] && shasum -a 256 "$f"; done | LC_ALL=C sort)"
  node website/scripts/sync-source.mjs
  after="$(git status --porcelain -uall -- website/content/source | sed -E 's/^.{3}//' | while IFS= read -r f; do [ -f "$f" ] && shasum -a 256 "$f"; done | LC_ALL=C sort)"
  # Files that were dirty before must hash the same afterwards (new dirty files from the sync itself are expected).
  lost="$(LC_ALL=C comm -23 <(echo "$before") <(echo "$after") || true)"
  [ -z "$lost" ] || { echo "an owner-dirty file changed during the sync:"; echo "$lost"; exit 1; }
  echo "sync done; owner-dirty files unchanged"
fi

echo "== 4/10 sync --check"
node website/scripts/sync-source.mjs --check

echo "== 5/10 static check (real tree, no build needed)"
npm --prefix website run check

# ---------------------------------------------------------------- steps 6 to 9: scratch copy
take_lock() {
  local waited=0
  while ! mkdir "$LOCK" 2>/dev/null; do
    if [ -n "$(find "$LOCK" -maxdepth 0 -mmin +60 2>/dev/null)" ]; then rmdir "$LOCK" 2>/dev/null || true; continue; fi
    [ "$waited" -lt 1800 ] || notrun "the scratch copy is locked by another run ($LOCK)"
    echo "   waiting for the scratch-copy lock..."; sleep 15; waited=$(( waited + 15 ))
  done
  LOCK_HELD=1
}
take_lock

echo "== 6/10 refresh scratch copy of website/ in $SCRATCH"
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

echo "== 7/10 build (webpack, in the scratch copy)"
( cd "$SCRATCH" && npm run build )

echo "== 8/10 build:turbo (in the scratch copy)"
rm -rf "$SCRATCH/.next"
( cd "$SCRATCH" && npm run build:turbo )

echo "== 9/10 check --http prod (next start on port 3107, in the scratch copy)"
if [ -n "$(lsof -tiTCP:3107 -sTCP:LISTEN 2>/dev/null || true)" ]; then
  notrun "port 3107 is busy"
fi
( cd "$SCRATCH" && npm run check -- --http prod )

cleanup

# ---------------------------------------------------------------- step 10: the owner's dev server
echo "== 10/10 owner dev server and output folder untouched"
DEV_PID_END="$(lsof -tiTCP:3001 -sTCP:LISTEN 2>/dev/null | head -1 || true)"
if [ -n "$DEV_PID_START" ]; then
  [ "$DEV_PID_END" = "$DEV_PID_START" ] || { echo "FAIL: the process listening on 3001 changed from $DEV_PID_START to ${DEV_PID_END:-none}"; exit 1; }
  echo "the owner's dev server (pid $DEV_PID_END) still listens on port 3001"
else
  echo "no dev server was listening on port 3001 at the start"
fi

echo "RESULT: all website gates passed (builds ran in a scratch copy; the owner's .next and dev server were not touched)."
