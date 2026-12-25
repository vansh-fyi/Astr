---
phase: 18-extensive-catalogue-discovery-and-observing-details
reviewed: 2026-12-26T00:00:00Z
depth: standard
files_reviewed: 42
files_reviewed_list:
  - lib/app/router/app_router.dart
  - lib/core/design/astr_glass.dart
  - lib/core/design/astr_guidance.dart
  - lib/core/design/astr_list.dart
  - lib/core/design/astr_search.dart
  - lib/features/catalog/data/artifacts/catalogue_prefix_store.dart
  - lib/features/catalog/data/artifacts/catalogue_release_reader.dart
  - lib/features/catalog/data/owned_cache/catalogue_detail_snapshot.dart
  - lib/features/catalog/data/repositories/catalog_repository_impl.dart
  - lib/features/catalog/data/repositories/catalogue_active_satellites.dart
  - lib/features/catalog/data/repositories/catalogue_search_provider_registry.dart
  - lib/features/catalog/data/repositories/catalogue_search_repository.dart
  - lib/features/catalog/data/repositories/celestrak_orbit_client.dart
  - lib/features/catalog/data/repositories/fixed_sky_discovery.dart
  - lib/features/catalog/data/repositories/orbit_provider_transport.dart
  - lib/features/catalog/data/repositories/satcat_discovery.dart
  - lib/features/catalog/data/repositories/sbdb_discovery.dart
  - lib/features/catalog/data/repositories/sbdb_orbit_client.dart
  - lib/features/catalog/data/services/catalogue_observing_impl.dart
  - lib/features/catalog/data/services/catalogue_visibility_trajectories.dart
  - lib/features/catalog/data/services/small_body_observing.dart
  - lib/features/catalog/domain/identity/catalogue_search.dart
  - lib/features/catalog/domain/services/catalogue_visibility.dart
  - lib/features/catalog/domain/services/i_catalogue_observing.dart
  - lib/features/catalog/presentation/providers/catalog_lookup_provider.dart
  - lib/features/catalog/presentation/providers/catalog_repository_provider.dart
  - lib/features/catalog/presentation/providers/catalogue_detail_sections_provider.dart
  - lib/features/catalog/presentation/providers/catalogue_observing_provider.dart
  - lib/features/catalog/presentation/providers/catalogue_recents_provider.dart
  - lib/features/catalog/presentation/providers/catalogue_search_provider.dart
  - lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart
  - lib/features/catalog/presentation/providers/object_detail_notifier.dart
  - lib/features/catalog/presentation/screens/catalog_screen.dart
  - lib/features/catalog/presentation/screens/object_detail_screen.dart
  - lib/features/dashboard/domain/logic/sky_verdict.dart
  - lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
  - lib/features/sky_map/sky_map_screen.dart
  - lib/features/sky_map/sky_search.dart
  - scripts/astr_catalogue_paths.dart
  - scripts/astr_catalogue_paths.py
  - scripts/astr_object_visibility.py
  - scripts/catalogue_matrix_check.py
  - scripts/catalogue_prefix_build.py
findings:
  critical: 2
  warning: 6
  info: 4
  total: 12
status: issues_found
---

# Phase 18: Code Review Report

**Reviewed:** 2026-12-26
**Depth:** standard
**Files Reviewed:** 42
**Status:** issues_found

## Summary

Reviewed the Phase 18 catalogue discovery and observing-detail sources, with the focus areas the request named: stale async results, cancellation and stop-record logic for network providers, cache bounds, identity and URI handling, time-zone and DST handling in visibility windows, and Red Mode and accessibility regressions.

Coverage note: the following were read in full or in the parts that carry logic: the search registry, repository, controller and view builder; all four discovery adapters; both orbit clients; the transport; the visibility classifier, scheduler, provider and trajectory adapter; the detail notifier, sections provider and both screens; the Sky Map hand-over diff. The prefix store, release reader, `catalogue_matrix_check.py`, `catalogue_prefix_build.py` and `sky_map_screen.dart` were reviewed through their diffs and targeted greps (path validation, pointer handling, cache bounds, subprocess and network use), not line by line.

What holds up well:

- No live discovery request can leave without an owner-cleared operation. `CatalogueSearchProviderRegistry.exchange` refuses on clearance before it inspects parameters, `_run` re-checks at the job's turn, and the production registry is built with no clearance and no contact string.
- The DST and time-zone handling in the visibility window is sound. `clock()` formats from the real per-instant UTC offset and rounds "from" up and "until" down. The small-body day bounds use `TZDateTime` with a `day + 1` constructor, which is DST-safe.
- The Dart and Python interval math agree (`floor(x + 0.5)` in both).
- The prefix store validates release ids before building paths and verifies hashes before serving.

