---
phase: 15-catalogue-artifacts-and-owned-caches
reviewed: 2026-12-19T00:00:00Z
depth: standard
files_reviewed: 47
files_reviewed_list:
  - .gitignore
  - android/app/src/main/kotlin/com/astr/app/MainActivity.kt
  - docs/catalogue-build-reproduction.md
  - docs/catalogue-pack-format.md
  - docs/catalogue-spec.md
  - docs/data/catalogue-release-vectors.json
  - docs/runtime-contracts.md
  - docs/session-handoff.md
  - ios/Runner/AppDelegate.swift
  - lib/features/catalog/data/artifacts/catalogue_disk_space.dart
  - lib/features/catalog/data/artifacts/catalogue_installer.dart
  - lib/features/catalog/data/artifacts/catalogue_manifest.dart
  - lib/features/catalog/data/artifacts/catalogue_release_reader.dart
  - lib/features/catalog/data/owned_cache/catalogue_owned_cache.dart
  - lib/features/catalog/data/owned_cache/catalogue_recents_store.dart
  - lib/features/catalog/domain/identity/catalogue_limits.dart
  - lib/features/catalog/presentation/providers/catalog_lookup_provider.dart
  - lib/features/catalog/presentation/providers/catalog_repository_provider.dart
  - lib/features/catalog/presentation/providers/catalogue_artifacts_provider.dart
  - lib/features/catalog/presentation/providers/catalogue_recents_provider.dart
  - lib/features/catalog/presentation/providers/object_detail_notifier.dart
  - lib/features/catalog/presentation/providers/rise_set_provider.dart
  - lib/features/catalog/presentation/providers/visibility_graph_notifier.dart
  - lib/features/catalog/presentation/screens/object_detail_screen.dart
  - lib/features/catalog/presentation/widgets/celestial_trivia_card.dart
  - lib/hive/hive.dart
  - scripts/catalogue_release.py
  - scripts/catalogue_release_pipeline.py
  - scripts/catalogue_release_publish.py
  - scripts/test_catalogue_release.py
  - test/features/catalog/data/artifacts/catalogue_crash_worker.dart
  - test/features/catalog/data/artifacts/catalogue_release_test.dart
  - test/features/catalog/data/owned_cache/catalogue_recents_test.dart
  - test/features/catalog/domain/identity/catalogue_limits_test.dart
  - test/features/catalog/presentation/catalogue_status_example_test.dart
  - test/features/catalog/presentation/screens/object_detail_screen_test.dart
  - website/content/catalogue-paths.mdx
  - website/content/flutter/catalogue_status_example.dart
  - website/content/source/lib/core/data/data_envelope.dart
  - website/content/source/lib/features/catalog/data/artifacts/catalogue_installer.dart
  - website/content/source/lib/features/catalog/data/artifacts/catalogue_manifest.dart
  - website/content/source/lib/features/catalog/presentation/providers/object_detail_notifier.dart
  - website/content/source/lib/features/catalog/presentation/providers/rise_set_provider.dart
  - website/content/source/lib/features/catalog/presentation/providers/visibility_graph_notifier.dart
  - website/content/source/lib/features/catalog/presentation/screens/object_detail_screen.dart
  - website/content/source/manifest.json
  - website/src/components/app/catalogue-status-example.tsx
  - website/src/mdx-components.tsx
findings:
  critical: 1
  warning: 8
  info: 7
  total: 16
status: issues_found
---

# Phase 15: Code Review Report

**Reviewed:** 2026-12-19
**Depth:** standard
**Files Reviewed:** 47
**Status:** issues_found

## Summary

Read in full: the Dart installer, manifest, reader, disk-space, Recents store, owned cache, limits, all
catalogue providers, the detail screen, the trivia card, `hive.dart`, both native free-space handlers, the
three Python scripts, the pack-format and catalogue-spec docs, and the website example (Dart and TSX).
The synced `website/content/source` copies were diffed against `lib/` and are byte-identical.

