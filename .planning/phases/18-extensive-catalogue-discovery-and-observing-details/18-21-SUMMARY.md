---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: 21
subsystem: catalogue-detail
tags: [provider-keys, sha256, snapshot-budget, clock-skew, review-fix]

requires:
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: detail sections (18-10), shared visibility result (18-12), CR-02 and WR-02 (18-18), WR-06 (18-19), WR-01 and WR-03 (18-20)
provides:
  - CatalogueObjectKey, the value key of the four detail position and sections families
  - skyFingerprint as a lowercase hex SHA-256 string; CatalogueVisibilityKey.sky as a String
  - the solar-system marker in the CatalogueVisibilitySubject key
  - a UTF-8 byte budget and a 5 minute clockSkew on CatalogueDetailSnapshot
affects: [phase 18 verification, discovery clearance]

actuals:
  tokens: 36000
  tasks: 3
  commits: 4

plan_head_before: 56c5f9f248a45f449d85d24b6b560111abcf1efe
plan_head_after: 5d9f67fbe2a297e81ce2e485259ee2850f68b6ec

tech-stack:
  added: []
  patterns:
    - "a Provider family is keyed on a value type that lists exactly the fields the provider reads, when the entity's own equality is narrower (id only)"
    - "a cache key uses a digest of the content, never a 32-bit hash"

key-files:
  created:
    - test/features/catalog/data/owned_cache/catalogue_detail_snapshot_test.dart
  modified:
    - lib/features/catalog/presentation/providers/catalogue_detail_sections_provider.dart
    - lib/features/catalog/presentation/screens/object_detail_screen.dart
    - lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart
    - lib/features/catalog/data/owned_cache/catalogue_detail_snapshot.dart
    - test/features/catalog/presentation/providers/object_input_state_test.dart
    - test/features/catalog/presentation/screens/object_detail_screen_test.dart
    - test/features/catalog/presentation/screens/catalogue_search_screen_test.dart
    - test/features/catalog/presentation/providers/catalogue_visibility_provider_test.dart
    - docs/runtime-contracts.md
    - docs/catalogue-spec.md
    - website/content/planets-sky.mdx

key-decisions:
  - "CelestialObject is not changed: its equality by id is relied on across the app, so the detail families take a separate CatalogueObjectKey and a test pins the entity's equality"
  - "The icon path is not part of CatalogueObjectKey because no provider reads it"
  - "The digest text carries the sample count and a unit separator between fields, so no two different skies can produce the same text"

requirements-completed: [CAT-08]

duration: about 1 h 40 min
completed: 2026-12-26
status: complete
---

# Phase 18 Plan 21: Content keys, a digest sky key and a byte-measured snapshot Summary

**An object reloaded under the same id with another position, brightness or name now gets its own detail position and guidance, the shared visibility cache is keyed on a SHA-256 digest of the sky instead of a 32-bit hash, and the detail snapshot is bounded in UTF-8 bytes and expires a time from the future.**

## Accomplishments

- WR-05. `CatalogueObjectKey` (Equatable; id, type, name, magnitude, ra, dec and `ephemerisId`) wraps the object. `catalogueObjectPositionInputKeyProvider`, `catalogueObjectPositionResultProvider`, `catalogueObjectPositionStateProvider` and `catalogueDetailSectionsProvider` are families over it. `retryCataloguePosition` still takes a `CelestialObject` and builds the key itself. The detail screen builds the key at its four call sites. `celestial_object.dart` has no diff.
- WR-04. `skyFingerprint` returns the lowercase hex SHA-256 of one canonical text: model, verdict model, night start and end, zone ratio, Moon illumination, sample count, then each sample's time, Sun altitude, limiting magnitude, dark flag, cloud percent, cloud saved time and omission reason, with a unit separator between fields, microseconds since the epoch in UTC for times, exact number text, `1`/`0` for the flag and `-` for absent. `CatalogueVisibilityKey.sky` and the snapshot's fingerprint are strings (the pending and withheld snapshots use an empty string). `CatalogueVisibilitySubject` props now include `ephemerisId`, which the family decision reads.
- Missing sky field check: I read `assembleCatalogueVisibility`. The classification reads `set.nightStart`, `set.nightEnd`, and each sample's time, dark, Sun altitude, limiting magnitude, cloud fraction (from the covered percent) and cloud saved time. All are in the digest, so no field was missing and none was added. Latitude and longitude are in the observer key and are validated against it.
- IN-01. The `pill` getter of `CatalogueGuidanceSection` is removed. The comments of `CatalogueGuidanceState` and `verdictPending` now say that `catalogueVisibilityProvider` computes the verdict and the detail screen reads that result.
- IN-02. `tryCreate` measures `utf8.encode(encode()).length` against `ownedFetchedMaxBytes ~/ 4`. `CatalogueDetailSnapshot.clockSkew` is 5 minutes (labelled an unmeasured proposal) and `expired` is true when the age is over `maxAge` or the retrieval time is more than `clockSkew` ahead of now.
- Docs: `docs/runtime-contracts.md` (the One visit and Sections paragraphs, including the as-built verdict source and the named residual), `docs/catalogue-spec.md` and `website/content/planets-sky.mdx` (digest key, byte bound and skew, `CatalogueObjectKey` in the excerpt symbols, and the Observing guidance row no longer says the verdict is computed by a later step). The three mirrors under `website/content/source` were regenerated, not hand-edited. No live check is claimed.

