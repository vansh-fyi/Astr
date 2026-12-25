---
phase: 18-extensive-catalogue-discovery-and-observing-details
verified: 2026-12-26T00:00:00Z
status: gaps_found
score: 3/5 must-haves verified
covered_files:
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-01-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-01-SUMMARY.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-02-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-02-SUMMARY.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-03-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-03-SUMMARY.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-04-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-04-SUMMARY.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-05-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-05-SUMMARY.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-06-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-06-SUMMARY.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-07-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-07-SUMMARY.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-08-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-08-SUMMARY.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-09-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-09-SUMMARY.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-10-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-10-SUMMARY.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-11-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-11-SUMMARY.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-12-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-12-SUMMARY.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-13-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-13-SUMMARY.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-14-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-14-SUMMARY.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-15-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-15-SUMMARY.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-16-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-16-SUMMARY.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-17-PLAN.md
  - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-17-SUMMARY.md
  - docs/catalogue-spec.md
  - docs/data/catalogue-source-matrix.json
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
covered_digest: "v3:sha256:2dfae50fe36ce9297c55e1b643ef1ce657055ea9d2c06689a5cc7fb126db6ed0"
behavior_unverified: 0
overrides_applied: 0
gaps:
  - truth: "Object details and Objects rows disclose when the cloud forecast behind a verdict is a saved (stale) copy (SC3, CAT-08, context D-12 stale state, Asteria disclosure rule)"
    status: failed
    reason: "CatalogueVisibilityKey is (observer, subject, sky fingerprint) only. cloudStale is passed to assembleCatalogueVisibility and stored in the cached science but is not in the key, and the fingerprint covers each hour's cloud.updatedAt, which does not change when a forecast ages fresh to stale without a successful refresh. The scheduler is an app-wide non-autoDispose Provider, so a result cached while fresh (cloudStale=false) is returned unchanged after availability becomes stale. _cloudNote then omits 'Cloud forecast saved N h ago'. The only stale test starts from an already-stale snapshot (catalogue_visibility_provider_test.dart:625), so the fresh-to-stale transition is untested. Matches code review CR-01 (open, not fixed)."
    artifacts:
      - path: "lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart"
        issue: "key built at ~838 omits cloudStale (class at 138); stale computed at 856; cached read in CatalogueVisibilityScheduler.run at ~636"
    missing:
      - "Add cloudStale to CatalogueVisibilityKey (or apply staleness at projection time, outside the cached science)"
      - "A test that moves the same sky from fresh to stale and expects the saved-copy note on a row and on the detail card"
human_verification:
  - test: "Clear each discovery operation with the owner (sesame_name, sesame_designation, vizier_gaia_dr3, esa_gaia_dr3, jpl_sbdb_exact, jpl_sbdb_name, celestrak_satcat_exact, celestrak_satcat_name), then run a permitted live capture per operation (C/2025 R3, a PANSTARRS list, an obscure Gaia ID, a SATCAT record, a Sesame answer)"
    expected: "Exact IDs, names, aliases, prefixes and typos resolve across the declared online corpus; outages show as outage, not as confirmed misses; the matrix flips cells from gated to built"
    why_human: "Provider permission and live capture are the owner's acts. Today the production registry has no clearance and no contact string, so no live discovery request can leave the app. SC1, SC2 and SC4 are met on fixtures only."
  - test: "Run Objects search and detail with TalkBack and VoiceOver, with a hardware keyboard, at 200% text on a 320 wide device, and under Red Mode on a device"
    expected: "Spoken group and status text is single and correct (watch review IN-03 doubled output), Search key submits, focus order is sane, no page overflow (a known 18 px overflow at 320 wide and 200% text is unlocated), quiet info pill is legible in Red Mode"
    why_human: "Only fixture screenshots and widget-test semantics exist. No device, screen-reader or Red Mode hardware evidence was produced (18-VALIDATION.md leaves the visual and accessibility box unchecked)."
  - test: "Open a non-ISS satellite detail page and judge the two pills (Brightness unknown, Orbit accuracy not yet verified)"
    expected: "One pill per D-09 and 18-10, or an owner decision that two are acceptable"
    why_human: "Design call recorded as a finding in 18-13 and not fixed."
---

# Phase 18: Extensive catalogue discovery and observing details Verification Report

