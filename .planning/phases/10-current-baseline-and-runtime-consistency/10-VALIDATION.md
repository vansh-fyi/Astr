---
phase: "10"
slug: "current-baseline-and-runtime-consistency"
status: draft
nyquist_compliant: false
wave_0_complete: false
created: "2026-10-31"
---

# Phase 10 — Validation Strategy

Planning contract only. No behavior tests, analysis, builds or visual checks have been run for this phase. Planner must replace the provisional map with exact plan/task/wave references; checker must review continuity and missing fixtures.

## Test Infrastructure

| Property | Value |
|---|---|
| Framework | Existing Flutter test / Riverpod overrides; website TypeScript/static/build/HTTP checks |
| Config | pubspec.yaml; website/package.json |
| Quick command | `flutter test test/features/context/astr_context_test.dart test/core/providers/observer_selection_provider_test.dart` |
| Full suite | `flutter test --reporter expanded` |
| Runtime | Not measured; measure during execution, never claim a historical runtime |

## Sampling Rate

After every task, run focused behavioral tests and analysis for changed Flutter code, sync affected source mirrors and run applicable website verification. No three consecutive tasks without automated verification. Each wave runs its cross-surface regression group. Before verify-work, run the complete Flutter suite, analysis and full website sequence; keep any failure or unrun check open.

Website order from `website/AGENTS.md`: source sync, `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod`. Isolate build output from owner's active servers. Runtime and feedback latency are unmeasured; target focused feedback under 120 seconds, split long checks if required without omitting them.

## Per-Task Verification Map

All commands are planning contracts, not executed behavior evidence. New fixtures are created by their owning task before its verify command. No test framework install is required.

| Task | Wave | Requirements | Threat Ref | Test type / secure behavior | Automated command | Fixture status | Result |
|---|---|---|---|---|---|---|---|
| 10-01-01 | 1 | DOC-01/02/03; RUN-01/02 | T-10-01 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/dashboard/presentation/widgets/conditions_card_test.dart test/core/design/astr_widgets_test.dart test/core/design/token_mirror_test.dart` | existing | pending |
| 10-01-02 | 1 | DOC-01/02/03; RUN-01/02 | T-10-01 | docs/source/evidence; current-input / ownership / honest outcome | `git diff --check` | existing | pending |
| 10-02-01 | 2 | DOC-01/02; RUN-01/02 | T-10-03 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/core/services/device_location_service_test.dart test/features/splash/domain/services/smart_launch_controller_test.dart` | existing | pending |
| 10-02-02 | 2 | DOC-01/02; RUN-01/02 | T-10-03 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/context/astr_context_test.dart test/features/context/presentation/widgets/location_sheet_test.dart` | existing | pending |
| 10-03-01 | 2 | DOC-01/02/03; RUN-01 | T-10-05 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/core/design/astr_feedback_test.dart test/core/design/token_mirror_test.dart` | existing | pending |
| 10-03-02 | 2 | DOC-01/02/03; RUN-01 | T-10-05 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/core/design/astr_feedback_test.dart test/core/design/red_mode_components_test.dart` | existing | pending |
| 10-04-01 | 3 | DOC-01/02; RUN-01 | T-10-07 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/context/astr_context_test.dart test/features/context/observer_lifecycle_test.dart` | new fixture created in this task | pending |
| 10-04-02 | 3 | DOC-01/02; RUN-01 | T-10-07 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/context/observer_lifecycle_test.dart test/features/context/presentation/widgets/location_sheet_test.dart` | new fixture created in this task | pending |
| 10-05-01 | 4 | DOC-01/02; RUN-01 | T-10-09 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/context/gps_reminder_test.dart` | new fixture created in this task | pending |
| 10-05-02 | 4 | DOC-01/02; RUN-01 | T-10-09 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/context/gps_reminder_test.dart test/features/context/presentation/widgets/gps_recovery_host_test.dart test/core/design/astr_feedback_test.dart` | new fixture created in this task | pending |
| 10-06-01 | 3 | DOC-01/02/03; RUN-01 | T-10-11 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/core/design/astr_widgets_test.dart test/core/design/token_guard_test.dart test/core/design/token_mirror_test.dart` | existing | pending |
| 10-06-02 | 3 | DOC-01/02/03; RUN-01 | T-10-11 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/core/design/astr_screen_test.dart test/core/design/font_assets_test.dart test/core/design/token_mirror_test.dart` | existing | pending |
| 10-07-01 | 5 | DOC-01/02; RUN-01/02 | T-10-12 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/app/bootstrap_test.dart test/core/design/astr_screen_test.dart` | new fixture created in this task | pending |
| 10-07-02 | 5 | DOC-01/02; RUN-01/02 | T-10-12 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/splash/presentation/splash_screen_test.dart test/features/splash/presentation/initialization_provider_test.dart test/app/router/startup_routing_test.dart test/features/splash/domain/services/smart_launch_controller_test.dart` | new fixture created in this task | pending |
| 10-07-03 | 5 | DOC-01/02; RUN-01/02 | T-10-12 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/splash/presentation/splash_screen_test.dart test/app/router/startup_routing_test.dart test/features/dashboard/presentation/pages/home_screen_test.dart` | new fixture created in this task | pending |
| 10-08-01 | 6 | DOC-01/02; RUN-01/02 | T-10-15 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/dashboard/presentation/providers/weather_provider_test.dart test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart test/features/dashboard/presentation/providers/visibility_race_test.dart test/features/dashboard/data/repositories/cached_weather_repository_test.dart` | existing | pending |
| 10-08-02 | 6 | DOC-01/02; RUN-01/02 | T-10-15 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/core/design/astr_feedback_test.dart test/core/design/astr_widgets_test.dart test/core/design/token_mirror_test.dart` | existing | pending |
| 10-08-03 | 6 | DOC-01/02; RUN-01/02 | T-10-15 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/dashboard/presentation/widgets/home_sky_hero_test.dart test/features/dashboard/presentation/pages/home_screen_test.dart test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart` | existing | pending |
| 10-09-01 | 7 | DOC-01/02; RUN-01/02 | T-10-17 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/dashboard/presentation/widgets/conditions_card_test.dart test/features/dashboard/presentation/widgets/moon_mini_card_test.dart test/features/dashboard/presentation/widgets/visibility_mini_card_test.dart` | existing | pending |
| 10-09-02 | 7 | DOC-01/02; RUN-01/02 | T-10-17 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/dashboard/presentation/widgets/conditions_graph_test.dart test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart test/features/dashboard/presentation/widgets/celestial_detail_sheet_test.dart test/features/dashboard/presentation/widgets/hourly_forecast_list_test.dart` | existing | pending |
| 10-09-03 | 7 | DOC-01/02; RUN-01/02 | T-10-17 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/dashboard/presentation/providers/tonight_highlights_provider_test.dart test/features/dashboard/presentation/widgets/highlights_feed_test.dart` | existing | pending |
| 10-10-01 | 8 | DOC-01/02; RUN-01/02 | T-10-19 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/forecast/data/forecast_envelope_test.dart` | new fixture created in this task | pending |
| 10-10-02 | 8 | DOC-01/02; RUN-01/02 | T-10-19 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/forecast/presentation/forecast_screen_test.dart test/features/forecast/data/forecast_envelope_test.dart` | new fixture created in this task | pending |
| 10-11-01 | 9 | DOC-01/02; RUN-01/02 | T-10-21 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/catalog/data/repositories/catalog_repository_impl_test.dart test/features/catalog/presentation/providers/object_detail_notifier_test.dart` | existing | pending |
| 10-11-02 | 9 | DOC-01/02; RUN-01/02 | T-10-21 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test test/features/catalog/presentation/providers/object_input_state_test.dart test/features/catalog/presentation/screens/object_detail_screen_test.dart test/features/catalog/presentation/widgets/visibility_graph_widget_test.dart` | new fixture created in this task | pending |
| 10-12-01 | 10 | DOC-01/02/03; RUN-01/02 | T-10-23 | docs/source/evidence; current-input / ownership / honest outcome | `npm --prefix website run check` | existing | pending |
| 10-12-02 | 10 | DOC-01/02/03; RUN-01/02 | T-10-23 | docs/source/evidence; current-input / ownership / honest outcome | `npm --prefix website run check` | existing | pending |
| 10-12-03 | 10 | DOC-01/02/03; RUN-01/02 | T-10-23 | behavior/unit/widget; current-input / ownership / honest outcome | `flutter test --reporter expanded ; git diff --check` | existing | pending |

