#!/usr/bin/env bash
# Watch script for quick task 261108-kji (D-04). The owner edits live, so whole `git status` hashes are brittle.
#   bash 261108-kji-watch.sh record NAME   write baseline/paths-NAME.txt and baseline/source-NAME.sha
#   bash 261108-kji-watch.sh check  NAME   fail if a dirty/untracked path appeared that the baseline lacks, or if any
#                                          file under website/content/source (the one area the gates can write) changed.
# Content edits to files that were already dirty are tolerated (the path set is compared, not file contents).
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"
T=".planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de"
B="$T/baseline"
mode="${1:-}"
name="${2:-}"
[ -n "$mode" ] && [ -n "$name" ] || { echo "usage: $0 record|check NAME" >&2; exit 2; }

paths() {
  # Path column of `git status --porcelain -uall`, outside .planning/, sorted. Rename lines keep the new path.
  git status --porcelain -uall | sed -E 's/^.{3}//; s/^.* -> //' | grep -v '^\.planning/' | LC_ALL=C sort -u
}

source_hash() {
  if [ -d website/content/source ]; then
    (cd website/content/source && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 shasum -a 256 2>/dev/null | shasum -a 256 | cut -d' ' -f1)
  else
    echo "no-source-dir"
  fi
}

case "$mode" in
  record)
    mkdir -p "$B"
    paths > "$B/paths-$name.txt"
    source_hash > "$B/source-$name.sha"
    echo "recorded $(wc -l < "$B/paths-$name.txt" | tr -d ' ') paths and source hash $(cat "$B/source-$name.sha")"
    ;;
  check)
    [ -f "$B/paths-$name.txt" ] && [ -f "$B/source-$name.sha" ] || { echo "FAIL: no baseline named $name" >&2; exit 1; }
    now="$(mktemp "${TMPDIR:-/tmp}/kji-watch.XXXXXX")"
    trap 'rm -f "$now"' EXIT
    paths > "$now"
    appeared="$(LC_ALL=C comm -13 "$B/paths-$name.txt" "$now")"
    fail=0
    if [ -n "$appeared" ]; then
      echo "FAIL: dirty or untracked paths appeared that the baseline lacks:" >&2
      echo "$appeared" >&2
      fail=1
    fi
    if [ "$(source_hash)" != "$(cat "$B/source-$name.sha")" ]; then
      echo "FAIL: a file under website/content/source changed since the baseline" >&2
      fail=1
    fi
    [ "$fail" -eq 0 ] || exit 1
    echo "watch ok ($name): no new dirty path, website/content/source unchanged"
    ;;
  *)
    echo "usage: $0 record|check NAME" >&2; exit 2 ;;
esac
