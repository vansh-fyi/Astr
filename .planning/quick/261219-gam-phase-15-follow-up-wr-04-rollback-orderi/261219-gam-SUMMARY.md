---
phase: quick-261219-gam
plan: 01
subsystem: catalogue-artifacts
tags: [catalogue, installer, rollback, flutter, website, WR-04, WR-08]
requires: [15-REVIEW-FIX]
provides:
  - CatalogueInstallReason.rollbackNotOlder
  - CatalogueRollbackResult.droppedCandidateId
  - exhaustive per-reason catalogueNote (Dart and TSX)
affects: [lib/features/catalog, website/content/flutter, docs]
key-files:
  modified:
    - lib/features/catalog/data/artifacts/catalogue_installer.dart
    - website/content/source/lib/features/catalog/data/artifacts/catalogue_installer.dart
    - scripts/catalogue_release.py
    - scripts/test_catalogue_release.py
    - test/features/catalog/data/artifacts/catalogue_release_test.dart
    - docs/catalogue-pack-format.md
    - docs/runtime-contracts.md
    - website/content/flutter/catalogue_status_example.dart
    - test/features/catalog/presentation/catalogue_status_example_test.dart
    - website/src/components/app/catalogue-status-example.tsx (UNCOMMITTED)
    - website/content/catalogue-paths.mdx (UNCOMMITTED)
requirements: [WR-04, WR-08]
status: complete
commits: 2
plan_head_before: e26492e8769994d3e46f18abfefa32d008504fea
plan_head_after: b2b880b593e0840b0d2fb376a8c0f3389d7f1441
actuals:
  tokens: 13000
  tasks: 3
  commits: 2
---

# Phase quick-261219-gam Plan 01: WR-04 rollback ordering and WR-08 install-refusal notes Summary

Rollback now orders releases by manifest `created_at`, reports a candidate it drops, and every install refusal has its own explicit note in the Flutter example and its web mirror.

## Commits

- `c548538` fix(15): WR-04 report the candidate a rollback drops and refuse a newer release (7 files: installer, synced copy, Python CLI and test, Dart release test, two docs)
- `b2b880b` fix(15): WR-08 give every install refusal its own update note (2 files: Dart example, example test)

## WR-04

- Mode 1 (switch back) returns the waiting candidate's id in the new `CatalogueRollbackResult.droppedCandidateId` (null when none). The drop is deliberate: keeping it would let the next read re-activate the release rolled away from.
- Mode 2 (staged) reads the source manifest and the active release's manifest before any write or download. A source whose `created_at` is strictly later throws `CatalogueInstallReason.rollbackNotOlder` and changes nothing. Equal and older are accepted.
- A guard after `_install` discards the staged release (candidate cleared, pruned) and throws the same reason if the source moved to a newer release between its two reads.
- The ordering check is skipped when there is no active release or its manifest cannot be read, so a damaged release can always be rolled away from.
- `build-fixture` gained `--created-at` (default unchanged, malformed values still refused by the existing manifest validation), with two Python tests.
- Docs: `docs/catalogue-pack-format.md` (Roll back bullet, `created_at` row) and `docs/runtime-contracts.md` (cache table row, lifecycle paragraph) state the ordering rule and the dropped-candidate report. No other sentence in those files or `docs/catalogue-spec.md` was contradicted.

## WR-08

- `catalogueNote` in `website/content/flutter/catalogue_status_example.dart` is an exhaustive switch expression with one explicit arm per `CatalogueInstallReason` and no `_ =>` arm. The two version-reason check still runs first.
- The TSX example has an exported `UpdateFailure` union (every reason name plus `clientIncompatible` and `unsupportedSchema`) and an exhaustive `updateFailureNote` switch with no default. Three playground cases were added between "Low space" and "Missing coverage": Not saved, Space unknown, Already installed.
- The mdx Outcome table has three new rows in playground order and one sentence under the table about the remaining refusals.
- `test/features/catalog/presentation/catalogue_status_example_test.dart` has a table-driven test over every reason (exact semantics label and Retry presence), a key-set equality check against `CatalogueInstallReason.values`, and cases for a malformed and the two version manifest reasons. The red state was observed once (11 failures against the old mapping) before the Dart switch was changed.

## Decisions at executor discretion

- Wording of reasons outside the owner's list follows the plan's table verbatim; the middle-dot release phrase is kept after the owner's two whole sentences (`... stays available. · Showing release X`).
- `droppedCandidateId` is also set by the staged mode when a different waiting candidate was replaced.
- Ordering check runs before any download, plus the post-staging guard (as planned).
- Two extra WR-04 tests beyond the seven planned: "mode 2 accepts a release created at the same time" and "mode 2 reports a different candidate it replaces" (nine tests in the group).
- Test 2 asserts the pointer text, release names, staging names and the active and candidate ids rather than calling `status()`, because a status read confirms a waiting candidate and would change the pointer.
- Tests 1 and 6 install the base release first (the plan text implied a previous release without saying so).

## Smooth roll-in tests

The "newer release replaces an unconfirmed candidate" and "a rolled-away release can be installed again" tests passed against the unchanged installer logic. No genuine break was found; nothing was fixed for them.

## Verification (real results)

- `python3 -m unittest discover -s scripts -p 'test_catalogue*.py'`: 178 tests, OK (1 skipped, pre-existing).
- `flutter test --no-pub test/features/catalog`: all 546 tests passed (includes the WR-04 group, the "5 rollback" test and the real killed-process group).
- `node website/scripts/sync-source.mjs --check`: 121 source copies match.
- From `website/`: `npx tsc --noEmit` pass, `npm run lint` pass, `npm run check` pass (exit 0), `npm run build` pass, `npm run build:turbo` pass (no `next dev` process was running).
- `npm run check -- --http prod`: NOT RUN (no production server was available).
- `flutter analyze --no-pub` on the changed Dart files: the Dart example and its test are clean; the installer and release test report 25 info-level lints, none in the lines this task added (checked by line number).
- Plan Task 2 automated verify (no wildcard arm, TSX leads present, owner markers present): all satisfied.

## Deviations from Plan

None beyond the extra tests and the test 2 assertion choice noted above.

## Files that REMAIN UNCOMMITTED

`website/content/catalogue-paths.mdx` and `website/src/components/app/catalogue-status-example.tsx` REMAIN UNCOMMITTED. They carry the owner's earlier edits (focus restore after Retry, wrapping choice group, "Retained detail" label, "Retained or evicted detail" row, keyboard-focus sentence) plus this task's additions (the `UpdateFailure` union and `updateFailureNote`, three playground cases, three table rows, one sentence). They were edited in place, never staged, reverted, checked out or stashed (`git stash list` is empty, nothing is staged). The owner must review and commit them together. The committed Dart example and tests do not depend on them.

## Self-Check: PASSED

Both commits exist and carry the Co-Authored-By trailer; neither contains an owner-dirty file; nothing under `cloudflare/` was touched; no production endpoint was called; no `.planning` file was committed.
