---
phase: 11-astronomy-contract-completion
verified: 2026-12-06T12:40:00Z
status: passed
score: 64/64 must-haves verified
covered_files: [".planning/phases/11-astronomy-contract-completion/11-01-PLAN.md",".planning/phases/11-astronomy-contract-completion/11-01-SUMMARY.md",".planning/phases/11-astronomy-contract-completion/11-02-PLAN.md",".planning/phases/11-astronomy-contract-completion/11-02-SUMMARY.md",".planning/phases/11-astronomy-contract-completion/11-03-PLAN.md",".planning/phases/11-astronomy-contract-completion/11-03-SUMMARY.md",".planning/phases/11-astronomy-contract-completion/11-04-PLAN.md",".planning/phases/11-astronomy-contract-completion/11-04-SUMMARY.md",".planning/phases/11-astronomy-contract-completion/11-05-PLAN.md",".planning/phases/11-astronomy-contract-completion/11-05-SUMMARY.md",".planning/phases/11-astronomy-contract-completion/11-06-PLAN.md",".planning/phases/11-astronomy-contract-completion/11-06-SUMMARY.md",".planning/phases/11-astronomy-contract-completion/11-07-PLAN.md",".planning/phases/11-astronomy-contract-completion/11-07-SUMMARY.md",".planning/phases/11-astronomy-contract-completion/11-08-PLAN.md",".planning/phases/11-astronomy-contract-completion/11-08-SUMMARY.md",".planning/phases/11-astronomy-contract-completion/11-09-PLAN.md",".planning/phases/11-astronomy-contract-completion/11-09-SUMMARY.md",".planning/phases/11-astronomy-contract-completion/11-10-PLAN.md",".planning/phases/11-astronomy-contract-completion/11-10-SUMMARY.md",".planning/phases/11-astronomy-contract-completion/11-11-PLAN.md",".planning/phases/11-astronomy-contract-completion/11-11-SUMMARY.md",".planning/phases/11-astronomy-contract-completion/11-12-PLAN.md",".planning/phases/11-astronomy-contract-completion/11-12-SUMMARY.md",".planning/phases/11-astronomy-contract-completion/11-13-PLAN.md",".planning/phases/11-astronomy-contract-completion/11-13-SUMMARY.md",".planning/phases/11-astronomy-contract-completion/11-14-PLAN.md",".planning/phases/11-astronomy-contract-completion/11-14-SUMMARY.md","NOTICE","docs/astronomy-replacement.md","docs/data/astronomy-phase-11-event-qualification.json","docs/data/astronomy-phase-11-qualification.json","docs/runtime-contracts.md","docs/session-handoff.md","lib/app/router/scaffold_with_nav_bar.dart","lib/core/design/astr_graph.dart","lib/core/design/astr_nav.dart","lib/core/design/astr_screen.dart","lib/core/design/astr_widgets.dart","lib/core/engine/ephemeris/horizon_events.dart","lib/core/providers/astronomy_observer_site_provider.dart","lib/core/providers/observer_input_provider.dart","lib/features/astronomy/data/jpl_astro_engine.dart","lib/features/astronomy/data/jpl_observing_ephemeris.dart","lib/features/astronomy/data/jpl_operation_coverage.dart","lib/features/astronomy/domain/entities/astronomy_observer_site.dart","lib/features/astronomy/domain/entities/astronomy_outcome.dart","lib/features/astronomy/domain/logic/observing_night_logic.dart","lib/features/astronomy/domain/repositories/i_astro_engine.dart","lib/features/astronomy/domain/services/i_observing_ephemeris.dart","lib/features/astronomy/presentation/providers/astro_engine_provider.dart","lib/features/astronomy/presentation/providers/astronomy_provider.dart","lib/features/astronomy/presentation/providers/observing_ephemeris_provider.dart","lib/features/catalog/data/services/visibility_service_impl.dart","lib/features/catalog/domain/entities/visibility_graph_data.dart","lib/features/catalog/domain/services/i_visibility_service.dart","lib/features/catalog/presentation/providers/rise_set_provider.dart","lib/features/catalog/presentation/providers/visibility_graph_notifier.dart","lib/features/catalog/presentation/screens/catalog_screen.dart","lib/features/catalog/presentation/screens/object_detail_screen.dart","lib/features/catalog/presentation/widgets/object_list_item.dart","lib/features/catalog/presentation/widgets/visibility_graph_widget.dart","lib/features/dashboard/presentation/providers/darkness_provider.dart","lib/features/dashboard/presentation/providers/home_facts_provider.dart","lib/features/dashboard/presentation/providers/night_window_provider.dart","lib/features/dashboard/presentation/providers/prime_view_provider.dart","lib/features/dashboard/presentation/providers/sky_verdict_provider.dart","lib/features/dashboard/presentation/providers/tonight_highlights_provider.dart","lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart","lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart","lib/features/dashboard/presentation/widgets/conditions_card.dart","lib/features/dashboard/presentation/widgets/conditions_graph.dart","lib/features/dashboard/presentation/widgets/moon_mini_card.dart","lib/features/forecast/data/repositories/forecast_repository.dart","lib/features/forecast/presentation/forecast_screen.dart","lib/features/forecast/presentation/providers/forecast_provider.dart","lib/features/profile/presentation/profile_screen.dart","scripts/ephemeris/README.md","scripts/ephemeris/generate_phase11_event_reference.py","scripts/ephemeris/generate_phase11_topocentric_reference.py","scripts/ephemeris/validate_phase11_events.dart","scripts/ephemeris/validate_phase11_topocentric.dart","test/core/design/astr_graph_test.dart","test/core/design/astr_screen_test.dart","test/core/engine/ephemeris/horizon_events_test.dart","test/features/astronomy/data/jpl_astro_engine_test.dart","test/features/astronomy/data/jpl_observing_ephemeris_test.dart","test/features/astronomy/domain/logic/observing_night_logic_test.dart","test/features/astronomy/ephemeris_boundary_test.dart","test/features/catalog/data/services/visibility_service_impl_test.dart","test/features/catalog/data/services/visibility_service_impl_test.mocks.dart","test/features/catalog/domain/services/visibility_service_test.dart","test/features/catalog/domain/services/visibility_service_test.mocks.dart","test/features/catalog/presentation/providers/object_input_state_test.dart","test/features/catalog/presentation/screens/object_detail_screen_test.dart","test/features/catalog/presentation/widgets/visibility_graph_painter_test.dart","test/features/catalog/presentation/widgets/visibility_graph_widget_test.dart","test/features/dashboard/presentation/pages/home_screen_test.dart","test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart","test/features/dashboard/presentation/providers/tonight_highlights_provider_test.dart","test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart","test/features/dashboard/presentation/widgets/celestial_detail_sheet_test.dart","test/features/dashboard/presentation/widgets/conditions_card_test.dart","test/features/dashboard/presentation/widgets/conditions_graph_test.dart","test/features/dashboard/presentation/widgets/moon_mini_card_test.dart","test/features/forecast/data/forecast_envelope_test.dart","test/features/forecast/presentation/forecast_screen_test.dart","test/features/splash/presentation/initialization_provider_test.dart","test/fixtures/ephemeris/phase11_event_reference.json","test/fixtures/ephemeris/phase11_topocentric_reference.json","test/navigation/navigation_test.dart","website/content/components/conditions-card.mdx","website/content/components/conditions-graph.mdx","website/content/components/graph-chrome.mdx","website/content/components/graph-legend.mdx","website/content/components/moon-card.mdx","website/content/components/nav-bar.mdx","website/content/components/object-graph.mdx","website/content/components/readout.mdx","website/content/components/screen.mdx","website/content/components/status.mdx","website/content/flutter/astr_graph.dart","website/content/flutter/astr_nav.dart","website/content/flutter/astr_screen.dart","website/content/flutter/astr_widgets.dart","website/content/planets-sky.mdx","website/content/source/lib/app/router/scaffold_with_nav_bar.dart","website/content/source/lib/core/providers/observer_input_provider.dart","website/content/source/lib/features/astronomy/data/jpl_observing_ephemeris.dart","website/content/source/lib/features/astronomy/domain/logic/observing_night_logic.dart","website/content/source/lib/features/catalog/data/services/visibility_service_impl.dart","website/content/source/lib/features/catalog/presentation/providers/rise_set_provider.dart","website/content/source/lib/features/catalog/presentation/providers/visibility_graph_notifier.dart","website/content/source/lib/features/catalog/presentation/screens/object_detail_screen.dart","website/content/source/lib/features/catalog/presentation/widgets/visibility_graph_widget.dart","website/content/source/lib/features/dashboard/presentation/providers/darkness_provider.dart","website/content/source/lib/features/dashboard/presentation/providers/home_facts_provider.dart","website/content/source/lib/features/dashboard/presentation/providers/night_window_provider.dart","website/content/source/lib/features/dashboard/presentation/providers/prime_view_provider.dart","website/content/source/lib/features/dashboard/presentation/providers/sky_verdict_provider.dart","website/content/source/lib/features/dashboard/presentation/providers/tonight_highlights_provider.dart","website/content/source/lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart","website/content/source/lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart","website/content/source/lib/features/dashboard/presentation/widgets/conditions_card.dart","website/content/source/lib/features/dashboard/presentation/widgets/conditions_graph.dart","website/content/source/lib/features/dashboard/presentation/widgets/moon_mini_card.dart","website/content/source/lib/features/forecast/data/repositories/forecast_repository.dart","website/content/source/lib/features/forecast/presentation/forecast_screen.dart","website/content/source/lib/features/forecast/presentation/providers/forecast_provider.dart","website/src/components/app/app-foundations.tsx","website/src/components/app/app-graphs.tsx","website/src/components/app/app-object-graph.tsx","website/src/components/app/app-ui.css","website/src/components/app/app-widgets.tsx","website/src/components/app/component-playgrounds.tsx","website/src/components/app/playground.tsx"]
covered_digest: "v3:sha256:66e623e9e9ec4dffb92ed7ff4fa2ed13eb76cd20e7f2a0ab0178389d98f88223"
behavior_unverified: 0
overrides_applied: 0
re_verification:
  previous_status: gaps_found
  previous_score: 61/64
  gaps_closed:
    - "ROADMAP SC4: API/science pages, model assumptions and caller behaviour agree (CR-01, Home night follows the documented one-night rule)"
    - "11-11 T1: both Home night routes and site-aware guidance use one qualified observer site and time model (CR-01)"
    - "11-13 T2: existing consumers preserve shared selection and real current events (CR-01)"
    - "AST-01 at the Objects graph caller / 11-04 prohibition: an unsupported or failed Moon layer keeps its own outcome (WR-01)"
  gaps_remaining: []
  regressions: []