## Task Commits

1. **Task 1 (tracer): key the detail position and sections on the object's content** - `9f0d977e` (fix)
2. **Task 2: key the visibility result on a digest of the sky** - `7eb39f52` (fix)
3. **Task 3a: measure the detail snapshot in bytes and expire a future time** - `76c16b5e` (fix)
4. **Task 3b: docs, mirrors and the website page** - `5d9f67fb` (docs)

The plan's app work is three commits and the docs work one commit, each with the Co-Authored-By trailer. `git rev-list --count 56c5f9f2..HEAD` gives 4.

## Red-then-green evidence

Each fix was observed red and green. For Task 1 and Task 3 the "revert" was a temporary edit of only the fix, restored from a copy kept in the scratchpad and checked by a clean diff; it was done just before the commit, not after it.

**Task 1 (WR-05).**
- Red against the unfixed object-keyed families: `detail sections: position, events and guidance (18-10) an object reloaded under the same id with other content gets its own sections and its own engine request` (expected 40, actual 20.0: the second object got the first object's position).
- Green after the fix: the same test, plus `CatalogueObjectKey is equal by what the providers read, not by the icon, and each field splits it` and `CelestialObject stays equal by id: the key exists so that the entity does not have to change`.
- With the key's props cut back to the id alone (the key then behaves like the entity), these three go red again: the same-id test, the key test and the entity-equality test (the last because the keys of two same-id objects become equal).
- The key tests and the entity test were written after the type existed (the type did not exist to compile against), so their first red observation is the props-cut-back run above.

**Task 2 (WR-04).**
- Red against the 32-bit fingerprint: `it is 64 lowercase hex characters, the same for equal content`; `two skies that the old 32-bit formula could not tell apart get different keys` (the bounded search found a collision and the current fingerprint returned equal values, 517377758 for both); `two subjects that differ only in the solar-system marker are different keys`.
- Green after the fix: all 25 tests of the file, with the CR-01 fresh-to-stale test and the scheduler bound tests unedited.
- With the function body returned to the 32-bit formula and the `ephemerisId` prop removed, the same three go red. The plan named only the function body for the digest tests; the subject test needs the prop hunk reverted too, so both hunks were reverted together. `each field it covers changes it` stayed green in both states, since the old hash also moved with each field; it pins the digest's coverage, not the old defect.
- The collision search finds a pair inside its 2,000,000 bound and fails, never skips, if it did not.

**Task 3 (IN-02).**
- Red before the rules (with `clockSkew` declared but unused): `a name of multi-byte characters that is short in characters but over the byte budget is refused`; `a stored snapshot over the byte bound reads as absent`; `a time within the clock skew ahead of now is current and one beyond it is expired`; `a time far in the future is expired, so a wrong device clock cannot keep it trusted forever`.
- Green after: all 7 tests of `catalogue_detail_snapshot_test.dart`. With the two rules reverted again, the same four go red; restored and green.

## Verification

- `flutter analyze --no-fatal-infos` on every touched lib and test file: no errors and no warnings; the remaining infos are in lines this plan did not write (the one `prefer_if_elements` hit of my own was fixed).
- Task verify tests: object_input_state, object_detail_screen, catalogue_search_screen, iss_objects_route and catalog_screen (199 pass, 9 capture tests skipped by design); catalogue_visibility_provider with the two screens (130 pass); snapshot, recents, object_detail_notifier and the detail screen (144 pass).
- Full `flutter test --no-pub`: the second run is green, **3980 passed, 30 skipped, 0 failed**. The first full run had 3979 passed and 1 failed: `inputRecoveryProvider weather that failed offline recovers by itself when the connection returns` (dashboard, `input_recovery_provider_test.dart:357`, a null check after a timer/settle sequence). It passes alone (19 of 19) and in the second full run; this plan touches nothing it reads. I treat it as a load-sensitive timing flake that already existed, and did not change it.
- `node website/scripts/sync-source.mjs` copied 150 files; `--check` reports `150 source copies match the repository`.
- Website chain run serially from `website/`: `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod`. The first pass printed success output for all six and no `FAIL`; my loop did not capture exit codes, so I re-ran `tsc` (exit 0), `lint` (exit 0) and `check` (exit 0) and read the build and prod-check output (`prod: all pages return 200`, console clean, server log clean). The two builds and the prod check were not repeated for an exit code.
- Phase 17 tests (`iss_objects_route_test`, `catalogue_orbit_integration_test`, `orbit_provider_client_test`) are inside the green full run. Nothing live was called: no provider, no Worker, R2 or D1; the production registry clears nothing.

## Deviations from Plan

- **The plan said four assertions on the removed getter; there were three.** `object_input_state_test.dart` held three assertions on `CatalogueGuidanceSection.pill` (lines for the position-failing test and two in the guidance test). The `.pill` assertions on `CataloguePositionLimit` stayed, since that getter is not removed. No other change.
- **[Rule 1 - Bug in an existing test] `catalogue_search_screen_test.dart` overrode the position for `siriusObject` while mounting `siriusUnknown`** (same id, no magnitude). That worked only because the old key ignored content; with the content key the override no longer matched and the unknown-brightness test hit the real engine. The override in `mountRoute` now follows the mounted object. This is the WR-05 behaviour showing in a fixture, not a regression. Commit `9f0d977e`.
- **The Task 1 revert check was done before its commit** (the same edit-and-restore, only earlier), not after. The evidence is the same.

**Total deviations:** 1 auto-fixed (Rule 1), 2 notes. **Impact:** none on scope.

## Known Stubs

None added.

## Threat Flags

None. No new endpoint, auth path or file access; the three threats of the plan (T-18-27, T-18-28, T-18-29) are mitigated as listed above. T-18-SC: no package was added; `crypto` was already in `pubspec.yaml`.

## Still open (named, not planned here)

- **Named residual to raise with the owner:** `objectEventsInputKeyProvider`, `objectEventsResultProvider` and `objectEventsStateProvider` in `rise_set_provider.dart` are keyed on `CelestialObject` and so on its id alone, like the families fixed here. The review did not list them and the dashboard shares them (about ten test files), so they were not changed. The detail sections provider reads them through the object inside the new key. A same-id object reloaded with another position would still read the first object's rise and set. Recorded in `docs/runtime-contracts.md`.
- **IN-03** (doubled screen-reader output on grouped and disabled rows; needs a TalkBack and VoiceOver run) and **IN-04** (the per-object provider families never dispose; needs a keep-alive policy decision) stay deferred, with no code in 18-18 to 18-21.
- Owner or device gated, not code: provider clearance and live captures for the 8 discovery operations; the comet and asteroid SPK ID decision; device, TalkBack, VoiceOver and hardware Red Mode checks; the two-pills-on-a-non-ISS-satellite-detail call; `AstrListRow` `titleMaxLines`; the shared pill's wrapping option; the unlocated 18 px detail overflow at 320 wide and 200% text.
- The 5 minute `clockSkew`, the 30 day `maxAge` and the byte share of one quarter of the owned budget are unmeasured proposals.
- Fixture evidence only. No device, screen-reader or live evidence exists for these fixes and none is claimed.

## Self-Check: PASSED

- Files exist: `test/features/catalog/data/owned_cache/catalogue_detail_snapshot_test.dart`, the four lib files and the three docs.
- Commits `9f0d977e`, `7eb39f52`, `76c16b5e` and `5d9f67fb` are ancestors of HEAD.
- `git diff 56c5f9f2..HEAD -- lib/features/catalog/domain/entities/celestial_object.dart` is empty; `CatalogueGuidanceSection` declares no `pill`; no document says the verdict is computed by a later plan.
