---
phase: 13-air-quality-in-sky-state-and-atmospherics
plan: "11"
subsystem: docs
tags: [website, air-quality, source-sync, verification, owner-confirmation]

requires:
  - phase: 13-air-quality-in-sky-state-and-atmospherics
    provides: datasource, cache repository and providers (plans 02, 03), screens (10), website pages (05, 07, 08), mirrors (09)
provides:
  - Air quality section on the weather-clouds page, and the transparency text that says what is modelled now
  - Manifest entries and synced copies for the datasource, cache repository and provider; the five copies that had drifted from plans 04 and 10 resynced
  - Full-phase verification record and the owner-confirmation list
affects: [owner confirmation of the proposals, SHIP-02 attribution check, Phase 19 legacy Darkness and Prime View]

plan_head_before: f840295a8265ef1b08bac5bafced6fb3c9103b00
plan_head_after: 515345a7a8e2e0b8675111db19fb9a8a2f555880

actuals:
  tokens: 14000
  tasks: 2
  commits: 1

tech-stack:
  added: []
  patterns:
    - "A page quotes a real file by symbol only after the file is listed in the manifest and synced"

key-files:
  created:
    - website/content/source/lib/features/dashboard/data/datasources/open_meteo_air_quality_service.dart
    - website/content/source/lib/features/dashboard/data/repositories/cached_air_quality_repository.dart
    - website/content/source/lib/features/dashboard/presentation/providers/air_quality_provider.dart
  modified:
    - website/content/weather-clouds.mdx
    - website/content/source/manifest.json
    - website/content/source/lib/features/dashboard/presentation/providers/sky_verdict_provider.dart
    - website/content/source/lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart
    - website/content/source/lib/features/dashboard/presentation/widgets/conditions_card.dart
    - website/content/source/lib/features/dashboard/presentation/widgets/home_sky_hero.dart
    - website/content/source/lib/my_app.dart

key-decisions:
  - "The page states the 0.1 degree figure as the returned-coordinate snapping seen in the research probes, and the provider's documented 0.4 degree CAMS global grid and 12 h cycle as unverified, rather than presenting either as the model resolution"
  - "The old Available but not used row for aerosol optical depth became a Dust row, because the optical depth is now fetched"
  - "The licence, attribution and limits live in the Air quality section; the Terms section keeps its text and points to it"

requirements-completed: ["AIR-01", "AIR-02", "AIR-03", "AIR-04", "AIR-05"]

coverage:
  - id: D1
    description: "The weather-clouds page documents the air-quality source honestly: variables and unit strings, domain pin and why, grid identity, unverified 3 hourly step, window and retention, 3 h and 12 h as proposals, independent values and the disclosed default, licence and in-app link, and that AQI is a health index not used in the sky calculation"
    requirement: AIR-01
    verification:
      - kind: other
        ref: "website: npm run check (sections declared and present, one CodeTabs, excerpt symbols) and check -- --http prod"
        status: pass
    human_judgment: true
    rationale: "The prose is checked structurally; whether each claim is right and the proposal wording is acceptable is the owner's call"
  - id: D2
    description: "Source copies under website/content/source match the repository, produced by scripts/sync-source.mjs and never edited by hand"
    requirement: AIR-05
    verification:
      - kind: other
        ref: "npm run check: 100 source copies match the repository (0 originals not present)"
        status: pass
    human_judgment: false
  - id: D3
    description: "Full phase verification: Python vectors, Dart suite, mirrors, website chain"
    verification:
      - kind: other
        ref: "see Verification Record"
        status: pass
    human_judgment: false
  - id: D4
    description: "Screenshot review of pill, readout, list-row, cloud-bar (every AQI state, Unhealthy 162, narrow f233), conditions-card, sky-hero and the new weather-clouds section at 1440 and 500 wide"
    verification: []
    human_judgment: true
    rationale: "I looked at the screenshots; no automated test asserts how they read, and the owner has not reviewed them"
  - id: D5
    description: "Device or simulator accessibility and red-mode checks"
    verification: []
    human_judgment: true
    rationale: "Not run: no device or simulator was used"

duration: 7min
completed: 2026-12-08
status: complete
---

# Phase 13 Plan 11: Air-quality documentation, source sync and phase verification Summary

**The weather-clouds page now documents the Open-Meteo air-quality source (us_aqi and the empty-unit aerosol optical depth, the pinned cams_global domain and why, grid identity, cadence, licence and its limits) with real excerpts of the datasource, cache and providers, the synced copies are current, and the whole phase's verification is recorded with every proposal listed for the owner.**

## Accomplishments

