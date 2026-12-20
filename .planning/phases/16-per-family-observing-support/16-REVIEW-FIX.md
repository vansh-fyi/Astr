---
phase: 16-per-family-observing-support
fixed_at: 2026-12-20T07:10:19Z
review_path: .planning/phases/16-per-family-observing-support/16-REVIEW.md
iteration: 1
findings_in_scope: 5
fixed: 5
skipped: 0
status: all_fixed
---

# Phase 16: Code Review Fix Report

**Fixed at:** 2026-12-20T07:10:19Z
**Source review:** .planning/phases/16-per-family-observing-support/16-REVIEW.md
**Iteration:** 1

**Summary:**
- Findings in scope: 5 (WR-01 to WR-05)
- Fixed: 5
- Skipped: 0
- IN-01 to IN-05 are outside the `critical_warning` scope and were not changed.

WR-01 to WR-04 change logic. Each has a test that failed before the fix, and each is marked for a human check of the behaviour.

## Fixed Issues

### WR-01: A retained solution stamped by a fast clock can never be replaced

**Status:** fixed: requires human verification
**Files modified:** `lib/features/catalog/data/repositories/orbit_solution_repository.dart`, `test/features/catalog/data/services/catalogue_orbit_integration_test.dart`, `docs/runtime-contracts.md`
**Commit:** 66c9697
**Applied fix:** A retained fetch time more than 5 minutes ahead of the clock no longer counts as newer than a real answer.

### WR-02: A superseded lookup still writes an identity note

**Status:** fixed: requires human verification
**Files modified:** `lib/features/catalog/data/repositories/orbit_solution_repository.dart`, `test/features/catalog/data/services/catalogue_orbit_integration_test.dart`, `docs/runtime-contracts.md`
**Commit:** 417e92e
**Applied fix:** The shared request now writes nothing. Each caller that is still current binds the answer itself, and supersession is checked again inside the note writer's turn. The documented identity-note contract holds: one note per alias, minted only after the provider names the object, `notKept` when it cannot be written.

### WR-03: A withdrawn element set is served when the follow-up catalogue request fails

**Status:** fixed: requires human verification
**Files modified:** `lib/features/catalog/data/repositories/celestrak_orbit_client.dart`, `test/features/catalog/data/repositories/orbit_provider_client_test.dart`, `test/features/catalog/data/services/catalogue_orbit_integration_test.dart`, `docs/orbit-provider-contracts.md`, `docs/runtime-contracts.md`
**Commit:** 177e926
**Applied fix:** Once the element query has said it holds no data, a failed catalogue request reads `noCurrentElements`. A refused status is still recorded and stops every later request. No recovery route was added.

**Beyond the review's suggestion:** a catalogue answer naming another number, or holding several rows, is treated the same as a `malformed` one. Both left the withdrawn set being served in the same way. The existing test that expected `identityMismatch` from the catalogue query was updated.

**Visible change:** the first answer after a refused catalogue request is now `noCurrentElements` without the HTTP status. `currentStop()` still reports it, and later requests return `providerStopped`.

### WR-04: A catalogue outage mints and persists a new device identity

**Status:** fixed: requires human verification
**Files modified:** `lib/features/catalog/data/repositories/orbit_solution_repository.dart`, `test/features/catalog/data/services/catalogue_orbit_integration_test.dart`, `docs/runtime-contracts.md`
**Commit:** 495d022
**Applied fix:** During `CatalogUnavailable` an existing note still answers. Without one the lookup returns the new `OrbitIdentityProblem.catalogueUnavailable`, asks no provider and mints nothing. No code outside the repository switches on that enum yet.

### WR-05: The observing-family check is not run by any gate

**Status:** fixed
**Files modified:** `website/scripts/check-docs.mjs`
**Commit:** 78e1e0d
**Applied fix:** `npm run check` now spawns `check-observing-families.mjs` and fails on a non-zero exit. A temporary `fetch(` in the browser port passed the gate before the change and failed it afterwards; the probe was removed.

## Verification

All gates ran in the main checkout (`workflow.use_worktrees` is false), on `main`, with the owner's uncommitted changes to `NOTICE`, `pubspec.yaml` and `catalogue_release_reader.dart` present in the tree.

| Check | Result |
| --- | --- |
| `flutter test` on `test/features/catalog` and `fixed_sky_observing_test.dart` | 723 passed |
| `flutter analyze` on the four touched Dart files | no issues |
| `node website/scripts/sync-source.mjs --check` | 127 copies match |
| `npx tsc --noEmit`, `npm run lint` | passed |
| `npm run build`, `npm run build:turbo` | passed |
| `npm run check`, `npm run check -- --http prod` | passed |

Not run: the rest of the Flutter test suite and the opt-in live smoke test. No request was made to JPL, CelesTrak or a production endpoint. Nothing was pushed.

---

_Fixed: 2026-12-20T07:10:19Z_
_Fixer: Claude (gsd-code-fixer)_
_Iteration: 1_
