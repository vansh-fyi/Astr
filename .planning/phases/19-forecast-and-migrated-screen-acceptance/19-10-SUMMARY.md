---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "10"
subsystem: night-keyed-providers
tags: [dart, riverpod, providers, sky-verdict, moon-phase, forecast-prerequisite, docs]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: 21-night weather window (19-05), kObservingNightRangeDays (19-01)
provides:
  - "nightKeyFor, nightPlotInputKeyFamily, nightPlotResultFamily, selectedNightFrameProvider: the observing night (place plus frame date) is the identity; Home reads the member for the selected frame"
  - "nightMoonPhaseInputKeyFamily and nightMoonPhaseFamily with the Moon instant rule (selected night at the selected instant, any other night at its 22:00 local anchor floored to the UTC hour)"
  - "skyVerdictInputKeyFamily, skyVerdictResultFamily, skyVerdictStateFamily, skySamplesInputKeyFamily, skySamplesResultFamily, skySamplesStateFamily"
  - "a private first-in-first-out gate of two concurrent gatherings (Moon phase plus Sun and Moon curves), and a superseded-build guard"
affects: [19-11, 19-13, 19-16, 19-23, 19-24, Forecast day rows, Upcoming events]

commits: 5
plan_head_before: 50abfdc15472ad38e2355f3b4ad59affdfa47032
plan_head_after: 8ba8864da005b82305b641fb16a98f422207a114

actuals:
  tokens: 19900   # chars/4 over the realized diff, excluding the generated website source mirrors
  tasks: 3
  commits: 5

key-files:
  created:
    - test/features/dashboard/presentation/providers/night_keyed_inputs_test.dart
  modified:
    - lib/features/dashboard/presentation/providers/night_window_provider.dart
    - lib/features/dashboard/presentation/providers/home_facts_provider.dart
    - lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
    - lib/features/dashboard/presentation/widgets/home_sky_hero.dart
    - lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart
    - lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart
    - docs/runtime-contracts.md
    - docs/astr_sky_synthesis.md
    - website/content/weather-clouds.mdx
    - website/content/components/conditions-graph.mdx
    - website/content/source/ (six refreshed mirrors)

key-decisions:
  - "D-21 (assumption-delta: promote): the observing night is the primary identity; Home's providers keep their names and are the family member for the selected frame, so Home and Forecast share one code path and there is no Forecast-only calculation."
  - "Moon instant rule: the selected night calls the engine exactly as Home always did (the selected instant, via moonPhaseResultProvider); any other night calls it at its 22:00 local anchor (unfloored, the instant a selection of that night takes) and keys it on the anchor's UTC hour. This makes a row equal Home after selection."
  - "skyVerdictStateProvider and its siblings keep reading the delegate providers (not the state family) so existing overrides of skyVerdictResultProvider in the Home tests keep working unchanged; the value is identical."
  - "Per-night work is bounded by a Provider-held gate of two (per container, not a global), covering the Moon phase and both curves, which is the only per-night CPU work; the cheap night call is not gated, as the plan states."

requirements-completed: []  # UX-01 stays open: this plan supplies the night-keyed providers only; the Forecast and Upcoming events screens that consume them are accepted by later plans

completed: 2026-12-28
---

# Phase 19 Plan 10: Night-keyed provider family Summary

**The observing night (place plus frame date) is now a Riverpod family for the night, the Moon phase, the sky verdict and the sky samples; Home reads the selected-frame member, and a night read as a non-selected row equals Home's answer after it is selected.**

## What was built

- **Task 1 (tracer), 968e8c72.** `nightKeyFor` builds the key of any night; `siteNightKey` calls it at the selected frame so its output is unchanged. `nightPlotResultFamily` holds the old body of `nightPlotResultProvider`, which is now a delegate that awaits the member for `selectedNightFrameProvider` (a value-compared provider, so a minute tick recomputes nothing). `nightMoonPhaseFamily` returns `moonPhaseResultProvider`'s own value for the selected frame and calls the engine at the 22:00 local anchor for any other. `skyVerdictResultFamily` and `skySamplesResultFamily` hold the old bodies, and `_gatherNightInputs` now takes a frame date and reads that night and that night's Moon.
- **Retry fix, 29d026b4 (deviation, below).**
- **Task 2, dd10aa69.** `skyVerdictStateFamily` and `skySamplesStateFamily` read the family result through `settledForKey` under the night's own key. A private `_NightWorkGate` (two at once, first in first out) wraps the Moon phase and the two curves; a build replaced while it waits or runs returns pending instead of publishing (an `onDispose` flag checked before and after the awaits).
- **Task 3, 0534af56 and 8ba8864d.** `runtime-contracts.md` and `astr_sky_synthesis.md` name the families, the delegates, the Moon instant rule, the gate and staleness. The two website SourceExcerpts name `skyVerdictResultFamily` and `nightPlotResultFamily`; the mirrors are synced.

