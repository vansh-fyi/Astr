---
phase: 13-air-quality-in-sky-state-and-atmospherics
plan: "10"
subsystem: ui
tags: [flutter, riverpod, air-quality, aqi, aod, haze, atmospherics, conditions-card, hero, attribution, accessibility]

requires:
  - phase: 13-air-quality-in-sky-state-and-atmospherics
    provides: keyed air-quality state, AirQualityReading, airQualityCanRetry, retryAirQuality (plan 03); haze cause and SkyVerdict.aerosolDefaultedHours (plan 04); mirrored AstrCloudAqi, AstrAqiCategory, readout placeholder, list-row subtitleMaxLines, hero notes (plan 09)
provides:
  - AirQualityWords (pure, shared): updatedLabel, validLabel, aodUsable, hazeDetail, the cloud-bar foot builder and the one statement
  - ConditionsCard AQI foot, independent of the cloud, with Retry only when a new attempt can help
  - AtmosphericsSheet AIR QUALITY and HAZE readouts, statement pill with Retry, Air and the sky row, Air quality data source row, openLink seam
  - ExternalUrls.openMeteo
  - HomeSkyHero.causeLabel haze case and HomeSkyHero.partialNotes
affects: [13-11 website source sync and device review, 13-ship SHIP-02 attribution wording, Phase 19 legacy Darkness and Prime View aerosols]

plan_head_before: aa2adfd6ce5762f4672534c9d0b4ae3834028646
plan_head_after: f840295a8265ef1b08bac5bafced6fb3c9103b00

actuals:
  tokens: 20000
  tasks: 3
  commits: 6

tech-stack:
  added: []
  patterns:
    - "One pure words helper owns the foot, the statement and the time labels, so the card and the sheet say the same thing for the same key"
    - "Hours are labelled in the observed place's zone through observerTime, with a date only when the local date differs; a zone that cannot be resolved gives null, never a UTC time"
    - "A threshold that must not be a literal is expressed through the printed precision: a haze loss that rounds to 0.0 at one decimal reads No dimming"
    - "A test seam added as a const constructor parameter defaulting to the existing helper (AtmosphericsSheet.openLink = openUrl)"

key-files:
  created:
    - lib/features/dashboard/presentation/widgets/air_quality_words.dart
    - test/features/dashboard/presentation/widgets/air_quality_words_test.dart
  modified:
    - lib/features/dashboard/presentation/widgets/conditions_card.dart
    - lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart
    - lib/features/dashboard/presentation/widgets/home_sky_hero.dart
    - lib/constants/external_urls.dart
    - test/features/dashboard/presentation/widgets/conditions_card_test.dart
    - test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart
    - test/features/dashboard/presentation/widgets/home_sky_hero_test.dart
    - test/features/dashboard/presentation/pages/home_screen_test.dart

key-decisions:
  - "The foot and the statement decide Retry from airQualityCanRetry and from a missing value in an otherwise ready reading (as plan 03 asked), never from CurrentInput.retryable; an unsupported date never has one"
  - "A running Retry is read from airQualityRetryingProvider, or from the result provider loading while a Retry is on offer, so a routine refresh of a settled reading stays quiet"
  - "No dimming is the loss rounding to 0.0 at one decimal, which is the plan's under-0.05-mag rule without the literal the acceptance criteria forbid"
  - "A recoverable whole-hour failure names both missing values in the one statement (Air quality unavailable, then the haze part), because the verdict assumed clear air for that hour"
  - "Month names come from a fixed English table, not intl DateFormat, so the labels cannot change with the phone's locale"
  - "The explanation subtitle builds the standard name from AstrAqiCategory.standard rather than writing it as a literal"

patterns-established:
  - "Screens never draw their own air-quality card, state or label: the sheet and the card use the mirrored AstrReadout, AstrPill, AstrListRow and AstrCloudAqi"
  - "The hero's partial-disclosure notes derive from the verdict's own counts and the hero's test harness makes any read of the air-quality providers throw"

requirements-completed: ["AIR-02", "AIR-03", "AIR-04", "AIR-05"]