---

# Phase 11: Astronomy contract completion Verification Report

**Phase Goal:** Qualify and finish the active JPL interface rather than replace the backend again (B6 / D2 remaining interface and scientific gates).
**Verified:** 2026-12-06T12:40:00Z
**Status:** passed
**Re-verification:** Yes, after gap closure. The previous report (2026-12-04, gaps_found, 61/64) had two gap entries: CR-01, which failed three truths (ROADMAP SC4, 11-11 T1 and 11-13 T2), and WR-01, a partial gap against AST-01 at the Objects-graph Moon layer.

## Goal Achievement

The engine contract was already verified as real in the first pass, and it still holds. `IQualifiedObservingEphemeris` is the only observing route, and every operation returns a sealed `AstronomyOutcome<T>`. `JplOperationCoverage` gates each operation, the CSPICE validators pass again, and Swiss is absent. The two caller defects behind the previous gaps are fixed in the current code, and each fix is covered by a behavioural test that I ran myself.

### Gap re-check (full three-level verification)

| Previous gap | Current code | Behavioural evidence | Result |
|--------------|--------------|----------------------|--------|
| CR-01: Home's night key used the noon frame, but the night was computed with the sunrise switch | `night_window_provider.dart:126-139`. `nightPlotResultProvider` now calls `observingNightForSite(civilDate: key.instant, site)`, so the night is a pure function of its key. `grep` shows `observingNightAtSite` has no production caller left. Home (`night_window_provider.dart:134`) and Objects (`visibility_graph_notifier.dart:76`) use the same call on the frame date. Forecast, the top bar (`scaffold_with_nav_bar.dart`), `home_screen.dart` and `sky_verdict_provider.dart` all key on `observingFrameDate`/`observingFrameOf`. `runtime-contracts.md:237` and `:244` now name `observingNightForSite` on the keyed frame. | `sky_verdict_provider_test.dart` › `the night is the frame its key names, before and after sunrise until local noon (CR-01)`: **1/1 passed**. A running session that crosses sunrise keeps the same key and night. A fresh launch after sunrise gets the same night under the same key. From local noon the key and the night move to the coming frame. The fake answers `scriptedNight(civilDate)`, so the test would catch a return to an instant-based night. | ✓ CLOSED |
| WR-01: the Objects-graph Moon layer collapsed every non-computed outcome into `[]` | `IVisibilityService.moonCurve` and `VisibilityServiceImpl.moonCurve` (lines 77-110) now return `AstronomyOutcome<List<GraphPoint>>`. A mismatch, or any sample without a phase, is a non-recoverable failure, never an empty list. `VisibilityGraphData.moonLayer` keeps that outcome. The notifier (lines 204-221) turns an errored provider into a typed failure instead of using `valueOrNull`, and an errored Moon day becomes a failed `VisibilityEventLayer` (`_settledDay`). `VisibilityGraphWidget.moonNote` names Date unsupported, Needs verified height or Unavailable in one pill. Retry (`retryVisibilityMoonCurve`) is offered only for a recoverable failure and does nothing while a reload is running. `runtime-contracts.md:368` documents this. | `visibility_graph_widget_test.dart` WR-01 group: **5/5 passed** (a recoverable failure keeps the plot and has its own Retry; unsupported, height-required and unrecoverable failures have no Retry; a missing curve and an unknown moonrise share one pill). | ✓ CLOSED |

