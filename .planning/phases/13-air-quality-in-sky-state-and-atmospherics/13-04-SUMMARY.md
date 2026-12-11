---
phase: 13-air-quality-in-sky-state-and-atmospherics
plan: "04"
subsystem: sky-verdict
tags: [aerosol, aod550, sky-verdict, riverpod, asyncvalue, haze-cause, partial-availability, dart]

requires:
  - phase: 13-air-quality-in-sky-state-and-atmospherics
    provides: aerosol-aware AstrSkyModel, SkyHourInput.aod550, SkyVerdict.aerosolDefaultedHours (plan 01); airQualityForecastProvider and AirQualityEligibility.aod550At (plan 03)
provides:
  - Haze as a named verdict cause (mean aerosol loss and mean rEq over the cause span), pinned in moon-up and moon-down nights including the best window
  - aerosolDefaultedHours counting contract (dark hours only; missing, non-finite or negative AOD) documented on SkyVerdict
  - skyVerdictResultProvider reading per-hour AOD from airQualityForecastProvider as an AsyncValue, never awaited, never a limit
  - Availability.partial when any dark hour used the default AOD (stale weather or zone still wins)
  - Verdict key model string sky-verdict-3
affects: [13-05 docs, 13-06 cloud-bar badge and Atmospherics readouts, 13-10 hero note and haze label]

plan_head_before: 6b02e09e7091c8d0f298bac250d449c068412f60
plan_head_after: 7d02224c16d2d15e666546c1b3a1be5d83405171

actuals:
  tokens: 9100
  tasks: 2
  commits: 2

tech-stack:
  added: []
  patterns:
    - "Non-blocking cross-feature input: ref.watch(provider) read as an AsyncValue (valueOrNull), so pending, failed and unsupported all mean no data and the dependent verdict recomputes when it arrives"
    - "Disclosure by count, not by limit: a defaulted input is carried as a fact on the result (aerosolDefaultedHours) and surfaced as Availability.partial, never as an InputLimit or a failure"
    - "Provider tests give the shared harness a covering default for an unrelated input, and cases about that input override it"

key-files:
  created: []
  modified:
    - lib/features/dashboard/domain/logic/sky_verdict.dart
    - test/features/dashboard/domain/logic/sky_verdict_test.dart
    - lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
    - test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart

key-decisions:
  - "The calculator already did the haze work in plan 01 (mean aerosolLoss and mean rEq into why, defaulted dark-hour count); Task 1 pins it with tests and documents the contract rather than changing behaviour"
  - "Missing, pending, failed or unsupported air quality is just no forecast: no InputLimit, no GuidanceInput entry, no failed result, and the provider never reads airQualityForecastProvider.future"
  - "Partial rule is elevation == null or aerosolDefaultedHours > 0; stale weather or zone is evaluated first and wins"
  - "Key model string is sky-verdict-3 (the previous value was sky-verdict-v2)"
  - "The shared provider-test harness defaults air quality to a covering envelope at the reference AOD so every original expectation stands unchanged"

requirements-completed: ["AIR-03", "AIR-02"]

coverage:
  - id: D1
    description: "The verdict names haze when it is the limiting factor (loss of at least 0.25 mag and above the moon and light losses) and keeps cause cloud, light and moon where they lead"
    requirement: AIR-03
    verification:
      - kind: unit
        ref: "test/features/dashboard/domain/logic/sky_verdict_test.dart (group aerosols: names haze, haze only above moon loss, city keeps light, clouded keeps cloud)"
        status: pass
    human_judgment: false
  - id: D2
    description: "State, right-now chip and best window respond to AOD in moon-down and moon-up nights at AOD 0.05, 0.15 and 0.60; hazy hours near a high moon shorten or remove the window while a clear night keeps it"
    requirement: AIR-03
    verification:
      - kind: unit
        ref: "test/features/dashboard/domain/logic/sky_verdict_test.dart (moon pairs, window shortens, window removed)"
        status: pass
    human_judgment: false
  - id: D3
    description: "aerosolDefaultedHours counts only dark hours with a missing, non-finite or negative AOD; all, some and none defaulted are distinguishable from it and darkHours; the baseline zone loss does not move with AOD"
    requirement: AIR-03
    verification:
      - kind: unit
        ref: "test/features/dashboard/domain/logic/sky_verdict_test.dart (group aerosolDefaultedHours, baseline zone untouched)"
        status: pass
    human_judgment: false
  - id: D4
    description: "Per-hour AOD from the air-quality cache reaches the verdict by the hour containing each night hour, never a neighbour, and the AQI never does"
    requirement: AIR-03
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart (each night hour takes its own AOD; AQI never reaches the verdict; a hole does not borrow a neighbour)"
        status: pass
    human_judgment: false
  - id: D5
    description: "Pending, failed, unsupported or partly covered air quality never withholds, delays or fails the verdict; it is partial, carries no limit, recomputes quietly under the same key when air quality arrives, and a new place is pending in the same frame"
    requirement: AIR-02
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart (pending without waiting; failed and unsupported; later arrival; new place; stale weather wins; limits unchanged)"
        status: pass
    human_judgment: false
  - id: D6
    description: "Whether the verdict should disclose defaulted hours while the first air-quality fetch for a place is still in flight, or hide the note until it settles"
    verification: []
    human_judgment: true
    rationale: "UI-SPEC edge flagged unresolved in the plan; a product wording decision for the owner, not something a test can establish"

