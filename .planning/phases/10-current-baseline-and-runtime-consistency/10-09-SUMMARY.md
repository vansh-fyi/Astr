---
phase: 10-current-baseline-and-runtime-consistency
plan: "09"
subsystem: runtime
tags: [flutter, riverpod, current-input, home, sheets, graphs, highlights, design-system, docs]
status: complete
requires:
  - phase: 10-08
    provides: CurrentInput availability/limits, settledForKey, WeatherGuidanceEligibility, VisibilityState.guidanceFor, weatherInputStateProvider, observingFrameDate, local Retry
provides:
  - home_facts_provider.dart: dayEventsStateProvider, observingNightStateProvider, nightFactsStateProvider, moonPhaseStateProvider, nightMoonStateProvider (NightMoon)
  - weatherHoursInputKeyProvider / weatherHoursResultProvider / weatherHoursStateProvider
  - darknessInputKeyProvider / darknessResultProvider / darknessStateProvider (darknessProvider and the -90 degree Moon fallback removed)
  - primeViewResultProvider / primeViewStateProvider (primeViewProvider removed)
  - tonightHighlightsInputKeyProvider / tonightHighlightsResultProvider / tonightHighlightsStateProvider (tonightHighlightsProvider removed)
  - ConditionsGraph.location and ConditionsGraph.timeLabels; HourlyForecastList.location and .from
  - ConditionsCard.weatherProblem (shared weather wording)
  - AstrTimeCell / AppTimeCell loading and unavailable states; AppConditionsCard times state
affects: [10-10, 10-11, 10-12, Forecast adapters, catalogue riseSetProvider/visibilityGraphProvider (10-11)]
actuals:
  tokens: 72000
  tasks: 3
  commits: 9
plan_head_before: 2833e8c08ea24e31ec382a9c23dad252cfde3660
plan_head_after: 2fb0bf9004377ec6ab7f47e6789a4e9269bb730d
tech-stack:
  added: []
  patterns:
    - "Each Home region, open sheet and graph reads a CurrentInput keyed by exactly the inputs its calculation uses; a new key is pending in the same frame, a same-key reload is quiet"
    - "Derived keyed results (Prime View, highlights, night Moon) check that every awaited input belongs to their own key before using it"
    - "Missing input is a failure with its reason, never a substitute value (no -90 degree Moon, no empty forecast, no empty highlights)"
    - "Times are formatted in the observed place's time zone (observerTime), never the device's"
key-files:
  created:
    - lib/features/dashboard/presentation/providers/home_facts_provider.dart
    - website/content/source/lib/features/dashboard/presentation/providers/home_facts_provider.dart
    - website/content/source/lib/features/dashboard/presentation/providers/darkness_provider.dart
    - website/content/source/lib/features/dashboard/presentation/providers/prime_view_provider.dart
    - website/content/source/lib/features/dashboard/presentation/providers/tonight_highlights_provider.dart
    - website/content/source/lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart
    - website/content/source/lib/features/dashboard/presentation/widgets/highlights_feed.dart
  modified:
    - lib/core/design/astr_widgets.dart
    - lib/features/dashboard/presentation/home_screen.dart
    - lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
    - lib/features/dashboard/presentation/providers/weather_provider.dart
    - lib/features/dashboard/presentation/providers/darkness_provider.dart
    - lib/features/dashboard/presentation/providers/prime_view_provider.dart
    - lib/features/dashboard/presentation/providers/tonight_highlights_provider.dart
    - lib/features/dashboard/presentation/widgets/conditions_card.dart
    - lib/features/dashboard/presentation/widgets/moon_mini_card.dart
    - lib/features/dashboard/presentation/widgets/visibility_mini_card.dart
    - lib/features/dashboard/presentation/widgets/conditions_graph.dart
    - lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart
    - lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart
    - lib/features/dashboard/presentation/widgets/hourly_forecast_list.dart
    - lib/features/dashboard/presentation/widgets/highlights_feed.dart
    - docs/runtime-contracts.md
    - website/content/components/conditions-card.mdx
    - website/content/components/moon-card.mdx
    - website/content/components/visibility-card.mdx
    - website/content/components/conditions-graph.mdx
    - website/content/components/cloud-cover-graph.mdx
    - website/content/components/highlights.mdx
    - website/content/weather-clouds.mdx
    - website/content/planets-sky.mdx
    - website/content/flutter/astr_widgets.dart
    - website/src/components/app/app-widgets.tsx
    - website/src/components/app/playground.tsx
    - website/content/source/manifest.json