- **Page.** A new Air quality section (id `air-quality`) after Transparency. It names the two variables and their unit strings (`USAQI` and the empty string), states that the AQI is a health index shown for information and not used in the sky calculation, and explains the `cams_global` pin (`cams_europe` returned no optical depth at the research test place, `auto` mixes models without naming them). It gives the grid identity, the unverified 3 hourly step, the request window (3 past, 4 forecast days, at most 200 hours) and retention (the weather window), the 3 h refresh and 12 h stale label as proposals, the independent values and the disclosed 0.05 default, the CC BY 4.0, non-commercial and call-limit terms, the in-app "CAMS via Open-Meteo.com" link, and what is not covered yet.
- **Stale text replaced.** The sentence that the app has no transparency measure and needs an unfetched variable is gone; the Transparency section now says what is modelled. The Fetched section points to the separate air-quality request. The Available but not used table's aerosol row became a Dust row.
- **Excerpts.** The single CodeTabs gained three `SourceExcerpt` lines (symbols `domain`, `aodMax`, `maxHours`, `getHourlyForecast`, `_valueArray`; `refreshInterval`, `staleAfter`, `_isStale`, `_isFresh`, `hourAt`, `refreshForecast`; `airQualityForecastProvider`, `AirQualityReading`, `AirQualityEligibility`, `airQualityCanRetry`). All resolved; the page still has exactly one CodeTabs.
- **Manifest and sync.** Three files added; `node scripts/sync-source.mjs` copied 100 files. Besides the three new copies, five existing copies had drifted (`sky_verdict_provider.dart`, `atmospherics_sheet.dart`, `conditions_card.dart`, `home_sky_hero.dart`, `my_app.dart`) and were refreshed by the script, not by hand.

## Task Commits

1. **Task 1 (page, manifest, source copies)** - `515345a` (docs; website files only: `weather-clouds.mdx`, `manifest.json` and nine copies under `website/content/source`)
2. **Task 2 (verification, owner list)** - no file change to commit. The 13-VALIDATION.md status update is under `.planning`, which is not committed.

Commit order for the phase is as the plan asks: app commits (plans 01 to 04, 06, 09, 10) before the website commits (05, 07, 08), and this plan's website commit is last. `git status` shows nothing staged. `commit_docs` is false, so the SDK docs commit is an intentional skip; `docs/air-quality-sky-state-plan.md` was not force-added.

## Verification Record

Each step is reported as run or not run, with real results.

