---
phase: 12-catalogue-source-feasibility-and-repository-contracts
plan: "06"
subsystem: testing
tags: [catalogue, capacity, r2-budget, integration_test, device-measurement, python]

requires:
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: "12-02 shared limits (recents_cap 40) and 12-03 prototype SQLite core (aliases table) that the probe measures"
provides:
  - "scripts/catalogue_capacity_check.py: results validator (--measurements, --allow-missing), embedded fixtures (--check), budget arithmetic (--budget)"
  - "docs/data/catalogue-budget-model.json: 5 GB ceiling, retained zone releases, R2 allowance and prices, assumed client read model, recents cap"
  - "integration_test/catalogue_capacity_probe_test.dart plus test_driver/integration_test.dart: owner-run on-device probe printing one ASTR_CAPACITY_RESULT line"
affects: [12-09 owner runbook, 12-11 owner device runs, 12-13 spec pages, 12-14 mirror, 12-15 handoff]

actuals:
  tokens: 8000
  tasks: 3
  commits: 3
plan_head_before: 8045dff1f79a49803cfb03af71b27f310f7d0c80
plan_head_after: 7ce3b9a45ed297cd6d41b49117b14a94e1fcd906

tech-stack:
  added: ["integration_test (Flutter SDK package, dev dependency)"]
  patterns: ["validator rejects by construction (strict JSON true, build mode allow-list), embedded in-memory positive and negative fixtures", "assumed inputs carry an assumed flag and every exposure line is suffixed as an assumed model"]

key-files:
  created:
    - scripts/catalogue_capacity_check.py
    - docs/data/catalogue-budget-model.json
    - integration_test/catalogue_capacity_probe_test.dart
    - test_driver/integration_test.dart
  modified:
    - pubspec.yaml

key-decisions:
  - "Validator accepts only physical iOS or Android runs in profile or release mode; low-end class is measured only when a low-end-reference run exists, otherwise not-measured; no device file is created by an agent"
  - "Cost is expressed as design-bounded exposure with a documented kill switch; alerts and the kill switch are never described as a cap or a guarantee"
  - "Probe has no URL; ASTR_CORE_URL (https), ASTR_CORE_SHA256 and ASTR_DEVICE_DECLARED are owner-supplied dart-defines"

requirements-completed: ["CAT-01"]

coverage:
  - id: D1
    description: "Results validator rejects emulator, debug, string-true flag, wrong recents cap, negative timing and unproven low-end claims"
    requirement: "CAT-01"
    verification:
      - kind: unit
        ref: "python3 scripts/catalogue_capacity_check.py --check"
        status: pass
    human_judgment: false
  - id: D2
    description: "Budget model arithmetic (6501141512 published bytes, 3498858488 headroom, 5555 installs on free reads, 28.80 USD at 50000 installs) with assumed inputs flagged"
    requirement: "CAT-01"
    verification:
      - kind: unit
        ref: "python3 scripts/catalogue_capacity_check.py --budget docs/data/catalogue-budget-model.json"
        status: pass
    human_judgment: false
  - id: D3
    description: "On-device probe compiles, analyses cleanly and refuses debug and non-physical runs; no device run was performed"
    requirement: "CAT-01"
    verification:
      - kind: other
        ref: "flutter analyze integration_test test_driver"
        status: pass
    human_judgment: true
    rationale: "The probe's behaviour (download, timing, RSS) can only be proven on a physical phone run by the owner (owner step O3); the agent ran no device measurement"

duration: 25min
completed: 2026-12-07
status: complete
---

# Phase 12 Plan 06: Capacity Validator, Budget Model and On-Device Probe Summary

**Device-results validator that refuses emulator, debug and wrong-cap figures, a scripted 5 GB / retained-release / read-exposure budget with every assumption flagged, and an owner-run integration_test probe with no built-in URL.**

## Performance

- **Duration:** about 25 min
- **Completed:** 2026-12-07
- **Tasks:** 3 (1 tracer, 2 auto)
- **Files:** 4 created, 1 modified (pubspec.yaml); pubspec.lock changed locally but is gitignored

## Accomplishments

- Validator (standard library only, no network import) with `--check`, `--measurements FILE [--allow-missing]` and `--budget FILE`. A missing results file with `--allow-missing` prints state `not-measured`; the file `docs/data/catalogue-device-measurements.json` does not exist. No emulator, simulator, desktop or debug figure can pass.
- Budget: ceiling 5,000,000,000 plus two retained zone releases of 750,570,756 gives total_published_bytes=6501141512, headroom_bytes=3498858488 against 10 GB; reads_per_install_month=1800 (assumed), installs_covered_by_free_reads=5555, overage_usd=28.80 at 50,000 installs. Output says "design-bounded exposure with a documented kill switch" and states alerts are not a spending cap.
- Probe: downloads the core from an owner-supplied https define, verifies SHA-256, opens read-only, times 200 exact and 200 prefix queries cold and warm, records peak RSS, prints one `ASTR_CAPACITY_RESULT ` JSON line and writes the same JSON to the documents directory. recents_cap_assumed is 40; per-object bytes stay null (not measured).

## Task Commits