key-decisions:
  - "10-09: Every Home card fact, open-sheet region, graph layer and highlight follows a CurrentInput keyed by exactly its inputs: day events (place + local date), observing night, night facts, night Moon, Prime View and highlights (place + frame), weather hours (place), darkness (place + UTC hour), moon phase (UTC hour, geocentric). Astronomy never waits for weather."
  - "10-09: Darkness needs this place's usable zone, the Moon's phase and the Moon's position; the -90 degree Moon fallback is removed and a compatible stale zone counts as usable (D-10)."
  - "10-09: Highlights no longer depend on observerSelectionProvider, so the elevation/weather answer no longer reloads them; failed night or positions are unavailable with a reason, distinct from a computed empty feed."
  - "10-09: Graph labels, hourly rows and celestial sheet times use observerTime; the hourly list starts at the selected time and Now is the hour holding the current instant."
requirements-completed: [DOC-01, DOC-02, RUN-01, RUN-02]
coverage:
  - deliverable: "Keyed Home card facts, times, moon phase and zone (Task 1)"
    human_judgment: false
    verification:
      - {kind: test, ref: "test/features/dashboard/presentation/widgets/conditions_card_test.dart", status: pass}
      - {kind: test, ref: "test/features/dashboard/presentation/widgets/moon_mini_card_test.dart", status: pass}
      - {kind: test, ref: "test/features/dashboard/presentation/widgets/visibility_mini_card_test.dart", status: pass}
  - deliverable: "Keyed open Atmospherics and celestial sheets, graph and hourly list (Task 2)"
    human_judgment: false
    verification:
      - {kind: test, ref: "test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart", status: pass}
      - {kind: test, ref: "test/features/dashboard/presentation/widgets/celestial_detail_sheet_test.dart", status: pass}
      - {kind: test, ref: "test/features/dashboard/presentation/widgets/conditions_graph_test.dart", status: pass}
      - {kind: test, ref: "test/features/dashboard/presentation/widgets/hourly_forecast_list_test.dart", status: pass}
  - deliverable: "Keyed progressive highlights (Task 3)"
    human_judgment: false
    verification:
      - {kind: test, ref: "test/features/dashboard/presentation/providers/tonight_highlights_provider_test.dart", status: pass}
      - {kind: test, ref: "test/features/dashboard/presentation/widgets/highlights_feed_test.dart", status: pass}
  - deliverable: "Website docs, source copies and live examples for the changed regions"
    human_judgment: true
    rationale: "All six ordered website checks pass on narrow index exports for each docs commit, but no state screenshots or 200% text / Red Mode / reduced-motion review were captured in this plan; desktop/narrow and simulator visual review stays open."
duration: 4h 42m
completed: 2026-11-02
---

# Phase 10 Plan 09: Keyed Home cards, open sheets, graphs and highlights Summary

**Every remaining observer-dependent Home region now reads a CurrentInput keyed by exactly the inputs its calculation uses. This covers the card facts and times, the moon phase and zone, the open Atmospherics and celestial sheets, the night graph layers, the hourly rows, darkness, Prime View and tonight's highlights. A new place or date is loading in its first frame, late replies are rejected, same-key refreshes are quiet, and astronomy never waits for weather. Missing inputs are failures with a reason, never a -90 degree Moon, an empty forecast or an empty feed.**

## Performance

- **Duration:** 4h 42m wall clock across three executor runs. The first run stopped on a full disk and the second on a provider quota.
- **Started:** 2026-11-02T05:24:39Z
- **Completed:** 2026-11-02T10:07Z
- **Tasks:** 3 of 3
- **Files changed:** 54, from 2833e8c to 2fb0bf9

## Accomplishments

- **Task 1 (earlier runs):** `home_facts_provider.dart` adds keyed day events, the observing night, night facts and the geocentric moon phase.
  - ConditionsCard, MoonMiniCard and VisibilityMiniCard follow their own keys.
  - AstrTimeCell and AppTimeCell gain loading and unavailable states.
  - A compatible stale zone reads as data, and a measurement is never fabricated as 0 MPSAS.