**On the remedy:** the old report suggested leaving out the MOON legend item when the layer is absent. The fix keeps the MOON legend, as on Home, and names the missing layer in the pill instead. This is documented as an owner design decision in `website/content/components/object-graph.mdx:90` ("The axis and the legend stay, MOON included, and one quiet info Pill…"). The truth under test, that a non-computed Moon layer never reads as no Moon interference, holds, so this is not a gap.

### Observable Truths

| # | Truth | Status | Evidence |
|---|-------|--------|----------|
| SC1 | Public callers distinguish rise/set events, confirmed event absence, unsupported dates and calculation failure, including polar cases | ✓ VERIFIED | Regression check: the sealed outcomes and event slots are unchanged. The UAT auto-coverage rows 11 to 54 pass. The consumer tests for the celestial sheet and Forecast (44/44) pass on the current working tree. |
| SC2 | Time scales, frames, observer height/datum and barycentre semantics are explicit through the engine boundary and its callers | ✓ VERIFIED | Regression check: provenance and site types are unchanged, and `verifiedAstronomyHeightProvider` still never promotes MSL. |
| SC3 | Pinned independent reference comparisons establish supported positions/events and validity limits; Swiss absent | ✓ VERIFIED | Re-run today. `validate_phase11_topocentric.dart` exits 0 on 720 cases, with all 7 classes `passed: true` (max 0.428″ IERS, 8.84″ and 9.99″ UTC policy). `validate_phase11_events.dart` exits 0, with every class `passed: true`. `ephemeris_boundary_test.dart` passes 4/4, and there is no `sweph` in pubspec.yaml. |
| SC4 | API/science pages, source excerpts, model assumptions and caller behaviour agree; physical-device timing reserved for Phase 20 | ✓ VERIFIED (was FAILED) | CR-01 and WR-01 are closed (see above). `runtime-contracts.md` now describes the code as it is. `sync-source.mjs --check` reports 94 source copies matching. `astr_graph.dart`, `astr_screen.dart` and `astr_nav.dart` match their website/content/flutter mirrors byte for byte. |
| 01 (3) | D-08/D-09 height pairs, D-11/D-12 time-error separation, NAIF identities on the DE442s digest | ✓ VERIFIED (3/3) | The validator re-ran green. |
| 02 (4) | D-05 thresholds, D-06 short excursion/touch, D-13 civil windows, incomplete window never certifies | ✓ VERIFIED (4/4) | Regression check. The event validator is green. |
| 03 (3) | Typed daily results, separate gates, site datum and provenance | ✓ VERIFIED (3/3) | Regression check. The artifacts pass. |
| 04 (15) | Home event rows, local status, Retry, 200%, pending on key change | ✓ VERIFIED (15/15) | Regression check. UAT 1 (human) passes. WR-03 now treats a Moon day as settled only when it is complete or has a certified rise inside the night (commit a762e24, with a test). |
| 05 (2) | Objects daily events qualified | ✓ VERIFIED (2/2) | UAT 2 (human) passes. |
| 06 (10) | Forecast local astronomy status, single Retry, date selection independent | ✓ VERIFIED (10/10) | `forecast_screen_test.dart` passes on the working tree, including `unsupported nights keep their astronomy, offer no Retry and leave the date selected`. UAT 3 passes. |
| 07 (2) | One typed provider; legacy projection removed | ✓ VERIFIED (2/2) | The boundary test still rejects the retired methods. |
| 08 (3) | Verified or qualified 0 m height; per-operation eligibility; geocentric phase without rotation | ✓ VERIFIED (3/3) | Regression check. WR-05: `JplAstroEngine` now memoises a malformed kernel (commit af7bfd2, with a test). |
| 09 (2) | Moon rows keep certified facts; phase stays when events unavailable | ✓ VERIFIED (2/2) | UAT 5 passes. |
| 10 (2) | Conditions graph keeps the curve with independent marker status | ✓ VERIFIED (2/2) | UAT 6 passes. |
| 11-T1 | Both Home night routes and site-aware guidance use one qualified observer site and time model | ✓ VERIFIED (was FAILED) | The key and the computation now both use the noon frame. The CR-01 provider test passes. |
| 11-T2 | Unsupported/failed prerequisites stay local; a clipped window cannot supply a whole-night verdict | ✓ VERIFIED | Regression check. UAT 7 passes. |
| 12 (8) | Object visibility: geometric plot, unresolved optional events, no-night vs empty, local status, Retry only recoverable, 200% | ✓ VERIFIED (8/8) | The WR-01 partial gap is closed (5/5 tests). WR-06: the NOW marker reads `observerClockProvider` (`visibility_graph_widget.dart:271`). UAT 4 passes ("A missing Moon layer is named in one pill"). |
| 13-T1 | Every qualified claim traces to pinned comparison data and the unchanged JPL payload; Swiss excluded | ✓ VERIFIED | Validators and boundary test as in SC3. |
| 13-T2 | Existing consumers preserve local availability, real current events, geometric claims, shared selection and per-operation provenance | ✓ VERIFIED (was FAILED) | Home, the top bar, Objects and Forecast now resolve the same night for one frame (CR-01). |
| 14 (2) | Whole-night claims need full eligibility; disjoint unsupported observation; recoverable load failure | ✓ VERIFIED (2/2) | UAT 51 to 54 pass. |