Two defects are reachable today or gate compliance once clearance is flipped, and six more weaken the stale-result and stop-record guarantees the phase set out to give.

## Critical Issues

### CR-01: Cloud staleness is not part of the visibility cache key, so the "saved copy" disclosure is lost

**File:** `lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart:838-867` (key built at 838, `stale` at 856, cached read at 636-640)
**Issue:** `CatalogueVisibilityKey` is `(observer, subject, skyFingerprint)`. `cloudStale` (`snapshot.availability == Availability.stale`) is passed to `assembleCatalogueVisibility` and stored inside the cached `CatalogueVisibilityScience`, but it is not in the key. The fingerprint covers each hour's `cloud.updatedAt`, which is the forecast's own saved time and does not change when a forecast ages from fresh to stale with no successful refresh. The sequence:

1. The science is computed while the weather is fresh, with `cloudStale=false`, and is cached in `_settled`.
2. The refresh interval passes and the refetch fails. The weather envelope becomes `stale` with identical hours and `updatedAt`.
3. `_SkySnapshot` changes (availability is in its props) and the autoDispose provider rebuilds.
4. The key is unchanged, so `scheduler.run` returns the cached science with `cloudStale=false`.

`_cloudNote` then omits "Cloud forecast saved N h ago · Clouds may have changed" on both the Objects row and the detail card. A verdict built on an old forecast reads as current. That contradicts the project's rule that unavailable or aged inputs are disclosed.
**Fix:** Keep staleness out of the cached science and apply it at projection time, or add it to the key.
```dart
// Option A: include it in the key
class CatalogueVisibilityKey extends Equatable {
  const CatalogueVisibilityKey({required this.observer, required this.subject, required this.sky, required this.cloudStale});
  final bool cloudStale;
  @override
  List<Object?> get props => <Object?>[observer, subject, sky, cloudStale];
}
// ...and pass cloudStale: stale when building the key at line 838.
```
Option B: store `cloudStale` only on the provider's result, by wrapping the cached science in a thin value that is rebuilt with the current flag after `scheduler.run` returns.

### CR-02: Discovery never honours `Retry-After`, although the registry and its doc comment say it does

**File:** `lib/features/catalog/data/repositories/catalogue_search_provider_registry.dart:746-767`; `lib/features/catalog/data/repositories/orbit_provider_transport.dart:253-257`
**Issue:** `HttpOrbitProviderTransport.discover` calls `onStatus(response.statusCode)` as soon as headers arrive, before it reads `retry-after`. `settle()` in `_run` records the status on its first call, from `onStatus`, with `retryAfter: null`. The later `settle(response.status, response.retryAfter)` returns immediately because `settled != null`. So the 1-day-capped "stated wait is honoured" branch in `_recordStatus` (`if (retryAfter != null) wait = ...`) is unreachable from discovery.

For Sesame, VizieR, ESA and JPL, a 429 or 503 that states `Retry-After: 3600` gets the generic 1-minute-doubling wait instead. The next search retries after about 60 seconds, in breach of the provider's own stated limit. `SbdbOrbitClient` honours the header (lines 438-439), so JPL is also inconsistent between its two clients sharing one queue.

This is latent only because no operation is cleared today. It must be fixed before any clearance, since the clearance record exists to guarantee exactly this behaviour.
**Fix:** Pass the parsed header through the status callback, or let the final response upgrade an already-recorded status.
```dart
// transport: read retry-after first, then report both
final Duration? retryAfter = /* parse as now */;
onStatus?.call(response.statusCode, retryAfter);

// registry: onStatus: (int status, Duration? wait) => settle(status, wait)
```
Also parse the HTTP-date form of `Retry-After`; `int.tryParse` silently drops it today.

## Warnings

### WR-01: A repository-level timeout leaves the exchange running or queued, and the only snapshot provider passes no cancel token

**File:** `lib/features/catalog/data/repositories/catalogue_search_repository.dart:1315-1330`; `lib/features/catalog/presentation/providers/catalogue_search_provider.dart:707-713`
**Issue:** `_askRemote` uses `Future.timeout(onTimeout: ...)`. The timeout result is shown, but the underlying `source.search` keeps going: nothing cancels the shared `CatalogueCancelToken`, because it is shared by every source of the search. A request that is still queued behind another one in the service's serial queue is dispatched later. It is counted against the service's cadence and stop record, and its answer is thrown away. A Retry then sends a second request. For SATCAT the in-memory memo hides this, but SBDB, Sesame and the Gaia services have no memo.