Every runnable command has an adjacent `<fails_when>` in its plan. Shared visual/behavior bundles run full website checks in addition to these focused checks. See each plan for exact test expectations and actual-results reporting.

## Wave 0 Requirements

Existing infrastructure is available; new behavior fixtures must be created in their owning slice before running verification:

- Controlled-clock lifecycle boundary and explicit picker/permission interruption tests.
- Location platform fake for GPS disabled, denial, acquisition timeout excluding prompt time.
- Persistent GPS reminder tests: Ignore/dismissal distinction, restart, ten-minute timing, coalescing, condition recheck, stale response and persistence failure.
- Startup/router readiness and optional-service failure tests independent of animation.
- Shared ring/star/skeleton widget states, focus, layout and static reduced motion.
- Cross-surface changed-input first-frame, progressive independent facts, quiet refresh and envelope/recovery tests.

## Manual-Only Verifications

| Behavior | Requirement | Instructions |
|---|---|---|
| Shared components and startup | DOC-01/02, RUN-01 | Review desktop and narrow website screenshots, app simulator states, reduced motion, 200% text, Red Mode, focus/dismissal and modal overlap. Record actual surfaces/evidence. |
| Real OS prompt/lifecycle integration | RUN-01 | Permission, settings, picker, short switch and genuine return paths. Automated fake-clock cases supplement actual runtime inspection. Physical-device release qualification remains Phase 20. |
| Developer accounts/testing lead time | Roadmap prerequisite | Record known/unknown status without secrets; consult official prerequisites when execution inventory runs. No submission authorized. |
| Evidence and scoped commits | DOC-02/03 | Inspect actual evidence and changed paths; never stage .planning or root CLAUDE.md; separate website/app commits. |

## Validation Sign-Off

- [ ] Exact plan/task verification map complete
- [ ] All task automated checks and failing directions reviewed
- [ ] No three consecutive tasks without automated verification
- [ ] New test fixtures explicitly created before use; no watch flags
- [ ] Full suite/analysis/site/visual results recorded, unrun checks open
- [ ] Nyquist compliance audited

**Approval:** pending
