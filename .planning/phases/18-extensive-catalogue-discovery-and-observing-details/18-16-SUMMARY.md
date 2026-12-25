---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "16"
subsystem: catalogue-visibility-inputs
tags: [sky-samples, trajectories, orbit-validity, riverpod, typed-observing]
requires:
  - phase: 18-10
    provides: "detail page with a pending naked-eye verdict; identity bound once at route entry"
  - phase: 11
    provides: "IQualifiedObservingEphemeris, fixedTrajectory, altitudeTrajectory, qualified night"
  - phase: 16
    provides: "SmallBodyObserving two-body model and OrbitSolutionRepository"
provides:
  - "SkySampleSet / SkySample / SkyCloud / SkyCloudOmission and SkyVerdictCalculator.samples: keyed hourly forecast and clear-sky samples from the verdict's own inputs"
  - "skySamplesResultProvider / skySamplesInputKeyProvider: the same selected night as Home's verdict, cloud never withholding"
  - "CatalogueVisibilityTrajectories, CatalogueTrajectory, CatalogueOrbitBasis: the one geometry input adapter for 18-11 and 18-12"
  - "ICatalogueObserving.altitudeTrajectory and SmallBodyObserving.altitudeTrajectory: validity-bound five-minute small-body sampling"
affects: [18-11, 18-12, 18-13, 18-15]

actuals:
  tokens: 58900
  tasks: 2
  commits: 4
plan_head_before: ac64b222fe29b2fad8fe778cae4d653306c42c74
plan_head_after: 52e9bc02d9b488cf1eb954437f776fe7e4c75045

tech-stack:
  added: []
  patterns:
    - "One gathering order (_gatherNightInputs) feeds the verdict and the samples, so they cannot disagree about the night, zone, Moon, curves, air quality or solar flux"
    - "A trajectory is a whole-night claim; it is validated against the asked night, site, spacing, order, finite altitudes and solution validity before it is exposed"
    - "A cloud that is not available is a named omission on its hour, never clear and never inferred from a category"

key-files:
  created:
    - lib/features/catalog/data/services/catalogue_visibility_trajectories.dart
    - test/features/catalog/data/services/catalogue_visibility_trajectories_test.dart
    - website/content/source/lib/features/dashboard/domain/logic/sky_verdict.dart
    - website/content/source/lib/features/catalog/data/services/catalogue_visibility_trajectories.dart
  modified:
    - lib/features/dashboard/domain/logic/sky_verdict.dart
    - lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
    - lib/features/catalog/data/services/small_body_observing.dart
    - lib/features/catalog/data/services/catalogue_observing_impl.dart
    - lib/features/catalog/domain/services/i_catalogue_observing.dart
    - test/features/dashboard/domain/logic/sky_verdict_test.dart
    - test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart
    - docs/astr_sky_synthesis.md
    - website/content/planets-sky.mdx
    - website/content/source/manifest.json

key-decisions:
  - "Sky samples are a projection of the verdict's own hours (shared _modelHour); the forecast and clear-sky hours differ in cloud alone, and no constant, threshold or vector changed"
  - "Cloud is the one input that does not withhold the samples: an hour with no usable forecast keeps its baseline and carries a named SkyCloudOmission (notCovered, unsupported, invalidValues, unavailable)"
  - "The sample key is the verdict's site night under model sky-samples-1, and the set records the verdict model it reproduces (sky-verdict-6); a set of another model is never joined to a verdict"
  - "Trajectories carry their own step: 15 minutes for an engine curve (the qualified operations do not offer another), 5 minutes for a small body; 18-11 must read step and not assume five minutes everywhere"
  - "A small body is qualified once for the whole night and sighted every 5 minutes inside the solution's validity; one failed sample fails the trajectory and stops the sampling; a night is at most 36 hours (proposal)"
  - "The orbit solution is read once per exact selected identity through OrbitSolutionRepository.resolveExact; a superseded read returns null so a late answer is never exposed"

requirements-completed: [CAT-08]

coverage:
  - id: D1
    description: "Same-input forecast and clear-sky hourly samples (real Sun and Moon altitude, limiting magnitude, sky brightness, cloud with saved time) projected from SkyVerdictCalculator, with named cloud omissions; the Home verdict is unchanged"
    requirement: CAT-08
    verification:
      - kind: unit
        ref: "test/features/dashboard/domain/logic/sky_verdict_test.dart#keyed sky samples (D-15)"
        status: pass
      - kind: integration
        ref: "test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart#keyed sky samples for the catalogue (18-16, D-15)"
        status: pass
      - kind: unit
        ref: "python3 -m unittest discover -s scripts -p test_astr_sky.py"
        status: pass
    human_judgment: false
  - id: D2
    description: "CatalogueVisibilityTrajectories asks fixedTrajectory, fixedSkyTrajectory or altitudeTrajectory for each applicable family and one validity-bound solution for a qualified small body, with typed exclusions and no unsupported samples"
    requirement: CAT-08
    verification:
      - kind: unit
        ref: "test/features/catalog/data/services/catalogue_visibility_trajectories_test.dart"
        status: pass
      - kind: integration
        ref: "test/features/catalog/data/services/catalogue_orbit_integration_test.dart"
        status: pass
    human_judgment: false
  - id: D3
    description: "Whether a sample projection and a trajectory adapter are the right shape for the Objects visibility, and the physical accuracy of two-body sightings for a real comet or asteroid over a night"
    verification: []
    human_judgment: true
    rationale: "Everything here is fixture behaviour and calculation parity; no observation, no real provider answer and no device run exists. The scorer (18-11) and the assembler (18-12) are what a person will see."

