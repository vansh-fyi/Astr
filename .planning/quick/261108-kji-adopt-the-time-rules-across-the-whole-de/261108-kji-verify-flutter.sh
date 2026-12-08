#!/usr/bin/env bash
# Flutter gate for quick task 261108-kji (D-04). Run from anywhere inside the checkout:
#   bash .../261108-kji-verify-flutter.sh                    compare with the baseline
#   bash .../261108-kji-verify-flutter.sh --record-baseline  write the baseline files (untouched tree only)
#
# Runs `flutter analyze lib test website/content/flutter` (the scope is never changed; whole-repo analyze has known
# errors in website/content/source/** and archive/**, out of scope) and `flutter test --reporter json` over the whole
# suite. Analyzer findings are normalised to severity, message, path and rule (no line or column, an edit moves lines)
# and compared as a multiset with the baseline. Tests are compared by suite path and name. The script writes no file
# inside the repository: scratch output goes to a temporary folder, and the entries of build/ and .dart_tool/ that this
# run created are removed at the end (never one that existed before).
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"
T=".planning/quick/261108-kji-adopt-the-time-rules-across-the-whole-de"
B="$ROOT/$T/baseline"
RECORD=0
[ "${1:-}" = "--record-baseline" ] && RECORD=1

# ---------------------------------------------------------------- disk guard
MIN_GIB="${KJI_MIN_FREE_GIB_FLUTTER:-2}"
FREE_KIB="$(df -Pk "$ROOT" | awk 'NR==2{print $4}')"
if [ "$FREE_KIB" -lt $(( MIN_GIB * 1024 * 1024 )) ]; then
  echo "NOT RUN: free disk space too low for the Flutter gate (floor ${MIN_GIB} GiB, free $(( FREE_KIB / 1024 )) MiB)"
  exit 1
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/astr-kji-flutter.XXXXXX")"

# ---------------------------------------------------------------- artifact bookkeeping
snap() { for d in build .dart_tool; do [ -d "$d" ] && (cd "$d" && ls -A | sed "s|^|$d/|"); done | LC_ALL=C sort || true; }
snap > "$WORK/entries-before.txt"
cleanup() {
  [ -d "$WORK" ] || return 0
  snap > "$WORK/entries-after.txt" || true
  LC_ALL=C comm -13 "$WORK/entries-before.txt" "$WORK/entries-after.txt" | while IFS= read -r e; do
    case "$e" in
      build/?*|.dart_tool/?*) rm -rf -- "$ROOT/$e"; echo "-- removed artifact this run created: $e" ;;
    esac
  done
  rm -rf "$WORK"
}
trap cleanup EXIT

# ---------------------------------------------------------------- analyzer
echo "== 1/2 flutter analyze lib test website/content/flutter"
set +e
flutter analyze lib test website/content/flutter > "$WORK/analyze.txt" 2>&1
ANALYZE_RC=$?
set -e
if ! grep -Eq 'No issues found!|[0-9]+ issues? found' "$WORK/analyze.txt"; then
  echo "NOT RUN: the analyzer did not report a result (exit $ANALYZE_RC)"; tail -20 "$WORK/analyze.txt"; exit 1
fi
python3 - "$WORK/analyze.txt" "$WORK/analyze-norm.txt" <<'PY'
import re, sys
src, dst = sys.argv[1:3]
out = []
for line in open(src, encoding="utf8"):
    line = line.rstrip("\n")
    m = re.match(r"^\s*(error|warning|info|hint) • (.*) • (\S+?):\d+:\d+ • (\S+)\s*$", line)
    if m:
        sev, msg, path, rule = m.groups()
        out.append(f"{sev} | {msg} | {path} | {rule}")
out.sort()
open(dst, "w", encoding="utf8").write("".join(l + "\n" for l in out))
PY
ANALYZE_N="$(wc -l < "$WORK/analyze-norm.txt" | tr -d ' ')"
echo "analyzer findings: $ANALYZE_N"

# ---------------------------------------------------------------- tests
echo "== 2/2 flutter test (whole suite, json reporter)"
set +e
flutter test --reporter json > "$WORK/test.jsonl" 2> "$WORK/test.err"
TEST_RC=$?
set -e
TEST_PY_RC=0
python3 - "$WORK/test.jsonl" "$WORK/failing.txt" "$WORK/test-summary.json" "$TEST_RC" <<'PY' || TEST_PY_RC=$?
import json, sys, os
src, failing_out, summary_out, rc = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
suites, tests, results = {}, {}, {}
done_ok = None
total = passed = skipped = 0
for line in open(src, encoding="utf8", errors="replace"):
    line = line.strip()
    if not line.startswith("{"):
        continue
    try:
        e = json.loads(line)
    except Exception:
        continue
    t = e.get("type")
    if t == "suite":
        suites[e["suite"]["id"]] = e["suite"].get("path", "")
    elif t == "testStart":
        tt = e["test"]
        tests[tt["id"]] = (suites.get(tt.get("suiteID"), ""), tt.get("name", ""))
    elif t == "testDone":
        results[e["testID"]] = e
    elif t == "done":
        done_ok = e.get("success")
