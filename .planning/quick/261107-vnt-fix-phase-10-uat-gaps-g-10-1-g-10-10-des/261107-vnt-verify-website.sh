#!/usr/bin/env bash
# Website parity gate for quick task 261107-vnt. Every plan runs this from any directory inside the checkout:
#   bash .planning/quick/261107-vnt-fix-phase-10-uat-gaps-g-10-1-g-10-10-des/261107-vnt-verify-website.sh
# Order follows website/AGENTS.md (tsc, lint, build, build:turbo, check, check --http prod) with the source sync and
# its --check inserted before the checks that read the copies.
#
# Plans in one wave edit disjoint files but share one .next folder and one HTTP port, so the build steps take a lock
# directory (mkdir is atomic) and wait their turn. The edit and Flutter work of other plans keeps running meanwhile.
#
# If a step fails in a file this plan did not touch, another plan in the same wave is probably mid-edit: wait two
# minutes, run the sync again and repeat, up to three times. A failure that survives that, or any failure in a file
# this plan touched, is real. Never edit another plan's file to make this pass.
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"
LOCK="$ROOT/.planning/quick/261107-vnt-fix-phase-10-uat-gaps-g-10-1-g-10-10-des/website-build.lock"

echo "== 1/8 tsc"
npm --prefix website exec -- tsc --noEmit -p website/tsconfig.json
echo "== 2/8 lint"
npm --prefix website run lint
echo "== 3/8 sync source copies"
node website/scripts/sync-source.mjs
echo "== 4/8 sync --check (copies equal the repository files)"
node website/scripts/sync-source.mjs --check

if pgrep -f "next dev" >/dev/null 2>&1; then
  echo "== 5-8/8 NOT RUN: a next dev server is running (the owner's). Do not build into its .next folder and do not stop it."
  echo "== static check only"
  npm --prefix website run check
  echo "RESULT: build, build:turbo and check --http prod NOT RUN (owner dev server active); report them as not run."
  exit 0
fi

# Wait for the build lock; a lock older than an hour is stale.
while ! mkdir "$LOCK" 2>/dev/null; do
  if [ -n "$(find "$LOCK" -maxdepth 0 -mmin +60 2>/dev/null)" ]; then rmdir "$LOCK" 2>/dev/null || true; fi
  echo "   waiting for the website build lock held by another plan..."
  sleep 20
done
trap 'rmdir "$LOCK" 2>/dev/null || true' EXIT

echo "== 5/8 build (webpack)"
npm --prefix website run build
echo "== 6/8 build:turbo"
npm --prefix website run build:turbo
echo "== 7/8 check"
npm --prefix website run check
echo "== 8/8 check --http prod (local next start on port 3107, not a remote site)"
npm --prefix website run check -- --http prod
echo "RESULT: all website gates passed."