duration: "not clock-measured at start; about 35 min"
completed: 2026-12-25
status: complete
---

# Phase 18 Plan 16: Keyed sky samples and qualified visibility trajectories Summary

**The selected night's sky is now exposed hour by hour (forecast and clear-sky baseline sharing every input but cloud) and the geometry of any object over that night comes from one adapter that asks only the qualified operation for its family, validates the answer, and refuses rather than extrapolates.**

## Performance

- **Duration:** not clock-measured at start; about 35 min by wall clock
- **Completed:** 2026-12-25
- **Tasks:** 2
- **Files modified:** 17 in the plan range (14 app, docs and website files plus tests and mirrors), see Task Commits

## Accomplishments

- `SkyVerdictCalculator.samples` projects the verdict's own hours into a `SkySampleSet`: per hour the real Sun and Moon altitude at mid-hour, the limiting magnitude and sky brightness as numbers, the aerosol used and whether it was the clear-air default, a `forecast` hour and a `clear` baseline that differ only in cloud, and the cloud with its saved time. An hour with no usable forecast keeps its baseline and a named omission; it is never assumed clear. The verdict path is unchanged (150 existing tests pass) because both build their hours from one private `_modelHour`.
- `skySamplesResultProvider` reads the same night as `skyVerdictResultProvider` through one shared gathering order (`_gatherNightInputs`); only a zone, night, Moon or curve gap withholds, with the verdict's own typed limit. Weather is judged hour by hour, so a forecast covering part of the night gives those hours a cloud and omits the rest with the reason that hour had.
- `CatalogueVisibilityTrajectories` is the single geometry input for 18-11 and 18-12: `fixedTrajectory` for a stored direction, `fixedSkyTrajectory` for a record with proper motion, `altitudeTrajectory` (through the typed service) for a JPL body, and, for a comet or asteroid, one exact orbit read plus bounded five-minute sightings qualified once for the whole night. Each result is checked for the asked night, site, spacing, order, finite altitudes and solution validity before it is exposed (T-18-16).
- Satellites, moons of other planets and objects with no model answer with the typed limitation the service already uses; nothing is sampled for them.

## Task Commits

1. **Task 1: Expose same-input forecast and clear-sky samples** - `eb23cd80` (feat, app and docs/astr_sky_synthesis.md), `673c830b` (docs, website)
2. **Task 2: Request qualified trajectories and validity-bound small-body samples** - `132d11e0` (feat, app), `52e9bc02` (docs, website)

**Plan metadata:** the SUMMARY and STATE commits follow this file.

## Files Created/Modified

- `lib/features/dashboard/domain/logic/sky_verdict.dart` - `SkyCloud`, `SkySample`, `SkySampleSet`, `SkyCloudOmission`, `SkySampleGap`, `SkyVerdictCalculator.samples`, shared `_modelHour`
- `lib/features/dashboard/presentation/providers/sky_verdict_provider.dart` - shared `_gatherNightInputs`, `skySamplesInputKeyProvider`, `skySamplesResultProvider`, model-string constants
- `lib/features/catalog/data/services/catalogue_visibility_trajectories.dart` - the adapter, `CatalogueTrajectory`, `CatalogueOrbitBasis`
- `lib/features/catalog/data/services/small_body_observing.dart` - `altitudeTrajectory`, `validityOf`, `trajectoryStep`, `trajectoryMaximum`
- `lib/features/catalog/data/services/catalogue_observing_impl.dart`, `lib/features/catalog/domain/services/i_catalogue_observing.dart` - `ICatalogueObserving.altitudeTrajectory` and its routing
- Tests: `sky_verdict_test.dart` (+16 cases), `sky_verdict_provider_test.dart` (+11), `catalogue_visibility_trajectories_test.dart` (32, new)
- `docs/astr_sky_synthesis.md` (section 9 subsection and changelog 1.3.1), `website/content/planets-sky.mdx` (two new sections, three new excerpts), `website/content/source/manifest.json` and three new mirrors, plus refreshed mirrors

## Decisions Made

See `key-decisions`. The one that 18-11 must honour: a trajectory has its own `step` (15 minutes for the qualified engine curves, 5 for a small body). The plan text calls the scorer's input "five-minute samples"; the qualified operations the plan told me to reuse sample every 15 minutes and are not in this plan's file list, so the adapter reports the step it got rather than resampling.

## Deviations from Plan

