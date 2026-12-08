---
phase: 11-astronomy-contract-completion
plan: "08"
subsystem: astronomy
tags: [jpl, de442s, observer, provenance, riverpod]
requires:
  - phase: "11-03"
    provides: Qualified daily events and the WGS84, UTC and kernel coverage policy.
provides:
  - Source-verified astronomy height and observer site before night resolution.
  - Qualified position operations with typed failures and science provenance.
  - Geocentric Moon illumination and elongation with independent time and kernel limits.
affects: ["11-14", "11-11", "AST-01", "AST-02"]
actuals:
  tokens: 15654
  tasks: 2
  commits: 3
plan_head_before: eaafbf947eec3dc50e4e630f16643e109afa53d1
plan_head_after: 423fca01f9acffdf822d50decb7b24a77ec66b9a
commits: 3
tech-stack:
  added: []
  patterns:
    - Snapshot the exact current astronomy site before asynchronous calculations.
    - Share the qualified WGS84 frame and provenance across the position and observing adapters.
key-files:
  created:
    - lib/core/providers/astronomy_observer_site_provider.dart
  modified:
    - lib/core/providers/observer_input_provider.dart
    - lib/features/astronomy/data/jpl_astro_engine.dart
    - lib/features/astronomy/data/jpl_observing_ephemeris.dart
    - lib/features/astronomy/data/jpl_operation_coverage.dart
    - lib/features/astronomy/domain/entities/celestial_position.dart
    - lib/features/astronomy/domain/entities/moon_phase_info.dart
    - lib/features/astronomy/domain/repositories/i_astro_engine.dart
    - lib/features/astronomy/presentation/providers/astro_engine_provider.dart
    - test/features/astronomy/data/jpl_astro_engine_test.dart
    - docs/runtime-contracts.md
    - website/content/planets-sky.mdx
    - website/content/source/lib/core/providers/observer_input_provider.dart
    - website/content/source/lib/features/astronomy/data/jpl_observing_ephemeris.dart
key-decisions:
  - Source-qualified WGS84 height updates the topocentric key at the same coordinates. Weather-grid MSL cannot supply that height.
  - Moon phase checks verified UTC–TAI and the Earth, Moon and Sun kernel chains without invoking the Earth-rotation model.
requirements-completed: [AST-01, AST-02]
coverage:
  - id: D1
    description: The active position provider and qualified observing service share the WGS84 height, target, frame and time policy.
    requirement: AST-01
    verification:
      - kind: integration
        ref: test/features/astronomy/data/jpl_astro_engine_test.dart
        status: pass
    human_judgment: false
  - id: D2
    description: Both supported height modes pass comparison with the independent CSPICE position matrix.
    requirement: AST-02
    verification:
      - kind: integration
        ref: test/features/astronomy/data/jpl_astro_engine_test.dart
        status: pass
      - kind: integration
        ref: dart run scripts/ephemeris/validate_phase11_topocentric.dart assets/ephemeris/de442s.bsp test/fixtures/ephemeris/phase11_topocentric_reference.json
        status: pass
    human_judgment: false
duration: 12min
completed: 2026-12-03
status: complete
---

# Phase 11 Plan 08 · Shared astronomy site and position coverage

The active JPL position engine now shares the qualified daily event adapter’s WGS84 geometry and date limits. A position carries its effective height, source, target identity and model provenance. Moon phase can remain available at the Earth-rotation cutoff because its geocentric calculation uses UTC–TAI and the relevant DE442s segments.

## Execution and commits

Started at 04:33:38 UTC and finished after about 12 minutes. Both tasks are complete across 14 paths.

1. Shared site, geometry and typed position/phase failures in `b51d291`. Planets Sky documentation and source mirrors in `872c5ec`.
2. Actual provider and source-change regression with the runtime caller contract in `423fca0`.

Planning metadata stayed local because `commit_docs` is disabled. AST-01 and AST-02 remain open at the phase level for their remaining plans and integrated verification.

## Task Commits

1. **Task 1: Shared site, typed positions and phase, and website documentation** — `b51d291`, `872c5ec`
2. **Task 2: Provider regression and runtime caller contract** — `423fca0`

## Verification

- The production adapter matched 720 pinned direction cases in each height mode. The offline comparison confirmed maxima of 8.8390″ with verified height and 9.9868″ with assumed 0 m when using measured-orientation reference epochs. Both Python reference generators reproduced their position and event fixtures byte for byte. The standalone Dart validators passed 720 position cases and 52 event windows with 93 crossings.
- The provider integration test changed height at the same coordinates and then changed only its source. It preserved the pending request’s old provenance and withheld that result from the new key. Selecting another place removed the former verified height and used a qualified fallback. The production phase provider retained the same keyed result while the night was pending. The MSL test showed a 4,205 m weather-grid payload stayed outside the astronomy input.
- The final focused Flutter suite passed 23 tests. Scoped analysis passed without findings. The first full suite run recorded an isolated null payload in the unchanged weather network-recovery test while Chrome checks were running. Its isolated 19-test rerun passed. A subsequent full run without concurrent site checks passed 1,533 tests with 12 established skips and zero failures. The iOS debug simulator build passed. No physical-device release checks ran.
- Both website verification runs passed TypeScript, ESLint, webpack, Turbopack, static consistency and production HTTP. All 91 source copies matched, and production Chrome console and server logs were clean. Turbopack retained the existing dynamic filesystem tracing warning. Reviewed Planets Sky at 1,230 × 900 and 390 × 860 with no horizontal overflow. Screenshots are `/tmp/astr-phase11-observer-desktop.png` and `/tmp/astr-phase11-observer-narrow.png`. This plan changed no app visual surface.
- Git diff checks passed. Logs are under `/tmp/astr-phase11-08-*` and the scratch path saved in `/tmp/astr-phase11-08-site-path`.

## Handoff and deviations

`astronomyObserverSiteProvider` depends on the resolved observer and the exact-coordinate `verifiedAstronomyHeightProvider`. The app has no verified device or weather ellipsoidal measurement. It can take a separately verified WGS84 value through that provider. Use `ObserverInputKey.fromAstronomySite` with `JplOperationCoverage.effectiveHeight(site)` to key qualified topocentric requests. Supply the appropriate civil-date or window identity for interval operations. Use `qualifiedAstroEngineProvider` and `getPositionForSite` or `getDeepSkyPositionForSite` when migrating a caller. The legacy `astroEngineProvider` shares the same implementation, and its coordinate-only methods apply the qualified ground-site policy.

Added optional success provenance to the existing `CelestialPosition` and `MoonPhaseInfo` entities. Daily events now call the same coverage-owned frame and provenance builders as positions. These additive files and the observing source mirror are required for common inputs and kept existing interfaces and fixtures compiling.

## Self-Check: PASSED

All 14 changed paths exist, all three scoped commits are reachable from the active branch, and the commit range passes the diff check.