Not read in depth: the large test files (`catalogue_release_test.dart`, `catalogue_recents_test.dart`,
`test_catalogue_release.py`, the crash worker), `catalogue-release-vectors.json`, `runtime-contracts.md`,
`session-handoff.md`, `catalogue-build-reproduction.md`, `mdx-components.tsx`. Treat those as unreviewed.

Overall: the install, confirm, prune design is careful, and the ledger, ownership and byte-budget logic holds up on tracing.
One real data-loss path exists in the installer when the active pointer is unreadable. Several
error-containment gaps let exceptions escape the "unreadable is never a miss, fall back to the seed"
contract. The Python verifier is looser than the Dart reader it feeds.

## Critical Issues

### CR-01: Installing while `active.json` is unreadable deletes the previously installed release, and the same release id can never be reinstalled

**File:** `lib/features/catalog/data/artifacts/catalogue_installer.dart:904-909, 925-928, 1003-1006, 571-631`
**Issue:** `recover()` and `prune()` correctly refuse to delete anything while the pointer is unreadable
(the doc comment on `recover` and `docs/catalogue-pack-format.md` both promise "deletes no release while
the pointer is unreadable"). `_install` does not keep that promise. It swallows the decode error
(`before = null`), stages a new release, writes a fresh pointer holding only the candidate, and then calls
`_prune()`. That prune now reads a valid pointer, treats every other directory under `releases/` as
unreferenced and deletes it. The release the damaged pointer used to name (and any release a newer app
build wrote under pointer schema 3, which `decode` rejects as `unsupported pointer version`) is erased
without ever having been proven bad.

The reverse case is also stuck. If the source names the same release id that is already on disk,
`target.existsSync()` throws `releaseConflict` forever, and nothing in `recover()` repairs a damaged
pointer (it only sets `damaged = true`). There is no path back to a working pointer except installing a
different release id.

**Fix:** In `_install`, distinguish "no pointer" from "pointer present but unreadable". For the unreadable
case either refuse with a typed reason or adopt without pruning:
```dart
CatalogueActivePointer? before;
bool pointerDamaged = false;
try {
  before = readPointer();
} on Object {
  pointerDamaged = true;
}
if (pointerDamaged) {
  throw const CatalogueInstallException(
      CatalogueInstallReason.storageFailed, 'the active pointer is unreadable; repair it before installing');
}
```
and add a repair step to `recover()` (for example rebuild the pointer from a release directory whose
manifest hash verifies) so a damaged pointer is not terminal. At minimum, skip the trailing `_prune()` when
`before` was lost to damage.

## Warnings

### WR-01: Block reads can throw a raw `FileSystemException`, bypassing the "unreadable, so fall back" contract

**File:** `lib/features/catalog/data/artifacts/catalogue_release_reader.dart:413-443` (callers at 889-922, 1028-1074, 977-991)
**Issue:** `_rows` calls `openSync`, `setPositionSync` and `readSync` with no I/O guard. A file removed or
truncated after `open()` validated lengths (a rollback prune racing a read that obtained its reader before
`lease()` pinned it, a storage fault) throws `FileSystemException`. Every caller only catches
`CatalogueReadException`, so the exception escapes `getObjectData`, `resolveId` and `resolveAlias`. For the
detail screen this becomes "Object unavailable" for an id the bundled seed could have answered (Sirius),
and `InstalledFirstCatalogLookup` throws to its caller. The class doc says an unreadable release "is never
an answer ... callers treat it as unavailable".
**Fix:** Wrap the file access in `_rows`:
```dart
try {
  handle = File(path).openSync();
  ...
} on FileSystemException catch (e) {
  throw CatalogueReadException('could not read ${entry.path}: ${e.message}');
}
```
Do the same for `File(path).lengthSync()` in `_checkFiles` and `_readCapped`.

### WR-02: `ObjectFamily.values.byName` throws `ArgumentError` inside `resolveAlias`

**File:** `lib/features/catalog/data/artifacts/catalogue_release_reader.dart:1065`
**Issue:** `_resolved` correctly uses `asNameMap()[...] ?? throw CatalogueReadException(...)`, but the
ambiguous-candidate branch of `resolveAlias` uses `ObjectFamily.values.byName(identity.family)`. A release
that lists a family this build does not know (the manifest is forward-compatible within schema 1) throws an
`ArgumentError`. It is not a `CatalogueReadException`, so it is not caught at line 1069 and the lookup throws
instead of falling back or reporting `CatalogUnavailable`.
**Fix:**
```dart
final ObjectFamily? family = ObjectFamily.values.asNameMap()[identity.family];
if (identity == null || parsed == null || family == null) {
  throw const CatalogueReadException('the alias index names an unlisted or unknown object');
}
```

### WR-03: Detail screen says "Not in the bundled catalogue" for an object the installed release lists but whose pack is missing

**File:** `lib/features/catalog/presentation/screens/object_detail_screen.dart:175-180` (envelope produced at `catalogue_release_reader.dart:898-904`)
**Issue:** For an object listed by the installed index whose pack is absent, `objectData` returns
`Availability.missingCoverage` with a message naming the pack, and `InstalledCatalogueRepository` passes it
through. `_lookupStatus` ignores `envelope.message` and renders a fixed "Not in the bundled catalogue ... This
object may exist; it is not listed here". That is wrong for an installed release (the identity is known and
listed) and contradicts `catalogue-pack-format.md`, which says the identity is kept and the pack named. The
user is told the object may not exist when the app knows it does.
**Fix:** When the envelope carries a release in `provenance` or a message, show it:
`detail: state.envelope?.message ?? 'The bundled catalogue is a small starter set...'` and use a title such
as "Detail not installed" when `envelope.provenance?.release != null`.