duration: 5min
completed: 2026-12-08
status: complete
---

# Phase 13 Plan 04: Haze cause and non-blocking AOD in the sky verdict Summary

**The night verdict now names haze as a cause, shortens or removes the best window under hazy moonlit hours, and reads per-hour AOD from the air-quality cache as a never-awaited AsyncValue, reporting a partial verdict (not a failure) whenever it had to assume clear air.**

## Performance

- **Duration:** about 5 min
- **Started:** 2026-12-08T16:09:21Z
- **Completed:** 2026-12-08T16:14:27Z (code), summary after
- **Tasks:** 2 (both tdd="true")
- **Files modified:** 4 (0 created, 4 modified; 490 insertions, 9 deletions)

## Accomplishments

- **Haze cause pinned (AIR-03, D-06).** `SkyVerdictCalculator.compute` already fed the mean `aerosolLoss` and mean `rEq` of the cause span to `AstrSkyModel.why` (plan 01). 33 new calculator cases prove it: a hazy moonless dark night is worse than the clear one and names haze (0.597 mag at AOD 0.60), a loss of 0.109 mag (AOD 0.15) is not named, haze loses to a bright high moon (about 3 mag), a city radiance keeps `light`, a clouded hazy night keeps `cloud`, and AOD 1.2 is worse than 0.5 (never clamped).
- **Moon-up and moon-down response including the window.** At zenith moon 60 degrees and full: AOD 0.05 keeps the 20:00 to 04:00 window, AOD 0.15 removes it (cause moon over the whole night). With the Moon up only in the last two dark hours, AOD 0.15 shortens the window from 20:00 to 04:00 down to 20:00 to 02:00. Moon up at 20 degrees: planets at 0.05 becomes few stars at 0.15. Moon down: Milky Way at 0.05 and 0.15, starry skies at 0.60.
- **Defaulted-hour contract (D-04).** Doc comments say `aerosolDefaultedHours` of the `darkHours` used the default AOD, which is clean air and not typical, and that the screens disclose it. Tests cover none, some, all, a twilight hour (not counted), NaN, infinity and negative values (counted), and no night (0). The baseline zone is untouched: the light loss is 1.301 mag at radiance 10 for AOD at the reference, missing and 0.60 alike.
- **Provider (AIR-02, D-05).** `skyVerdictResultProvider` does `ref.watch(airQualityForecastProvider)` as an `AsyncValue`, uses `valueOrNull?.payload`, and builds each `SkyHourInput` with `AirQualityEligibility.aod550At(forecast, hours[i])`. It never awaits the forecast and never turns its failure into a limit. `Availability.partial` when the height is unknown or `aerosolDefaultedHours > 0`; stale weather or zone is evaluated first and wins. Model string is now `sky-verdict-3`.
- **Provider tests (13 new, 46 in the file).** Covering air quality gives 0 defaulted and available; a graded AOD ramp gives a mean haze loss of exactly 1.0857 x 0.04 x 3.5, so each hour takes its own value; hazy air gives cause haze; a different AQI (10 versus 500) gives an identical verdict; a never-completing future still yields a partial verdict within the timeout; a thrown error, provider-unavailable, offline and unsupported all give a partial verdict with no limit and no error; partial coverage (AQI-only hour, missing tail hours, a hole between covered hours) defaults only those hours; arrival later recomputes the same key and the verdict is never withdrawn in between; a new place is pending in the same frame; stale weather wins with or without air quality; a failed air quality adds no limit to a weather limit.
- **Mutation check (provider RED evidence).** With `aod550: null` temporarily forced in the provider, 8 tests failed (covering, per-hour, hazy, partial coverage, hole, arrival, unknown height with measured AOD, and one pre-existing availability case); the provider was restored byte-for-byte and all pass.

