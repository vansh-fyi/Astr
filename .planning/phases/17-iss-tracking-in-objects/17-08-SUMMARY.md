---
phase: 17-iss-tracking-in-objects
plan: "08"
subsystem: presentation
tags: [iss, riverpod, observing, orbit, owned-cache, weather, clock, test-only-qualification]

requires:
  - phase: 17-iss-tracking-in-objects
    provides: "17-02 identity, 17-03 verified ISS site, 17-04 refusal and recovery contract, 17-05 viewing intervals"
  - phase: 17-iss-tracking-in-objects
    provides: "17-07 is HALTED: no ISS element-age limit is qualified. Built behind the hold on the owner's standing instruction (see Dependency override)"
provides:
  - "issTrackingProvider(objectId): the route-facing, ISS-only projection of position, passes, orbit freshness and forecast cloud, keyed and owned"
  - "IssObserving / issObservingProvider: the station over the real CatalogueDeviceObserving, with the identity check IssPassVisibility lacks"
  - "docs/runtime-contracts.md section 'ISS tracking (Phase 17, plan 08)'"
affects: [17-09, 17-10, iss-orbit-age-limit]

estimate:
  tokens: 15000
  raw_tokens: 15000
  tasks: 2
  confidence: low
actuals:
  tokens: 25250  # chars/4 over the 101066-byte diff of lib, test and docs
  tasks: 2
  commits: 3
plan_head_before: c8499498f7cbc94b209c75f40750d60aa95a6380
plan_head_after: 9bb159c909f300e2a7ef83bbdadd22fb94b88b55
commits: 3

tech-stack:
  added: []
  patterns:
    - "a projection owns one key: place, instant, mode, verified height and element-set identity; a new key is pending in the same frame, a late answer is dropped by generation and by ownership"
    - "a live tick evaluates the held element set only; it never asks a provider and never searches"
    - "forecast annotates classified rows after the fact and can neither add, remove nor reclassify one"

key-files:
  created:
    - lib/features/catalog/presentation/providers/iss_tracking_provider.dart
    - test/features/catalog/presentation/providers/iss_tracking_provider_test.dart
  modified:
    - lib/features/catalog/presentation/providers/catalogue_observing_provider.dart
    - docs/runtime-contracts.md
    - lib/features/catalog/presentation/providers/catalog_notifier.dart
    - lib/features/catalog/presentation/providers/catalog_repository_provider.dart
    - lib/features/catalog/presentation/providers/catalogue_recents_provider.dart
    - lib/features/catalog/presentation/providers/object_detail_notifier.dart
    - website/content/source/lib/features/catalog/presentation/providers/object_detail_notifier.dart

key-decisions:
  - "17-08: no ISS age limit exists in product code. The app as shipped refuses both sections with IssRefusal.orbitUnqualified; every qualified path runs under the test-only SatelliteObserving.withElementAge"
  - "17-08: position goes through CatalogueDeviceObserving (full identity dispatch); predictions go through IssObserving, which repeats the identity and family check IssPassVisibility does not make"
  - "17-08: live window = the first live instant, kept for 6 hours (windowRoll) so adjacent live instants never search again; a pass in progress at a roll reads as clipped at the window start"
  - "17-08: pass cloud is the time-weighted mean of the hourly forecast over the viewing intervals, or the hour holding the geometric peak; one missing hour makes the value unknown, never partial"

requirements-completed: []  # ISS-02, ISS-03 and ISS-04 are NOT complete: no orbit age limit is qualified (17-07 halted) and no screen reads the projection yet

