---
phase: "11"
slug: astronomy-contract-completion
status: validated
nyquist_compliant: true
wave_0_complete: true
created: "2026-12-02"
---

# Phase 11 · Validation strategy

## Test infrastructure

| Property | Value |
| --- | --- |
| Framework | Flutter 3.35.1 and `flutter_test`, pinned offline reference fixtures, and website build and consistency checks |
| Configuration | `pubspec.yaml`, `analysis_options.yaml`, and `website/package.json` |
| Quick run | `flutter test --no-pub test/core/engine/ephemeris/horizon_events_test.dart test/features/astronomy/data/jpl_observing_ephemeris_test.dart` |
| Full suite | `flutter test` and scoped `flutter analyze` for changed Dart files |
| Baseline | 207 focused tests passed during research. See `11-RESEARCH.md` for the command and scope. |

## Sampling rate

- After each task, run the closest automated tests, analyze changed Dart targets and run `git diff --check`.
- At each wave boundary, run the full Flutter suite. For each applicable website change, sync source excerpts and run TypeScript, lint, both builds, static consistency and production HTTP checks as specified by `website/AGENTS.md`.
- Run the full phase regression before `$gsd-verify-work 11`. Measure test runtimes during execution.

## Per-task verification map

Each task specifies its primary automated check and any applicable analysis, source, fixture, website and visual checks in its plan. All execution checks ran green on 2026-12-04: full `flutter test` 1696 passed, 12 skipped, 0 failed; both Phase 11 validators exit 0.

