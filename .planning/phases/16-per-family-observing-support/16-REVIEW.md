---
phase: 16-per-family-observing-support
reviewed: 2026-12-20T06:44:15Z
depth: standard
files_reviewed: 47
files_reviewed_list:
  - integration_test/orbit_provider_native_smoke_test.dart
  - lib/core/engine/ephemeris/fixed_sky_astrometry.dart
  - lib/core/engine/ephemeris/sgp4_propagator.dart
  - lib/core/engine/ephemeris/small_body_propagation.dart
  - lib/core/engine/ephemeris/topocentric.dart
  - lib/features/astronomy/data/jpl_astro_engine.dart
  - lib/features/astronomy/data/jpl_observing_ephemeris.dart
  - lib/features/astronomy/data/jpl_operation_coverage.dart
  - lib/features/astronomy/domain/services/i_observing_ephemeris.dart
  - lib/features/catalog/data/legacy/natural_satellite_data.dart
  - lib/features/catalog/data/legacy/natural_satellite_lookup.dart
  - lib/features/catalog/data/owned_cache/catalogue_owned_cache.dart
  - lib/features/catalog/data/owned_cache/catalogue_recents_store.dart
  - lib/features/catalog/data/repositories/celestrak_orbit_client.dart
  - lib/features/catalog/data/repositories/fixed_sky_seed_inputs.dart
  - lib/features/catalog/data/repositories/orbit_provider_transport.dart
  - lib/features/catalog/data/repositories/orbit_solution_repository.dart
  - lib/features/catalog/data/repositories/sbdb_orbit_client.dart
  - lib/features/catalog/data/services/catalogue_observing_impl.dart
  - lib/features/catalog/data/services/satellite_observing.dart
  - lib/features/catalog/data/services/small_body_observing.dart
  - lib/features/catalog/data/services/visibility_service_impl.dart
  - lib/features/catalog/domain/repositories/i_natural_satellite_directory.dart
  - lib/features/catalog/domain/services/i_catalogue_observing.dart
  - lib/features/catalog/presentation/providers/catalog_lookup_provider.dart
  - lib/features/catalog/presentation/providers/catalogue_observing_provider.dart
  - lib/features/catalog/presentation/providers/rise_set_provider.dart
  - lib/hive/hive.dart
  - scripts/ephemeris/check_observing_family_acceptance.py
  - scripts/ephemeris/check_observing_reference_inputs.py
  - scripts/ephemeris/generate_fixed_sky_reference.py
  - scripts/ephemeris/generate_satellite_reference.py
  - scripts/ephemeris/generate_small_body_reference.py
  - scripts/natural_satellite_snapshot.py
  - test/features/astronomy/data/fixed_sky_observing_test.dart
  - test/features/catalog/data/artifacts/catalogue_release_test.dart
  - test/features/catalog/data/repositories/orbit_provider_client_test.dart
  - test/features/catalog/data/services/catalogue_orbit_integration_test.dart
  - test/features/catalog/data/services/satellite_observing_test.dart
  - test/features/catalog/data/services/small_body_observing_test.dart
  - test/features/catalog/domain/identity/natural_satellite_observing_test.dart
  - test/features/catalog/presentation/observing_family_example_test.dart
  - website/content/flutter/observing_family_example.dart
  - website/scripts/check-observing-families.mjs
  - website/src/components/app/observing-family-example.tsx
  - website/src/lib/astr-observing-family.ts
  - website/src/mdx-components.tsx
findings:
  critical: 0
  warning: 5
  info: 5
  total: 10
status: issues_found
---

# Phase 16: Code Review Report

**Reviewed:** 2026-12-20T06:44:15Z
**Depth:** standard
**Files Reviewed:** 47
**Status:** issues_found

## Summary

No blocker was found. Five warnings and five info items follow, mostly in the orbit lookup path (`orbit_solution_repository.dart` and `celestrak_orbit_client.dart`), where no screen is a consumer yet.

Coverage limits of this review:

- The runtime code under `lib/` was read. `natural_satellite_data.dart` is generated and was checked with `natural_satellite_snapshot.py --check` rather than row by row.
- The large test files were run and scanned for skips and clock dependence, not read line by line. 295 tests passed and 8 were skipped (local datasets absent), in a scratch copy of the tree.
- WR-01, WR-02 and WR-03 were reproduced with temporary probes over a fake transport. WR-04 and the info items come from reading the code.
- No live network request was made. No source file was edited. `flutter analyze` and the website builds were not run.