**1. [Rule 3 - Blocking] Source manifest additions** - Found during Task 1 and 2. The new website excerpts name `sky_verdict.dart` and `catalogue_visibility_trajectories.dart`, which were not in `website/content/source/manifest.json` (not in the plan's `files_modified`). Added both and ran the sync tool. Commits `673c830b`, `52e9bc02`.

**2. [Rule 2 - Missing critical] Provider tests live in the existing provider test file.** The plan's Task 1 verify runs only `sky_verdict_test.dart`; the same-input provider behaviour (shared night, partial and stale weather, missing Zone, wrong inputs) can only be asserted against the provider harness in `sky_verdict_provider_test.dart`. I added 11 cases there and ran both files; the plan's own command does not run the second file.

**3. [Rule 3 - Environmental] `flutter analyze lib/features/dashboard` exits 1** with 44 info-level findings, all in files this plan did not touch (weather and light-pollution repositories and providers). Command and result: `flutter analyze lib/features/dashboard` returned rc=1; `flutter analyze lib/features/dashboard | grep -c sky_verdict` returned 0; `dart analyze` of the two files I changed reports "No issues found!". `flutter analyze lib/features/catalog/data/services/ --no-fatal-infos` reports "No issues found!". I did not fix the pre-existing infos (scope boundary).

**Total deviations:** 3 (1 blocking, 1 missing-critical, 1 environmental). **Impact:** no scope change; no gate was weakened.

## Issues Encountered

- The first run of the repository-backed trajectory tests failed because a retained solution is only kept for a visited Recents object; the test now queues one provider body per read and asserts the read count. This is a test fixture fact, not a product change.

## Verification Results (actual)

- `flutter test --no-pub test/features/dashboard/domain/logic/sky_verdict_test.dart` - 64 passed. `sky_verdict_provider_test.dart` - 68 passed. `test/features/dashboard/domain/logic` plus the provider file before my tests - 150 passed.
- `python3 -m unittest discover -s scripts -p test_astr_sky.py` - 108 passed (the Python reference is untouched; the projection is Dart only, no vector changed).
- `node website/scripts/sync-source.mjs` and `--check` - 146 copies match.
- Website, run twice (after each website change): `npx tsc --noEmit` OK; `npm run lint` clean; `npm run build` rc 0; `npm run build:turbo` rc 0; `npm run check` rc 0; `npm run check -- --http prod` rc 0 (pages 200, Chrome console clean, server log clean).
- `flutter test --no-pub test/features/catalog/data/services/catalogue_visibility_trajectories_test.dart test/features/catalog/data/services/catalogue_orbit_integration_test.dart` - 75 passed. Whole `test/features/catalog` - 1,328 passed, 6 skipped.
- Distinguish: fixture behaviour and calculation parity (the forecast hours equal the verdict's hours field for field for six nights) are tested. Physical accuracy, a real provider answer and a device run are **not** covered.

## Not applicable or not run

- Visual verification and screenshots: not applicable. This plan adds no screen, widget or copy; it exposes typed values for 18-11 and 18-12. No React/TypeScript example changed, so there is no website component to align (the website changes are prose, tables and source excerpts).
- No live JPL, CelesTrak, Open-Meteo or Worker call was made; every provider payload is made up and the transport is a fake.
- No device or phone run.

## Open items

1. **18-11 step.** The scorer must read each trajectory's `step` (15 min for engine curves, 5 min for small bodies), not assume five minutes. If five-minute engine samples are wanted, `IQualifiedObservingEphemeris` needs a step argument or the adapter must call `fixedSkyPosition` per sample; that is an interface change outside this plan.
2. **Comet and asteroid trajectory needs an SPK ID.** `smallBody` takes an exact `sbdb` alias. SBDB search candidates carry a designation, not an SPK ID (STATE.md, 18-10), so no chosen comet or asteroid can reach `smallBody` until the owner decides how an SPK ID is obtained. Nothing was invented; until then those rows stay `--:--`.
3. **18-12 assembly.** The provider that joins `skySamplesResultProvider` with `CatalogueVisibilityTrajectories` and the key `{object, solution, model, observer, night}` is 18-12. This plan only provides both inputs.
4. **Constants are proposals.** The 5-minute step and the 36-hour bound are unmeasured; neither was validated on a device.
5. **Source mirror for `catalogue_observing_impl.dart`** is not registered (no page excerpts it); only the interface and small-body mirrors were refreshed.

## Known Stubs

None. The trajectory and sample types carry real computed values; the unavailable cases are typed outcomes, not placeholders. (The detail page's naked-eye verdict remains the 18-10 stub, `--:--` with `No naked-eye verdict yet`, awaiting 18-11/18-12; this plan does not change it.)

## Threat Flags

None. T-18-16 is mitigated: wrong site, time, solution validity and missing scope are refused before samples are exposed (tests in `catalogue_visibility_trajectories_test.dart`, group "refusals before exposure"). T-18-SC: no dependency added.

## Self-Check: PASSED

- Files: `catalogue_visibility_trajectories.dart`, its test, the two mirrors and this SUMMARY exist on disk.
- Commits `eb23cd80`, `673c830b`, `132d11e0`, `52e9bc02` are ancestors of HEAD; `git rev-list --count ac64b222..HEAD` was 4 before this commit.
- Working tree: only the owner's `docs/next-steps.md` and `.planning/phases/19-*` remain uncommitted, as at the start.