**Score:** 64/64 truths verified (0 present but behaviour-unverified). Both behaviour-dependent truths that previously failed, the CR-01 key/night invariant across sunrise and the WR-01 outcome preservation, are backed by named tests that I ran and that pass.

### Advisory (New Scope, Unevidenced)

None.

### Required Artifacts

I ran `gsd-tools verify.artifacts` on all 14 plans: **34/34 pass** (every plan `all_passed: true`).

| Artifact | Status | Details |
|----------|--------|---------|
| `lib/features/dashboard/presentation/providers/night_window_provider.dart` | ✓ VERIFIED (was WIRED, INCORRECT) | The night is computed from the frame its key names |
| `lib/features/catalog/data/services/visibility_service_impl.dart` | ✓ VERIFIED (was PARTIAL) | `moonCurve` returns a typed outcome |
| `lib/features/catalog/domain/entities/visibility_graph_data.dart` | ✓ VERIFIED | `moonLayer` keeps the outcome. Without a computed curve there are no best-viewing windows, and the pill explains why. |
| `lib/features/catalog/presentation/widgets/visibility_graph_widget.dart` | ✓ VERIFIED | `moonNote` and the scoped Retry. The NOW marker follows the observer clock. |
| All other phase artifacts | ✓ VERIFIED | Unchanged since the first verification. They pass the regression check. |