**Phase Goal:** Replace the static-list experience with complete declared search and progressive observing guidance.
**Verified:** 2026-12-26
**Status:** gaps_found
**Re-verification:** No, initial verification

All evidence here is fixture-only. No provider operation has owner clearance, and no live capture, device, TalkBack, VoiceOver or Red Mode hardware check exists. Nothing below is claimed beyond that.

## Goal Achievement

### Observable Truths (ROADMAP success criteria)

| # | Truth | Status | Evidence |
|---|-------|--------|----------|
| 1 | People find exact IDs/designations, names, aliases, prefixes and typo candidates across the declared online corpus; numeric suggestions need explicit choice; outages are never confirmed misses | PARTIAL, owner-gated (human_needed) | Search stack is built and wired: `catalogue_search.dart` classifier, `catalogue_search_repository.dart`, `catalogue_search_provider.dart` controller, `catalog_screen.dart` and `sky_search.dart` consume it. Absence cache holds only validated complete misses; ambiguous numeric entries are explicit. The 4 targeted test files pass (161 passed, 9 skipped captures, 0 failed). But `catalogueSearchProviderRegistryProvider` clears no operation and sets no contact string, so no online provider is ever contacted. The matrix itself records 14 family/mode cells gated, 26 open, 0 built for whole declared scope. "Across the declared online corpus" is not achievable at runtime today. |
| 2 | Bundled Popular metadata, cleared providers and bounded index portions merge by stable identity, with visible scope/completeness, truncation, offline and per-provider states | VERIFIED on fixtures, PARTIAL live | `catalogue_prefix_store.dart` (hash-verified, release id validated), repository merge, per-source status/retry/loadMore in the controller, `astr_search.dart` group/status components with mirrored website copy (`cmp` identical per 18-13). "Cleared providers" is an empty set today, so the provider arm is exercised only by scripted transports. |
| 3 | Details show identity first then position, events and guidance progressively; unknown photometry and unavailable calculations explicit; Objects rows show rating and local window from the same guidance with distinct Not visible, Too cloudy, unavailable | FAILED in one reachable path (gap) | Progressive sections: `catalogue_detail_sections_provider.dart`, `object_detail_screen.dart`, `astr_guidance.dart` wired (imports confirmed); `catalogue_visibility_provider.dart` is consumed by both `catalog_screen.dart` and `object_detail_screen.dart`; visibility test and detail screen test pass. Distinct states are covered by tests. Defect: CR-01 above. The stale-forecast disclosure that these surfaces are built to show is dropped when a result cached while fresh is reused after the forecast becomes stale. Confirmed by reading the key class, the key build and the app-wide scheduler cache. |
| 4 | Deep/obscure, ambiguous, fragment/hyperbolic, unsupported-kernel and stale-orbit cases reconcile against the declared corpus; a first slice does not stand in for full coverage | VERIFIED as honest reconciliation, not as coverage (human_needed) | `docs/data/catalogue-source-matrix.json` `reconciliation`: 8 families x 5 modes (40 cells), 10 operations, 16 cases, 6 gates, 17 open items. `catalogue_matrix_check.py --check` and `astr_catalogue_paths.py --check` re-run here: ok. 7 of 16 release cases are built on fixtures; 7 gated; 2 open (hyperbolic: no SPK ID path; ISS gates, CAT-07 open). The phase refuses to claim coverage it lacks; the coverage itself is not there. |
| 5 | Component pages, source/coverage matrix and runtime match, including keyboard/screen-reader and narrow-layout states | PARTIAL (human_needed) | Mirrors: 18-13 records four `cmp` identical, `sync-source --check` 150 copies, website chain rc 0 (not re-run here). Keyboard, semantics and 320/200% states are asserted by widget tests only. No screen reader, hardware keyboard or device run. Known open: unlocated 18 px overflow at 320 wide and 200% text, detail graph title breaks inside a word, quiet info pill faint in Red Mode (contrast unmeasured), review IN-03 possible doubled spoken output. |

**Score:** 3/5 truths verified (2 and 4 as fixture-level verified; 3 failed in a reachable path; 1 and 5 are owner/device gated). Counting strictly, the status cannot be `passed`.

### Required Artifacts