Not re-reported, as accepted: no CelesTrak stop recovery route, unmeasured satellite element age, missing NOTICE credits.

## Narrative Findings (AI reviewer)

## Warnings

### WR-01: A retained solution stamped by a fast clock can never be replaced

**File:** `lib/features/catalog/data/repositories/orbit_solution_repository.dart:296-297` (with `:316`)

**Issue:** `retain` refuses any answer whose `fetchedAt` is earlier than the retained copy's. If the device clock was ahead when the copy was retained and was then corrected, every later fetch is refused with `inputsChanged` until real time passes the bad stamp. Meanwhile:

- The copy is never fresh, because line 316 compares the absolute difference. Every lookup therefore asks the provider again. The SBDB client has no minimum interval after a success.
- When the provider cannot be reached, the old copy is served in place of all the newer answers that were discarded.

Reproduced with a clock one month fast at retention: three lookups after the correction gave three requests, each with `RetainOutcome.inputsChanged`.

**Fix:** Do not let a stamp from the future outrank a real answer.

```dart
final ProviderOrbit? held = _reopen(ticket, target);
if (held == null) return true;
final DateTime latestPlausible = _now().toUtc().add(const Duration(minutes: 5));
return held.fetchedAt.isAfter(latestPlausible) || !held.fetchedAt.isAfter(orbit.fetchedAt);
```

Add a test that retains under a fast clock, corrects it, and expects the next answer to be kept.

### WR-02: A superseded lookup still writes an identity note

**File:** `lib/features/catalog/data/repositories/orbit_solution_repository.dart:414-441` (contract stated at `:259-261`)

**Issue:** `resolveExact` documents that once `inputsCurrent` is false "nothing is written or answered". `_fetchAndBind` binds and writes the note with no such check. For a new identifier, a lookup superseded while the request was open returns `OrbitLookupSuperseded` and still persists a device identity. Reproduced: the answer was superseded and `writeOrder.length` was 1.

The note counts against the 1,000 cap and can evict an older unprotected note. The existing superseded test uses an identity that is already noted, so it does not cover this.

**Fix:** Keep the shared request free of writes and bind in `_resolve`, once per caller, after the check. `readOrBind` already makes concurrent binds safe.

```dart
final _Fetch fetch = await _fetch(target);
if (!_isCurrent(inputsCurrent)) return const OrbitLookupSuperseded();
final _Identity bound = known != null ? _unknown : await _bind(target, fetch.result);
```

If the write is meant to survive supersession, change the documentation at line 261 and in `docs/runtime-contracts.md` instead.

### WR-03: A withdrawn element set is served when the follow-up catalogue request fails

**File:** `lib/features/catalog/data/repositories/celestrak_orbit_client.dart:560-571`

**Issue:** When GP answers that it holds no data, the client asks SATCAT. If that second request fails (timeout, offline, stop, too large, malformed), the SATCAT failure replaces the GP statement. None of those failures is in `_withdrawn`, so the repository serves the retained element set with, for example, `refreshFailure: timeout`, even though the provider has just said it holds no current elements.

The next call inside 12 hours returns `noCurrentElements` with no further request and drops the retained slot. Reproduced: first answer `OrbitSolutionFound(reopened: true)` with `timeout`, second answer one minute later `noCurrentElements`.

`docs/runtime-contracts.md` says a "no current elements" statement drops the retained slot. The provider contract documents the second answer, but not the first.

**Fix:** Once GP has said it has no data, a failed catalogue request should only cost the decay detail, not the statement.

```dart
final _Answer answer = await _send(policy, CelestrakDataset.satcat, number, userAgent);
if (answer.failure != null) {
  return const OrbitNotFetched(OrbitFetchFailure.noCurrentElements);
}
final OrbitNotFetched result = CelestrakParser.satcat(answer.body!, number);
```

Apply the same rule when `satcat` parses to `malformed`. The stop is still recorded and enforced. Update any test and contract row that expects the SATCAT failure to surface.

### WR-04: A catalogue outage mints and persists a new device identity

