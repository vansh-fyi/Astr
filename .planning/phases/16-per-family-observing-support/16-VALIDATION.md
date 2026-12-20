---
phase: "16"
slug: "per-family-observing-support"
status: validated
nyquist_compliant: false
wave_0_complete: true
audited: "2026-12-20"
created: "2026-12-19"
---

# Phase 16 Validation Strategy

## Test Infrastructure

Flutter test (pubspec.yaml), Python unittest and website checks (website/package.json). Run each task's focused check and measure runtime during execution.

## Sampling Rate

Run each task's focused check. Run affected regressions per wave, including `flutter test --no-pub test/features/astronomy test/features/catalog` and affected core tests. Run the ordered website checks for website changes. Website output and mirror writers run only in one plan per affected wave: 16-01 in wave 2, 16-07 in wave 5, and 16-08 in wave 6 checks site evidence without editing website sources; any newly qualified public records reopen the owning 16-07 task with exclusive website writers. 16-02 writes app and root scientific docs only. Keep shared website output and mirror directories exclusive during these tasks.

## Per-Task Verification Map

| Task | Wave | Requirement | Threat references | Successful behavior | Automated command | Target availability | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 16-01-01 | 2 | CAT-07 | T-16-01, T-16-02 | Use one evaluated star direction in position, event and trajectory paths | `flutter test --no-pub test/features/astronomy/data && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod)` | Existing infrastructure, task-created focused tests | Green except `--http prod`, not run |
| 16-01-02 | 2 | CAT-07 | T-16-01, T-16-02 | Connect listed objects to the shared evaluator and broaden independent references | `flutter test --no-pub test/features/astronomy/data/fixed_sky_observing_test.dart test/features/catalog/data/services/visibility_service_impl_test.dart test/features/catalog/presentation/screens/object_detail_screen_test.dart && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod)` | Existing infrastructure, task-created focused tests | Green except `--http prod`, not run |
| 16-02-01 | 2 | CAT-07 | T-16-03, T-16-04 | Resolve one real moon and return its own unsupported result | `flutter test --no-pub test/features/catalog/domain/identity test/features/astronomy/ephemeris_boundary_test.dart` | Existing infrastructure, task-created focused tests | Green |
| 16-02-02 | 2 | CAT-07 | T-16-03, T-16-04 | Prove the coverage and identity rules over the moon listing | `flutter test --no-pub test/features/catalog/domain/identity test/features/catalog/data/artifacts` | Existing infrastructure, task-created focused tests | Green |
| 16-03-01 | 3 | CAT-07 | T-16-05, T-16-06 | Calculate one asteroid position and daily crossing from the same solution | `flutter test --no-pub test/features/catalog/data/services/small_body_observing_test.dart` | Existing infrastructure, task-created focused tests | Green |
| 16-03-02 | 3 | CAT-07 | T-16-05, T-16-06 | Qualify conic families and label photometry estimates | `flutter test --no-pub test/features/catalog/data/services/small_body_observing_test.dart` | Existing infrastructure, task-created focused tests | Green |
| 16-04-01 | 3 | CAT-07 | T-16-07, T-16-08 | Find one actual near-Earth geometric pass from an independently verified element set | `flutter test --no-pub test/features/catalog/data/services/satellite_observing_test.dart` | Existing infrastructure, task-created focused tests | Green |
| 16-04-02 | 3 | CAT-07 | T-16-07, T-16-08 | Exercise both deep-space resonance modes and qualify prediction age | `flutter test --no-pub test/features/catalog/data/services/satellite_observing_test.dart` | Existing infrastructure, task-created focused tests | Green |
| 16-05-01 | 3 | CAT-07 | T-16-09, T-16-10, T-16-11 | Fetch one validated asteroid or comet solution by canonical SBDB identity | `flutter test --no-pub test/features/catalog/data/repositories/orbit_provider_client_test.dart` | Existing infrastructure, task-created focused tests | Green |
| 16-05-02 | 3 | CAT-07 | T-16-09, T-16-10, T-16-11 | Fetch matching GP CSV and identity/decay detail without violating provider cadence | `flutter test --no-pub test/features/catalog/data/repositories/orbit_provider_client_test.dart` | Existing infrastructure, task-created focused tests | Green |
| 16-06-01 | 4 | CAT-07 | T-16-12, T-16-13, T-16-14 | Reopen valid orbital data with explicit ownership and preserve exact provider identity after eviction and restart | `flutter test --no-pub test/features/catalog/data/services/catalogue_orbit_integration_test.dart test/features/catalog/data/owned_cache` | Existing infrastructure, task-created focused tests | Green |
| 16-06-02 | 4 | CAT-07 | T-16-12, T-16-13, T-16-14 | Exercise both families through expiry, provider failure and ownership races | `flutter test --no-pub test/features/catalog/data/services/catalogue_orbit_integration_test.dart test/features/catalog/data/owned_cache test/features/catalog/domain/identity && flutter build web --no-pub` | Existing infrastructure, task-created focused tests | Green |
| 16-07-01 | 5 | CAT-07 | T-16-15, T-16-16 | Show one computed observing case and one reasoned missing case in both examples | `flutter test --no-pub test/features/catalog/presentation/observing_family_example_test.dart && node website/scripts/check-observing-families.mjs && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod)` | Existing infrastructure, task-created focused tests | Green except `--http prod`, not run |
| 16-07-02 | 5 | CAT-07 | T-16-15, T-16-16 | Demonstrate the remaining family results and publish qualified windows | `flutter test --no-pub test/features/catalog/presentation/observing_family_example_test.dart && node website/scripts/check-observing-families.mjs && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod) && python3 scripts/catalogue_matrix_check.py --check-mdx && npm --prefix website run check:catalogue` | Existing infrastructure, task-created focused tests | Green except `--http prod`, not run |
| 16-08-01 | 6 | CAT-07 | T-16-17, T-16-18 | Reproduce one supported and one explicit blocked result before any live calls | `python3 scripts/ephemeris/check_observing_family_acceptance.py --self-test` | Existing infrastructure, task-created focused tests | Green |
| 16-08-02 | 6 | CAT-07 | T-16-17, T-16-18 | Confirm native smoke opt-in and revalidate the authoritative reference ledger before any late use | `python3 scripts/ephemeris/check_observing_reference_inputs.py --check-ledger && python3 scripts/ephemeris/check_observing_family_acceptance.py --self-test` | Existing infrastructure, task-created focused tests | Green |
| 16-08-03 | 6 | CAT-07 | T-16-17, T-16-18 | Run approved native smoke, independent science comparisons and final evidence checks | `flutter test --no-pub test/features/astronomy test/features/catalog test/core/engine && python3 scripts/catalogue_matrix_check.py --check-mdx && node website/scripts/sync-source.mjs --check && (cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod) && python3 scripts/ephemeris/check_observing_family_acceptance.py --check` | Existing infrastructure, task-created focused tests | Blocked, deferred: `--check` exit 1 (2 satellite families); other local steps green; `--http prod` and native smoke not run |
| 16-09-01 | 1 | CAT-07 | T-16-19, T-16-20 | Classify one independently qualified control and inventory missing launch inputs | `python3 scripts/ephemeris/check_observing_reference_inputs.py --self-test` | Existing infrastructure, task-created focused tests | Green |
| 16-09-02 | 1 | CAT-07 | T-16-19, T-16-20 | Record approval or the offline path before reference acquisition | `python3 scripts/ephemeris/check_observing_reference_inputs.py --check-ledger` | Existing infrastructure, task-created focused tests | Green |