## Tracer gate

Task 1 was `type="tracer"`; the mode is interactive with `human_verify_mode` end-of-phase and an automated-only verify, so the verify was re-run before expanding: `sky_verdict_provider_test.dart`, `night_keyed_inputs_test.dart` and `home_screen_test.dart` passed (91 cases), then Task 2 followed.

## Verification (real results)

- `flutter test --no-pub` over the whole repository after the last code change: 4070 passed, 30 skipped (pre-existing FFI skips), 0 failed.
- `night_keyed_inputs_test.dart`: 13 cases pass. Mutation check: raising the gate to nine made the seven-night test fail with peak 7 against expected 2, so the bound is real.
- `sky_verdict_provider_test.dart`, `home_screen_test.dart`, `conditions_card_test.dart`, `home_sky_hero_test.dart` and `atmospherics_sheet_test.dart` pass with no edits to their expectations.
- `flutter analyze` over `lib/features/dashboard`, `lib/features/catalog` and the new test: no error or warning in any file this plan touched. The command still exits non-zero, because of infos and warnings that were already there in untouched files (`weather_provider.dart`, `open_meteo_weather_service.dart`, `iss_tracking_section.dart` and others); the Task 1 and 2 verify lines open with `flutter analyze lib/features/dashboard/presentation/providers`, which therefore cannot pass on this repository regardless of this plan. Recorded, not fixed (out of scope).
- Website, in the stated order: `sync-source.mjs` (150 copies) then `--check` ok, `npx tsc --noEmit` 0, `npm run lint` 0, `npm run build` 0, `npm run build:turbo` 0, `npm run check` 0, `npm run check -- --http prod` 0 (all pages 200, console and server log clean).
- Not run: no simulator capture (the plan states providers only, no layout; Home and Forecast are looked at by 19-16, 19-23 and 19-24). No production service was called.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Retry stopped re-running the selected night**
- **Found during:** Task 2 full-suite run (`atmospherics_sheet_test.dart`, "one Retry runs the night again", expected 2 night calls, got 1).
- **Issue:** Home's night, verdict and samples providers became delegates of cached family members, so `ref.invalidate(nightPlotResultProvider)` (and the verdict and samples equivalents) no longer reran the calculation. A user's Retry would have done nothing.
- **Fix:** the three Retry paths also invalidate the member for the selected frame (`nightPlotResultFamily`, `skyVerdictResultFamily`, `skySamplesResultFamily`); the delegate is still invalidated so overrides keep working.
- **Files modified:** `home_sky_hero.dart`, `atmospherics_sheet.dart`, `catalogue_visibility_provider.dart` (none were in the plan's file list).
- **Commit:** 29d026b4

### Plan wording adjusted (not bugs)

- `nightKeyFor` takes `(site, frameDate, {model})`, not `(observer, site, frameDate, ...)`: the observer was unused once the frame date is explicit. `siteNightKey` keeps the observer form.
- `skyVerdictStateProvider` was not re-pointed at `skyVerdictStateFamily` (see decisions): existing tests override `skyVerdictResultProvider` and expect the state to follow it. The value is identical.
- The Task 1 commit carries the samples family as well, because `_gatherNightInputs` serves both and cannot be parameterised for one alone; Task 2 carries the state families, the gate and the staleness tests.
- The place-change and date-change tests drive `updateDate` through a test notifier that reproduces what the real one does (the selected instant is the wall-clock time in the place's zone, not the current time), the way `forecast_screen_test.dart` does; the real notifier needs location services, GetStorage and geocoding.

## Known Stubs

None.

## Threat Flags

None. T-19-21 is mitigated as planned: every member carries the place-and-frame key and is read through `settledForKey`, a superseded build is checked before and after its awaits, and tests cover place change, date change and a late reply.

## Deferred Issues

- Pre-existing analyzer findings listed above (not caused by this plan).
- Family members are plain (not auto-disposing) providers, bounded by the distinct frame dates read in a session; if 19-13 reads many more dates, an `autoDispose` or eviction decision belongs there.

## Self-Check: PASSED

- Files present: night_keyed_inputs_test.dart and the three provider files, the three widget and catalogue files, both docs, both mdx pages.
- Commits present on main: 968e8c72, 29d026b4, dd10aa69, 0534af56, 8ba8864d.