Separately, `catalogueSearchSnapshotProvider` calls `repository.search(..., isCurrent: ...)` with no `cancel`. Disposal only flips `current`, so queued and active exchanges of a superseded text are never cancelled or aborted. It is unused today (see IN-01), but it is the one path that breaks the "queued work never starts, active work is aborted" rule.
**Fix:** Give each remote call its own child token and cancel it on timeout.
```dart
final CatalogueCancelToken own = CatalogueCancelToken();
cancel.onCancel(own.cancel);
try {
  return await source.search(query, cancel: own, cursorToken: cursorToken).timeout(_remoteTimeout, onTimeout: () {
    own.cancel();
    return catalogueSourceStatus(source.id, query, CatalogueSourceState.timeout, reason: FailureReason.timeout);
  });
}
```
Delete `catalogueSearchSnapshotProvider`, or give it a `CatalogueCancelToken` cancelled in `onDispose`.

### WR-02: A request cancelled after admission is reported to CelesTrak as "offline", which starts a transport backoff

**File:** `lib/features/catalog/data/repositories/catalogue_search_provider_registry.dart:737-741`; `lib/features/catalog/data/repositories/celestrak_orbit_client.dart:820-837`
**Issue:** When a SATCAT job is cancelled between `policy.admit` (which counts it and writes the record) and the dispatch, the registry reports `reportNoAnswer(..., OrbitTransportFault.offline)` as a way to un-count the request. In `CelestrakOrbitClient.reportNoAnswer`, `fault == offline` also calls `_backOff()`: `_transportFailures++` and `_offlineUntil = now + 5s·2ⁿ`, up to 15 minutes. No request was sent and nothing about the network was learned, yet repeated quick supersessions escalate the wait. The wait then makes `admit` answer `backingOff`, and the GP and active-group paths answer `backingOff` too (`_send` line 1026). The user sees "Satellite search paused" and the Sky Map's saved-group refresh is delayed, with no failure behind either. `admit` awaits a disk write, so the window is real on a slow device.
**Fix:** Add a distinct "never sent" report that un-counts without backing off, for example `Future<void> reportNotSent(operation, parameters)`, and use it in the cancelled-after-admit path.

### WR-03: A superseded search's `finally` clears state that now belongs to the newer search

**File:** `lib/features/catalog/presentation/providers/catalogue_search_provider.dart:968-970, 995-997` (state reset at 1070-1071)
**Issue:** `_supersede()` clears `_retrying` and `_loadingMore` for the new generation. The old generation's `retry()` and `loadMore()` still run their `finally` blocks when their awaited search returns, and they unconditionally do `_retrying.remove(sourceId)` and `_loadingMore = false`. If the newer search has since started its own Retry or Load more, the old finally lets a second one begin in parallel. The `_retrying.add` and `_loadingMore` guards exist to prevent exactly that. The effect is a duplicate request to a rate-limited provider.
**Fix:** Capture the generation and clear only when it still matches.
```dart
} finally {
  if (generation == _generation) _retrying.remove(sourceId);
}
// loadMore: if (generation == _generation) _loadingMore = false;
```

### WR-04: The sky fingerprint is a 32-bit hash used as key equality

**File:** `lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart:156-168, 138-151`
**Issue:** `skyFingerprint` returns `Object.hash(...)` and `CatalogueVisibilityKey` treats two keys as equal when this int is equal. A collision hands one night's classified result to another sky (a different Zone, Moon or cloud). The 64-entry cache keeps collision odds low, but the failure is a silently wrong verdict, not a miss, and the cache lives for the whole run.
**Fix:** Key on the full content, for example a string built from the same fields or `Equatable` over `set.samples`. Alternatively, store the fingerprint source object in the key and compare it by value.

### WR-05: `CelestialObject` equality is by id only, but providers are keyed on the whole object

