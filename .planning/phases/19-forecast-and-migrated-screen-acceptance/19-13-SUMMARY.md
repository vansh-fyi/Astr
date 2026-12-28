---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "13"
subsystem: sky-verdict-night-state
tags: [dart, riverpod, sky-verdict, astronomical-state, cloud-free, forecast-prerequisite, docs]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: night-keyed provider families (19-10), 21-night weather window (19-05), kObservingNightRangeDays (19-01)
provides:
  - "SkyVerdictCalculator.computeCloudFree: the unchanged sky model run with every hour's cloud as zero"
  - "NightSkyState (verdict, cloudFree, weatherUsable, weatherLimit, weatherIncluded), skyNightStateInputKeyFamily, skyNightStateFamily, skyNightStateStateFamily, skyNightStateModel"
  - "kRatedNightHorizon (10, the owner's rate-every-covered-night answer) and isNightRated, its only reader"
  - "docs/astr_sky_synthesis.md section and website sky-states.mdx section 'A night without weather'"
affects: [19-16, 19-17, 19-23, 19-24, 19-26, Forecast day rows, Upcoming events]

commits: 3
plan_head_before: c1b1b9cafc86582a3e9eaf29282c9a2461dcc4cb
plan_head_after: 1f62e529f3a54620dcfeef26eeb9b2ff685be3e1

actuals:
  tokens: 13500   # chars/4 over the realized diff of lib, test, docs and website prose (generated mirrors excluded)
  tasks: 3
  commits: 3      # measured before this SUMMARY's own commit

key-files:
  created:
    - test/features/dashboard/presentation/providers/night_sky_state_test.dart
  modified:
    - lib/features/dashboard/domain/logic/sky_verdict.dart
    - lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
    - test/features/dashboard/domain/logic/sky_verdict_test.dart
    - docs/astr_sky_synthesis.md
    - website/content/sky-states.mdx
    - website/content/source/lib/features/dashboard/domain/logic/sky_verdict.dart
    - website/content/source/lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
    - .planning/phases/19-forecast-and-migrated-screen-acceptance/19-OWNER-DECISIONS.md

key-decisions:
  - "OQ-3 (owner): every night with usable weather is rated like Home, including plus 8 to plus 10. kRatedNightHorizon equals kObservingNightRangeDays (10) and is read by isNightRated alone; nights before today are never beyond it."
  - "OQ-2 (owner): the astronomical-state words are the same as Home's; the existing Weather unavailable pill is used beyond coverage. No new copy was written."
  - "The verdict body was extracted into one private function, _verdictFromInputs, used by skyVerdictResultFamily (cloudFree false) and skyNightStateFamily, so a covered night is Home's verdict by construction, not by a parallel copy."
  - "A cloud-free verdict is availability partial (cloud is missing from it, as for the samples) and is aged only by the zone, never by weather it did not use."
  - "Polar day is a NightSkyState whose verdict has no state, cloudFree false, weatherUsable true: a computed answer, never a rated or cloud-free night."

requirements-completed: []  # UX-01 stays open: this plan supplies the state only; the Forecast and events screens that show it are accepted by later plans

completed: 2026-12-28
---

# Phase 19 Plan 13: The astronomical state of a night Summary

**A night with no usable weather now has an honest astronomical state: the unchanged sky model run with cloud as zero, carried in a `NightSkyState` whose required `cloudFree` flag stops it being read as a clear sky, while every night with usable weather (up to plus 10) is exactly Home's verdict.**

## What was built

