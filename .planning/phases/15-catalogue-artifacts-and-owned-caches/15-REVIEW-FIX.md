---
phase: 15-catalogue-artifacts-and-owned-caches
fixed_at: 2026-12-19T06:04:40Z
review_path: .planning/phases/15-catalogue-artifacts-and-owned-caches/15-REVIEW.md
iteration: 1
findings_in_scope: 9
fixed: 7
skipped: 2
status: partial
---

# Phase 15: Code Review Fix Report

**Fixed at:** 2026-12-19T06:04:40Z
**Source review:** .planning/phases/15-catalogue-artifacts-and-owned-caches/15-REVIEW.md
**Iteration:** 1

**Summary:**
- Findings in scope: 9 (CR-01, WR-01 to WR-08)
- Fixed: 7
- Skipped: 2

**Verification ran in the main checkout** (`workflow.use_worktrees` is false; no worktree was created).
Final state: `flutter test --no-pub test/features/catalog` passed (514 tests), and
`python3 -m unittest discover -s scripts -p 'test_catalogue*.py'` passed (176 tests, 1 skipped, as before).
`node website/scripts/sync-source.mjs --check` reports all 121 copies in sync. Each new regression test was
also run against the unfixed code where practical (WR-01, WR-05 and the WR-07 Python tests fail without
their fix). No Kotlin or Swift file was touched, so nothing needed the Android toolchain. No production
endpoint was called.

## Fixed Issues

### CR-01: Installing while `active.json` is unreadable deletes the previously installed release

**Files modified:** `lib/features/catalog/data/artifacts/catalogue_installer.dart`,
`website/content/source/lib/features/catalog/data/artifacts/catalogue_installer.dart` (synced copy),
`test/features/catalog/data/artifacts/catalogue_release_test.dart`, `docs/catalogue-pack-format.md`,
`docs/runtime-contracts.md`
**Commit:** e3ac3b7
**Status:** fixed: requires human verification (logic change in the install and recovery state machine)
**Applied fix:**
- `_install` no longer treats an unreadable pointer as "no pointer". After its own recovery pass it refuses
  with `CatalogueInstallReason.storageFailed` when the pointer is still unreadable and any of these holds:
  the read was an I/O error, the file is a well-formed pointer of a newer schema, or at least one release
  directory still verifies. Only when the pointer is damaged and no usable release exists does it proceed
  (nothing is lost then). In that branch a leftover directory under the same release id is removed so the id
  is not blocked forever (the "same release id can never be reinstalled" half of the finding).
- `recover()` gained a repair path. An unreadable pointer (not an I/O error, not a newer build's schema) is
  rebuilt from release directories whose manifest decodes, names the directory, has whole core files and
  opens through the validator. One or two verified releases are adopted: newest `created_at` active, the
  other previous. Three or more are left alone rather than guessed. A rebuilt pointer prunes nothing in the
  same pass, and `CatalogueRecoveryReport` has a new `repairedPointer` field (also in `toJson` and `isEmpty`).
- Regression tests (new group "an unreadable active pointer never costs an installed release (CR-01)"):
  damaged pointer rebuilt, then an upgrade staged beside the kept release; a newer-schema pointer is left
  byte-identical and the install refuses with `storageFailed`; three verified releases are not guessed at; a
  damaged pointer with no usable release does not block installing; the same release id reinstalls over
  damaged leftovers.
- `docs/catalogue-pack-format.md` and `docs/runtime-contracts.md` (recovery paragraph) now describe the
  repair and the refusal.

### WR-01: Block reads can throw a raw `FileSystemException`

**Files modified:** `lib/features/catalog/data/artifacts/catalogue_release_reader.dart`,
`test/features/catalog/data/artifacts/catalogue_release_test.dart`
**Commit:** 331aadf
**Applied fix:** `_rows`, `_checkFiles` and `_readCapped` convert `FileSystemException` into
`CatalogueReadException`, so a file removed after open is reported as unreadable and the seed still answers.
New test deletes the block files under a cached reader and checks Sirius falls back to the seed and a pack
object is `corrupt`, never absence.

### WR-02: `ObjectFamily.values.byName` throws `ArgumentError` inside `resolveAlias`

**Files modified:** `lib/features/catalog/data/artifacts/catalogue_release_reader.dart`
**Commit:** 611b4e6
**Applied fix:** the ambiguous-candidate branch uses `asNameMap()[identity.family]` and throws
`CatalogueReadException` for an unknown family, as the review suggested. No dedicated regression test: an
unknown family can only come from a hash-pinned release built with one, which the Python builder does not
emit, so the case could not be set up without a bespoke fixture.

### WR-03: Detail screen says "Not in the bundled catalogue" for a listed object whose pack is missing

**Files modified:** `lib/features/catalog/presentation/screens/object_detail_screen.dart`,
`website/content/source/lib/features/catalog/presentation/screens/object_detail_screen.dart` (synced copy),
`test/features/catalog/presentation/screens/object_detail_screen_test.dart`
**Commit:** bb6eed3
**Applied fix:** when a `missingCoverage` envelope carries a release in its provenance, the screen shows
"Detail not installed" with the envelope's message (the pack is named). A seed miss keeps the existing copy.
New widget test covers it. The title wording "Detail not installed" is mine, following the review's
suggestion; the owner may want different copy.

### WR-05: Pack install and removal throw raw `FileSystemException`

**Files modified:** `lib/features/catalog/data/artifacts/catalogue_installer.dart`,
`website/content/source/lib/features/catalog/data/artifacts/catalogue_installer.dart` (synced copy),
`test/features/catalog/data/artifacts/catalogue_release_test.dart`
**Commit:** 37f5521
**Applied fix:** the pack renames in `installPack` and `removePack` map `FileSystemException` to
`CatalogueInstallException(storageFailed)`. A directory already at the pack's destination (a damaged copy
that failed the pack check) is moved aside into staging trash before the new pack is renamed in. New test
covers the damaged-directory case and a refused rename (read-only `packs` directory, skipped on Windows).