| Step | Result |
|---|---|
| `python3 scripts/test_astr_sky.py` | run: Ran 28 tests, OK |
| `diff -q website/content/flutter/astr_widgets.dart lib/core/design/astr_widgets.dart` | run: no output (identical) |
| `diff -q website/content/flutter/astr_list.dart lib/core/design/astr_list.dart` | run: no output (identical) |
| `flutter test --no-pub` (full) | run, exit 0: **2,297 passed, 12 skipped, 0 failed** against the Phase 12 baseline of 1,940 passed, 12 skipped, 0 failed (+357 passed, skips unchanged) |
| `flutter analyze` on lib/core/utils, lib/core/config, lib/core/design, lib/features/dashboard, lib/constants, lib/hive, lib/my_app.dart, test/core, test/features/dashboard | run, **exit 1**: 280 issues = 273 infos, 7 warnings, 0 errors. Every one sits in a file or line this phase did not author (checked against the phase's file list and `git blame`; the 7 warnings are in `open_meteo_weather_service.dart`, `hive.dart:15` (the 2025 `openBox('settings')` line), `astro_engine_test.dart`, `database_service_test.dart` and `seeing_calculator_test.dart`). None of the air-quality files, the design mirrors or the new tests has a finding. Not fixed: out of scope |
| `node scripts/sync-source.mjs` | run: copied 100 files |
| `npx tsc --noEmit` | run: no output, pass |
| `npm run lint` | run: pass |
| `npm run build` (webpack) | run: exit 0 |
| `npm run build:turbo` | run: exit 0 |
| `npm run check` | run: exit 0; "100 source copies match the repository (0 originals not present)", vectors ok |
| `npm run check -- --http prod` | run: exit 0; all pages 200, headless Chrome console clean, server log clean |
| Screenshots at 1440 and 500 wide (headless Chrome) of pill, readout, list-row, cloud-bar, conditions-card, sky-hero, and the weather-clouds Air quality section | run and looked at. Cloud bar shows every foot state (Good 42, Unhealthy 162, stale with time, loading, unavailable with Retry, not supported, narrow f233 column) with the percentage and track unchanged; toned pills in three tones plus quiet grey; readout `--`; list-row full subtitle; hero haze label and both partial notes; the new section reads without overflow and its table stacks at 500. I did not screenshot the Variants playgrounds' every combination. The conditions-card page's first screen showed no AQI foot; its AQI examples were not located in the crops. Owner has not reviewed any of these |
| Device or simulator accessibility, VoiceOver, TalkBack, red-mode overlay | **not run** (no device or simulator) |
| Live Open-Meteo or Worker call | **none made**; `check --http prod` is the website's own local check |

A production build was run into the output folder only after confirming no `next` process or listener existed; the one server I started for screenshots (port 3917) was stopped afterwards. `scripts/check-docs.mjs`, `globals.css` and every vector are unchanged.

13-VALIDATION.md: 22 rows moved from pending to green (those whose commands were covered by the runs above). Rows 13-06-01 and 13-06-02 (grep commands) were not run here and 13-11-02 (analyze exits 1; human review outstanding) stays pending. `nyquist_compliant` untouched.

## Owner Confirmation List (proposals, each one constant)

Nothing below is adopted until you confirm it. The page and the docs label each as a proposal.

| Proposal | Constant and place | Cost to change |
|---|---|---|
| Domain pin `cams_global` | `OpenMeteoAirQualityService.domain`, `lib/features/dashboard/data/datasources/open_meteo_air_quality_service.dart` | reversible, one constant |
| Refresh 3 h and stale label 12 h | `CachedAirQualityRepository.refreshInterval` and `staleAfter`, `lib/features/dashboard/data/repositories/cached_air_quality_repository.dart` | reversible, one constant each |
| Missing-AOD default and reference 0.05 | `AstrSkyModel.aodReference`, `lib/core/utils/astr_sky_model.dart` (mirrors `AOD_REFERENCE` in `scripts/astr_sky.py`, the vectors in `test/fixtures/astr_sky_model.vectors.json`, and the docs) | costly: moves baselines and vectors |
| Haze cause rule (named when loss is at least 0.25 mag and larger than the moon and light losses) | `AstrSkyModel.lossNoticeableMag`, same file (mirrors `LOSS_NOTICEABLE_MAG`) | costly |
| Tested range 0.5 | `AstrSkyModel.aodTestedMax`, same file (mirrors `AOD_TESTED_MAX`) | costly |
| US AQI as the standard (D-01) | `AstrAqiCategory.standard` and its bands, `website/content/flutter/astr_widgets.dart`, mirrored byte for byte into `lib/core/design/astr_widgets.dart` | costly, owner-decided |
| AQI tint mapping (green Good, sodium airglow Moderate and Sensitive, oxygen airglow Unhealthy and above; oxygen airglow also colours errors) | `AstrAqiCategory.tone`, same file | reversible |
| Attribution wording "CAMS via Open-Meteo.com" and the link | `lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart` (source row), `lib/constants/external_urls.dart`, `NOTICE`; the exact Copernicus sentence is unverified, SHIP-02 re-checks | reversible |
| AOD plausibility bound 5.0 and response cap 200 hours | `OpenMeteoAirQualityService.aodMax` and `maxHours` | reversible |
| Legacy Darkness readout and Prime View excluded from aerosols until Phase 19 (OQ7) | documented limit | decision, not a constant |
| Automatic transport recovery for air quality deferred (OQ8) | documented in the provider file and `docs/runtime-contracts.md` | decision, not a constant |

Other open items from earlier plans: whether the hero shows the "assuming clear air" note while the first fetch for a place is in flight; whether haze that only removes moonlit hours may improve the displayed state; the `--` default for all readouts and the number-only badge; the web list-row subtitle clamp parity; the 2 logical pixel margin of the AQI foot at w233 and 200% text.

## Deviations from Plan

**1. [Procedural] One website commit, no second.** Task 2 changed nothing that is committed (the VALIDATION.md update lives under `.planning`), so the plan's single closing website commit is the only commit of this plan.

**2. [Rule 1 - stale claim] The Available but not used table's aerosol row.** The plan did not mention it; leaving "Aerosol optical depth ... not used" in a table of unused variables would contradict the new section, so the row became a Dust row.

**3. [Plan wording] 0.1 degree grid.** The plan asks for "0.1 degree grid snapping". The page says the returned coordinates snapped to 0.1 degrees in the research probes, and gives the provider's documented 0.4 degree model grid as unverified, so the figure is not read as the model resolution.

**Total deviations:** 3 (1 Rule 1, 2 wording or procedural). **Impact:** none on scope.

## Issues Encountered

- `flutter analyze` on the plan's directories exits non-zero on pre-existing findings (see the table). Recorded, not fixed.
- Headless Chrome full-page screenshots of 6,000 pixels are downscaled in review, so each was cropped to read it; the 500 wide weather-clouds shot needed an 11,000 pixel window to reach the new section.

## Known Stubs

None.

## Threat Flags

None. No new network surface, endpoint or package. T-13-26 mitigated (each step recorded with its real result or as not run, counts against the baseline), T-13-27 mitigated (copies synced by the script and verified by `npm run check`), T-13-28 mitigated (no Worker or Open-Meteo call), T-13-SC: no package added.

## Next Phase Readiness

Phase 13 plans are all executed. Outstanding before the phase can be called validated: the owner's confirmation of the list above, a device pass (VoiceOver, TalkBack, red overlay), SHIP-02's re-check of the attribution wording, and the unrun 13-06 grep rows.

## Self-Check: PASSED

- Files exist: the three new source copies, `weather-clouds.mdx` and `manifest.json` (all FOUND).
- Commit `515345a` is an ancestor of HEAD; `git rev-list --count f840295..HEAD` is 1, matching `commits: 1`.
- Task 1 acceptance: the "no transparency measure today" sentence is gone (0 matches), `cams_global`, `CC BY 4.0` and `health index` present, one `<CodeTabs`, manifest lists the three files, `npm run check` exit 0, `globals.css` and `check-docs.mjs` unchanged.
- Task 2 acceptance: both `diff -q` silent; verification table above; owner list with locations above; `git diff --cached --name-only` empty, so no `.planning` file or root CLAUDE.md staged.
