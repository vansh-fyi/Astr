#!/usr/bin/env bash
# Standard last line of every task's verify for quick task 261108-kji (D-04).
#   bash 261108-kji-post.sh web|flutter|none <taskid> [watch-baseline-name]
# web      runs the website gate into baseline/gate-<taskid>.txt; fails unless it holds `RESULT: all website gates
#          passed` and no NOT RUN line.
# flutter  does the same with the Flutter gate (`RESULT: flutter gates passed`), then `owner-check --flutter-clean`
#          (run it after the app commit: the Flutter tree must be clean again).
# none     no gate.
# Every mode ends with `owner-check` (index empty, owner untracked files intact, owner hunks intact, owner-line text
# present). If a watch baseline name is given, `watch.sh check <name>` runs as well. One line per check; the first
# failure stops the script with a non-zero exit.
# KJI_GATE_WEB / KJI_GATE_FLUTTER override the gate script (used only to test this script).
set -uo pipefail

mode="${1:-}"
task="${2:-}"
watch="${3:-}"
case "$mode" in web | flutter | none) ;; *)
  echo "usage: $0 web|flutter|none <taskid> [watch-baseline-name]" >&2
  exit 2
  ;;
esac
case "$task" in t[0-9]*) ;; *)
  echo "usage: $0 web|flutter|none <taskid> [watch-baseline-name]   (taskid is t<integer>)" >&2
  exit 2
  ;;
esac
[[ "$task" =~ ^t[0-9]+$ ]] || {
  echo "taskid must be t<integer>" >&2
  exit 2
}

ROOT="$(git rev-parse --show-toplevel)" || exit 2
cd "$ROOT" || exit 2
T=".planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de"
H="$T/261108-kji-stage-mine.py"
G_WEB="${KJI_GATE_WEB:-$T/261108-kji-verify-website.sh}"
G_FLUTTER="${KJI_GATE_FLUTTER:-$T/261108-kji-verify-flutter.sh}"
WATCH="$T/261108-kji-watch.sh"
OUT="$T/baseline/gate-$task.txt"

fail() {
  echo "post[$mode $task] FAIL: $1" >&2
  exit 1
}

run_gate() {
  local script="$1" success="$2" label="$3"
  [ -f "$script" ] || fail "$label gate script is missing: $script"
  mkdir -p "$T/baseline"
  bash "$script" >"$OUT" 2>&1
  local rc=$?
  if grep -q 'NOT RUN' "$OUT"; then
    grep 'NOT RUN' "$OUT" | head -3 >&2
    fail "$label gate printed NOT RUN (see $OUT); a step that did not run is not a pass"
  fi
  [ "$rc" -eq 0 ] || fail "$label gate exited $rc (see $OUT)"
  # the gate appends a note after the success text (as the Flutter gate does), so the line is matched by its start
  grep -qF "$success" "$OUT" && [ "$(grep -F "$success" "$OUT" | tail -1 | cut -c1-${#success})" = "$success" ] || fail "$label gate did not print the success line '$success' (see $OUT)"
  echo "post[$mode $task] $label gate: ok ($success; no NOT RUN; log $OUT)"
}

case "$mode" in
  web) run_gate "$G_WEB" "RESULT: all website gates passed" "website" ;;
  flutter)
    # the success line may carry a trailing summary in parentheses
    [ -f "$G_FLUTTER" ] || fail "Flutter gate script is missing: $G_FLUTTER"
    mkdir -p "$T/baseline"
    bash "$G_FLUTTER" >"$OUT" 2>&1
    rc=$?
    if grep -q 'NOT RUN' "$OUT"; then
      grep 'NOT RUN' "$OUT" | head -3 >&2
      fail "Flutter gate printed NOT RUN (see $OUT); a step that did not run is not a pass"
    fi
    [ "$rc" -eq 0 ] || fail "Flutter gate exited $rc (see $OUT)"
    grep -q '^RESULT: flutter gates passed' "$OUT" || fail "Flutter gate did not print 'RESULT: flutter gates passed' (see $OUT)"
    echo "post[$mode $task] Flutter gate: ok (RESULT: flutter gates passed; no NOT RUN; log $OUT)"
    python3 "$H" owner-check --flutter-clean >/dev/null 2>"$OUT.owner" || {
      cat "$OUT.owner" >&2
      fail "owner-check --flutter-clean failed (the Flutter tree must be clean after the app commit)"
    }
    rm -f "$OUT.owner"
    echo "post[$mode $task] Flutter tree clean after the app commit: ok"
    ;;
  none) ;;
esac

if ! python3 "$H" owner-check 2>"$T/baseline/.owner-check-err.txt" >"$T/baseline/.owner-check-out.txt"; then
  cat "$T/baseline/.owner-check-err.txt" >&2
  fail "owner-check failed"
fi
echo "post[$mode $task] $(cat "$T/baseline/.owner-check-out.txt")"
rm -f "$T/baseline/.owner-check-err.txt" "$T/baseline/.owner-check-out.txt"

if [ -n "$watch" ]; then
  bash "$WATCH" check "$watch" || fail "watch check '$watch' failed"
  echo "post[$mode $task] watch '$watch': ok"
fi
echo "post[$mode $task] all checks passed"