1. **Task 1: Tracer, validator rejects non-device results** - `b0af763` (feat)
2. **Task 2: Budget model and read exposure bound** - `a563527` (feat)
3. **Task 3: On-device probe and integration_test dev dependency** - `7ce3b9a` (feat)

No plan-metadata commit: `commit_docs` is false, so nothing under `.planning/` was committed.

## Checks actually run

- `python3 scripts/catalogue_capacity_check.py --check` : pass ("ok   capacity validator (fixtures)").
- `python3 scripts/catalogue_capacity_check.py --measurements docs/data/catalogue-device-measurements.json --allow-missing` : state not-measured, exit 0; without the flag exit 1.
- `python3 scripts/catalogue_capacity_check.py --budget docs/data/catalogue-budget-model.json` : pass ("ok   budget model (assumed inputs flagged)").
- Scratch copy with recents.cap 20 : `FAIL recents.cap 20 differs from the shared limit 40`, exit 1. Scratch copy with client_read_model assumed false : FAIL, exit 1. (Scratch files were kept outside the repo.)
- `flutter analyze integration_test test_driver` : "No issues found!"
- `flutter test --no-pub test/core/engine/database` : "All tests passed!" (58 tests; desktop tests, not phone figures).
- `git diff --check` on the committed files: clean. `cloudflare/` and `data/zones/` unmodified. Network-import grep on the script prints 0; probe has no http/dio import and no `http://` or `https://` string.
- No device run was performed by the agent; no figure from this plan is a phone measurement.

## The six rejection messages (Task 1 acceptance)

1. emulator: `runs[0].device.is_physical_device must be the JSON boolean true (emulator and simulator runs are rejected), got False`
2. debug: `runs[0].build_mode must be one of ['profile', 'release'] (debug timings are rejected), got 'debug'`
3. string "true": `runs[0].device.is_physical_device must be the JSON boolean true (...), got 'true'`
4. cap 20: `runs[0].recents_cap_assumed must equal the shared recents limit 40, got 20`
5. negative timing: `runs[0].queries.exact_cold_ms.p50 must be greater than or equal to 0, got -1`
6. low-end claim: `low_end_class is 'measured' but no run has device.class 'low-end-reference'`

## Supported profile invocation (for the plan 12-09 runbook)

Outcome: `flutter drive` accepts `--profile` and `--release`; `flutter test` has no build-mode flag, so `flutter drive` is the only supported form. Confirmed from `flutter drive --help` (--profile, --release, --dart-define, --dart-define-from-file, --driver, -d), not by a device run:

```
flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/catalogue_capacity_probe_test.dart --profile -d <device> \
  --dart-define=ASTR_CORE_URL=<https url> --dart-define=ASTR_CORE_SHA256=<hex> \
  --dart-define=ASTR_DEVICE_DECLARED='<json>'
```

`ASTR_DEVICE_DECLARED` is a JSON object with soc, ram_mb, storage_type, free_bytes, class, network {kind, note}, thermal_battery; shell quoting is awkward, so the runbook may prefer `--dart-define-from-file`. The harness fails on any missing declared field instead of guessing. The printed document holds one run; the owner merges runs into `docs/data/catalogue-device-measurements.json` and validates it.

`integration_test` resolved from the Flutter SDK (`pubspec.lock`: `integration_test: dependency: "direct dev", source: sdk`). `flutter pub get` also reported "Changed 6 dependencies" in the gitignored lock; pubspec.yaml diff is only the one entry.

## Decisions Made

- Cold timing is "first pass after open" (exact then prefix) and the OS cache is not dropped; timings include the sqflite plugin channel. This is stated in a `timing_note` field of each run.
- `docs/catalogue-owner-gates.md` is named by the budget model's kill switch but does not exist yet; it is a plan 12-09 deliverable and the script does not check for it.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Lint findings in the probe**
- **Found during:** Task 3
- **Issue:** `flutter analyze` reported depend_on_referenced_packages (path), do_not_use_environment (the three defines) and prefer_const_declarations.
- **Fix:** removed the `path` import (string concatenation with Platform.pathSeparator), added a file-level ignore for do_not_use_environment with the reason (owner-supplied compile-time defines are the design), made build mode a const.
- **Files modified:** integration_test/catalogue_capacity_probe_test.dart
- **Verification:** "No issues found!"
- **Committed in:** `7ce3b9a`

**Total deviations:** 1 auto-fixed (Rule 3). **Impact:** none on scope.

## Known Stubs

None. Budget fields `planned_core_bytes`, `planned_index_bytes` and `recents.per_object_bytes` are null by design (not measured) and are the figures the owner runs fill in.

## Threat Flags

None beyond the plan's threat model (T-12-16, T-12-17, T-12-18 mitigated as listed; T-12-SC accepted, SDK package only).

## Issues Encountered

None.

## Next Phase Readiness

Plans 12-09 (owner runbook, bucket gate flag on the same script) and 12-11 (owner device runs O3) can build on this. The 50 MB core stays a proposal until validated owner results exist.

## Self-Check: PASSED

Files found: scripts/catalogue_capacity_check.py, docs/data/catalogue-budget-model.json, integration_test/catalogue_capacity_probe_test.dart, test_driver/integration_test.dart. Commits b0af763, a563527, 7ce3b9a are ancestors of HEAD; commit count measured 3 from plan_head_before.