coverage:
  - id: D1
    description: "Home's cloud bar carries an independent AQI foot in every state: loading, data, stale with Air quality updated HH:mm, unavailable with Retry, unsupported without Retry, retryBusy as the loading foot; the cloud percentage and track are untouched"
    requirement: AIR-04
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/widgets/conditions_card_test.dart (group the AQI foot of the cloud bar)"
        status: pass
      - kind: unit
        ref: "test/features/dashboard/presentation/widgets/air_quality_words_test.dart (group foot)"
        status: pass
    human_judgment: false
  - id: D2
    description: "Times are the observed place's zone (half-hour zone kept), with a date only when the local date differs"
    requirement: AIR-04
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/widgets/air_quality_words_test.dart (groups updatedLabel, validLabel); conditions_card_test.dart (updated time is the observed place time)"
        status: pass
    human_judgment: false
  - id: D3
    description: "Atmospherics shows AIR QUALITY (US AQI, value, category) and HAZE (AOD, two decimals, dimming detail) after the four readouts; each fails alone with -- and its badge, never the word Unavailable"
    requirement: AIR-05
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart (group air quality: AIR QUALITY and HAZE)"
        status: pass
    human_judgment: false
  - id: D4
    description: "One statement pill under the grid joins stale age, missing AQI, unsupported date, assumed clear air for the hour and for some hours, with Retry only when recoverable; loading and a running Retry draw neither"
    requirement: AIR-05
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart; air_quality_words_test.dart (group statement)"
        status: pass
    human_judgment: false
  - id: D5
    description: "Explanation row Air and the sky and the pressable Air quality data source row opening https://open-meteo.com/, shown only beside a displayed value, with the spoken attribution label"
    requirement: AIR-05
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart (explanation row, source row cases, opener spy)"
        status: pass
    human_judgment: true
    rationale: "The words are tested; the attribution wording is a proposal that SHIP-02 re-verifies against Open-Meteo's licence, and how the rows read on a device has not been seen by the owner"
  - id: D6
    description: "A new place is pending in the same frame on the sheet, never the previous place's air quality (D-08a), through the real keyed providers"
    requirement: AIR-02
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart (a new place is pending in the same frame)"
        status: pass
    human_judgment: false
  - id: D7
    description: "The hero reads Limited by haze and discloses an assumed clear sky in words (all hours, some hours, none), with no Retry and no read of air quality"
    requirement: AIR-03
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/widgets/home_sky_hero_test.dart (groups causeLabel, partialNotes, the hero discloses an assumed clear sky)"
        status: pass
    human_judgment: false
  - id: D8
    description: "How the badge, statement, rows and hero notes look and read on a device with VoiceOver and TalkBack, and under the red overlay"
    verification: []
    human_judgment: true
    rationale: "Device and assistive-technology review is plan 11; no automated test establishes how it looks or sounds to a person"

duration: 13min
completed: 2026-12-08
status: complete
---

# Phase 13 Plan 10: Air quality on the screens Summary

**Home's cloud bar now carries an independent AQI foot, Atmospherics gains AIR QUALITY and HAZE readouts with one statement, an explanation row and a CAMS via Open-Meteo.com source row, and the hero names haze and says in words when it assumed clear air, all read from the keyed air-quality providers and the mirrored design components.**

## Performance

- **Duration:** about 13 min
- **Started:** 2026-12-08T16:22:11Z
- **Completed:** 2026-12-08T16:34:18Z (code); summary after
- **Tasks:** 3 (all tdd="true"; RED then GREEN for each)
- **Files:** 10 (2 created, 8 modified; 1193 insertions, 3 deletions)

## Accomplishments

- **AirQualityWords** (pure, 37 cases): `updatedLabel` and `validLabel` in the observed zone (Delhi's half-hour zone, a date such as `4 Jan, 23:00` when the local date differs, never a UTC time), `hazeDetail` from the model (`Above tested range` past `aodTestedMax`, `No dimming` when the loss prints as 0.0, else `Stars dimmed X mag`), `aodUsable` (the verdict's rule: finite and at least zero), the cloud-bar `foot` for every state and the one `statement` with its Retry rule.
- **ConditionsCard:** watches `airQualityInputStateProvider` and passes the foot as `aqi:`; cloud, times and Explore arguments are as they were. 11 new cases: loading, data, stale with note, place-zone time, date prefix, missing AQI, recoverable failure, unsupported without Retry, cloud error beside a data foot, cloud data beside an unavailable foot, and a Retry tap that asks the repository to refresh once and shows exactly the loading foot until it settles.
- **AtmosphericsSheet:** AIR QUALITY (badge `US AQI`, value, category as detail, no meter, bars or icon) and HAZE (badge `AOD`, two decimals, dimming detail) after the original four; the unavailable cells show `--` with the badge; the statement pill and tiny Retry; `Air and the sky`; and `Air quality data` (shown only beside a displayed value) opening `ExternalUrls.openMeteo` through `openUrl`. 26 new cases, including the real keyed providers for a place change.
- **HomeSkyHero:** `haze` maps to `Limited by haze`; `partialNotes` gives `Haze unavailable, assuming clear air`, `Haze unavailable for some hours, assuming clear air` or nothing, from `aerosolDefaultedHours` and `darkHours` alone. The test harness makes any read of the air-quality providers throw, so the hero provably does not touch them.
- **Existing expectations:** all kept. The home screen tests only gained a pending air-quality override. One existing sheet assertion lists the readout labels and had to include the two new cells (see Deviations).

