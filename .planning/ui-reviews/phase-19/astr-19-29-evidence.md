# Plan 19-29 evidence: full verification and owner-gate ledger

Date: 2026-12-29 (every command below was run on this date on `main`, starting at commit `497837bd`). Output is real and trimmed only where marked. Raw logs: `/private/tmp/claude-501/s/219819141227/scratchpad/v29/`. No production Astr service was called. No device was used. Nothing in this file is a device result.

## 1. Commands and real results

### 1.1 `flutter test --no-pub` (the whole suite)

```
02:32 +4555 ~121: /Users/hp/Desktop/Work/Repositories/Astr/test/navigation/navigation_test.dart: (tearDownAll)
02:32 +4555 ~121: All tests passed!
exit=0
```

4555 passed, 121 skipped, 0 failed, in one run. The three files that earlier executors saw fail once each in a full run, `input_recovery_provider_test`, `iss_objects_route_test` (4 tests) and `sky_path_test` (1 test), all passed in this run, so no file was re-run alone to separate a failure. They stay listed as flaky in section 3 because passing once does not show the cause was removed. `test/features/sky_map` was also run alone: `+30: All tests passed!`.

### 1.2 `flutter analyze`

Whole repository (`flutter analyze`, the plan's command): `6293 issues found.`, exit 1. By severity: 4458 errors, 99 warnings, 1736 infos. By top-level directory: `website` 4717, `test` 966, `lib` 572, `scripts` 30, `archive` 8. All 4458 errors are under `website/` (4454, the app mirror in `website/content/source` analysed out of its own package) or `archive/` (4); there are 0 errors in `lib`, `test` and `scripts`. This whole-repository count cannot be compared with a baseline; no earlier record of it exists.

`flutter analyze lib` (the form the earlier handoff recorded): `572 issues found.`, exit 1; 22 warnings, 550 infos, 0 errors. The record of 2026-12-21 (Phase 17) was 516 findings and 21 warnings, so the count is higher by 56 findings and one warning since that record. `git blame` was run on every one of the 572 lines: none was last written by a Phase 19 commit; all belong to earlier work (Phases 17 and 18 and quick tasks sit between the two records). By that measure Phase 19 added no finding to `lib`.

`test` and `scripts`: 966 findings in `test` (0 errors, 17 warnings, 949 infos) and 30 in `scripts` (0 errors, 1 warning). By `git blame`, 24 of the info-level lints in `test` are on lines written by Phase 19 plans, and none is a warning or error:

| File | Lint | Count |
| --- | --- | --- |
| `test/features/context/astr_context_test.dart` | `avoid_escaping_inner_quotes` 1, `cascade_invocations` 3 | 4 |
| `test/features/dashboard/presentation/providers/night_keyed_inputs_test.dart` | `avoid_redundant_argument_values` | 1 |
| `test/features/profile/presentation/screens/locations_states_test.dart` | `always_specify_types` 11, `cascade_invocations` 1, `directives_ordering` 1 | 13 |
| `test/features/splash/presentation/splash_terms_states_test.dart` | `always_specify_types` 2, `prefer_int_literals` 4 | 6 |

These are left unfixed (outside this plan's files; style only) and are open item 3.23 below.

`flutter analyze lib/features/sky_map`: `5 issues found.`, exit 1 (infos; the plan's `&&` chain therefore stops at this step, as 19-24 also found for its own chain). `flutter test --no-pub test/features/sky_map`: `+30: All tests passed!`.

### 1.3 Repository-wide token guard

Command: the `rg` of the plan over `lib/features lib/app lib/main.dart lib/my_app.dart` with the two generated-file globs.

```
lib/features/sky_map/sky_map_screen.dart:1624:                          .copyWith(fontWeight: FontWeight.bold),
```

One hit, as expected. It is the OQ-11 line (the plan and the owner called it line 1622; it is now line 1624). The owner answered report-only, so it is unchanged and open.

### 1.4 Zero-caller greps for every deleted path

`rg -n "ForecastLogic|HighlightsFeed|TonightHighlights|tonightHighlightsState|QualitativeConditionService|BortleMpsasConverter|conditionQualityProvider|ForecastRepository\b|IForecastRepository|forecast_logic|qualitative_condition_service|bortle_mpsas_converter|tonight_highlights" lib test --glob '!*.g.dart'` returned no match (exit 1). A second search for `HighlightItem`, `HighlightsLogic`, `HighlightCard`, `BortleBar`, `ConditionQuality`, `highlightTimeProvider`, `highlights_feed`, `highlight_card` returned no match. The fifteen deleted files found in `git log --diff-filter=D` (highlights entities, logic, providers and widgets, `forecast_logic.dart`, the Forecast repository and interface, `qualitative_condition_service.dart`, `bortle_mpsas_converter.dart`, `condition_quality.dart`, `condition_quality_provider.dart`, `bortle_bar.dart`) do not exist.

### 1.5 Mirrors

`cmp` of every `website/content/flutter/astr_*.dart` against `lib/core/design/`: 22 identical, 0 different, 0 without an app copy.

### 1.6 Event validators

```
dart run scripts/ephemeris/validate_events_astronomical.dart assets/ephemeris/de442s.bsp docs/data/events-usno-moon-seasons.json
Moon phases: compared 74, largest difference 41.3 s (limit 90 s); Equinoxes: 3, 18.8 s; Solstices: 3, 30.4 s            exit=0
dart run scripts/ephemeris/validate_events_geometry.dart assets/ephemeris/de442s.bsp docs/data/events-geometry-reference.json
Oppositions: 7, 15.6 s (60 s); Greatest elongations: 11, 0.2 s (120 s); Moon conjunctions: 85, 2.1 s (60 s);
Planet conjunctions: 23, 53.0 s (600 s); Horizons spot checks all inside 1800 s (largest: Jupiter opposition 867.0 s)  exit=0
dart run scripts/ephemeris/validate_events_eclipse.dart assets/ephemeris/de442s.bsp docs/data/events-eclipse-reference.json
Lunar like for like: 8 compared, 0.04 s greatest, 0.07 s contact (10 s); published: 2.6 s (120 s), contacts 62.8 s (180 s);
Solar like for like: 20 eclipses, 0.06 s (30 s); local: 13 visible cases, 0.045 s (10 s)                                  exit=0
```

(Lines condensed from the validators' own output; the full text is in `v29/validators.txt`.) "Solar local published circumstances: not run" is the validator's own statement: the USNO eclipse service ends in 2024 and no published local circumstances were used.

### 1.7 Website, in the order of `website/AGENTS.md`

| Step | Result |
| --- | --- |
| `npx tsc --noEmit` | exit 0, no output |
| `npm run lint` | ran, no finding printed (exit status not captured on the first run; the run printed only the script header) |
| `npm run build` | completed, every route listed as static, no error (exit status not captured on the first run) |
| `npm run build:turbo` | completed, every route listed as static, no error (exit status not captured on the first run) |
| `npm run check` | exit 0 (re-run with the status captured after the last documentation edit); no line begins `FAIL`; includes `ok   145 source copies match the repository`, the event row, event list and forecast day row component checks and the page-contract checks |
| `node website/scripts/sync-source.mjs --check` | exit 0: `ok   145 source copies match the repository (0 originals not present)` |
| `npm run check -- --http prod` | **Not run.** It requests the production site, which this plan must not do. |

For `npm run lint`, `npm run build` and `npm run build:turbo` the exit status was not captured on the run that produced the output above (the output was piped through `tail`); their output shows no error or failed route. `tsc`, `check` and `sync-source --check` were re-run after the last documentation edit with the status captured, all 0.

### 1.8 Not run

- `npm run check -- --http prod` (production request).
- The three-port visibility and sky checks (`scripts/astr_sky.py`, the Dart model tests as a port check, the website TypeScript port): no scorer or model changed in this plan, and the plan says to run them only if one did. The whole Flutter suite did run the Dart model tests.
- Any physical-device, simulator or screen-reader run. No capture was made in this plan; no screen changed.
- The conditional OQ-11 fix: not made (owner answer report-only).
- The Python reference generators (they need the pinned wheels and network sources): not re-run; only the Dart validators against the committed references were run.

## 2. Documentation reconciliation made in this plan

`docs/next-steps.md`: a current-status paragraph for the end of Phase 19, the C3 to C7 notes, a paragraph of open findings, the Phase 20 order and two stale "until Phase 19" sentences. `docs/astr_sky_synthesis.md` and `docs/runtime-contracts.md`: the DARKNESS and Prime View "until Phase 19" sentences (stale: Phase 19 did not change them and the Atmospherics sheet still reads both calculators), the Events "later plans" sentence (stale: all finders are registered), the plus 10 sentence (now states finding F1 and that the last selectable night is +9), and the Release checks sentence. `docs/celestial-events.md`: a status table of every event type (built, qualified against, coverage, owner conventions), the open D-18 types and the open row findings. `docs/session-handoff.md`: the Phase 19 acceptance record. `scripts/ephemeris/README.md`: the event generators and validators were missing and are now listed (outside this plan's file list; named as a deviation in the summary). No website page was found stale by `npm run check`; plans 19-33's reconciliation held.

## 3. Owner-visible findings carried into the ledger (all open; none decided; none fixed here)

| # | Finding | Source |
| --- | --- | --- |
| 3.1 | F1: the +10 night is only partly inside the retained weather window (ends 00:00 of day +11). Forecast shows it static: astronomical state, `--:--`, pill Weather unavailable; last selectable night +9. Contradicts D-19 wording for +10. Owner: leave open, report. Skipped test in `atmospherics_sheet_test.dart`; `WINDOWS.md` 36 | 19-24, 19-26, 19-33 |
| 3.2 | F2: a Retry beside the air-quality pill at +6, where it can never succeed. `WINDOWS.md` 37 | 19-24 |
| 3.3 | F3: Home at 320 wide, MOONRISE and MOONSET break mid-word in the conditions card | 19-24 |
| 3.4 | F4: Home at 320 wide, the visibility card label truncates; text at 150 percent or more overflows the Home card pair | 19-24 |
| 3.5 | Objects at 320 wide and 200 percent text: overflow in `catalog_screen.dart` `_inView` | 19-25 |
| 3.6 | Add location says nothing for a failed or empty search | 19-27 |
| 3.7 | A failed read of the saved places is shown as empty | 19-27 |
| 3.8 | A failure to accept the Terms is invisible; Splash has no stale or offline presentation | 19-28 |
| 3.9 | Red Mode: the dimmer controls (the filled `AstrGlassButton` and the outline button) | 19-24 and earlier |
| 3.10 | The day-offset words on Upcoming events rows repeat the date column | 19-23 |
| 3.11 | Moon phase, equinox and solstice rows carry a map button (19-18); the owner may not want it | 19-18 |
| 3.12 | The ISS pass list and disclosure row are built but no screen draws them | 19-33 |
| 3.13 | The Sun minimum altitude for solar eclipses reuses the 5 degree lunar constant; the owner never confirmed it | 19-34 |
| 3.14 | Rotation coverage ends 2027-05-20 as a stated bound; IERS Bulletin C 73 is due about January 2027 | 19-09, 19-32 |
| 3.15 | Meteor showers are not shipped (D-03 not cleared) | 19-22, 19-35 |
| 3.16 | The weather payload is about four times larger (504 hourly rows per retained place); not measured on a device | 19-05 |
| 3.17 | Flaky tests: `input_recovery_provider_test`, `iss_objects_route_test` (4), `sky_path_test` (1) each failed once in a full run and passed alone; all passed in the full run of 2026-12-29 | earlier executors |
| 3.18 | Stale `scripts/ephemeris/README.md` entries: the event generators and validators were not listed (fixed in this plan) | 19-11, 19-17, 19-20, 19-34 |
| 3.19 | `docs/stellarium-map-research.md` line 21 still says the topocentric window ends 2027-02-27; the file is git-ignored and was not edited | 19-32 |
| 3.20 | The legacy `DarknessCalculator` and `PrimeViewCalculator` still feed the Atmospherics DARKNESS readout and Prime View; no aerosol or natural term | 19-33, 19-29 |
| 3.21 | The Sky Map font-weight token-guard hit (OQ-11) | this plan |
| 3.22 | Tier B legacy code not deleted (OQ-10) | this plan |
| 3.23 | 24 info-level style lints in four Phase 19 test files (section 1.2) | this plan |
| 3.24 | The provider gap from 19-20 and 19-21: `event_visibility_provider.dart` returns no-night for polar day before any rule and needs a ready sky even for an eclipse rule; 19-34 reports the eclipse rule works without a night | 19-20, 19-21, 19-34 |

## 4. Owner-gate ledger

Answers are the rows of `19-OWNER-DECISIONS.md` unless stated. "Open" means no owner answer closes it.

| Gate | Plan | Answer or state |
| --- | --- | --- |
| EPH-MECHANISM | 19-03 | Answered: bounded-utc-policy (mechanism B, end 2027-05-20) |
| Python tool install (three wheel digests) | 19-03 | Approved by the owner in the Task 2 dialog; recorded in `19-03-SUMMARY.md` and `19-EPHEMERIS-SPIKE.md` (no row in the decisions table) |
| OPEN-1 | 19-19 | Answered: defaults (no subtitle, seven rows, days first) |
| OPEN-2 | 19-12 | Answered: section 5 default for the day row |
| OPEN-3 | 19-06 | Answered: defaults (occurrence not shown) |
| OPEN-4, OPEN-4b | 19-18 | Answered: defaults (candidate glyphs; a conjunction opens its first-named object; no control for a radiant) |
| OPEN-5 | 19-06 | Answered: 24-hour times |
| OPEN-6 | 19-18 | Answered: the toast says Sky Map |
| OPEN-7 | 19-19 | Answered: tap goes to Home, no mark |
| OPEN-8 | 19-08 | Answered: per-row Clouds not included note |
| OPEN-9 | 19-08 | Answered: captions as written |
| OPEN-10 | 19-08 | Answered: date column authored by the website page, 320 wide |
| OQ-1 | 19-19 | Answered: no aerosol note on a row |
| OQ-2 | 19-13 | Answered: same words as Home; Weather unavailable beyond coverage |
| OQ-3 | 19-13 | Answered: rate every covered night |
| OQ-4A | 19-07 | Answered: Moon phases informational |
| OQ-4B | 19-22 | Answered: peak night only; proposals 20 degrees, magnitude 5.0, 75/50/25/10 percent (no shower ships, so no effect yet) |
| OQ-4C | 19-20 | Answered: greatest night only |
| OQ-5 | 19-17 | Answered: equal ecliptic longitude; proposals 5 and 3 degrees |
| OQ-6 | 19-20 | Answered: NASA convention; Moon minimum altitude 5 degrees; shares 90, 60, 30, 10 |
| OQ-8 | 19-18 | Answered: limitation accepted (Sky Map opens at its live time) |
| OQ-9 | 19-19 | Answered: no extra named staleness bugs |
| OQ-10 | 19-29 | Answered 2026-12-29: report-only (Tier B stays). **Open** as dead code |
| OQ-11 | 19-29 | Answered 2026-12-29: report-only (Sky Map line stays). **Open** as one token-guard hit |
| D-18 | 19-29 | Answered 2026-12-29: report-only (types stay out). **Open** as unbuilt types |
| OQ-7 (meteor table rights, research question) | 19-22 | Answered through D-03-SOURCE below; it has no row of its own |
| D-03-SOURCE | 19-22 | Answered: not cleared. **Open** until a source is cleared; no meteor shower ships |
| F1 (+10 night) | 19-24 | Owner: leave open, report. **Open**, not a decisions-table row |
| Sun minimum altitude (solar eclipse) | 19-34 | **Open**: never confirmed by the owner (finding 3.13) |
| Section 3 findings 3.2 to 3.12, 3.16 to 3.19, 3.24 | various | **Open**: no owner decision on any |

## 5. Phase 20 inputs (no device claim is made anywhere above)

Physical Android and iOS runs of Home, Atmospherics, Objects, Forecast, Settings, Locations, Add location, Splash and Terms; narrow-device (320) and large-text (150 and 200 percent) runs; VoiceOver and TalkBack; Red Mode on a device; a measured frame budget for event scans (QUAL-02) and for the local solar eclipse calculation; the weather payload and Hive entry sizes; and the date-reopened coverage ends when IERS Bulletin C 73 appears.

## 6. Requirements

UX-01, UX-02 and UX-03 are not marked complete by this plan. The phase verifier decides.
