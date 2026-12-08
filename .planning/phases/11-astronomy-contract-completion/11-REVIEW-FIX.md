---
phase: 11-astronomy-contract-completion
fixed_at: 2026-12-04T12:18:27Z
review_path: .planning/phases/11-astronomy-contract-completion/11-REVIEW.md
iteration: 1
findings_in_scope: 7
fixed: 7
skipped: 0
status: all_fixed
---

# Phase 11: Code Review Fix Report

**Fixed at:** 2026-12-04T12:18:27Z
**Source review:** .planning/phases/11-astronomy-contract-completion/11-REVIEW.md
**Iteration:** 1

**Summary:**
- Findings in scope: 7 (fix scope: Critical and Warning; the 6 Info findings were not attempted)
- Fixed: 7 (WR-01 applied directly after this pass, see its entry)
- Skipped: 0

**Where verification ran:** in the main checkout on `feat/reliability-foundation`. `workflow.use_worktrees` is `false`, so no worktree was created. Each fix was checked with `flutter analyze` on the touched files and `flutter test` on the affected feature folders. After the last fix the full suite passed: `flutter test` gave +1702, ~12 skipped (the FFI-only tests), 0 failed. `flutter analyze` reports no issues on any touched `lib/` file. The remaining `lib/` analyzer output (493 infos and warnings) is all in files these fixes did not touch. `website/scripts/sync-source.mjs --check` passes: all 94 mirrored copies match. Each commit that changed a mirrored `lib/` file also carries its `website/content/source/` copy.

## Fixed Issues

### WR-01: Objects graph silently drops failed Moon/Sun layers; contract says the layer "keeps its own outcome"

**Files modified:** `lib/features/catalog/domain/services/i_visibility_service.dart`, `lib/features/catalog/data/services/visibility_service_impl.dart`, `lib/features/catalog/domain/entities/visibility_graph_data.dart`, `lib/features/catalog/presentation/providers/visibility_graph_notifier.dart`, `lib/features/catalog/presentation/widgets/visibility_graph_widget.dart`, `docs/runtime-contracts.md`, tests; website `object-graph.mdx`, `app-object-graph.tsx`, `playground.tsx`, source copies
**Commit:** b92e27d (app), 616f25d (website)
**Status:** fixed (applied directly at the owner's request, 2026-12-04, after the fixer pass skipped it)
**Applied fix:** Website first: the Object graph page documents the Moon layer's states (one quiet info pill under the axis in the Conditions graph's words, the small replay Retry only for a recoverable curve failure, MOON legend kept as on Home), with a new "Moon curve failed" playground state. Then the app: `moonCurve` returns `AstronomyOutcome<List<GraphPoint>>`; `VisibilityGraphData.moonLayer` keeps it; an errored moonrise day becomes a failed layer instead of being dropped; `VisibilityEventLayer.riseSettled` uses Home's WR-03 rule; `retryVisibilityMoonCurve` reruns only the Moon curve. Six new widget tests; full suite +1707 ~12 passed; website tsc, lint, both builds, check and `check --http prod` passed; screenshots reviewed at 1280 and 500 px. No mocks needed regenerating (`IVisibilityService` has no generated mock).

### CR-01: Home night key (noon frame) does not determine the computed night (sunrise switch), so the same key can show an ended or a different night

**Status:** fixed: requires human verification (this changes product behaviour; see below)
**Files modified:** `lib/features/dashboard/presentation/providers/night_window_provider.dart`, `test/features/dashboard/presentation/pages/home_screen_test.dart`, `test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart`, `test/features/dashboard/presentation/providers/tonight_highlights_provider_test.dart`, `test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart`, `test/features/dashboard/presentation/widgets/conditions_card_test.dart`, `docs/runtime-contracts.md`, `website/content/source/lib/features/dashboard/presentation/providers/night_window_provider.dart`
**Commit:** 72de43b
**Applied fix:** This uses the reviewer's first option. `nightPlotResultProvider` now calls `observingNightForSite(civilDate: key.instant, site)` on the noon-to-noon frame date carried in its key, in place of `observingNightAtSite(instant: observer.selectedDate)`. The computed night is now a pure function of the key, and Home matches the top bar, Objects and Forecast. The documented single rule supports this choice (runtime-contracts.md, "Date selection": the label, verdict, highlights and Forecast cannot disagree, and every night provider keys on `observingFrameDate`). The dashboard test fakes now answer `observingNightForSite` with the same scripted night. A new provider test (sky_verdict_provider_test.dart) covers three things:
- A running session that crosses sunrise keeps the same key and night.
- A fresh launch after sunrise gets that same night.
- From local noon, the key and the night move to the coming frame.

The two runtime-contracts.md paragraphs that named `observingNightAtSite` for Home were updated.
**Human check:** between sunrise and local noon, Home now shows the night that just ended (the frame the top bar already labels), not the coming night. If the owner wants the coming night after sunrise, the alternative is the reviewer's second option: move `observingFrameOf` to a sunrise-based rule on every screen. That is a cross-screen product decision.

### WR-02: Daily altitude peak (shown as TRANSIT) is null whenever the day's maximum falls on an edge sample, so a complete day reads "Transit unavailable"