### Key Link Verification

| From | To | Status | Details |
|------|----|--------|---------|
| sky_verdict_provider, home_facts_provider, observer selection | night_window_provider (`nightPlotStateProvider`) | WIRED (logic defect fixed) | One night per key |
| visibility_graph_widget → visibility_graph_notifier → visibility_service_impl | `moonCurve` outcome | WIRED (was PARTIAL) | Outcome → `withLayers(moonLayer:)` → `moonNote` → pill and Retry |
| `retryVisibilityMoonCurve` | `_moonCurveProvider(interval)` | WIRED | Invalidates only the Moon curve, and only when it is not loading |
| visibility_graph_widget | `observerClockProvider` | WIRED | WR-06 |
| website/content/source mirrors | lib originals | WIRED | 94/94 match |
| All other links from the first verification | | WIRED | Regression check |

### Data-Flow Trace (Level 4)

| Artifact | Data | Source | Real data | Status |
|----------|------|--------|-----------|--------|
| Home verdict, Prime View, highlights | night interval | `observingNightForSite` on the keyed frame | yes, and consistent with the key | ✓ FLOWING (was key-inconsistent) |
| Objects graph Moon layer | `AstronomyOutcome<List<GraphPoint>>` | `altitudeTrajectory` × `getMoonPhaseInfo` | yes when computed. A failure keeps its kind. | ✓ FLOWING (was STATIC on failure) |
| Conditions card event cells | `DayEventSlots` | `dailyEvents` | yes | ✓ FLOWING |
| Forecast night rows | `ForecastDayState` | typed Moon and astronomy facts plus weather | yes | ✓ FLOWING |