## Task Commits

1. **Task 1: haze cause pinned, defaulted-hour contract documented** - `e0a3f1c` (test)
2. **Task 2: per-hour AOD into the verdict provider without waiting** - `7d02224` (feat)

## Files Created/Modified

- `lib/features/dashboard/domain/logic/sky_verdict.dart` - doc comments only: the defaulted-hour contract and the haze cause (no behaviour change)
- `test/features/dashboard/domain/logic/sky_verdict_test.dart` - `night()` helper extended with `aod`, `aodAt` and `moonAt`; new group `aerosols`; imports `AstrSkyModel`
- `lib/features/dashboard/presentation/providers/sky_verdict_provider.dart` - non-blocking AQ watch, per-hour `aod550`, partial rule, `sky-verdict-3`, doc comments
- `test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart` - `airQuality()` envelope helper, covering default override in `containerFor`, `extra` pass-through on `verdict()`, new group of 13 cases

## Existing expectations that moved

- `sky_verdict_test.dart`: none. All 11 original cases pass unmodified; the moonlight baseline shift from AOD 0 to AOD 0.05 was already absorbed in plan 01 and moved nothing.
- `sky_verdict_provider_test.dart`: none, by design. With no air-quality override the original case "real inputs give a state, a window and a cause" went from `Availability.available` to `Availability.partial` (the real forecast provider cannot open its Hive box in the harness, so every dark hour defaulted), which is exactly the new rule. The harness now supplies a covering envelope at the reference AOD by default, so all 31 original expectations stand untouched and nothing was loosened. Cases about air quality override it.
- `home_sky_hero_test.dart` and `home_screen_test.dart`: pass unchanged, no air-quality override needed.

## Decisions Made

- The calculator needed no behaviour change; Task 1 is pinning plus documentation (see Deviations).
- Default harness override is a covering envelope, not the plan's "failed or empty envelope", to keep original expectations unmoved (see Deviations).
- Key string went from `sky-verdict-v2` to `sky-verdict-3`.
- The AQ watch sits after the weather envelope read, as the plan says, so the verdict still starts without it and recomputes when it arrives.

## Deviations from Plan

**1. [Procedural] Two commits instead of one app commit.** The plan's last line asks for one app commit; the dispatcher requires a commit per task, as in plans 01 to 03. `.planning` and the root CLAUDE.md were not staged by the task commits.

**2. [TDD note] Task 1 tests were green on first run.** The plan marks Task 1 tdd="true", but plan 01 had already wired the haze cause and the defaulted-hour count into the calculator (13-01 summary, "Observations for later plans"). The unexpected green was investigated, not ignored: the new cases assert behaviour that genuinely exists. The only source change is documentation. No separate RED commit exists for Task 1; the plan is `type: execute`, so no gate is enforced. Task 2 has a mutation-based RED (above) rather than a separate test commit.

**3. [Plan wording] Default air-quality override in the provider harness.** The plan suggested a failed or empty default envelope "so their old expectations stand". A failed default would make the verdict partial and move the original availability expectation, so a covering envelope at `AstrSkyModel.aodReference` is the default instead; this is the only way the old expectations stand unchanged. Recorded above under moved expectations.

**4. [Rule 3 - Blocking, trivial] Analyzer finding in own file.** `directives_ordering` flagged the `astr_sky_model.dart` import placed out of order in the provider test; fixed before the commit.

**Total deviations:** 4 (1 Rule 3, 3 procedural or plan-wording). **Impact:** none on scope or behaviour.

## Issues Encountered