| Artifact | Status | Details |
|----------|--------|---------|
| `lib/features/catalog/domain/identity/catalogue_search.dart` | VERIFIED | exists, substantive, imported by registry, repository, discovery adapters |
| `catalogue_search_provider_registry.dart`, `fixed_sky_discovery.dart`, `sbdb_discovery.dart`, `satcat_discovery.dart` | VERIFIED (wired) | referenced by repository and search provider; production registry has no clearance by design |
| `catalogue_prefix_store.dart`, `catalogue_release_reader.dart` | VERIFIED | consumed by repository and search provider |
| `astr_glass.dart`, `astr_search.dart`, `astr_list.dart`, `astr_guidance.dart` | VERIFIED | consumed by Objects and detail screens; website mirrors reported byte-identical (18-13, not re-run) |
| `catalogue_visibility.dart`, `catalogue_visibility_provider.dart` | PARTIAL | wired to rows and detail; CR-01 cache-key defect |
| `catalogue_detail_sections_provider.dart`, `object_detail_screen.dart` | VERIFIED | progressive sections wired |
| `docs/data/catalogue-source-matrix.json`, `scripts/catalogue_matrix_check.py` | VERIFIED | checker passes; reconciliation block present |

`verify.artifacts` returned all_passed for every plan. `verify.key-links` reported "Target not referenced in source" for the plans' path-string links (the verb matches literal text, not Dart imports); wiring was therefore checked by import grep instead (all links above present).

### Key Link Verification

| From | To | Status |
|------|----|--------|
| search provider -> classifier (`catalogue_search.dart`) | WIRED |
| search provider -> provider registry, SATCAT/SBDB/fixed-sky adapters, prefix store | WIRED |
| `catalog_screen.dart` -> `astr_search.dart`, `catalogue_visibility_provider.dart` | WIRED |
| `object_detail_screen.dart` -> `catalogue_detail_sections_provider.dart`, `catalogue_visibility_provider.dart`, `astr_guidance.dart` | WIRED |
| visibility provider -> shared scheduler cache -> science with `cloudStale` | WIRED but key omits `cloudStale` (gap) |

### Behavioral Spot-Checks

| Behavior | Command | Result | Status |
|----------|---------|--------|--------|
| Visibility, search screen, detail screen, search controller | `flutter test --no-pub` on the 4 named test files | 161 passed, 9 skipped (opt-in captures), 0 failed | PASS |
| Matrix and rendered docs agree | `python3 scripts/catalogue_matrix_check.py --check` | ok | PASS |
| Python catalogue contracts | `python3 scripts/astr_catalogue_paths.py --check` | ok | PASS |
| Fresh to stale keeps the saved-copy note | no test exists | n/a | FAIL by code reading (CR-01) |

No third-party service was contacted. Full suites (3912 flutter tests, website chain) were not re-run; 18-13 records them. Bare `flutter analyze` exits 1 with 4195 errors, all in website/content mirrors and archive/ per 18-13 (not re-run).

### Probe Execution

No probe scripts declared. Step 7c: not applicable.

### Requirements Coverage

| Requirement | Source Plans | Description | Status | Evidence |
|-------------|--------------|-------------|--------|----------|
| CAT-03 | 18-01..18-09, 18-13, 18-14 | search exact/name/alias/prefix/typo across declared online corpus | PARTIAL, owner-gated | built on fixtures; no provider cleared; matrix: no cell built for whole scope |
| CAT-04 | 18-01..18-09, 18-13, 18-14 | combine bundled, cleared providers and bounded portions with scope/truncation/offline/failure | PARTIAL | merge and states built; "cleared providers" empty; live behaviour unproven |
| CAT-08 | 18-10..18-13, 18-15..18-17 | progressive detail and rows with distinct states | PARTIAL, gap | built; stale disclosure defect CR-01 |

All three IDs appear in plan frontmatter and in REQUIREMENTS.md (lines 54, 55, 59, traceability 144, 145, 149); no ORPHANED requirement. REQUIREMENTS.md marks all three `[x]` / Complete. That overstates the evidence: it should read as built on fixtures with owner gates open. This verification does not edit REQUIREMENTS.md.

### Anti-Patterns Found