**File:** `lib/features/catalog/data/repositories/orbit_solution_repository.dart:381-383`

**Issue:** `_identify` handles `CatalogUnavailable` exactly like `CatalogNotFound`. If an installed release lists the SPK ID or NORAD number but cannot be read, and there is no note yet, the lookup mints a random device ID and writes it as the lasting identity. Once the catalogue reads again, the same object answers under its canonical ID. Recents and retained payloads held under the device ID are then split from it, and no redirect links the two (the app's redirect table is empty).

This contradicts the rule stated in `catalog_lookup.dart` that an outage is never a miss.

**Fix:** Use an existing note during an outage, but do not mint one. Return a problem such as `OrbitIdentityProblem.catalogueUnavailable` when the lookup is `CatalogUnavailable` and `readByAlias` is null.

### WR-05: The observing-family check is not run by any gate

**File:** `website/scripts/check-observing-families.mjs:1-107`

**Issue:** `npm run check` runs `scripts/check-docs.mjs`, which does not call this script (it does call `time-port-probe.mjs`). Vector parity is still asserted when the example renders. The other assertions run only when someone types the command: no payload, contact or address in the public vectors, no network call in the browser code, fixture hashes, and the differences `planets-sky.mdx` states. A later change can break any of these while every required check passes.

**Fix:** Spawn it from `check-docs.mjs` the way the time probe is spawned, and fail on a non-zero exit. It passed when run by hand during this review.

## Info

### IN-01: A pass cell can be unavailable with no reason given

**File:** `website/content/flutter/observing_family_example.dart:123-139`

**Issue:** For a pass already in progress at the start of the window, or still in progress at its end, RISE or SET shows `--:--`. The pill then reads "UTC · geometric, not visibility", which does not explain the gap. The project rule is that the pill below explains every unavailable cell. No product path reaches this today.

**Fix:** Add "Already up at the start" or "Still up at the end" to the note when `riseUtc` or `setUtc` is null.

### IN-02: Some refusals give the wrong reason

**File:** `lib/features/catalog/data/services/catalogue_observing_impl.dart:81-87, 120-145, 165-202`

**Issue:** The missing-orbit check runs before the "operation not offered" answer. Daily events or magnitude for a satellite, and passes for a comet or asteroid, answer `orbitSolutionMissing` when no orbit is supplied. A caller would fetch an orbit and only then be told the operation does not exist. A request for a planet that carries an orbit answers "No orbit propagator is built for this object yet".

**Fix:** Answer the not-offered operations before looking at `request.orbit`, and answer a stray orbit on a planet with `orbitSolutionRejected`.

### IN-03: NaN stands for an unknown magnitude

**File:** `lib/features/catalog/data/services/satellite_observing.dart:107`, `lib/features/catalog/data/services/small_body_observing.dart:91`

**Issue:** `CelestialPosition.magnitude` is non-nullable, so both adapters store `double.nan`. A consumer that sorts, compares or JSON-encodes it gets a silently wrong order or a thrown error.

**Fix:** Make `magnitude` a `double?` before Phases 17 and 18 add consumers.

### IN-04: A failed request is also reported as an unhandled error

**File:** `lib/features/catalog/data/repositories/orbit_solution_repository.dart:408-410`, `sbdb_orbit_client.dart:365-367`, `celestrak_orbit_client.dart:437-439`

**Issue:** `unawaited(request.whenComplete(...))` creates a second future that completes with the same error and has no listener. If `request` throws (for example the client provider fails), the caller gets the error and the zone also reports it as unhandled.

**Fix:** Append `.ignore()` to the `whenComplete` future in all three places.

### IN-05: Two implementations of one fixed-sky position

**File:** `lib/features/astronomy/data/jpl_astro_engine.dart:85-107`, `lib/features/astronomy/data/jpl_observing_ephemeris.dart:141-162`

**Issue:** `getFixedSkyPositionForSite` and `fixedSkyPosition` compute the same thing with separate validation and error mapping. No screen calls either one, so they can drift unnoticed.

**Fix:** Keep one and delegate to it, or remove the unused one when the detail screen is rebuilt.

---

_Reviewed: 2026-12-20T06:44:15Z_
_Reviewer: Claude (gsd-code-reviewer)_
_Depth: standard_