### Behavioral Spot-Checks

| Behavior | Command | Result | Status |
|----------|---------|--------|--------|
| CR-01 night across sunrise | `flutter test test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart --plain-name "CR-01"` | +1, all passed | ✓ PASS |
| WR-01 Moon layer outcome | `flutter test test/features/catalog/presentation/widgets/visibility_graph_widget_test.dart --plain-name "WR-01"` | +5, all passed | ✓ PASS |
| Swiss boundary | `flutter test test/features/astronomy/ephemeris_boundary_test.dart` | +4, all passed | ✓ PASS |
| Position qualification | `dart run scripts/ephemeris/validate_phase11_topocentric.dart …` | exit 0, 720 cases, 7/7 classes passed | ✓ PASS |
| Event qualification | `dart run scripts/ephemeris/validate_phase11_events.dart …` | exit 0, all classes passed | ✓ PASS |
| Uncommitted UAT UI changes do not break Phase 11 consumers | `flutter test celestial_detail_sheet_test.dart forecast_screen_test.dart astr_graph_test.dart` | +44, all passed | ✓ PASS |
| Source mirrors | `node website/scripts/sync-source.mjs --check` | 94 copies match | ✓ PASS |
| Full suite | orchestrator regression gate (not re-run, per the one-full-run rule) | 1710 passed, 12 skipped; Worker vitest 18 passed | ✓ PASS (reported) |

### Probe Execution

No `scripts/*/tests/probe-*.sh` is declared or present for this phase. The phase's runnable checks are the two validators above, which I re-ran.

### Requirements Coverage

| Requirement | Source Plans | Description | Status | Evidence |
|-------------|--------------|-------------|--------|----------|
| AST-01 | 01–14 (14 plans) | Callers receive typed event absence/failure and documented time/frame/elevation conventions through the shared interface, incl. polar and unsupported dates | ✓ SATISFIED | The engine boundary is typed. Home's night now follows its documented time convention (CR-01 closed). The Objects Moon layer keeps its typed outcome (WR-01 closed). UAT 54/54. |
| AST-02 | 01, 02, 03, 07, 08, 13, 14 (7 plans) | Active JPL backend kept, independently checked accuracy and validity limits, approved barycentre semantics, truthful provenance, no Swiss | ✓ SATISFIED | The validators re-ran green, the boundary test passes, and there is no sweph. |

There are no orphaned requirements. REQUIREMENTS.md maps only AST-01 and AST-02 to Phase 11, and both appear in the plan frontmatter. **Bookkeeping note:** REQUIREMENTS.md still shows both as `[ ]` with traceability status `Gaps Found` (lines 22, 23, 110, 111). The orchestrator should update them to Complete.

### Anti-Patterns Found