root = os.getcwd() + "/"
failing = []
for tid, e in results.items():
    suite, name = tests.get(tid, ("", f"<unknown {tid}>"))
    suite = suite.replace(root, "")
    if e.get("skipped"):
        skipped += 1
        continue
    if not e.get("hidden"):
        total += 1
    if e.get("result") == "success":
        if not e.get("hidden"):
            passed += 1
        continue
    # hidden non-success results (loading failures, setUpAll) are failures too: a compile error hides there
    failing.append(f"{suite} :: {name}")
failing.sort()
open(failing_out, "w", encoding="utf8").write("".join(l + "\n" for l in failing))
json.dump({"exit_code": rc, "done_success": done_ok, "tests": total, "passed": passed, "skipped": skipped,
           "failing": len(failing)}, open(summary_out, "w"), indent=2)
if done_ok is None:
    print("NOT RUN: the test reporter did not finish (no done event)"); sys.exit(3)
PY
if [ "$TEST_PY_RC" -ne 0 ]; then tail -20 "$WORK/test.err"; exit 1; fi
FAIL_N="$(wc -l < "$WORK/failing.txt" | tr -d ' ')"
echo "tests: $(python3 -c "import json;d=json.load(open('$WORK/test-summary.json'));print(d['tests'],'run,',d['passed'],'passed,',d['skipped'],'skipped')"), failing: $FAIL_N (exit $TEST_RC)"

# ---------------------------------------------------------------- record or compare
if [ "$RECORD" -eq 1 ]; then
  mkdir -p "$B"
  cp "$WORK/analyze-norm.txt" "$B/flutter-analyze-before.txt"
  cp "$WORK/failing.txt" "$B/flutter-test-failing-before.txt"
  python3 - "$WORK/test-summary.json" "$B/flutter-test-before.json" "$ANALYZE_N" <<'PY'
import json, sys, subprocess
d = json.load(open(sys.argv[1]))
d["analyzer_findings"] = int(sys.argv[3])
d["flutter"] = subprocess.run(["flutter", "--version"], capture_output=True, text=True).stdout.splitlines()[0]
json.dump(d, open(sys.argv[2], "w"), indent=2)
PY
  echo "baseline recorded: $ANALYZE_N analyzer findings, $FAIL_N failing tests"
  exit 0
fi

for f in flutter-analyze-before.txt flutter-test-failing-before.txt; do
  [ -f "$B/$f" ] || { echo "NOT RUN: baseline file missing: $B/$f"; exit 1; }
done
NEW_FINDINGS="$(python3 - "$B/flutter-analyze-before.txt" "$WORK/analyze-norm.txt" <<'PY'
import sys
from collections import Counter
base = Counter(l.rstrip("\n") for l in open(sys.argv[1], encoding="utf8"))
now = Counter(l.rstrip("\n") for l in open(sys.argv[2], encoding="utf8"))
for k, v in (now - base).items():
    print(f"{k}  (x{v} new)")
PY
)"
NEW_FAILING="$(LC_ALL=C comm -13 <(LC_ALL=C sort "$B/flutter-test-failing-before.txt") "$WORK/failing.txt")"
FAILED=0
if [ -n "$NEW_FINDINGS" ]; then echo "NEW analyzer findings:"; echo "$NEW_FINDINGS"; FAILED=1; fi
if [ -n "$NEW_FAILING" ]; then echo "NEW failing tests:"; echo "$NEW_FAILING"; FAILED=1; fi
if [ "$TEST_RC" -ne 0 ] && [ "$FAIL_N" -eq 0 ]; then echo "flutter test exited $TEST_RC with no failing test parsed"; FAILED=1; fi
# Artifact cleanup runs before the verdict so the verdict is the last line.
if [ "$FAILED" -ne 0 ]; then cleanup; echo "RESULT: flutter gates FAILED"; exit 1; fi
cleanup
echo "RESULT: flutter gates passed ($ANALYZE_N analyzer findings and $FAIL_N failing tests, all in the baseline)"