### WR-06: `putFetched` has no "inputs still current" guard

**Files modified:** `lib/features/catalog/data/owned_cache/catalogue_owned_cache.dart`,
`test/features/catalog/data/owned_cache/catalogue_recents_test.dart`
**Commit:** 0d06bdf
**Status:** fixed: requires human verification (API addition; no caller passes it yet, see IN-01)
**Applied fix:** `putFetched` takes an optional `inputsCurrent` callback passed through `_put`, matching
`putCalculation`; false or throwing yields `RetainOutcome.inputsChanged`. I chose the callback rather than
comparing release strings for ordering, because no release ordering is defined. Because the parameter is
optional, existing callers are unchanged and nothing yet enforces it; Phase 18 consumers must pass it.

### WR-07: Python `verify_release` is weaker than the Dart reader; `_coverage_ok` type disagreement

**Files modified:** `scripts/catalogue_release.py`, `scripts/test_catalogue_release.py`
**Commit:** 00cd017
**Applied fix:** `verify_release` now checks each fence file as the Dart reader does (format, schema, kind,
contiguous offsets from 0, length bounds, `rows >= 1`, 64-character hashes, key order strict for detail and
non-decreasing for alias, blocks covering the blocks file, per-block row counts) and refuses with a new
reason `bad_fences`. `_coverage_ok` requires every listed `pack_id` to be a string and `objects` to be an
int count (no bool or float). Eight new tests; all fail on the unfixed script. The fixture release still
verifies and the Dart round-trip tests pass. The shared vectors file was not extended (see the note under
Skipped).

## Skipped Issues

### WR-04: Rollback drops a staged candidate silently and never checks the "older" release is older

**File:** `lib/features/catalog/data/artifacts/catalogue_installer.dart:716-720, 733-746`
**Reason:** skipped: needs a product decision, no change made.
- Preserving the candidate in mode 1 (`candidateRef: pointer.candidateRef`) would make the next read confirm
  that candidate (`_resolve` confirms any candidate), which silently undoes the rollback. Dropping it is
  arguably the intended behaviour; the question is whether to report it, which changes the
  `CatalogueRollbackResult` shape.
- Enforcing "older" in mode 2 needs a defined release ordering. `created_at` is the only candidate, and the
  fixture builder gives every fixture release the same default `created_at`, so a strict check would fail
  the existing rollback rehearsal tests. The owner needs to decide the ordering (and the typed reason) first.
**Original issue:** Mode 1 discards a staged candidate without reporting it; mode 2 installs whatever
release the source names and calls it a rollback, with no check that it is older than the active one.

### WR-08: Update-failure note maps every other install reason to "Update could not be verified" with a Retry

**File:** `website/content/flutter/catalogue_status_example.dart:52-59`, mirrored in
`website/src/components/app/catalogue-status-example.tsx:59-66`
**Reason:** skipped: needs a product decision and touches a file with the owner's uncommitted edits.
The fix is new user-facing copy and a decision about which reasons offer Retry (the "unavailable values"
rule and the website-first component pipeline make that the owner's call). The TSX mirror is one of the two
files with uncommitted working-tree edits that must not be modified, and changing only the Dart example
would leave the two out of step. Add the cases to both examples and the Flutter test together.
**Original issue:** Only `lowDisk` and `sourceFailed` have their own wording; `spaceUnknown`,
`storageFailed`, `releaseConflict`, `readersActive`, `stagingInvalid` and others fall to "could not be
verified" with Retry, which is wrong for several of them.

## Notes

- Info findings IN-01 to IN-07 are outside `fix_scope: critical_warning`. IN-07 also concerns the owner's
  uncommitted `catalogue-paths.mdx` and `catalogue-status-example.tsx`, which were not modified, staged,
  stashed or reverted. They are still the only modified tracked files outside `.planning/`.
- Pre-existing `dart analyze` info-level lints in the touched files were left alone; no new errors or
  warnings.

---

_Fixed: 2026-12-19T06:04:40Z_
_Fixer: Claude (gsd-code-fixer)_
_Iteration: 1_