coverage:
  - id: D1
    description: "Position and likely-visible and geometric passes come from one owned element set through the real provider graph and match the independent CSPICE/ERFA control"
    requirement: ISS-02
    verification:
      - kind: integration
        ref: "test/features/catalog/presentation/providers/iss_tracking_provider_test.dart#one qualified snapshot through the real provider graph"
        status: pass
    human_judgment: false
  - id: D2
    description: "Keyed projection: idempotent for equal keys, pinned manual instant, local ticks search nothing, place and instant changes replace the key at once, late answers are dropped"
    requirement: ISS-03
    verification:
      - kind: integration
        ref: "iss_tracking_provider_test.dart#keys, clock and ownership"
        status: pass
    human_judgment: false
  - id: D3
    description: "Orbit epoch and fetch time distinct; offline and provider-stop notices keep the saved set; a new eligible epoch replaces position and passes together; absent or retired visit retains nothing"
    requirement: ISS-04
    verification:
      - kind: integration
        ref: "iss_tracking_provider_test.dart#a saved orbit keeps serving..., #a new eligible element set..., #a visit retired..."
        status: pass
    human_judgment: false
  - id: D4
    description: "Forecast cloud per viewing period or peak never changes a pass or its class; a gap makes it unknown"
    requirement: ISS-03
    verification:
      - kind: integration
        ref: "iss_tracking_provider_test.dart#forecast cloud beside the classification (D-13)"
        status: pass
    human_judgment: false
  - id: D5
    description: "An enabled, qualified ISS element-age limit (D-01, D-02)"
    requirement: ISS-04
    verification: []
    human_judgment: true
    rationale: "17-07 is halted; no limit is qualified and none was assumed. The shipped app refuses."

duration: not measured
completed: 2026-12-21
status: complete
---

# Phase 17 Plan 08: ISS tracking projection Summary

**`issTrackingProvider` now gives the Objects route one owned, keyed ISS result (position, passes with viewing classification, orbit epoch and fetch time, forecast cloud). As the app ships it still reports the typed refusal "orbit accuracy not yet verified": no age limit was invented, and every qualified path is exercised only under a test-only age window.**

## Dependency override

17-08 lists 17-07 in `depends_on`, and 17-07 is **halted** (`17-07-SUMMARY.md`, `docs/iss-orbit-qualification.md`): no ISS element-age limit is qualified. The owner was away and had said to keep going, knowing 17-08 and 17-09 would be built behind the hold. So:

- the provider and its contracts are built and tested;
- product code holds **no** ISS age limit. `SatelliteObserving.qualifiedElementAge` is still empty, and the shipped provider composition answers `IssRefusal.orbitUnqualified` for both position and passes (a test runs the app composition without the override and asserts it, and that no Sun or pass search happens);
- every qualified path runs through the `@visibleForTesting` `SatelliteObserving.withElementAge` (3 days), the way 17-04 did for its recovery policy;
- the real limit is recorded as an **open gate** (below). No rule was weakened and no requirement is marked complete.

## What Was Built

- **`lib/features/catalog/presentation/providers/iss_tracking_provider.dart`** (new). `issTrackingProvider(ObjectId)` is an auto-disposed notifier family keyed by the canonical visit.
  - Another object answers `notTheStation` and asks nothing.
  - For the station it captures the Recents ownership before the element set is asked for, listens to the context, the verified site, the weather revision and a local ticker, and is invalidated by an eviction announcement.
  - One `IssTracking` state: `key`, `isLoading`, `isLive`, `instantUtc`, `IssOrbitDetails` (solution, epoch, fetch time, reopened, refresh failure, `notice`), `position` and `predictions` as `IssAvailable` or `IssUnavailable(IssRefusal)`.
  - Rules: identical key and instant answer from the held projection; a place, instant, mode or height change is pending in the same frame; an answer for an older generation or a retired owner is dropped; a new element set with the same site and window replaces position and passes together; a live tick evaluates the held set only; the live window is anchored and rolls after 6 hours; the element set is re-checked at most once per repository interval (2 hours) or at `retryAt`.
  - `issCloudCover` is the pure annotation: time-weighted mean over viewing intervals, or the peak hour; any missing or invalid hour is unknown.