## Planning Coverage Audit

| Source | Item | Plans |
| --- | --- | --- |
| Roadmap | Launch family capabilities, independent positions/events, explicit invalidity, provenance and Phase 12 gates | 16-01 through 16-08 |
| Requirements | CAT-07 for all family adapters, held limits and discoverable unsupported objects | 16-01 through 16-08 |
| Context | D-01 natural satellite identity and no substitute | 16-02, 16-07 |
| Context | D-02, D-03, D-05 small-body accuracy, unavailable behavior and estimated magnitude | 16-03, 16-06, 16-07 |
| Context | D-04, D-08 owned offline, expiry and decay | 16-04, 16-06, 16-07 |
| Context | D-06, D-07, D-10 both satellite branches, geometric passes and measured age windows | 16-04, 16-07, 16-08 |
| Context | D-09 native live fetching plus policy, cache and rights gates | 16-05, 16-06, 16-08 |
| Context | D-11 real existing fixed-sky events/trajectory, public examples and current screen boundary | 16-01, 16-07 |
| Research | Source-qualified fixed-sky target, SOFA, EOP/height, planetary regressions and v1 compatibility | 16-01, 16-02 |
| Research | Independent model versus prediction evidence, scientific bounds and unavailable cases | 16-03, 16-04, 16-08 |
| Research | JPL contact, CelesTrak stop and cadence, source ownership, web support and private references | 16-05, 16-06, 16-07, 16-08 |
| Research | Safe fixture publication, cross-language parity and example visual review | 16-07, 16-08 |
| Research | Prior input clearance, authoritative natural-satellite directory selection and offline fallback | 16-09, 16-02, 16-08 |