| Task | Wave | Requirement | Threat ref | Scope | Principal automated command | Status |
| --- | --- | --- | --- | --- | --- | --- |
| 11-01-01 | 1 | AST-01, AST-02 | T-11-01 | Trace one pinned reference case into the active JPL position path | `dart run scripts/ephemeris/validate_phase11_topocentric.dart assets/ephemeris/de442s.bsp test/fixtures/ephemeris/phase11_topocentric_reference.json` | ✅ Green (2026-12-04) |
| 11-01-02 | 1 | AST-01, AST-02 | T-11-02 | Qualify the target, rotation and height position matrix | `dart run scripts/ephemeris/validate_phase11_topocentric.dart assets/ephemeris/de442s.bsp test/fixtures/ephemeris/phase11_topocentric_reference.json` | ✅ Green (2026-12-04) |
| 11-02-01 | 1 | AST-01, AST-02 | T-11-03 | Trace one independent narrow crossing pair to the production search | `dart run scripts/ephemeris/validate_phase11_events.dart assets/ephemeris/de442s.bsp test/fixtures/ephemeris/phase11_event_reference.json` | ✅ Green (2026-12-04) |
| 11-02-02 | 1 | AST-01, AST-02 | T-11-04 | Expand event qualification across civil windows and target classes | `dart run scripts/ephemeris/validate_phase11_events.dart assets/ephemeris/de442s.bsp test/fixtures/ephemeris/phase11_event_reference.json` | ✅ Green (2026-12-04) |
| 11-03-01 | 2 | AST-01, AST-02 | T-11-05 | Trace a typed daily event through real observer inputs and one production JPL adapter | `flutter test --no-pub test/features/astronomy/data/jpl_observing_ephemeris_test.dart test/features/astronomy/ephemeris_boundary_test.dart` | ✅ Green (2026-12-04) |
| 11-03-02 | 2 | AST-01, AST-02 | T-11-05 | Distinguish per-slot uncertainty from absence and whole-operation failure | `flutter test --no-pub test/features/astronomy/data/jpl_observing_ephemeris_test.dart test/features/astronomy/ephemeris_boundary_test.dart` | ✅ Green (2026-12-04) |
| 11-08-01 | 3 | AST-01, AST-02 | T-11-06 | Share verified heights, time scales and independent operation limits across the adapters | `flutter test --no-pub test/features/astronomy/data/jpl_astro_engine_test.dart test/features/astronomy/data/jpl_observing_ephemeris_test.dart` | ✅ Green (2026-12-04) |
| 11-08-02 | 3 | AST-01, AST-02 | T-11-06 | Exercise the active position provider with shared site identity across selection changes | `flutter test --no-pub test/features/astronomy/data/jpl_astro_engine_test.dart test/features/astronomy/data/jpl_observing_ephemeris_test.dart` | ✅ Green (2026-12-04) |
| 11-14-01 | 4 | AST-01, AST-02 | T-11-07 | Trace a qualified full-night request through the actual observing adapter | `flutter test --no-pub test/features/astronomy/domain/logic/observing_night_logic_test.dart test/features/astronomy/data/jpl_observing_ephemeris_test.dart` | ✅ Green (2026-12-04) |
| 11-14-02 | 4 | AST-01, AST-02 | T-11-07 | Extend qualified trajectory and retry paths on the same observing service | `flutter test --no-pub test/features/astronomy/data/jpl_observing_ephemeris_test.dart test/features/astronomy/domain/logic/observing_night_logic_test.dart` | ✅ Green (2026-12-04) |
| 11-04-01 | 5 | AST-01 | T-11-08 | Trace an actual daily event through the new boundary into the Home Conditions card | `flutter test --no-pub test/features/dashboard/presentation/widgets/conditions_card_test.dart test/core/design/astr_widgets_test.dart test/core/design/token_mirror_test.dart` | ✅ Green (2026-12-04) |
| 11-04-02 | 5 | AST-01 | T-11-09 | Exercise bounded event-slot disclosure and local recovery in Home | `flutter test --no-pub test/features/dashboard/presentation/widgets/conditions_card_test.dart test/core/design/astr_widgets_test.dart test/core/design/token_mirror_test.dart` | ✅ Green (2026-12-04) |
| 11-09-01 | 6 | AST-01 | T-11-15 | Trace a qualified Moon event into its card and celestial sheet | `flutter test --no-pub test/features/dashboard/presentation/widgets/moon_mini_card_test.dart` | ✅ Green (2026-12-04) |
| 11-09-02 | 6 | AST-01 | T-11-15 | Prove that Moon details retain valid facts through coverage and selection changes | `flutter test --no-pub test/features/dashboard/presentation/widgets/celestial_detail_sheet_test.dart test/features/dashboard/presentation/widgets/conditions_card_test.dart` | ✅ Green (2026-12-04) |
| 11-10-01 | 7 | AST-01 | T-11-16 | Trace a valid geometric curve through the Home Conditions graph with an indeterminate event marker | `flutter test --no-pub test/features/dashboard/presentation/widgets/conditions_graph_test.dart test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart` | ✅ Green (2026-12-04) |
| 11-10-02 | 7 | AST-01 | T-11-16 | Verify Home graph night and local failure distinctions | `flutter test --no-pub test/features/dashboard/presentation/widgets/conditions_graph_test.dart test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart` | ✅ Green (2026-12-04) |
| 11-11-01 | 8 | AST-01 | T-11-17 | Trace one qualified night through Home guidance from the shared site | `flutter test --no-pub test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart` | ✅ Green (2026-12-04) |
| 11-11-02 | 8 | AST-01 | T-11-17 | Carry qualified inputs to the remaining Home astronomy callers | `flutter test --no-pub test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart test/features/dashboard/presentation/providers/tonight_highlights_provider_test.dart` | ✅ Green (2026-12-04) |
| 11-05-01 | 9 | AST-01 | T-11-10 | Trace daily object rise/set from the qualified engine into the existing detail rows | `flutter test --no-pub test/features/catalog/presentation/providers/object_input_state_test.dart test/features/catalog/presentation/screens/object_detail_screen_test.dart` | ✅ Green (2026-12-04) |
| 11-05-02 | 9 | AST-01 | T-11-10 | Keep object list and detail event projections consistent across selection changes | `flutter test --no-pub test/features/catalog/presentation/providers/object_input_state_test.dart test/features/catalog/presentation/screens/object_detail_screen_test.dart` | ✅ Green (2026-12-04) |
| 11-12-01 | 10 | AST-01 | T-11-11 | Trace a valid object visibility curve through the actual route with an indeterminate optional event | `flutter test --no-pub test/features/catalog/domain/services/visibility_service_test.dart` | ✅ Green (2026-12-04) |
| 11-12-02 | 10 | AST-01 | T-11-11 | Prove Object graph no-night, computed-empty and genuinely recoverable states | `flutter test --no-pub test/features/catalog/presentation/widgets/visibility_graph_widget_test.dart test/features/catalog/presentation/providers/object_input_state_test.dart test/features/catalog/data/services/visibility_service_impl_test.dart` | ✅ Green (2026-12-04) |
| 11-06-01 | 11 | AST-01 | T-11-12 | Trace one unsupported astronomy date through the Forecast repository and screen | `flutter test --no-pub test/features/forecast/data/forecast_envelope_test.dart test/features/forecast/presentation/forecast_screen_test.dart` | ✅ Green (2026-12-04) |
| 11-06-02 | 11 | AST-01 | T-11-12 | Document and verify Forecast local state and real shared recovery behavior | `flutter test --no-pub test/features/forecast/presentation/forecast_screen_test.dart test/features/forecast/data/forecast_envelope_test.dart test/core/design/token_mirror_test.dart` | ✅ Green (2026-12-04) |
| 11-07-01 | 12 | AST-01, AST-02 | T-11-13 | Exercise and retain a real typed route with the nullable compatibility path removed | `flutter test --no-pub test/features/astronomy/ test/features/astronomy/ephemeris_boundary_test.dart test/features/catalog/data/services/visibility_service_impl_test.dart test/features/splash/presentation/initialization_provider_test.dart test/navigation/navigation_test.dart` | ✅ Green (2026-12-04) |
| 11-07-02 | 12 | AST-01, AST-02 | T-11-13 | Reconcile active event access in startup, generated fakes and source examples | `flutter test --no-pub test/features/astronomy/data/jpl_observing_ephemeris_test.dart test/features/astronomy/ephemeris_boundary_test.dart test/features/splash/presentation/initialization_provider_test.dart test/navigation/navigation_test.dart` | ✅ Green (2026-12-04) |
| 11-13-01 | 13 | AST-01, AST-02 | T-11-14 | Trace the active release geometry and events to both offline references | `dart run scripts/ephemeris/validate_phase11_topocentric.dart assets/ephemeris/de442s.bsp test/fixtures/ephemeris/phase11_topocentric_reference.json` | ✅ Green (2026-12-04) |
| 11-13-02 | 13 | AST-01, AST-02 | T-11-14 | Confirm and record full active app, documentation and scientific acceptance | `dart run scripts/ephemeris/validate_phase11_topocentric.dart assets/ephemeris/de442s.bsp test/fixtures/ephemeris/phase11_topocentric_reference.json` | ✅ Green (2026-12-04) |

