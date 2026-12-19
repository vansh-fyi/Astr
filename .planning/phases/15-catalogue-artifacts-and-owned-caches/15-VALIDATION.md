---
phase: "15"
slug: catalogue-artifacts-and-owned-caches
status: validated
nyquist_compliant: true
wave_0_complete: true
created: "2026-12-18"
---

# Phase 15 — Validation strategy

## Test infrastructure

| Property | Value |
| --- | --- |
| Framework | Python unittest, Flutter test, Dart subprocess crash harness, existing website checks |
| Configuration | Existing Dart and website configuration. Tests use local fixtures and temporary directories. |
| Quick run | Run the task's targeted automated command after it adds its tests. |
| Full run | Run the catalogue Python release suite and `flutter test --no-pub test/features/catalog test/app test/core/engine/database`. Run the full applicable website checks for website changes. |
| Timing | Measure during execution. Keep long real-input builds and the browser suite separate from the focused tests. |

## Sampling rate

Run each task's automated checks before completion, the affected suites after each wave, and the applicable phase-wide checks before verify-work. Capture per-command exit status, scope and unavailable inputs.

## Per-task verification map

| Task ID | Plan | Wave | Requirement | Threat Ref | Secure Behavior | Test Type | Automated Command | Failing direction | File Exists | Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 15-01-01 | 01 | 1 | CAT-05 | T-15-01 | Build a local release, install it and read it via the app composition | automated | `python3 -m unittest scripts/test_catalogue_release.py && flutter test --no-pub test/features/catalog/data/artifacts` | Python or Flutter exits non-zero, Python reports no tests, or the run cannot complete the build→install→canonical read of the fixture. | Existing tools, task adds any new fixtures | Covered by the task suite and the phase regression runs. [Evidence](15-01-SUMMARY.md#verification) |
| 15-01-02 | 01 | 1 | CAT-05 | T-15-02 | Pin Python and Dart manifest and identity agreement | automated | `python3 -m unittest scripts/test_catalogue_release.py && flutter test --no-pub test/features/catalog/data/artifacts && python3 scripts/catalogue_identity_check.py --check` | Python, Flutter or the identity checker exits non-zero, Python reports no tests, or a shared valid/invalid vector returns the wrong result. | Existing tools, task adds any new fixtures | Covered by the task suite and the phase regression runs. [Evidence](15-01-SUMMARY.md#verification) |
| 15-02-01 | 02 | 1 | CAT-06 | T-15-03 | Record and restore one real route visit | automated | `flutter test --no-pub test/features/catalog/data/owned_cache && flutter test --no-pub test/features/catalog/presentation/screens/object_detail_screen_test.dart && node website/scripts/sync-source.mjs --check` | A Flutter suite exits non-zero, runs no tests, or the source-copy check reports a missing or differing screen mirror. | Existing tools, task adds any new fixtures | Covered by the task suite and the phase regression runs. [Evidence](15-02-SUMMARY.md#verification) |
| 15-02-02 | 02 | 1 | CAT-06 | T-15-04 | Enforce distinct ordering, redirect handling and durable ownership | automated | `flutter test --no-pub test/features/catalog/data/owned_cache && python3 scripts/catalogue_identity_check.py --check` | Flutter or the identity checker exits non-zero, Flutter runs no tests, or its summary reports a failing distinct-order or redirect case. | Existing tools, task adds any new fixtures | Covered by the task suite and the phase regression runs. [Evidence](15-02-SUMMARY.md#verification) |
| 15-03-01 | 03 | 2 | CAT-05 | T-15-05 | Resume a reconciled release after a failed stage | automated | `python3 -m unittest scripts/test_catalogue_release.py` | The named Python suite exits non-zero, reports no tests, or reports failing checkpoint reuse or resumed-output parity. | Existing tools, task adds any new fixtures | Covered by the task suite and the phase regression runs. [Evidence](15-03-SUMMARY.md#verification) |
| 15-03-02 | 03 | 2 | CAT-05 | T-15-06 | Ingest eligible fixed-sky sources and reject coverage drift | automated | `python3 -m unittest scripts/test_catalogue_release.py` | The named Python suite exits non-zero, reports no tests, or reports failing reconciliation against the declared rows or membership. | Existing tools, task adds any new fixtures | Covered by the task suite and the phase regression runs. [Evidence](15-03-SUMMARY.md#verification) |
| 15-04-01 | 04 | 3 | CAT-05 | T-15-07 | Rehearse permission-checked fake publication and rollback | automated | `python3 -m unittest scripts/test_catalogue_release.py` | The named Python suite exits non-zero, reports no tests, or reports a failing A→B→A, interrupted C or rights denial case. | Existing tools, task adds any new fixtures | Covered by the task suite and the phase regression runs. [Evidence](15-04-SUMMARY.md#verification) |
| 15-04-02 | 04 | 3 | CAT-05 | T-15-08 | Measure local scratch samples without making distributable outputs | automated | `python3 -m unittest scripts/test_catalogue_release.py && git check-ignore .catalogue-scratch/fixture/manifest.json` | The named Python suite exits non-zero or reports no tests, or git check-ignore does not confirm the dry-run path is ignored. | Existing tools, task adds any new fixtures | Covered by the task suite and the phase regression runs. [Evidence](15-04-SUMMARY.md#verification) |
| 15-05-01 | 05 | 2 | CAT-05 | T-15-09 | Upgrade through a bounded candidate and reopen after interruption | automated | `flutter test --no-pub test/features/catalog/data/artifacts` | Flutter exits non-zero, reports no tests, or reports a failing low-disk, prior-until-confirmed or bounded pack lookup case. | Existing tools, task adds any new fixtures | Covered by the task suite and the phase regression runs. [Evidence](15-05-SUMMARY.md#verification) |
| 15-05-02 | 05 | 2 | CAT-05 | T-15-10 | Test real killed-process recovery and both rollback modes | automated | `flutter test --no-pub test/features/catalog/data/artifacts` | Flutter exits non-zero, reports no tests, or a subprocess misses a required crash seam or metadata preservation assertion. | Existing tools, task adds any new fixtures | Covered by the task suite and the phase regression runs. [Evidence](15-05-SUMMARY.md#verification) |
| 15-06-01 | 06 | 3 | CAT-06 | T-15-11 | Evict a real delayed write and reopen without payload resurrection | automated | `flutter test --no-pub test/features/catalog/data/owned_cache && flutter test --no-pub test/features/catalog/presentation/screens/object_detail_screen_test.dart && node website/scripts/sync-source.mjs --check` | A Flutter suite exits non-zero or runs no tests, the late write remains visible after reopen, or the source-copy check identifies a missing or changed copy. | Existing tools, task adds any new fixtures | Covered by the task suite and the phase regression runs. [Evidence](15-06-SUMMARY.md#verification) |
| 15-06-02 | 06 | 3 | CAT-06 | T-15-12 | Bound per-object storage and transient query cache | automated | `flutter test --no-pub test/features/catalog/data/owned_cache && flutter test --no-pub test/features/catalog/domain/identity && python3 scripts/catalogue_identity_check.py --check` | Flutter or the identity checker exits non-zero, Flutter runs no tests, or a byte, interval, item or TTL boundary assertion fails. | Existing tools, task adds any new fixtures | Covered by the task suite and the phase regression runs. [Evidence](15-06-SUMMARY.md#verification) |
| 15-07-01 | 07 | 4 | CAT-05, CAT-06 | T-15-13 | Show one real offline fallback state in both examples | automated | `node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod) && flutter test --no-pub test/features/catalog/presentation/catalogue_status_example_test.dart` | A widget, sync, type, lint, build, consistency or HTTP check exits non-zero, no widget test ran, or retained content/provenance is absent for the fixture. | Existing tools, task adds any new fixtures | Passed, including owner review of the offline tracer. [Evidence](15-07-SUMMARY.md#verification) |
| 15-07-02 | 07 | 4 | CAT-05, CAT-06 | T-15-14 | Demonstrate failure states and reproduce the phase gates | automated | `python3 -m unittest scripts/test_catalogue_release.py && flutter test --no-pub test/features/catalog test/app test/core/engine/database && flutter analyze lib/features/catalog test/features/catalog && python3 scripts/catalogue_matrix_check.py --check-mdx && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod) && npm --prefix website run check:catalogue && flutter test --no-pub test/features/catalog/presentation/catalogue_status_example_test.dart` | Any suite, analysis, check or build exits non-zero, a test runner reports zero executed tests, a catalogue widget displays incorrect state, or source-copy comparison reports drift. | Existing tools, task adds any new fixtures | Passed with the owner-approved analysis comparison. Broad analysis exited 1 and changed-file analysis passed. [Evidence](15-07-SUMMARY.md#verification) |

## Wave 0 requirements

Use existing runners. Each tracer task introduces its own executable verification and fixture. Record newly planned test files as pending in the map.

## Manual-only verifications

| Behavior | Requirement | Verification |
| --- | --- | --- |
| Real pinned source build and local scale evidence | CAT-05 | Run the documented commands against approved and locally staged inputs. Record exact input pins, counts and gates for unavailable samples. Observed fixture counts remain fixture evidence. |
| Website examples for offline, stale and recoverable states | CAT-05, CAT-06 | Inspect screenshots of affected documentation states and record the applicable checks. Apply any in-scope design corrections during verify-work. |

Physical-device capacity measurements and production publication are later qualification gates.

## Validation sign-off

- [x] Each task has an executable verification command and the related evidence.
- [x] Test targets are bounded and run without watch mode.
- [x] Source-dependent evidence records input availability and pins.
- [x] All 14 tasks have automated coverage and their execution evidence is linked above.

Owner approval of the offline tracer and the analysis baseline comparison is recorded in [plan 15-07](15-07-SUMMARY.md).

The full Flutter regression run recorded 2,778 passes and 12 skips. The Python regression run used `scripts/.venv/bin/python -m unittest discover -s scripts -p 'test_*.py'` and recorded 915 passes and one skip for unstaged pinned OpenNGC inputs. Logs are in `.planning/ui-reviews/phase-15/`. Source-dependent real builds and physical-device or production qualification stay under their separate gates.

## Validation Audit 2026-12-18

| Metric | Count |
|---|---|
| Gaps found | 0 |
| Resolved | 0 |
| Escalated | 0 |
