---
phase: 13-air-quality-in-sky-state-and-atmospherics
plan: "09"
subsystem: ui
tags: [design-system, flutter, widget-tests, aqi, accessibility, contrast, mirror]

requires:
  - phase: 13-air-quality-in-sky-state-and-atmospherics
    provides: toned pill, readout placeholder, list-row subtitle lines (plan 07) and AstrAqiCategory, cloud-bar AQI foot, hero data-state notes (plan 08), as website Flutter sources
provides:
  - lib/core/design/astr_widgets.dart and astr_list.dart as byte mirrors of the website sources
  - Widget tests for AstrPill.tone, AstrAqiCategory, the cloud-bar AQI foot in every state, hero data-state notes, readout placeholder, list-row subtitleMaxLines
  - Measured composited contrast of the three toned pills (15.21, 15.34 and 15.65 to 1) and the measured foot width at w233 and 200 percent text
affects: [13-10, 13-11]

actuals:
  tokens: 16200
  tasks: 2
  commits: 3
plan_head_before: 2140573cc98b36b8508ec22192f9f6f5a9f0a0bb
plan_head_after: e84d5d5c88e00c9711b766030536670be760d83f

tech-stack:
  added: []
  patterns:
    - "Mirror by cp from website/content/flutter, enforced by token_mirror_test and diff -q"
    - "Contrast measured in a test with the WCAG luminance formula over the composited pill fill"

key-files:
  created:
    - test/core/design/astr_aqi_category_test.dart
  modified:
    - lib/core/design/astr_widgets.dart
    - lib/core/design/astr_list.dart
    - test/core/design/astr_list_test.dart
    - test/core/design/astr_widgets_test.dart
    - test/core/design/red_mode_components_test.dart

key-decisions:
  - "The mirror is a cp of the two website files and nothing else; the owner's uncommitted calendar edits were left untouched and unstaged"
  - "Cloud-bar foot tests host the bar in a scroll view, because AstrCloudBar's Column is main-axis max and fills a bounded host, which would hide height checks and cause false overflow at 200 percent text"
  - "Per-task commits (three: RED test, GREEN mirror, Task 2 tests) rather than the single app commit the plan's closing note names"

patterns-established:
  - "Spoken labels asserted with find.bySemanticsLabel under tester.ensureSemantics"
  - "A foot or note state compared by bar height across states, so a state change cannot jump the layout"

requirements-completed: ["AIR-04", "AIR-05"]

coverage:
  - id: D1
    description: "The design mirror is byte-identical to the website sources"
    requirement: "AIR-04"
    verification:
      - kind: other
        ref: "diff -q website/content/flutter/astr_widgets.dart lib/core/design/astr_widgets.dart; diff -q website/content/flutter/astr_list.dart lib/core/design/astr_list.dart"
        status: pass
      - kind: unit
        ref: "test/core/design/token_mirror_test.dart"
        status: pass
      - kind: unit
        ref: "test/core/design/token_guard_test.dart"
        status: pass
    human_judgment: false
  - id: D2
    description: "AstrAqiCategory band edges, labels, tones and the US AQI standard name"
    requirement: "AIR-04"
    verification:
      - kind: unit
        ref: "test/core/design/astr_aqi_category_test.dart"
        status: pass
    human_judgment: false
  - id: D3
    description: "Toned pill, cloud-bar AQI foot in every state, Retry rules, retryBusy, cloud meaning unchanged, w233 at 200 percent text"
    requirement: "AIR-04"
    verification:
      - kind: unit
        ref: "test/core/design/astr_widgets_test.dart (groups AstrPill tone, AstrCloudBar AQI foot)"
        status: pass
    human_judgment: true
    rationale: "The tests prove structure, spoken labels and layout at w233 and 200 percent text. How the toned badge and the foot look on a device and under the real red overlay has not been seen by anyone; the owner has not reviewed it."
  - id: D4
    description: "Readout placeholder, list-row subtitleMaxLines and hero data-state notes"
    requirement: "AIR-05"
    verification:
      - kind: unit
        ref: "test/core/design/astr_list_test.dart; test/core/design/astr_widgets_test.dart (group AstrSkyHero data-state notes)"
        status: pass
    human_judgment: false
  - id: D5
    description: "Measured composited contrast of the toned pill words is at least 4.5 to 1"
    requirement: "AIR-04"
    verification:
      - kind: unit
        ref: "test/core/design/astr_aqi_category_test.dart (group toned pill contrast)"
        status: pass
    human_judgment: false
  - id: D6
    description: "Meaning survives the red overlay: number, standard name and spoken category"
    requirement: "AIR-04"
    verification:
      - kind: unit
        ref: "test/core/design/red_mode_components_test.dart"
        status: pass
    human_judgment: true
    rationale: "The test proves the words and spoken label exist under RedModeOverlay; whether the tint steps remain distinguishable enough to the eye is a device judgement."