The deterministic edge probe classified CAT-07 as unclassified. The phase gates therefore depend on explicit behavior assertions for uncertain and unavailable results and the independent family-specific comparisons above.

## Wave 0 Requirements

Existing test infrastructure is available. Establish independent references and focused test targets in the tasks that first use them.

## Manual-Only Verifications

| Behavior | Requirement | Why manual | Evidence |
| --- | --- | --- | --- |
| Native provider smoke | CAT-07 | Requires current source clearance, authorized JPL contact and approved native target | `flutter test integration_test/orbit_provider_native_smoke_test.dart -d "$ASTR_ORBIT_SMOKE_DEVICE" --dart-define-from-file="$ASTR_ORBIT_SMOKE_CONFIG"`; evidence covers both exact provider lookups from a clean store with no preseeded identities |
| Science example visuals | CAT-07 | Review changed rendered examples | Reviewed desktop and narrow screenshots |

## CAT-07 Behaviour Coverage

| Behaviour | Automated evidence | Status |
| --- | --- | --- |
| Stars and deep-sky positions and events, M31/M42/M45 OpenNGC centres | `fixed_sky_observing_test.dart` | Green |
| Planets and natural satellites, moons discoverable and unsupported | `natural_satellite_observing_test.dart`, `jpl_observing_ephemeris_test.dart` | Green |
| Asteroids, comets, near-parabolic and hyperbolic orbits, limits, estimated magnitude | `small_body_observing_test.dart` | Green |
| Satellite SGP4/SDP4 and pass calculation, typed refusals | `satellite_observing_test.dart` | Green (passes use a test-only age window) |
| Satellite positions and passes in the product, within a published tolerance and element-age limit | `check_observing_family_acceptance.py --check` | Blocked, deferred by owner |
| Provider fetch, owned offline reopen, expiry, decay | `orbit_provider_client_test.dart`, `catalogue_orbit_integration_test.dart` | Green (fake transport) |
| Public examples and web parity | `observing_family_example_test.dart`, `check-observing-families.mjs` | Green |

## Audit 2026-12-20

- `flutter test --no-pub test/features/astronomy test/features/catalog test/core/engine`: 1044 passed, none skipped. This covers every Flutter file named in the map.
- `flutter build web --no-pub`, ledger self-test and check, acceptance self-test, matrix and moon-snapshot checks, mirror check, observing-families check, `tsc`, lint, both website builds, `npm run check` and `check:catalogue`: all exit 0.
- Acceptance `--check`: exit 1, `CAT-07 OPEN: 2 of 10 families blocked` (both satellite branches).
- Not run: `check -- --http prod` (Clarity hosts not blocked), the native provider smoke (live requests), manual visual review.
- The working tree held uncommitted owner changes (including `pubspec.yaml` and `catalogue_release_reader.dart`) during these runs.
- No tests added: no behaviour was found without one.

## Validation Sign-Off

- [ ] Verify sampling and record measured feedback latency (latency not measured)
- [ ] Record independent reference provenance, date bounds and measured tolerances (none for satellites)
- [x] Verify public fixture clearance
- [x] Record real wave test results

**Approval** Partial. `nyquist_compliant` stays false while the satellite launch behaviour has no passing check.