| File | Line | Pattern | Severity | Impact |
|------|------|---------|----------|--------|
| `catalogue_visibility_provider.dart` | 138-151, 838-867 | stale flag outside cache key (CR-01) | BLOCKER | stale-forecast disclosure can vanish; reachable in app |
| `catalogue_search_provider_registry.dart`, `orbit_provider_transport.dart` | 746-767, 253-257 | `Retry-After` never honoured by discovery (CR-02) | WARNING (latent) | no operation cleared today; must be fixed before any clearance |
| `catalogue_search_repository.dart` | 1315-1330 | timeout does not cancel exchange (WR-01) | WARNING | wasted, uncounted-for requests once live |
| `celestrak_orbit_client.dart` | 820-837 | cancelled-after-admit reported as offline, escalates back-off (WR-02) | WARNING | false "paused" state |
| `catalogue_search_provider.dart` | 968-997 | superseded `finally` clears newer flags (WR-03) | WARNING | duplicate request possible |
| `catalogue_visibility_provider.dart` | 156-168 | 32-bit hash as key equality (WR-04) | WARNING | possible wrong verdict on collision |
| `celestial_object.dart` with providers | 28-33 | equality by id, families keyed on object (WR-05) | WARNING | stale position after reload |
| `celestrak_orbit_client.dart`, `satcat_discovery.dart` | 780, 154 | no durable name cadence (WR-06) | WARNING | repeat name searches inside 12 h |
| IN-01..IN-04 | various | dead code, snapshot bytes, doubled semantics, unbounded families | INFO | see 18-REVIEW.md |

Debt-marker scan over the phase's catalog, design, sky_map and script files found no TBD/FIXME unreferenced marker; the two `XXX` hits are Roman-numeral designation data in `lib/features/catalog/data/legacy/natural_satellite_data.dart`, not debt markers. All 12 review findings remain open per 18-REVIEW-DISPOSITION.md.

### Human Verification Required

1. **Owner clearances and live captures.** Clear each of the 8 discovery operations by name, then capture representative answers (C/2025 R3, a PANSTARRS list, an obscure Gaia ID, a SATCAT record, a Sesame answer). Expected: SC1, SC2 and SC4 become true at runtime and the matrix cells move from gated to built. Why human: owner act and live access; none exists.
2. **Screen reader, keyboard and device Red Mode.** TalkBack, VoiceOver, hardware keyboard, 320 wide at 200% text, Red Mode on hardware. Expected: no doubled spoken text, no overflow, legible quiet pill. Why human: only fixture captures exist.
3. **Two pills on a non-ISS satellite detail page.** Owner judges one versus two. Why human: design call.

### Gaps Summary

One gap is a real defect in built behaviour: the stale-forecast disclosure (CR-01) is lost when a classified result cached while the forecast was fresh is reused after the forecast turns stale. It sits on success criterion 3 and requirement CAT-08, is reachable in the shipped app (the scheduler cache is app-wide and the key omits the flag), and has no test for the fresh-to-stale transition. It is a small fix (add `cloudStale` to `CatalogueVisibilityKey`, or apply it at projection time) with one regression test. Phase 19 mentions stale/offline contracts for Objects/detail, but that match is generic, so the gap is not deferred.

Separately, the phase goal ("complete declared search") is not met at runtime because every online discovery operation is uncleared. That is an owner gate, not a code defect, and is reported as human_needed. The work documents this honestly (14 gated, 26 open, 0 fully built) and the checker refuses to promote cells past their evidence. REQUIREMENTS.md marking CAT-03, CAT-04 and CAT-08 as Complete should be reconsidered by the owner against this.

CR-02 (Retry-After) is a hard prerequisite to any provider clearance; WR-01 to WR-06 weaken stale-result and stop-record guarantees and should be triaged before clearance.

---

_Verified: 2026-12-26_
_Verifier: Claude (gsd-verifier)_

## Orchestrator addendum (2026-12-26)

The one blocking gap (CR-01) was fixed in commit 198b8d97 with a regression test that fails without the fix; the catalog and dashboard suites pass (2467 passed, 9 skipped). The report's status above is the verifier's original verdict and was not re-run. What remains is owner or device gated (provider clearance, device/TalkBack/VoiceOver/Red Mode evidence) plus review findings CR-02 and WR-01..WR-06, which stay open. The phase is deliberately NOT marked complete in ROADMAP.