- **`catalogue_observing_provider.dart`** (modified). `IssObserving` and `issObservingProvider` over the real `catalogueObservingProvider`: `position` through the device service, `predictions` through `IssPassVisibility` after the identity and family check (17-05 left that to this plan), plus the orbit lookup and retain. `issPassVisibilityProvider` builds the classifier from the same `satelliteObservingProvider` and `jplObservingEphemerisProvider` as every other path, so a test override flows through. The identity lookup is now one shared private provider.
- **`docs/runtime-contracts.md`**: section "ISS tracking (Phase 17, plan 08)": activation, inputs, key, instant, key changes, one snapshot, ticks, freshness and notices, typed results, weather, data sent, the as-shipped state.
- **`iss_tracking_provider_test.dart`** (new, 20 tests).

## Task Commits

The two tasks share one provider file whose pieces (key, ownership, tick, orbit recheck, cloud) are interleaved, so they were built and verified together and committed together (see Deviations).

1. **Tasks 1 and 2: provider, observing boundary, tests and contract** - `1de64a3` (feat)
2. **Rule 3: old analyzer findings in the providers directory** - `59b1747` (chore)
3. **Website source copy resync** - `9bb159c` (docs)

`.planning` was not staged. Nothing was pushed.

## Affected Documentation and Surfaces

| Surface | Change |
|---|---|
| Specification | `docs/runtime-contracts.md`, new "ISS tracking" section; one sentence in "Orbit solutions" |
| Website component or API page | none. Provider-only task: no component, page, example or visual changed |
| Manifest copy | `object_detail_notifier.dart` resynced (its copy differs by the removed field); `sync-source.mjs --check`: 130 copies match |
| Visual surface | none; nothing renders this projection yet (17-09) |

## Verification