duration: 45min
completed: 2026-12-08
status: complete
---

# Phase 13 Plan 09: Design Mirror and Component Tests Summary

**The toned pill, US AQI foot, readout placeholder, list-row lines and hero notes are mirrored byte for byte into `lib/core/design` and proven by 50 new tests, with composited pill contrast measured at 15.2 to 15.7 to 1 and the foot measured to fit (189 of 191) at w233 and 200 percent text.**

## Performance

- **Duration:** about 45 min (start time was not captured at launch; this is an estimate)
- **Completed:** 2026-12-08T16:06Z
- **Tasks:** 2
- **Files modified:** 6 (1 created)

## Accomplishments

- Mirror: `website/content/flutter/astr_widgets.dart` and `astr_list.dart` copied with `cp` over the `lib/core/design` files. `diff -q` is clean and `token_mirror_test.dart` and `token_guard_test.dart` pass.
- Readout and list row: the placeholder readout draws `--` in the title style with its badge and no detail, meter, bars or icon; without it the default `Unavailable` plus detail look is unchanged; data, loading and stale ignore it; the merged semantics read label, badge and dash. `subtitleMaxLines: null` shows the full three-sentence subtitle at 200 percent text and makes the row taller than the default clamp of two. The backstop edge is asserted: `Unhealthy for Sensitive Groups` is in the readout's semantics label at 200 percent while the visible detail keeps `maxLines: 2`.
- `AstrAqiCategory`: pairs 50/51, 100/101, 150/151, 200/201, 300/301, the extremes 0 and 500, a negative value and values above 500; labels, tones (aurora green, sodium airglow twice, oxygen airglow three times) and the standard name `US AQI`.
- Toned pill: stroke is the tone's 400 stop, fill is that stop at `Mag.m4`, words are palette 50; quiet wins; no tone and `deepSpace` keep the accent look; `auroraPink` and `spaceGrey` fail the assert.
- Cloud-bar foot: data Good 42 and Unhealthy 162, stale with note, loading, unavailable with note and Retry (and the Retry press), unsupported with the note and no Retry, Retry needing the note, `retryBusy` drawing exactly the loading foot (same bar and spinner size, no note or Retry). Spoken labels `US AQI 42, Good`, `US AQI loading` (once, the spinner's own label not read) and `US AQI unavailable`. Bar height is equal for the loading, data and unavailable foot at 1x and 2x text. The foot reads the same in every cloud state: data, loading, error, error without Retry, compact error with and without Retry (same badge, size and leading edge; the cloud's own Retry is never an AQI Retry). The percentage, label, track and error group keep their offsets with or without `aqi`. `AstrConditionsCard.aqi` reaches the bar.
- Hero: in the data state every note follows the cause, Best time and note in order, at `labelSm`, with no icon, pill or Retry; loading ignores notes.
- Red mode: with `RedModeOverlay` enabled the toned badges draw `US AQI 42` and `US AQI 162` and speak their category, and a stale cloud-bar foot speaks `US AQI 120, Unhealthy for Sensitive Groups` and shows its age in words.

## Measurements (recorded, not trusted)

| Measure | Value |
|---|---|
| Contrast, aurora green (palette 50 over 400 at Mag.m4 over ink) | 15.21 to 1 |
| Contrast, sodium airglow | 15.34 to 1 |
| Contrast, oxygen airglow | 15.65 to 1 |
| Badge `US AQI 162` at w233 and 200 percent text | 189.0 wide, free width 191.0 (2 to spare) |
| Widest badge over the whole range 0 to 500 at the same setting | 189.0 (at value 10; all values are within 1 px) |
| Same badge at w233 and 100 percent text | 118.4 wide |

All three ratios clear 4.5 to 1 by a wide margin, so the owner stop rule did not trigger and no stop, opacity step or tone was changed. The ratio uses ink as the backdrop; on a real sky background the glass is lighter, so the true ratio sits a little lower but far above 4.5.

The plan's UI-SPEC figures (about 126 against 191) were checked against a real measurement: at 100 percent text the badge is 118.4, at 200 percent it is 189.0, so the 200 percent fit holds but with only 2 logical pixels to spare. A wider font fallback or a further change to the pill padding would break it; the test asserts the fit.

## Task Commits