Scope: 57 non-planning files changed since 0a923ab (the fix commits plus the uncommitted UAT UI changes), together with the 104 files from the first verification.

| File | Line | Pattern | Severity | Impact |
|------|------|---------|----------|--------|
| (all scanned files) | — | TBD/FIXME/XXX | none found | — |
| (all scanned files) | — | TODO/HACK/PLACEHOLDER | none found | — |
| jpl_operation_coverage.dart | 25 | Rotation support ends 2027-02-27 | ℹ️ Info | IN-01, a documented product limit, now 83 days away. Topocentric operations will return Date not supported after that date until the coverage is extended. |
| 11-REVIEW-DISPOSITION.md | — | IN-01 to IN-06 still `open` | ℹ️ Info | Info-severity review findings that were not in fix scope. None contradicts a must-have. |
| jpl_observing_ephemeris.dart | `_peakAltitude` | A day without an interior culmination still reads "Transit unavailable" | ℹ️ Info | The remainder of WR-02, recorded in REVIEW-FIX as a copy decision |

The previous Blocker (CR-01) and the Warnings WR-01 to WR-06 are all resolved in the code. I checked each fix commit against the current source, not against its commit message.

### Uncommitted UAT owner changes (checked against Phase 11 must-haves)

| Change | Impact on Phase 11 |
|--------|--------------------|
| Graph legend on the title row (`astr_graph.dart`, mirrored) | Layout only. Legend items are unchanged. The Moon pill and Retry render below the graph as before (WR-01 tests pass). |
| Celestial sheet without the RISE AND SET header and the TIMEZONE readout | The four typed event cells, pill and Retry stay in `AstrEventTimes`, and the times are still read in the place's zone (`celestial_detail_sheet_test` › `times read in the observed place time zone` passes). Only the offset label readout is removed. No must-have requires it. |
| Screen header spacing, scrolling header, nav-bar page clip | Layout only. The Forecast and Settings screens gain `scrollHeader: true`. Forecast tests pass. |
| NOTICE: DE440 removed from planned sources; planets-sky dates the first-check table | Copy now matches what ships (DE442s) and separates the 2026-10-12 checks from the Phase 11 qualification. These were the two minor notes in UAT 8. |

None of these breaks a Phase 11 must-have.

### Prohibitions (judgment-tier)

| Prohibition | LLM-judge verdict (non-authoritative) | Human resolution |
|-------------|----------------------------------------|------------------|
| Agreement with a mathematical reference must not be presented as validation against physical observations | Holds ("model comparison, not observation" in astronomy-replacement, runtime-contracts and planets-sky). The new planets-sky wording dates the old checks and keeps this framing. | UAT 8 and 10: pass (owner-requested check) |
| Weather-grid MSL or an assumed 0 m must not be presented as verified ellipsoidal height | Holds | UAT auto-coverage pass, UAT 8 pass |
| Unavailable or unqualified astronomy must not appear as a confirmed event absence | **Now holds everywhere.** The Objects-graph Moon layer violation (WR-01) is fixed. | UAT 1, 2, 4 and 6: pass (human) |
| An unsupported date must not change the selected date or hide independently supported results | Holds | UAT 3: pass (human) |

### Human Verification Required

None outstanding. 11-UAT.md is complete with 54/54 passing: 10 human checkpoints (device and simulator surfaces, Red Mode, reduced motion, screen readers, 200% text, and website wording) and 44 coverage auto-passes. This covers every human item from the previous report.

### Gaps Summary

There are no gaps. The phase goal is achieved. The active JPL interface is typed and qualified against pinned CSPICE references, and both validators re-ran green today. Provenance is honest, and Swiss stays absent. Both caller-level defects from the first verification are fixed and covered by tests:

- **CR-01:** Home's night is now a pure function of its noon-frame key, the same frame the top bar, Objects and Forecast use.
- **WR-01:** the Objects-graph Moon layer keeps its typed outcome and names a missing layer in one pill, with Retry only when it can help.

AST-01 and AST-02 are both satisfied. The orchestrator should update REQUIREMENTS.md (still `[ ]` / Gaps Found) to Complete.

---

_Verified: 2026-12-06T12:40:00Z_
_Verifier: Claude (gsd-verifier)_