**File:** `lib/features/catalog/domain/entities/celestial_object.dart:28-33` with `catalogue_detail_sections_provider.dart:189, 207, 333`
**Issue:** `==` compares `id` alone. `catalogueObjectPositionResultProvider`, `catalogueObjectPositionInputKeyProvider` and `catalogueDetailSectionsProvider` are families keyed on the object, and their closures read `object.ra`, `object.dec`, `object.magnitude` and `object.name`. Riverpod reuses the first instance for any later object with the same id. A reload that yields different coordinates, magnitude or name for that id (a newly installed release) keeps showing the old position and the old guidance state until the family entry is evicted. `CatalogueVisibilitySubject` already handles this correctly by listing the fields in its own `props`.
**Fix:** Key these families on a small value type (`id`, `type`, `name`, `magnitude`, `ra`, `dec`), or on the id plus a content hash, and look the object up inside the provider.

### WR-06: A name search has no durable cadence or per-text throttle for SATCAT, SBDB or Sesame

**File:** `lib/features/catalog/data/repositories/celestrak_orbit_client.dart:780-781`; `lib/features/catalog/data/repositories/satcat_discovery.dart:154-160`
**Issue:** `CelestrakOrbitClient.admit` applies the 12-hour per-object interval only when the request carries `CATNR`. A `NAME` request returns `proceed` with nothing recorded, so the interval exists only in `SatcatDiscovery._memo`, a 32-entry in-memory map that is lost on restart and evicted by newer searches. Repeating the same name after a restart, or after 32 other searches, goes to CelesTrak again within 12 hours. SBDB name and Sesame searches have no memo at all. Each is one explicit person action, but Retry, re-submit and a hand-over from the Sky Map (`CatalogueHandoff`, which sets `_submitted = true`) make repeats cheap.
**Fix:** Record name requests in the same durable `sent` map under a hashed key such as `satcat:name:<sha256(lowercased text)>`, with the same cadence and the same pruning in `_save`. Add a short in-memory hold for the JPL and Sesame name searches.

## Info

### IN-01: Dead and stale code

**File:** `catalogue_search_provider.dart:707-713`; `catalogue_detail_sections_provider.dart:96-128, 318-330`
**Issue:** `catalogueSearchSnapshotProvider` has no reader (see WR-01 for why that matters). `CatalogueGuidanceSection.pill` has no reader, and the `CatalogueGuidanceState.verdictPending` doc still says the verdict is "a later plan of this phase" although `catalogueVisibilityProvider` now computes it.
**Fix:** Remove the provider and the `pill` getter, and update the `verdictPending` comment.

### IN-02: Detail snapshot budget is measured in characters, and a future timestamp never expires

**File:** `lib/features/catalog/data/owned_cache/catalogue_detail_snapshot.dart:51, 83`
**Issue:** `snapshot.encode().length` counts UTF-16 units against `ownedFetchedMaxBytes ~/ 4`, a byte limit, so multi-byte names can exceed the intended bound. `expired` uses `now.difference(retrievedAt) > maxAge`, so a stored `at` that is far in the future (a wrong device clock when it was written) gives a negative age and never expires.
**Fix:** Measure `utf8.encode(...).length`, and treat `retrievedAt` more than a small skew ahead of `now` as expired.

### IN-03: Doubled screen-reader output on grouped and disabled rows

**File:** `lib/core/design/astr_search.dart:160-169`; `lib/core/design/astr_list.dart:370-378`
**Issue:** `AstrSearchGroup` labels its container with the family name and then renders `AstrSectionHeader(label)` with the same text as a child under `explicitChildNodes: true`, so a screen reader can announce the family twice. The non-pressable `AstrListRow` branch (used by disabled "Search online" rows) sets `Semantics(label: semanticLabel)` without excluding its child text, so the title and subtitle are also read after the combined label. Neither affects Red Mode, which is handled globally by the overlay; the design files use role tokens only (no raw colours).
**Fix:** Wrap the section header in `ExcludeSemantics` inside the group, and use `excludeSemantics: true` on the non-pressable row when a `semanticLabel` is given.

### IN-04: Per-object provider families live for the whole session

**File:** `lib/features/catalog/presentation/providers/catalogue_detail_sections_provider.dart:189, 207, 303, 333`
**Issue:** The position input key, result, state and sections families are not `autoDispose`. Each visited object adds four providers and one cached result that persist until a Recents eviction fires. `invalidateWhenEvicted` only covers objects that have a canonical id and a Recents store. The growth is small but unbounded over a long session.
**Fix:** Use `.autoDispose` for the families, keeping the results alive through the screen's own watchers, or cap with a keep-alive policy.

---

_Reviewed: 2026-12-26_
_Reviewer: Claude (gsd-code-reviewer)_
_Depth: standard_