1. **Task 1 RED: failing tests for the readout placeholder and list-row lines** - `0256e61` (test). The suite failed to compile against the old design files, as expected.
2. **Task 1 GREEN: mirror the design source into the app** - `413ab82` (feat)
3. **Task 2: toned pill, category, foot, hero notes, red mode and contrast tests** - `e84d5d5` (test)

**Plan metadata:** committed separately (docs: complete plan)

## Files Created/Modified

- `lib/core/design/astr_widgets.dart` - byte mirror (AstrPill.tone, AstrAqiCategory, AstrCloudAqi, AstrCloudBar.aqi, AstrConditionsCard.aqi, AstrSkyHero data notes)
- `lib/core/design/astr_list.dart` - byte mirror (AstrReadout.placeholder, AstrListRow.subtitleMaxLines)
- `test/core/design/astr_aqi_category_test.dart` - new: bands, labels, tones, standard, contrast
- `test/core/design/astr_list_test.dart`, `astr_widgets_test.dart`, `red_mode_components_test.dart` - extended; every existing case kept

## Decisions Made

See key-decisions. The three UI-SPEC open items (oxygen airglow tint also colours errors, `--` as the default for all readouts, number-only badge) are untouched and remain owner review items.

## TDD Gate Compliance

Task 1 followed RED then GREEN: `0256e61` (test, failing to compile) then `413ab82` (feat, mirror). Task 2 tests were written after the mirror, against already-landed and already-website-reviewed behaviour, so there is no RED commit for it; each test was written to the spec, and they assert behaviour the mirror already provides. There was no refactor step.

## Deviations from Plan

**1. [Process] Three commits rather than the single app commit the plan's closing note names**
- Per-task commits with a RED and GREEN split for Task 1. Only `lib/core/design` and `test/core/design` files were staged; no `.planning`, root `CLAUDE.md` or calendar file.

**2. [Rule 1 - Harness bug in my own test] Foot tests overflowed in a bounded host**
- **Found during:** Task 2
- **Issue:** `AstrCloudBar` draws a main-axis-max `Column`, so in a bounded test host (600 high) it fills the height. That made a height comparison vacuous and caused a false 144 pixel overflow at 200 percent text.
- **Fix:** the test helper hosts the bar in a `SingleChildScrollView`, as a real scrolling screen does. `lib/core/design` was not edited.
- **Commit:** `e84d5d5`

**3. [Scope note] `flutter analyze` is not exit 0 for the changed directories**
- `flutter analyze lib/core/design test/core/design` reports 5 info-level lints, all in files this plan does not touch (`astr_gradients.dart`, `astr_opacity.dart` x2, `astr_type.dart`; the five are pre-existing). No issue is reported in a file this plan changed or created, after fixing the lints my own tests raised. Left alone per the scope boundary; logged below.

**Total deviations:** 3 (1 process, 1 harness bug, 1 scope note). **Impact:** none on scope or contract.

## Verification (each step run, results)

- `diff -q` on both mirrored files: run, clean.
- `flutter test --no-pub test/core/design/`: run, 396 tests, all passed, including `token_mirror_test.dart` and `token_guard_test.dart`.
- `flutter analyze lib/core/design test/core/design`: run, 5 pre-existing infos in untouched files, none in this plan's files.
- Device checks (VoiceOver and TalkBack reading, real red overlay, real font metrics): not run.

## Issues Encountered

- The unrelated owner edits (`lib/core/design/astr_calendar.dart`, `test/app/router/night_picker_sheet_test.dart`, `website/content/components/night-calendar.mdx`, `website/content/flutter/astr_calendar.dart`) were left modified and unstaged. `token_mirror_test.dart` passes with them because the app and website calendar copies are edited together.
- `dart format` was run once on `astr_widgets_test.dart` and reformatted the whole file; I reverted the file with `git checkout -- <file>` and re-applied only my additions, so the diff is additions only.

## Deferred Items

- Pre-existing analyzer infos in `astr_gradients.dart:9,79`, `astr_opacity.dart:12,35`, `astr_type.dart:53` (not caused by this plan).

## Known Stubs

None.

## Threat Flags

None. No new endpoint, auth path or file access; no package added.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness

- Plan 10 can pass `AstrCloudAqi` and hero `notes` from the air-quality providers; the mirrored components and their behaviour are now proven in `test/core/design`.
- Owner to know: the foot fits at w233 and 200 percent text by 2 logical pixels (189 of 191).

## Self-Check: PASSED

- Files exist: `test/core/design/astr_aqi_category_test.dart` and the five modified paths.
- Commits `0256e61`, `413ab82`, `e84d5d5` are ancestors of HEAD.

---
*Phase: 13-air-quality-in-sky-state-and-atmospherics*
*Completed: 2026-12-08*