| Check | Result |
|---|---|
| `flutter analyze lib/features/catalog/presentation/providers` (the plan's command) | exit 0, no issues, after the Rule 3 cleanup |
| `flutter analyze` on the two new files and `catalogue_observing_provider.dart` | no issues |
| `flutter test --no-pub .../iss_tracking_provider_test.dart` | 20 passed |
| Task 2 command: the same with `catalogue_orbit_integration_test.dart` | 63 passed |
| `flutter test --no-pub test/features/catalog` | 802 passed |
| `flutter test --no-pub` (whole suite) | 3139 passed, 12 skipped, 0 failed |
| `node website/scripts/sync-source.mjs --check` | ok, 130 copies match |
| Website `tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check` | all exit 0 (run because a source copy changed) |

Mutation checks, each restored after: keeping a live anchor, dropping the generation and ownership check, dropping the full-coverage rule of the cloud mean, skipping the late-visit retention, republishing instead of reusing an equal key, removing the window roll, zeroing the cloud weighting, and re-keying on every tick each made at least one test fail.

**Not run:** `npm run check -- --http prod` (it requests the production site, and this run's rule is no production request); any device or simulator, Red Mode, large-text or screen-reader check, which concern the screen (17-09).

## Provenance

- The control is `synthetic-greenwich` in `test/fixtures/ephemeris/iss_visibility.json`: a made-up 51.6 degree element set at Greenwich, 18 passes and their viewing intervals computed independently with CSPICE and ERFA in 17-05. The provider's classes, reasons and interval times match it within 1 s, and peak altitudes within 0.01 degrees.
- No provider or Astr endpoint was contacted. The transport, the clocks, the site, the place and the forecast are test doubles; the Hive boxes are real, in a temporary directory.

## Decisions Made

- **Position and passes from one solution, two calls.** Position uses the device service per call (a tick re-runs one SGP4 evaluation); passes use `IssPassVisibility`. Both take the same `SatelliteOrbitInput`, and each carries its `solutionId` so a test (and 17-09) can check they agree.
- **Sections carry a shared refusal.** When a cause is shared (for example no verified height), position and predictions hold the same `IssRefusal`, so a screen shows one pill.
- **Cloud basis.** Viewing period: time-weighted mean over the viewing intervals (clipped ends reach to the pass's or the window's end). Other passes: the forecast hour that holds the geometric peak. This is the executor's reading of "viewing period or peak" in the UI contract, not an owner approval.
- **Live cadence.** One second, injectable. Chosen for smooth values at about 7 km/s; no phone timing was taken.

## Deviations from Plan

**1. [Interpretation] The two tasks were not committed separately.** The provider, ownership, tick, recheck and cloud code are one file, built together; the tracer gate (re-run Task 1's verify before expanding) was met by running the whole file's tests after the first group passed, not by a separate commit. One app commit holds both.

**2. [Rule 3 - Blocking] Old analyzer findings.** The plan's `flutter analyze lib/features/catalog/presentation/providers` exited 1 on findings already in four files (`catalog_notifier.dart`, `catalog_repository_provider.dart`, `catalogue_recents_provider.dart`, `object_detail_notifier.dart`). Fixed in `59b1747` with no behaviour change (`Ref` for deprecated ref types, a tearoff, `show Either`, an unused `Ref` field removed while the constructor keeps its parameter). `object_detail_notifier.dart` is a website source copy, so its copy was resynced (`9bb159c`) and the website checks run.

**3. [Rule 2 - Missing critical] Identity check for predictions.** `IssPassVisibility` checks no identity (17-05). `IssObserving.predictions` repeats the dispatch check: the canonical station ID, the artificial-satellite family and a satellite orbit input.

**4. Files beyond the plan's list:** the four lint files and one website copy (above). `catalogue_observing_impl.dart` was not changed.

## Issues Encountered

- A first reading of the control mapped pass 8 to 19 December; it is on 20 December. The gap test was corrected before commit, and a mutation check now fails if the coverage rule is removed.
- The repository retains a recent's orbit itself, so an explicit retain only matters for a visit that settles while the provider answers. A test now covers that, and a mutation that disables the explicit retain fails it.

## Known Stubs

None. No value is hard-coded to empty; the shipped refusal is a typed result of the real refusal in the satellite service.

## Open Gates

| Gate | State |
|---|---|
| ISS element-age limit (D-01, D-02) | Open. 17-07 is halted; the shipped app refuses. The real limit, or the owner's decision on the 17-07 findings, is needed before any prediction is shown |
| ISS-02, ISS-03, ISS-04 | Not complete (no limit, no screen) |
| Start of the projection before a limit exists (for 17-09 and the owner) | Starting `issTrackingProvider` makes the station's one element-set request (CATNR 25544) even though the app computes nothing. Clearance `orbitSourceApprovalProvider.celestrak` is true, the cadence and stop rules hold, and automatic retry stays off, but a screen may prefer to wait for a limit |
| CelesTrak policy permission for the 500/503 retry (17-04 gate 1) | Open, unchanged |
| `17-UI-SPEC.md` provider-stop sentence "paused until the app is updated" (17-04 gate 2) | Still false for the app's policy; the projection exposes `IssOrbitNotice.paused` only |
| Cloud basis, live cadence and the 6 hour window roll | Executor's choices; need owner review |
| `check -- --http prod`, device, Red Mode, large text, screen reader | Not run |

## Threat Surface

T-17-08 mitigated and tested: the only provider request is the station's catalogue number; the forecast is requested per selected place; a superseded key's answer is dropped. T-17-SC: no package added. No new endpoint, auth path or schema.

## Next Phase Readiness

17-09 can read `issTrackingProvider(canonicalId)` after the visit is recorded and render `position`, `predictions`, `orbit` and the shared refusal. It should show `IssTracking.manoeuvreNote` and decide whether to start the projection at all while the shipped app refuses.

---
*Phase: 17-iss-tracking-in-objects*
*Completed: 2026-12-21*

## Self-Check: PASSED

`iss_tracking_provider.dart` and `iss_tracking_provider_test.dart` exist; commits `59b1747`, `1de64a3` and `9bb159c` are ancestors of HEAD.