The new Dart validators and fixtures are produced in 11-01 and 11-02 before the corresponding checks run. Existing Flutter test targets are extended by the assigned tasks. Mirror verification first runs the strict source copy for missing-original detection, then verifies the resulting copies.

### Source coverage audit

| Source | Scope | Plans |
| --- | --- | --- |
| ROADMAP · Phase 11 goal | Qualified active JPL contract, honest caller outcomes, preserved JPL identity and documentation | 11-01 through 11-14 |
| REQUIREMENTS · AST-01 | Typed events and explicit indeterminate slots, confirmed absence, qualified date/frame/height, local failure and all affected caller states | 11-02 through 11-14 |
| REQUIREMENTS · AST-02 | Independent evidence, target IDs, limits, approved kernel and no Swiss | 11-01, 11-02, 11-03, 11-07, 11-08, 11-13, 11-14 |
| RESEARCH | Position/rotation/height, independent crossing topology, offline reproduction, caller coverage and exact keys | 11-01, 11-02, 11-03, 11-07, 11-08, 11-11, 11-13, 11-14 |
| RESEARCH | Home, Objects, Forecast, functioning examples and actual checks | 11-04, 11-05, 11-06, 11-09, 11-10, 11-11, 11-12, 11-13 |
| CONTEXT | D-01 through D-04 · typed event slots and independently useful data | 11-03, 11-04, 11-05, 11-06, 11-09, 11-10, 11-12, 11-14 |
| CONTEXT | D-05 through D-07 · event convention, grazing topology and geometric graphs | 11-02, 11-03, 11-04, 11-05, 11-10, 11-12, 11-13 |
| CONTEXT | D-08 through D-10 · verified and qualified fallback heights, local unsupported height | 11-01, 11-03, 11-04, 11-05, 11-06, 11-08, 11-09, 11-10, 11-11, 11-12, 11-14 |
| CONTEXT | D-11 through D-14 · certified time policy, full-window coverage and independent date selection | 11-01, 11-02, 11-03, 11-06, 11-08, 11-10, 11-11, 11-12, 11-13, 11-14 |
| UI-SPEC | All 26 explicit state requirements and the component value/documentation rule | E1 and E3 in 11-04, E2 in 11-12, E4 in 11-06 |

The requirement edge classifier could not classify AST-01 or AST-02. Their unresolved classification is recorded in 11-03. Concrete manually identified boundary predicates are covered in execution checks and remain subject to actual evidence.

## Wave 0 requirements

- [x] Repeatable baseline and the initial end-to-end acceptance case for the first plan.
- [x] Regression cases for local-day boundaries, partial coverage, effective height changes and MSL datum handling.
- [x] Independently searched fixture cases for approved planetary IDs and near-grazing event topology. Include a narrow pair and an exact touch in deterministic mathematical tests.
- [x] Explicit commands for the pinned reference tools and expected artifact digests. Keep parity and independent accuracy evidence distinct.

## Manual verification

| Behavior | Requirement | Why manual | Verification |
| --- | --- | --- | --- |
| Existing layout, accurate availability copy, curve and marker behavior, readability and accessibility | AST-01 | Visual and interaction review | Inspect affected real app screens on the simulator and affected examples at desktop and narrow website widths. Exercise supported date, unsupported date, recoverable failure, a single crossing and confirmed absence. |
| Geometric altitude and model assumptions are consistent across documented examples and callers | AST-01, AST-02 | Review of scientific terminology and provenance | Check the affected examples and app states against the qualified coverage table. Record checks and screenshots actually completed. Physical-device timing is Phase 20. |

## Validation sign-off

- [x] Plans assign every task an automated check or an explicit Wave 0 prerequisite.
- [x] Sampling is continuous and avoids watch-mode commands.
- [x] All missing fixtures and test targets have a wave owner.
- [x] Measured feedback latency is recorded.
- [x] Nyquist compliance is verified after implementation.

**Approval** Validated 2026-12-04 (automated coverage complete; Manual verification rows remain manual-only)

## Validation Audit 2026-12-04

| Metric | Count |
|---|---|
| Gaps found | 0 |
| Resolved | 0 |
| Escalated | 0 |