## Task Commits

1. **Task 1 RED** - `802fba5` (test): words, foot and card cases; the words file did not exist yet (compile failure) and 11 card cases failed on a null foot
2. **Task 1 GREEN** - `5953d26` (feat): `air_quality_words.dart` and the card foot
3. **Task 2 RED** - `07bc368` (test): sheet cases; failed to compile on the missing `openLink` seam and `ExternalUrls.openMeteo`
4. **Task 2 GREEN** - `1fb65b4` (feat): readouts, statement, explanation and source rows, URL constant
5. **Task 3 RED** - `f77e6d2` (test): hero cases; failed to compile on the missing `partialNotes`
6. **Task 3 GREEN** - `f840295` (feat): haze label and partial notes

**Plan metadata:** committed separately (docs: complete plan)

## Files Created/Modified

- `lib/features/dashboard/presentation/widgets/air_quality_words.dart` - the shared words, foot and statement
- `lib/features/dashboard/presentation/widgets/conditions_card.dart` - the AQI foot wiring
- `lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart` - two readouts, statement, two rows, `openLink` seam
- `lib/features/dashboard/presentation/widgets/home_sky_hero.dart` - haze label, `partialNotes`, notes on the data hero
- `lib/constants/external_urls.dart` - `openMeteo`
- `test/features/dashboard/presentation/widgets/air_quality_words_test.dart` - new
- `test/features/dashboard/presentation/widgets/{conditions_card,atmospherics_sheet,home_sky_hero}_test.dart` and `test/features/dashboard/presentation/pages/home_screen_test.dart` - extended

## Decisions Made

See key-decisions. Plan 13-04's note asked for the haze label "in all three languages": hero cause labels in this app are English literals with no localisation table, so one English label was added; nothing in the repository to extend for the other languages.

## TDD Gate Compliance