- **Window-share behaviour makes some hazy nights read better (flagged in plan 01, now measured).** When haze pushes only the moonlit hours below the usable limit, the best window shortens to the moon-free hours and the night state is computed from those, so it can improve. Moon up for the last 2 dark hours: AOD 0.05 gives planets visible over the whole 20:00 to 04:00 window (cause moon); AOD 0.15 gives Milky Way visible over 20:00 to 02:00 (cause none); moon up for 3 hours: AOD 0.10 is few stars, AOD 0.15 is Milky Way. The plan's behaviour line "a hazy night with a bright high moon is not better than the reference night" therefore holds for a night with the Moon up throughout (asserted at 20 and 60 degrees) but not for a night with the Moon up for only part of it, so no such assertion was written for the partial-moon case; the window shortening is asserted instead. This is the existing window design, not a bug in this plan; it is an owner decision for the model docs (plan 05) whether an hour made unusable by haze should drag the state.
- Directory-wide `flutter analyze lib/features/dashboard/presentation/providers test/features/dashboard/presentation/providers` exits non-zero on 27 pre-existing findings in other test files (`weather_provider_test.dart`, `observer_elevation_provider_test.dart`, `visibility_context_error_test.dart`); none is in a file this plan changed (grep of the output for `sky_verdict` and `air_quality` is empty after the import fix). The logic directories analyze clean ("No issues found!").
- No live Open-Meteo call and no Worker call was made; air quality is a scripted envelope throughout.

## Verification Run

- `flutter test --no-pub test/features/dashboard/domain/logic/sky_verdict_test.dart test/features/dashboard/domain/logic/aerosol_tracer_test.dart test/core/utils/astr_sky_model_test.dart` - run, All tests passed (65).
- `python3 scripts/test_astr_sky.py` - run, OK (28 tests); reference and vectors untouched.
- `flutter analyze lib/features/dashboard/domain/logic test/features/dashboard/domain/logic` - run, No issues found.
- `flutter test --no-pub test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart test/features/dashboard/presentation/providers/air_quality_provider_test.dart` - run, All tests passed (71).
- `flutter test --no-pub test/features/dashboard/presentation/widgets/home_sky_hero_test.dart test/features/dashboard/presentation/pages/home_screen_test.dart` - run, All tests passed (36).
- `flutter test --no-pub test/features/dashboard test/core/utils/astr_sky_model_test.dart` (wider regression) - run, All tests passed (616).
- `flutter analyze` on the providers directories - run, exits non-zero only on the pre-existing findings above; the two changed files are clean.
- Acceptance greps: `sky_verdict.dart` has no `aqi` or `aerosolInTestedRange`; `sky_verdict_provider.dart` contains `ref.watch(airQualityForecastProvider)` and no `airQualityForecastProvider.future`; it contains `sky-verdict-3` and no `sky-verdict-v2`; no `InputLimit` or `GuidanceInput` entry for air quality (the enum file has an empty diff).

## For the docs changelog (plan 06)

- No existing expectation moved from the moonlight baseline change (AOD 0 to AOD 0.05); recorded in plans 01 and 04.
- Verdict model string is now `sky-verdict-3`.
- Limit to record: the legacy Atmospherics Darkness readout and Prime View shading (DarknessCalculator, PrimeViewCalculator, marked Replace) do not include aerosols until Phase 19; success criterion 2 is met by the verdict's window and Best time.
- Window-share interaction above (a part-night haze can improve the state by shortening the window).

## Known Stubs

None.

## Threat Flags

None beyond the plan's register. T-13-10 mitigated: `aerosolDefaultedHours` is carried in the verdict, drives `Availability.partial`, and the default equals the clean-air reference so a defaulted hour is never cleaner than clean (asserted). T-13-11 mitigated: the forecast is watched as an AsyncValue, never awaited and never converted to a limit; pending, thrown, provider-unavailable, offline and unsupported sources all tested. T-13-SC: no package added.

## Next Phase Readiness

- The screens can word the partial disclosure from `SkyVerdict.aerosolDefaultedHours` and `darkHours` alone (none, some, all) and from `Availability.partial`; no recomputation is needed.
- `HomeSkyHero.causeLabel` still has no `haze` case (plan 01 note); the verdict can now produce it, so plan 10 must add the label in the three languages before the cause reaches the screen.
- Open for the owner: whether to show the defaulted-hours note while the first air-quality fetch for a place is in flight (the verdict then reads `aerosolDefaultedHours == darkHours` and updates quietly on arrival), and whether haze that only removes moonlit hours should be allowed to improve the displayed state.

## Self-Check: PASSED

- Files exist: all 4 modified files FOUND on disk and in `git diff --stat` (490 insertions, 9 deletions).
- Commits `e0a3f1c` and `7d02224` are ancestors of HEAD; `git rev-list --count 6b02e09..7d02224` is 2, matching `commits: 2`.
- Task acceptance criteria re-run and passing: haze cause test and defaulted 0 versus darkHours test present; hazy moon-up not-better test present; watch and model string greps as above; pending-future provider test and partial versus available provider tests present.