- **Task 2: Atmospherics sheet.** The sheet reads keyed inputs:
  - the night and the night Moon (`nightMoonStateProvider`: the Moon's curve and its rise inside the night);
  - the day events and the hour's weather;
  - the place's weather hours (`weatherHoursStateProvider`);
  - the Prime View (`primeViewStateProvider`) and the darkness (`darknessStateProvider`).
- **Task 2: weather outage.** An outage keeps the events, the Moon curve and the darkness. The card's weather wording appears beside the readouts, with Retry only when it can help. No night, a failed night and a pending night stay distinct.
- **Task 2: darkness.** It needs this place's usable zone, the Moon's phase and the Moon's position. The -90 degree Moon fallback is removed.
- **Task 2: place time.** ConditionsGraph axis labels, HourlyForecastList rows and CelestialDetailSheet times read in the observed place's time zone.
  - The hourly rows start at the selected time.
  - Now is the hour holding the current instant, compared as instants.
  - A pending celestial sky shows four loading cells.
  - The TIMEZONE readout never shows the phone's offset.
- **Task 3:** `tonightHighlightsStateProvider` is keyed by place and frame on the keyed night, and the `observerSelectionProvider` dependency is gone.
  - A minute tick or a weather answer keeps the rows quietly.
  - A new place is pending at once, and late replies are rejected.
  - Failure, empty and no-night stay distinct.
- **Docs:** `docs/runtime-contracts.md` and the conditions-graph, cloud-cover-graph, weather, planets and highlights pages are updated. The manifest registers darkness_provider, prime_view_provider, celestial_detail_sheet, tonight_highlights_provider and highlights_feed, and the source copies are synced (75 copies match).

## Task Commits

1. **Task 1: Card loading and partial facts**
   - `9d6633d` test(10-09): add failing tests for keyed Home card facts, times and phase
   - `d437564` feat(10-09): key Home card facts, times and moon phase to their own inputs
   - `ab34609` docs(10-09): document keyed Home card facts, times and moon phase
2. **Task 2: Open sheets and graphs**
   - `3e7daec` test(10-09): add failing tests for keyed open sheets and graphs
   - `68da5b4` feat(10-09): key the open Atmospherics and celestial sheets and graphs
   - `b91959c` docs(10-09): document the keyed open sheets, graphs and darkness
3. **Task 3: Progressive highlights**
   - `72711e3` test(10-09): add failing tests for keyed progressive highlights
   - `680e0c4` feat(10-09): key tonight's highlights to the place and night
   - `2fb0bf9` docs(10-09): document the keyed highlights states

There was no REFACTOR commit.

## TDD Evidence

Each RED ran in `/tmp/astr10-09-red`, a HEAD copy with compile-only stubs that keep HEAD semantics.

- **Cards:** `10-09-cards-red.test.cjs` / `-evidence.json`, 8 targets, from an earlier run.
- **Sheets:** `10-09-sheets-red.test.cjs` / `-evidence.json`, 7 targets, RED_EVIDENCE_OK. Each target failed on its planned assertion:
  - London's time cells were still data in Delhi's first frame.
  - The DARKNESS readout was absent on a weather failure.
  - DARKNESS was loading instead of unavailable without the Moon position.
  - The celestial cells read 01:00 instead of 06:30, and data instead of loading.
  - The graph labels read 12:30 instead of 18:00.
  - The hourly list was empty because it filtered by the device clock.
- **Highlights:** `10-09-highlights-red.test.cjs` / `-evidence.json`, 2 targets, RED_EVIDENCE_OK.
  - The provider kept the previous place's value through the reload (line 217).
  - The feed showed loading after a same-night minute tick.
- **GREEN:** focused tests pass, and the full suite passes (`timeout 900 flutter test`: +1115, 12 skipped). `flutter analyze` reports no errors; the remaining warnings were already there.

## Website Checks

All six ordered checks passed on narrow index exports: tsc, lint, build, build:turbo, check and check --http prod. `node_modules` and `.next` were removed after each run.

- `ab34609` re-verified on HEAD: `scratchpad/10-09-t1web-recheck/`, ALL_OK. The earlier pre-commit run in `10-09-t1web/` had also passed.
- Task 2 docs: `scratchpad/10-09-t2web/`, ALL_OK.
- Task 3 docs: `scratchpad/10-09-t3web/`, ALL_OK, with 75 source copies matching.

## Decisions Made

- **Keys.**
  - Day events: place and local date.
  - Observing night, night facts, night Moon, Prime View and highlights: place and frame.
  - Weather hours: place only.
  - Darkness: place and UTC hour.
  - Moon phase: UTC hour, because it is geocentric.
- **Night moonrise.** It is the Moon's rise from either civil date the night spans, kept only if it falls inside the night. The calls are the same ephemeris calls as the visibility graph, so no new model is introduced.
- **Darkness and stale zones.** Darkness treats a compatible stale zone as usable, matching `guidanceFor` and D-10. HEAD treated stale as an error.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing critical] Device-time and selection-blind time handling**
- **Found during:** Task 2.
- **Issue:**
  - `HourlyForecastList` filtered rows and picked Now by the device clock's local fields.
  - The graph and the celestial sheet formatted the instants' own UTC or device fields.
  - The TIMEZONE readout fell back to the device offset.