### WR-04: Rollback drops a staged candidate silently and never checks the "older" release is older

**File:** `lib/features/catalog/data/artifacts/catalogue_installer.dart:716-720, 733-746`
**Issue:** Mode 1 writes `CatalogueActivePointer(activeRef: previous)`, which discards `candidateRef`. A
candidate staged but not yet confirmed is un-recorded, then pruned as unreferenced, with no report. Mode 2
installs whatever release the source's pointer names and calls it a rollback. Nothing compares it with the
active release, so passing the current upstream source "rolls forward" and presents it as a rollback with
`mode: staged`. The doc says "an older verified release".
**Fix:** Preserve the candidate in mode 1 (`candidateRef: pointer.candidateRef`) or state that it is dropped
in the result. For mode 2, require `manifest.createdAt` (or an explicit release ordering) to be earlier than
the active manifest's, else throw a typed reason.

### WR-05: Pack install and removal throw raw `FileSystemException`, not typed install failures

**File:** `lib/features/catalog/data/artifacts/catalogue_installer.dart:835, 848, 891`
**Issue:** The rest of the installer maps storage faults to `CatalogueInstallException(storageFailed/lowDisk)`
(see `_fetch`, `_writePointer`, the release rename). `installPack` renames pack directories and `removePack`
renames the pack to trash with no guard. A rename onto an existing non-empty directory (a damaged pack whose
files fail `installedPackIds` but whose directory exists), a full volume or a permissions fault surfaces as an
untyped `FileSystemException`. The cleanup `on Object { ... rethrow }` rethrows it unchanged. UI code written
against the documented typed reasons will not classify it.
**Fix:** Catch `FileSystemException` around those renames and rethrow
`CatalogueInstallException(CatalogueInstallReason.storageFailed, e.message)`. For the damaged-directory case,
move the existing directory aside first.

### WR-06: `putFetched` has no "inputs still current" guard, so a late older payload replaces a newer one