- **Task 1 (owner decision, resolved by the owner's answer).** OQ-2 and OQ-3 recorded in `19-OWNER-DECISIONS.md` (commit 0309d116) before any code: rate every covered night; same state words as Home; the existing Weather unavailable pill beyond coverage.
- **Task 2 (tracer), c8866615.** `SkyVerdictCalculator.computeCloudFree` maps every hour to the same input with `cloudPercent` 0 and calls `compute`, so the zone check, aerosol default, natural term and window rules are the same code. `skyNightStateFamily` gathers the night with `weatherRequired: false` and returns Home's verdict (cloudFree false) when every night hour has usable weather and `isNightRated`, otherwise the cloud-free verdict (cloudFree true) with the weather `InputLimit` when weather is not usable. Stops (pending, a night that is not computed, a zone limit) keep their results and limits; polar day is a computed answer.
- **Task 3, 1f62e529.** `astr_sky_synthesis.md` (section in section 9 and changelog 1.3.3) and `sky-states.mdx` (new section "A night without weather", the symbols `computeCloudFree`, `kRatedNightHorizon`, `isNightRated` and `NightSkyState` quoted from the mirrors, a limits bullet).

## Proposals flagged for owner review (not owner-approved)

- **The one-sentence sky-states model entry.** The owner gave no wording. Drafted as a proposal, shown as such on the page and in the docs: *a night without usable weather shows its astronomical state, the sky model with cloud left out, which is not a clear sky and says nothing about weather.* Please review or replace it.
- **The horizon rule** is marked a proposal and the cloud skill by lead time (plus 8 to plus 10, coarser interpolated model) is marked unverified on the page and in the docs.

## Tracer gate

Task 2 was `type="tracer"` (interactive, `human_verify_mode` end-of-phase, automated-only verify), so the verify was re-run before expanding: the four test files passed (165 cases) before Task 3.

## Verification (real results)

- `flutter test --no-pub` over the four verify files (`sky_verdict_test.dart`, `night_sky_state_test.dart`, `night_keyed_inputs_test.dart`, `sky_verdict_provider_test.dart`): 165 passed, 0 failed. `night_sky_state_test.dart` lists 15 cases. `sky_verdict_provider_test.dart` and `night_keyed_inputs_test.dart` pass unchanged.
- Whole repository `flutter test --no-pub` after the last code change: 4268 passed, 30 skipped (pre-existing FFI skips), 0 failed.
- Mutation check: setting `kRatedNightHorizon` to 7 made the horizon-constant test and the "plus 8 to plus 10 are rated" test fail; restored.
- `flutter analyze` on the files this plan touched (`sky_verdict_provider.dart`, `sky_verdict.dart`, `night_sky_state_test.dart`): no issues. `flutter analyze lib/features/dashboard` as the plan writes it still exits non-zero because of 50 or so infos and warnings in untouched files (`weather_provider.dart`, `weather_repository_impl.dart`, `bortle_provider.dart` and others) that existed before; the same was recorded in 19-10. Not fixed (out of scope). The sky model files are untouched: `rg "cloudFree|computeCloudFree" lib/core/utils/astr_sky_model.dart scripts/astr_sky.py` returns nothing.
- Website, in the stated order: `sync-source.mjs` (150 copies) then `--check` ok, `npx tsc --noEmit` 0, `npm run lint` 0, `npm run build` 0, `npm run build:turbo` 0, `npm run check` 0, `npm run check -- --http prod` 0 (every page 200, console and server log clean).
- Not run: no simulator capture (the plan has no screen; the Forecast row that shows this state is looked at by 19-23 and 19-26). No production service was called.

## Deviations from Plan

### Auto-fixed Issues

None. One interpretation to note: the plan's text for a night with a failed zone says "keep their existing outcomes"; with both weather and zone failing, `skyVerdictResultFamily` reports two limits (weather, zone) but `skyNightStateFamily` reports the zone limit only, because weather is not required for this state.

### Plan wording adjusted

- `NightSkyState` also has `weatherIncluded` (the opposite of `cloudFree`) and constructor asserts (a rated state needs usable weather; a weather limit belongs to unusable weather).
- The plan's T-19-22 test "a screen-facing read cannot be built without the flag" is covered as: `cloudFree` is a required constructor parameter (compile-time), and the assertion test proves the two invalid combinations throw.

## Notes for later plans

- Forecast rows and event ratings read `skyNightStateStateFamily(frameDate)`. When `cloudFree` is true, show weather as `--:--` with the existing Weather unavailable pill (when `weatherUsable` is false); a cloud-free verdict may never be worded, coloured or rated as clear.
- With the owner's OQ-3 answer, `cloudFree` true with `weatherUsable` true happens only for a covered night beyond plus 10, which the selectable range does not offer; it is kept so the constant is the one place to tighten the rule.
- Family members are plain providers (see 19-10); if a screen reads many dates, an autoDispose or eviction decision belongs to that plan.
- Files touched outside the plan's list: none. The plan's list included `website/content/source/manifest.json`, which needed no change because both mirrored files were already listed.

## Known Stubs

None.

## Threat Flags

None. T-19-22 is mitigated as planned: the `cloudFree` flag is a required field on every state, tests assert the cause is never cloud and the state is never Cloudy for a cloud-free verdict, and the docs and the page say weather is not included.

## Deferred Issues

- Pre-existing analyzer findings in untouched dashboard files (above).

## Self-Check: PASSED

- Files present: `night_sky_state_test.dart`, the two logic and provider files, `astr_sky_synthesis.md`, `sky-states.mdx`, both mirrors, `19-OWNER-DECISIONS.md` with rows OQ-2 and OQ-3.
- Commits present on main: 0309d116, c8866615, 1f62e529.