Each task has a `test(13-10)` commit before its `feat(13-10)` commit. The RED states were compile failures for the missing helper, seam and function (as in plans 09 and 13-03's skeletons), plus 11 assertion-level failures for the card. The plan is `type: execute`, so the format-based RED classifier was not run; the semantic assessment is that every failure was on a symbol or behaviour the plan introduces, not on setup or fixtures. No refactor commit.

## Deviations from Plan

**1. [Procedural] Six commits instead of one app commit.** The plan's closing note asks for one; the dispatcher requires a commit per task and the TDD addendum RED then GREEN, as in plans 01 to 04 and 09. Only the ten plan files were staged; `.planning` and the root CLAUDE.md were not.

**2. [Rule 1 - plan contradiction] One existing sheet assertion had to change.** `atmospherics_sheet_test.dart`, case "seeing is no readout now", asserted the readout labels were exactly `VISIBILITY, DARKNESS, HUMIDITY, TEMP`. The plan itself adds two readouts after them, so the list now ends with `AIR QUALITY, HAZE`. Its intent (SEEING is no readout) is untouched. Commit `1fb65b4`.

**3. [Plan wording] `updatedLabel` and `validLabel` return `String?`, and `foot` returns a non-null `AstrCloudAqi`.** The plan said `String` and `AstrCloudAqi?`. A zone that cannot be resolved gives null (the owner rule: a UTC or device time is never shown as the place's time) and the callers drop the time or say `Air quality is out of date`; `foot` is never null because every state has a foot, and the card passes a loading foot when there is no observer yet.

**4. [Plan wording] Fixed English month table instead of intl `DateFormat`.** Same `d MMM, HH:mm` output, but it cannot change with the phone's locale (the app has an easy_localization Turkish mode that would otherwise render Turkish month names beside English copy).

**5. [Acceptance vs plan] `No dimming` is the loss printing as 0.0 at one decimal.** The plan words it as under 0.05 mag, but its own acceptance criteria forbid that literal in the words file. A loss under 0.05 rounds to 0.0, so the two are the same rule (`aodForLoss(0.04)` is covered by a test).

**6. [Rule 2 - disclosure] A recoverable whole-hour failure names both values.** The plan did not say what the statement reads when no reading exists. It reads `Air quality unavailable · Haze unavailable, assuming clear air (AOD 0.05) for the selected hour`, because the verdict did assume clear air for that hour and D-04 forbids hiding that.

**7. [Seam] `AtmosphericsSheet({openLink = openUrl})`.** The plan allowed a seam only if needed: the url_launcher platform cannot be reached in a widget test without an extra dependency, so the opener is a const constructor parameter. `ConditionsCard` still builds `const AtmosphericsSheet()`.

**Total deviations:** 7 (1 Rule 1, 1 Rule 2, 5 procedural or wording). **Impact:** none on scope; the existing hero, card and home screen expectations are unchanged.

## Issues Encountered

- A `ProviderScope` reused by a second `pumpWidget` inside one test kept the first run's state, so the "no Unavailable word" and "source row shown" cases were rewritten as one test per shape.
- `flutter analyze` on the plan's directories exits non-zero on 17 pre-existing infos in files this plan did not touch (`weather_provider_test.dart`, `visibility_context_error_test.dart`, `celestial_detail_sheet_test.dart`, `highlights_feed_test.dart`, `sky_state_background_test.dart`, and one in `conditions_card_test.dart:719` from an older case). None is in a line this plan added; recorded, not fixed.
- Plan 13-04's open question (note while the first fetch for a place is in flight) is as the plan flagged: the hero shows the all-hours note until air quality arrives, then clears it quietly.

## Verification Run

- `flutter test --no-pub` on `air_quality_words_test.dart`, `conditions_card_test.dart`, `atmospherics_sheet_test.dart`, `home_sky_hero_test.dart` and `home_screen_test.dart`: run, all passed.
- `flutter test --no-pub test/features/dashboard test/core/design test/features/context`: run, All tests passed (1174).
- `flutter analyze lib/features/dashboard/presentation/widgets lib/constants test/features/dashboard/presentation/widgets`: run, 18 findings, all pre-existing infos in other files; none in any file this plan changed except the older line 719 noted above.
- Acceptance greps: `air_quality_words.dart` and `atmospherics_sheet.dart` contain neither `0.05` nor `US AQI` nor the band numbers; `atmospherics_sheet.dart` has `subtitleMaxLines: null` twice and the labels `AIR QUALITY`, `HAZE`, `Air and the sky`, `Air quality data`; `external_urls.dart` has `https://open-meteo.com/`; `conditions_card.dart` has `retryAirQuality` and `aqi:`; `home_sky_hero.dart` has `Limited by haze` and `notes:`.
- No live Open-Meteo or Worker call was made; every source is a mocktail mock or a scripted provider value.
- Device checks (VoiceOver, TalkBack, red overlay, real fonts): not run (plan 11).

## Known Stubs

None.

## Threat Flags

None beyond the plan's register. T-13-23 mitigated: the screens read only `airQualityInputStateProvider`, and a test through the real keyed providers shows a new place pending in the same frame. T-13-24 mitigated: one `https` constant opened through `openUrl`, no user-supplied URL, a failed open is logged and not thrown. T-13-25 mitigated: the source row appears whenever an air-quality value is displayed and never otherwise (wording flagged for SHIP-02). T-13-SC: no package added.

## Next Phase Readiness

- Plan 11 syncs the website source copies of the changed files and does the device and accessibility review. Owner items still open: the tint mapping, the 12 h stale label, the 0.05 default and the `Above tested range` guard, and the attribution wording (SHIP-02).
- The Atmospherics Darkness readout and Prime View still do not include aerosols (documented limit, Phase 19).

## Self-Check: PASSED

- Files exist: `air_quality_words.dart`, `air_quality_words_test.dart` and the eight modified paths, all in `git diff --stat` for the plan range.
- Commits `802fba5`, `5953d26`, `07bc368`, `1fb65b4`, `f77e6d2` and `f840295` are ancestors of HEAD; `git rev-list --count aa2adfd..f840295` is 6, matching `commits: 6`.
- Task acceptance criteria re-run and passing (greps and test groups above).


## Post-execution change (2026-12-08, owner request during UAT)

The Home AQI badge, the Atmospherics 'Air and the sky' explanation row and the 'Air quality data' source row were removed. AIR QUALITY and HAZE readouts and the statement pill remain. The in-app Open-Meteo/CAMS attribution link is therefore gone; placement is open (SHIP-02). Statements above describing those rows reflect the state at plan completion.
