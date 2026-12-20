---
phase: "17"
slug: "iss-tracking-in-objects"
status: draft
nyquist_compliant: false
wave_0_complete: false
created: "2026-12-20"
---

# Phase 17 — Validation Strategy

## Test Infrastructure

| Property | Value |
|---|---|
| Framework | Flutter unit and widget tests, Python reference tooling, and the existing website checks |
| Quick run | `flutter test --no-pub test/features/catalog/data/services/satellite_observing_test.dart test/features/catalog/data/repositories/orbit_provider_client_test.dart` |
| Regression run | `flutter test --no-pub test/features/catalog test/features/astronomy test/core/engine` |
| Sampling latency | Measure during execution and record alongside the results |

## Sampling Rate

- Run the narrow verification command for each task and the relevant regression suite after each wave.
- Before phase verification, run the phase comparison against pinned inputs, Flutter analysis and regression tests, and the website checks in the order specified in `website/AGENTS.md`.
- Measure actual feedback runtimes during execution. Capture windows and human dispositions are tracked separately from fast test latency.

## Per-Task Verification Map

| Task ID | Wave | Requirement | Threat Ref | Test type | Automated command | Status |
|---|---:|---|---|---|---|---|
| 17-01-01 | 1 | ISS-04 | T-17-01 | tracer | `python3 scripts/ephemeris/qualify_iss_orbit.py self-test` | Pending |
| 17-01-02 | 1 | ISS-04 | T-17-01 | auto | `python3 scripts/ephemeris/qualify_iss_orbit.py inventory` | Pending |
| 17-02-01 | 1 | ISS-01 | T-17-02 | tracer | `flutter analyze lib/features/catalog/presentation/screens/catalog_screen.dart lib/features/catalog/data/repositories/catalog_repository_impl.dart && flutter test --no-pub test/features/catalog/presentation/screens/iss_objects_route_test.dart && node website/scripts/sync-source.mjs && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod)` | Pending |
| 17-02-02 | 1 | ISS-01 | T-17-02 | auto | `flutter analyze lib/features/catalog/data/repositories/catalog_repository_impl.dart && flutter test --no-pub test/features/catalog/presentation/screens/iss_objects_route_test.dart test/features/catalog/data/owned_cache/catalogue_recents_test.dart && node website/scripts/sync-source.mjs && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod)` | Pending |
| 17-03-01 | 1 | ISS-02, ISS-04 | T-17-03 | tracer | `flutter analyze lib/core/providers/iss_observer_site_provider.dart && flutter test --no-pub test/core/providers/iss_observer_site_provider_test.dart test/core/engine/ephemeris/observer_layer_test.dart` | Pending |
| 17-03-02 | 1 | ISS-02, ISS-04 | T-17-03 | auto | `flutter analyze lib/core/providers/iss_observer_site_provider.dart && flutter test --no-pub test/core/providers/iss_observer_site_provider_test.dart test/features/dashboard/presentation/providers/observer_elevation_provider_test.dart` | Pending |
| 17-04-01 | 1 | ISS-04 | T-17-04 | tracer | `flutter analyze lib/features/catalog/data/repositories/celestrak_orbit_client.dart && flutter test --no-pub test/features/catalog/data/repositories/orbit_provider_client_test.dart` | Pending |
| 17-04-02 | 1 | ISS-04 | T-17-04 | auto | `flutter analyze test/features/catalog/data/repositories/orbit_provider_client_test.dart test/features/catalog/data/services/catalogue_orbit_integration_test.dart && flutter test --no-pub test/features/catalog/data/repositories/orbit_provider_client_test.dart test/features/catalog/data/services/catalogue_orbit_integration_test.dart` | Pending |
| 17-05-01 | 2 | ISS-02, ISS-03 | T-17-05 | tracer | `python3 scripts/ephemeris/generate_iss_visibility_reference.py --check && node website/scripts/check-iss-visibility.mjs && flutter analyze lib/features/catalog/data/services/iss_pass_visibility.dart && flutter test --no-pub test/features/catalog/data/services/iss_pass_visibility_test.dart test/features/catalog/data/services/satellite_observing_test.dart && node website/scripts/sync-source.mjs && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod)` | Pending |
| 17-05-02 | 2 | ISS-02, ISS-03 | T-17-05 | auto | `python3 scripts/ephemeris/generate_iss_visibility_reference.py --check && node website/scripts/check-iss-visibility.mjs && flutter analyze lib/features/catalog/data/services/iss_pass_visibility.dart && flutter test --no-pub test/features/catalog/data/services/iss_pass_visibility_test.dart && node website/scripts/sync-source.mjs && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod)` | Pending |
| 17-06-01 | 3 | ISS-02, ISS-03, ISS-04 | T-17-06 | tracer | `flutter analyze lib/core/design/astr_list.dart && cmp website/content/flutter/astr_list.dart lib/core/design/astr_list.dart && flutter test --no-pub test/core/design/astr_list_test.dart && node website/scripts/sync-source.mjs && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod)` | Pending |
| 17-06-02 | 3 | ISS-02, ISS-03, ISS-04 | T-17-06 | auto | `node website/scripts/sync-source.mjs && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod)` | Pending |
| 17-06-03 | 3 | ISS-02, ISS-03, ISS-04 | T-17-06 | auto | `cmp website/content/flutter/astr_list.dart lib/core/design/astr_list.dart && flutter analyze lib/core/design/astr_list.dart && flutter test --no-pub test/core/design/astr_list_test.dart` | Pending |
| 17-07-01 | 4 | ISS-02, ISS-04 | T-17-07 | tracer | `flutter analyze scripts/ephemeris/validate_iss_orbit.dart && python3 scripts/ephemeris/qualify_iss_orbit.py self-test && python3 scripts/ephemeris/qualify_iss_orbit.py compare --report` | Pending |
| 17-07-02 | 4 | ISS-02, ISS-04 | T-17-07 | checkpoint:decision | `python3 scripts/ephemeris/qualify_iss_orbit.py compare --report` | Pending |
| 17-07-03 | 4 | ISS-02, ISS-04 | T-17-07 | auto | `flutter analyze lib/features/catalog/data/services/satellite_observing.dart && python3 scripts/ephemeris/qualify_iss_orbit.py compare --require-qualified && flutter test --no-pub test/features/catalog/data/services/satellite_observing_test.dart && node website/scripts/sync-source.mjs && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod)` | Pending |
| 17-08-01 | 5 | ISS-02, ISS-03, ISS-04 | T-17-08 | tracer | `flutter analyze lib/features/catalog/presentation/providers && flutter test --no-pub test/features/catalog/presentation/providers/iss_tracking_provider_test.dart` | Pending |
| 17-08-02 | 5 | ISS-02, ISS-03, ISS-04 | T-17-08 | auto | `flutter analyze lib/features/catalog/presentation/providers && flutter test --no-pub test/features/catalog/presentation/providers/iss_tracking_provider_test.dart test/features/catalog/data/services/catalogue_orbit_integration_test.dart` | Pending |
| 17-09-01 | 6 | ISS-01, ISS-02, ISS-03, ISS-04 | T-17-09 | tracer | `flutter analyze lib/features/catalog/presentation && flutter test --no-pub test/features/catalog/presentation/screens/iss_objects_route_test.dart && node website/scripts/sync-source.mjs && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod)` | Pending |
| 17-09-02 | 6 | ISS-01, ISS-02, ISS-03, ISS-04 | T-17-09 | auto | `flutter test --no-pub test/features/catalog/presentation/screens/iss_objects_route_test.dart test/features/catalog/presentation/screens/object_detail_screen_test.dart && flutter analyze lib/features/catalog && node website/scripts/sync-source.mjs && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod)` | Pending |
| 17-10-01 | 7 | ISS-01, ISS-02, ISS-03, ISS-04 | T-17-10 | tracer | `python3 scripts/ephemeris/generate_iss_visibility_reference.py --check && node website/scripts/check-iss-visibility.mjs && flutter test --no-pub test/features/catalog/data/services/iss_pass_visibility_test.dart && node website/scripts/sync-source.mjs && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod)` | Pending |
| 17-10-02 | 7 | ISS-01, ISS-02, ISS-03, ISS-04 | T-17-10 | checkpoint:decision | `flutter test --no-pub test/features/catalog/data/repositories/orbit_provider_client_test.dart` | Pending |
| 17-10-03 | 7 | ISS-01, ISS-02, ISS-03, ISS-04 | T-17-10 | auto | `flutter analyze lib && flutter test --no-pub test/features/astronomy test/features/catalog test/core/engine && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod)` | Pending |

## Wave 0 Requirements

Existing Flutter, Python and website checks supply infrastructure. Every new test path or comparator is created by the first task that verifies it. The matched capture ledger begins in 17-01. Real reference eligibility and owner dispositions gate production enablement independently of fixtures.

## Manual-Only Verifications

| Behavior | Requirement | Test instructions |
|---|---|---|
| ISS detail legibility and interaction | ISS-02, ISS-03, ISS-04 | Review the existing Objects detail route and website examples at narrow and desktop widths. Capture screenshots of expanded passes and unavailable states. Check keyboard or screen-reader labels, red overlay, and reduced motion. |
| Independent orbit evidence and use terms | ISS-04 | Confirm the reference provenance, uncertainty, date coverage, and provider-policy disposition before enabling an age limit or automated recovery. Record the actual comparison or explicit blocker. |

## Validation Sign-Off

- [ ] Every plan task has an automated command or an explicit prerequisite for its evidence.
- [ ] Verification commands run without watch mode and cover adjacent tasks in every wave.
- [ ] Real mid-phase and final verification results are recorded.

**Approval pending.**