**Status:** fixed: requires human verification (algorithm change)
**Files modified:** `lib/features/astronomy/data/jpl_observing_ephemeris.dart`, `test/features/astronomy/data/jpl_observing_ephemeris_test.dart`, `website/content/source/lib/features/astronomy/data/jpl_observing_ephemeris.dart`
**Commit:** c17ac60
**Applied fix:** `_peakAltitude` now finds local maxima instead of the single global grid maximum:
- Every 10-minute sample that rises from the one before and does not fall to the one after is a candidate. Edge samples are checked against their one neighbour.
- Each candidate is refined by golden-section search between its neighbouring samples, in the new `_refineMaximum` helper.
- A refinement that lands within 1 s of a window edge is dropped, because it is the slope of a culmination outside the day.
- The highest remaining maximum is returned.

The grid now always includes the window end. The rising check is strict, so a flat curve does not refine every sample. A new test uses a direction on the equator that crosses the Greenwich meridian at about 00:03 UTC on 1 December 2023. It failed on the old code (peak null) and passes now. The existing Sun peak tests are unchanged and pass.
**Not done:** the reviewer also suggested a typed "no culmination inside this day" answer for days with no interior maximum, for example a Moon day that skips its upper transit. That needs a new entity field and new copy for the TRANSIT note, which is a copy decision. Those days still return null and read "Transit unavailable".

### WR-03: Moon-rise "unsettled" check ignores the day-level limitation, so an incomplete Moon day can hide an uncertified rise inside the night without a note

**Status:** fixed
**Files modified:** `lib/features/dashboard/presentation/providers/home_facts_provider.dart`, `test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart`, `website/content/source/lib/features/dashboard/presentation/providers/home_facts_provider.dart`
**Commit:** a762e24
**Applied fix:** `settled` in `nightPlotMoonRisesResultProvider` now switches on the rise slot:
- An indeterminate rise is unsettled.
- A crossings slot is settled only when the day is complete or one of its certified rises falls inside the night.
- A confirmed absence is settled only on a complete day.

A new widget test gives 2 January an unresolved part and only an afternoon rise, outside the night. It asserts the pill "Moonrise unavailable after midnight". The test failed before the fix and passes after it.

### WR-04: Darkness keyed per UTC hour is computed once at whatever minute the hour first ran, so the Moon altitude is up to ~59 minutes stale (comment claims a quiet refresh)

**Status:** fixed
**Files modified:** `lib/features/dashboard/presentation/providers/darkness_provider.dart`, `test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart`, `docs/runtime-contracts.md`, `website/content/source/lib/features/dashboard/presentation/providers/darkness_provider.dart`
**Commit:** 79d52e9
**Applied fix:** `darknessResultProvider` now reads the Moon's position at the keyed UTC hour plus 30 minutes (`key.instant`), not at `observer.selectedDate`. The value is now a pure function of the key. The wrong "refreshed quietly" doc comment was corrected, and the runtime-contracts.md darkness sentence now says "at the middle of the keyed hour". The key is unchanged, so there is no loading flash every few minutes. A new test checks that both 21:02 and 21:58 ask for the Moon at 21:30. The geocentric Moon phase (`moonPhaseResultProvider`) still uses the selected minute within its own hour key. Its drift within an hour is negligible, and it is outside this finding's scope.

### WR-05: `JplAstroEngine` re-reads a malformed kernel on every request, contradicting the documented memoisation policy

**Status:** fixed
**Files modified:** `lib/features/astronomy/data/jpl_astro_engine.dart`, `test/features/astronomy/data/jpl_astro_engine_test.dart`
**Commit:** af7bfd2
**Applied fix:** `JplAstroEngine` now has the same memoised `_ready` policy as `JplObservingEphemeris`:
- Concurrent callers share one load attempt.
- Only a recoverable failure of that attempt is forgotten.
- A `FormatException` or `UnsupportedError` stays memoised.

Both kernel call sites use `_ready`, and `_kernelFailure` uses the shared `_recoverableKernelError`. A new test checks two cases. A malformed loader is read once across six phase and position calls, each reporting a non-recoverable `kernelLoad` failure. A temporary `StateError` is loaded again on the next request. This file is not in the website mirror manifest.

### WR-06: Objects graph "NOW" marker and current-position dot use the wall clock instead of the injected observer clock

**Status:** fixed
**Files modified:** `lib/features/catalog/presentation/widgets/visibility_graph_widget.dart`, `test/features/catalog/presentation/widgets/visibility_graph_widget_test.dart`, `website/content/source/lib/features/catalog/presentation/widgets/visibility_graph_widget.dart`
**Commit:** ed59bfd
**Applied fix:** `_buildGraph` reads `ref.watch(observerClockProvider)()` inside the build path and passes it to `VisibilityGraphPainter.currentTime`, in place of `DateTime.now()`. The one-minute timer is kept and documented as repaint-only. The widget test `host()` helper gained an optional `clock` override, and a new test checks that the painter's `currentTime` equals the injected clock.

---

_Fixed: 2026-12-04T12:18:27Z_
_Fixer: Claude (gsd-code-fixer)_
_Iteration: 1_