- **Fix:**
  - Times go through `observerTime` for the place.
  - The hourly rows start at the selected time, and Now compares instants.
  - TIMEZONE is loading until the place resolves.
- **Commit:** `68da5b4`

**2. [Rule 3 - Blocking] Removed providers' consumers**
- **Found during:** Tasks 2 and 3.
- **Issue:** `darknessProvider`, `primeViewProvider` and `tonightHighlightsProvider` were replaced by keyed providers.
- **Fix:**
  - The `darknessProvider` override was removed from `conditions_card_test.dart`, a file outside the task list.
  - The sheet and feed tests now drive the real keyed providers over scripted skies.
- **Commits:** `68da5b4`, `72711e3`

**3. [Rule 1 - Bug] Highlights reloaded on weather**
- **Found during:** Task 3.
- **Issue:** Through `observerSelectionProvider` → `observerElevationProvider`, every elevation or weather answer and every minute tick reloaded the highlights and flashed loading.
- **Fix:** The highlights read the keyed observing night directly.
- **Commit:** `680e0c4`

**Unlisted files:**
- `weather_provider.dart`, `home_facts_provider.dart`, `darkness_provider.dart` and `prime_view_provider.dart` hold the keyed inputs the sheet needs.
- `docs/runtime-contracts.md` was updated.
- New source copies were registered for darkness_provider, prime_view_provider and celestial_detail_sheet.

**Total deviations:** 3 auto-fixed (1 Rule 1, 1 Rule 2, 1 Rule 3). **Impact:** each was needed for correctness or compilation. No new dependency, no formula change, and no change to cache schemas.

### Scope notes

- **Owner hunks left unstaged.** Only the 10-09 hunks of `conditions-graph.mdx`, `cloud-cover-graph.mdx` and `manifest.json` were staged, through `hunks.py pick` and `git apply --cached --unidiff-zero`. The owner's GraphTheme/token edits and the manifest deletions stay in the working tree. Nothing under `.planning/` and no root CLAUDE.md was staged.
- **Untracked owner files, edited in place and not committed:**
  - `website/content/components/hourly-forecast.mdx`: one paragraph on `HourlyForecastList` place time, the selected start, Now by instant, loading and the unavailable copy.
  - `website/content/components/readout.mdx`: one paragraph on the keyed weather readouts and the independent darkness.
  - Committing either file would publish unrelated owner work.
- **Left for 10-11:**
  - The catalogue's `riseSetProvider`, `visibilityGraphProvider` and `locationOffsetLabelProvider`. The celestial sheet still reads them; only its formatting and loading states changed.
  - The visibility graph widget's own `hourlyForecastProvider` read.
- **No shared variant extension in Tasks 2 and 3.** The existing AstrStatus/AppStatus (loading, empty, unavailable, error with Retry), AstrReadout states, AstrTimeCell states (added in Task 1) and AstrHighlights states covered every case.
- **Highlights Retry.** AstrHighlights has no Retry action and none was added, because that would be a component API extension. Unavailable carries its reason note.

## Known Stubs

None.

## Deferred / Open Verification

- **Visual review not captured:**
  - desktop and narrow screenshots of the changed doc pages;
  - simulator sheets across loading, error, partial and NoNight;
  - 200% text, Red Mode and reduced motion.
- A build is not visual acceptance, so these stay open and are recorded in the WINDOWS ledger.

## Issues Encountered

- The first two executor runs stopped on a full disk and on a provider quota (429).
- This run re-verified `ab34609`'s website checks before Task 2. Free disk stayed at 6.2 GB throughout.

## Next Phase Readiness

Ready for 10-10. 10-11 owns the catalogue-keyed `riseSetProvider` and `visibilityGraphProvider`.

## Self-Check: PASSED