**File:** `lib/features/catalog/data/owned_cache/catalogue_owned_cache.dart:339-342, 44-46`
**Issue:** `FetchedPayloadKey` documents that "a newer release, solution or schema ... replaces the older
one". The replacement is by slot (`kind|source`) with no ordering. Two fetches for the same owner (an old
release's request that finishes after a newer one was retained) are accepted in arrival order, so the older
payload overwrites the newer. `putCalculation` has `inputsCurrent` for this; `putFetched` does not, although
ownership is only half of "discard late writes" (spec section 7).
**Fix:** Add an `inputsCurrent` callback to `putFetched` (as `putCalculation` has) and pass it through
`_put`, or compare the release and solution against what is already stored for the slot and refuse a
downgrade.

### WR-07: Python `verify_release` is weaker than the Dart reader and `_coverage_ok` disagrees with Dart on types

**File:** `scripts/catalogue_release.py:583-615, 202-214`
**Issue:** `verify_release` is the gate before `publish-local` and the pipeline's reconcile, but it only checks
file lengths, file hashes and per-block hashes. The Dart reader additionally requires contiguous offsets,
blocks covering the file exactly, `rows >= 1`, sorted fences, the right `kind`, and row counts. A release
with a gap, an overlap or unsorted fences passes `verify` and the rights guard, is published, and then every
device refuses it at `open`. A negative `offset` in a fence also slices from the end of `data` in Python.
Separately, `_coverage_ok` compares `{pack_id: objects}` dicts with `==`, so `objects: true` or `1.0` equals `1`
and is accepted, while Dart's `_coverage` requires `objects is int` and refuses it (`bad_coverage`). The "both
decoders agree" claim in the format doc does not hold for that case.
**Fix:** In `verify_release`, check contiguity (`block["offset"] == expected`), `rows >= 1`, `length` bounds,
the `kind`, key order, and that the last block ends at `installed_length`. In `_coverage_ok`, require
`_is_count(p.get("objects"))` for every listed pack before comparing. Add a vector for each case.

### WR-08: Update-failure note maps every other install reason to "Update could not be verified" with a Retry

**File:** `website/content/flutter/catalogue_status_example.dart:52-59`, mirrored in `website/src/components/app/catalogue-status-example.tsx:59-66`
**Issue:** Only `lowDisk` and `sourceFailed` get their own wording. `spaceUnknown`, `storageFailed`,
`releaseConflict`, `readersActive`, `stagingInvalid` and the rest all fall to `_ =>` and say "could not be
verified" and offer Retry. `spaceUnknown` (no free-space reader) and `releaseConflict` cannot be fixed by
retrying, and neither is a verification failure. The web example has only four `updateFailure` kinds, so the
documented behaviour cannot show this gap.
**Fix:** Handle `spaceUnknown` and `storageFailed` explicitly (for example "Free space to update" or "Update
could not be saved", no Retry for `spaceUnknown`), and map only `hashMismatch`, `lengthMismatch` and
`stagingInvalid` to the "verified" wording. Add the cases to the TSX example and the Flutter test.

## Info

### IN-01: The owned cache, query cache, notes provider and Recents provider have no production consumer

**File:** `lib/features/catalog/presentation/providers/catalogue_recents_provider.dart:47-72, 131-137, 276-301`
**Issue:** `catalogueOwnedCacheProvider`, `catalogueQueryCacheProvider`, `catalogueRecentIdsProvider` and
`cataloguePopularProvider` are not read anywhere in `lib/`. Nothing calls `putFetched`, `putCalculation`,
`readPayload` or `putPayload`. The spec section "Recents store and note container (Phase 15, built)" and the
"eviction removes owned payloads" acceptance are therefore only exercised by unit tests; the live app records
visits and notes only. `catalogueQueryCacheProvider` is never instantiated, so its eviction listener never
attaches. This is consistent with Phase 18 owning the consumers, but the spec wording "built" reads as
integrated.
**Fix:** State "no screen reads these yet" next to the "built" heading in `catalogue-spec.md`, or wire one real
consumer before the phase is called complete.

### IN-02: Manifest decode does not enforce `installed_length == length` for the `identity` encoding

**File:** `lib/features/catalog/data/artifacts/catalogue_manifest.dart:321-411`, `scripts/catalogue_release.py:306-325`
**Issue:** The format doc says the two are equal while the encoding is `identity`. Neither decoder checks it.
A manifest with a mismatch downloads every byte, then fails at `_checkFiles` as `stagingInvalid`. Safe, but
the failure is late and costs a full download.
**Fix:** Reject `installed_length != length` at decode time with `bad_length`, and add a vector.

### IN-03: Inventory path `manifest.json` or a path ending `.part` collides with installer scratch names

**File:** `lib/features/catalog/data/artifacts/catalogue_manifest.dart:94-100`, `catalogue_installer.dart:942-945, 1131-1132`
**Issue:** The installer keeps its own `manifest.json` marker and `<path>.part` partials in the same staging
tree. An inventory entry named `manifest.json` has its marker treated as a mismatched finished file and
deleted; entries `a` and `a.part` share one partial file. The manifest is hash-pinned and built by the owner,
so this is not exploitable, only a malformed-release trap.
**Fix:** Reject inventory paths equal to `manifest.json` or ending in `.part` in both validators.

### IN-04: Bucket `pointer.release_id` is never compared with the manifest's `release_id`

**File:** `lib/features/catalog/data/artifacts/catalogue_installer.dart:1017-1043`
**Issue:** `_readBucketManifest` reads `manifest_path` and `manifest_sha256` but ignores the pointer's
`release_id`. A pointer whose id and manifest disagree is accepted. The hash still pins the bytes, so it is a
consistency check, not a security hole.
**Fix:** Read `release_id` and require it to equal `manifest.releaseId` and appear in `manifest_path`.

### IN-05: Dead branch in `_run_attempt`

**File:** `scripts/catalogue_release_publish.py:377-384`
**Issue:** `replaced = True` is the last statement in the `try`, so `if replaced: raise` in the `except` can
never run. It reads as if a post-replacement failure is handled when it is not.
**Fix:** Remove `replaced`, or move the status write inside the `try` after it if a post-replace failure should
be handled.

### IN-06: iOS free-space reading counts purgeable space

**File:** `ios/Runner/AppDelegate.swift:37-47`
**Issue:** `volumeAvailableCapacityForImportantUsage` includes space the OS may purge. The installer's
`lowDisk` budget can pass where a real write later hits `ENOSPC`. The `_isOutOfSpace` mapping catches that
mid-write, so the effect is a late failure, not corruption.
**Fix:** Keep it but record the choice in `docs/catalogue-pack-format.md` ("Space"), or prefer
`volumeAvailableCapacityKey` for a conservative figure.

### IN-07: Docs and website example are inconsistent with the code in small ways (the uncommitted edits are included)

**File:** `docs/catalogue-pack-format.md:272`, `website/content/catalogue-paths.mdx` (uncommitted), `website/src/components/app/catalogue-status-example.tsx:52, 69, 129-131` (uncommitted)
**Issue:**
- "Pending expansion" still lists "Installing a pack into an already installed release; today packs are chosen
  at install time" while the same page and `installPack` document and ship that feature.
- The uncommitted edit renames the case label and the table row to "Retained detail", but the note text in
  both the TSX and the Dart example is still "Detail saved on this device", so the label and the pill use
  different words for one state.
- In the uncommitted TSX edit, the `!object` branch now wraps `AppStatus` in a plain `<div ref={retryRegion}>`,
  so the status is no longer the stage's direct child. If `.app-stage.is-column` relies on direct-child
  layout, the status may size differently; this needs a visual check at desktop and narrow width, which the
  site rules require. The focus-restoration logic itself (`restoreRetryFocus`, the layout effect, the
  `activeElement === document.body` guard) is correct on tracing.
**Fix:** Delete the stale pending bullet. Pick one word ("retained") for label and note. Look at the playground
in the browser before committing the TSX change.

---

_Reviewed: 2026-12-19_
_Reviewer: Claude (gsd-code-reviewer)_
_Depth: standard_
