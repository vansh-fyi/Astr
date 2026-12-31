---
status: complete
phase: 19-forecast-and-migrated-screen-acceptance
source: [19-VERIFICATION.md]
started: 2026-12-29T08:58:35Z
updated: 2026-12-31T07:53:05Z
---

## Current Test

[testing complete]

Tests 5 to 12 were reported as issues, fixed on 2026-12-31 and closed when the owner asked to close the phase after using the running app. They were not walked through again one by one. Later changes: 19-POST-UAT-CHANGES.md.

## Tests

### 1. Plus 10 with real weather, then Atmospherics at plus 6 and plus 4
expected: Plus 10 shows a rating and a cloud value and opens Home on that night; plus 11 is static with one "Weather unavailable" pill; Atmospherics at plus 6 shows the haze note with no Retry, at plus 4 the note with the small Retry.
result: pass

### 2. Text at 150 percent and at the largest size on a phone (Home, Atmospherics, Objects, Add location, Terms, Locations)
expected: Time cells stand two by two with whole labels; VISIBILITY above MOON, full width, nothing clipped; no overflow stripe on any screen; Objects status readable. Open findings 3.26 and 3.27 are at this combination.
result: pass

### 3. Terms failed save, and Add location no-match and failed search
expected: Toast "Couldn’t save your answer. Try again." and the person stays on Terms; "No results found" for a search with no match and "Couldn't search right now" for a failed search.
result: pass

### 4. Nine migrated screens plain and under the Settings Red Mode switch; map button on an Events of today row
expected: Each screen matches its documented states in Red Mode; Sky Map finds the object, unsupported kinds show the "Sky Map" toast.
result: pass

### 5. Header date is never truncated (reported during test 1)
expected: The date button in the header always shows the whole date, for example "Dec 30".
result: pass
note: "Fixed 2026-12-31 in 0e3af25f. The date button grows with its text; seen whole on the simulator."
reported: "some dates like Dec 30 are truncating. Dates should never truncate."
severity: cosmetic

### 6. Seeing varies with conditions (reported during test 1)
expected: The seeing value reflects the conditions of the selected place and night.
result: pass
note: "Fixed 2026-12-31 in 0e3af25f. Seeing recalculated with upper wind; varied hour by hour on the simulator, -- when too cloudy."
reported: "seeing is always \"Excellent\" no matter what."
severity: major

### 7. Cloud cover bar and Visibility card open Atmospherics (reported during test 2)
expected: Tapping the cloud cover bar or the Visibility card opens the Atmospherics sheet, the same as Explore, and each component has a pressed state.
result: pass
note: "Fixed 2026-12-31 in 0e3af25f. Both open Atmospherics with a pressed state; seen on the simulator."
reported: "Two things we had before and i wanna bring it back with their components having a pressed state: hitting cloud cover bar, visibility card tapping them also opened atmospherics sheet same as hitting explore button."
severity: major

### 8. No pill when the Moon does not rise (reported during test 2)
expected: When the Moon does not rise on the date, the cell shows --:-- and no explanatory pill appears.
result: pass
note: "Fixed 2026-12-31 in 0e3af25f. --:-- with no pill; seen on the simulator."
reported: "remove the badge which says 'The Moon doesn't rise on this date.', --:-- is fine."
severity: cosmetic

### 9. Moon card opens its detail (reported during test 2)
expected: Tapping the Moon card opens the Moon detail that existed in an earlier version.
result: pass
note: "Fixed 2026-12-31 in 0e3af25f. Opens the Moon sheet without Trivia. Covered by a widget test; the sheet without Trivia was not captured on the simulator."
reported: "Moon card should also tap to reveal the moon card which was there was in previous highlights i guess."
severity: major

### 10. Forecast rows show the visibility bar (reported during test 2)
expected: Each Forecast row shows a bar that fills according to visibility, as in the previous version.
result: pass
note: "Fixed 2026-12-31 in 0e3af25f. Five bars by sky state; the owner reviewed the rows and refined them."
reported: "this forecast sucks, I liked the previous one. I liked the bar which fills up based on visibility. It was more clear to understand."
severity: major

### 11. Settings content is centre aligned (reported during test 4)
expected: On Settings, the contents sit centre aligned instead of towards the top.
result: pass
note: "Fixed 2026-12-31 in 0e3af25f. Fixed in the shared list row; seen on the simulator."
reported: "things are more top aligned. Things should be Center aligned. (clarified: first one was for settings)"
severity: cosmetic

### 12. Events of today sits inside a card, with a smaller moon circle, and Forecast events match (reported during test 4)
expected: On Home, Events of today sits inside another card and its moon circle is smaller; the events on Forecast get the same design improvement.
result: pass
note: "Fixed 2026-12-31 in 0e3af25f. One card and a 34 mark on both screens; the owner reviewed and refined both."
reported: "This should be inside another card. also moon circle should be smaller. its too big. (clarified: second was home's 'events for today'; improve this design in forecast as well)"
severity: cosmetic

## Summary

total: 12
passed: 12
issues: 0
pending: 0
skipped: 0
blocked: 0

## Gaps

- gap_id: G-19-5
  truth: "The date button in the header always shows the whole date, for example Dec 30."
  status: resolved
  resolved_by: "0e3af25f (fixed directly at the owner's request, no gap plan)"
  reason: "User reported: some dates like Dec 30 are truncating. Dates should never truncate."
  severity: cosmetic
  test: 5
  root_cause: "The date pill is a fixed AstrSpace.f55 wide; after snug padding and the border about 43 remains, too little for a two-digit day such as Dec 30, and AstrGlassButton cuts a one-line label with an ellipsis."
  artifacts:
    - path: "lib/core/design/astr_nav.dart"
      issue: "AstrTopBar fixes the date button at AstrSpace.f55; _kTopBarFlank is built on that width"
    - path: "lib/core/design/astr_glass.dart"
      issue: "AstrGlassButton label: maxLines 1 with ellipsis"
  missing:
    - "The date pill fits every date in full, at every text size"
    - "Website top bar docs first, then the mirrored component"
- gap_id: G-19-6
  truth: "The seeing value reflects the conditions of the selected place and night."
  status: resolved
  resolved_by: "0e3af25f (fixed directly at the owner's request, no gap plan)"
  reason: "User reported: seeing is always \"Excellent\" no matter what."
  severity: major
  test: 6
  root_cause: "WeatherRepositoryImpl._hour calls calculateSeeing with a single temperature, so the 3-hour variance is always 0 and its penalty never applies. The score starts at 10 and only wind above 20 km/h (or above 30 km/h in humid air) brings it under 9, so nearly every hour reads Excellent. The humidity bonus then hides the first wind penalty. Upper-level wind is not an input."
  artifacts:
    - path: "lib/features/dashboard/data/repositories/weather_repository_impl.dart"
      issue: "_hour passes one-element lists for temperature, wind and humidity"
    - path: "lib/core/services/seeing_calculator.dart"
      issue: "Base score 10 with small penalties; surface inputs only"
    - path: "lib/features/dashboard/data/repositories/cached_weather_repository.dart"
      issue: "Stores seeing score and label, so cached hours keep old values after a fix"
  missing:
    - "Pass a real multi-hour temperature window for each hour"
    - "Owner decision: fix the window only, or also recalibrate with upper-level wind"
    - "Invalidate or recompute cached seeing values"
    - "Tests at the repository level, not only the calculator"
- gap_id: G-19-7
  truth: "Tapping the cloud cover bar or the Visibility card opens the Atmospherics sheet, the same as Explore, and each component has a pressed state."
  status: resolved
  resolved_by: "0e3af25f (fixed directly at the owner's request, no gap plan)"
  reason: "User reported: Two things we had before and i wanna bring it back with their components having a pressed state: hitting cloud cover bar, visibility card tapping them also opened atmospherics sheet same as hitting explore button."
  severity: major
  test: 7
  root_cause: "AstrCloudBar and AstrVisibilityCard take no onPressed; only the Explore button opens AtmosphericsSheet."
  artifacts:
    - path: "lib/core/design/astr_widgets.dart"
      issue: "AstrCloudBar, AstrConditionsCard and AstrVisibilityCard have no press callback or pressed state"
    - path: "lib/features/dashboard/presentation/widgets/conditions_card.dart"
      issue: "Only onExplore opens the sheet"
    - path: "lib/features/dashboard/presentation/widgets/visibility_mini_card.dart"
      issue: "No tap"
  missing:
    - "A documented pressable option with a pressed state on both components"
    - "Both open AtmosphericsSheet; the cloud Retry stays its own control"
- gap_id: G-19-8
  truth: "When the Moon does not rise on the date, the cell shows --:-- and no explanatory pill appears."
  status: resolved
  resolved_by: "0e3af25f (fixed directly at the owner's request, no gap plan)"
  reason: "User reported: remove the badge which says 'The Moon doesn't rise on this date.', --:-- is fine."
  severity: cosmetic
  test: 8
  root_cause: "ConditionsCard.timesNote passes the Moon's confirmed absence (BodyEvents.fact) to the info pill by design; the owner has now reversed that for the Moon not rising."
  artifacts:
    - path: "lib/features/dashboard/presentation/widgets/conditions_card.dart"
      issue: "eventCells builds the fact and timesNote draws it"
  missing:
    - "No pill for a Moon that does not rise; the cell keeps --:-- and its spoken words"
    - "Keep the pills for unavailable, unsupported and height-required times"
- gap_id: G-19-9
  truth: "Tapping the Moon card opens the Moon detail that existed in an earlier version."
  status: resolved
  resolved_by: "0e3af25f (fixed directly at the owner's request, no gap plan)"
  reason: "User reported: Moon card should also tap to reveal the moon card which was there was in previous highlights i guess."
  severity: major
  test: 9
  root_cause: "The Moon opened CelestialDetailSheet from Tonight's highlights. That stack was deleted in 59da1319 (19-16) and MoonMiniCard was never pressable, so Home lost its way to the Moon sheet. The sheet still exists and is used by Sky Map."
  artifacts:
    - path: "lib/features/dashboard/presentation/widgets/moon_mini_card.dart"
      issue: "Documented as not pressable"
    - path: "lib/core/design/astr_widgets.dart"
      issue: "AstrMoonCard has no onPressed"
    - path: "lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart"
      issue: "Still available; only sky_map_screen.dart opens it"
  missing:
    - "A documented pressable option on the Moon card that opens the Moon's CelestialDetailSheet"
- gap_id: G-19-10
  truth: "Each Forecast row shows a bar that fills according to visibility, as in the previous version."
  status: resolved
  resolved_by: "0e3af25f (fixed directly at the owner's request, no gap plan)"
  reason: "User reported: this forecast sucks, I liked the previous one. I liked the bar which fills up based on visibility. It was more clear to understand."
  severity: major
  test: 10
  root_cause: "6017466a (19-19) replaced the row's rating word and AstrRatingBars with AstrForecastDayRow (state and cause text plus a cloud value), and fca2fe63 deleted the star-rating path behind the bars."
  artifacts:
    - path: "lib/core/design/astr_forecast.dart"
      issue: "AstrForecastDayRow has no bars"
    - path: "lib/features/forecast/presentation/forecast_screen.dart"
      issue: "Rows no longer show a rating"
  missing:
    - "Bring AstrRatingBars back to the Forecast day row"
    - "Owner decision: how the sky state fills the bars, and what stays beside them"
- gap_id: G-19-11
  truth: "On Settings, the contents sit centre aligned instead of towards the top."
  status: resolved
  resolved_by: "0e3af25f (fixed directly at the owner's request, no gap plan)"
  reason: "User reported: things are more top aligned. Things should be Center aligned. (clarified: first one was for settings)"
  severity: cosmetic
  test: 11
  root_cause: "AstrListRow wraps its content in a Column with the default start alignment inside a container with a 55 minimum height, so a row whose content is shorter than that sits at the top. One-line Settings rows show it. The cause is in the shared row, not in Settings."
  artifacts:
    - path: "lib/core/design/astr_list.dart"
      issue: "The cell's Column has no mainAxisAlignment, so short content is top aligned"
  missing:
    - "Row content is vertically centred at the minimum height, in the shared component and its website source"
- gap_id: G-19-12
  truth: "On Home, Events of today sits inside another card and its moon circle is smaller; the events on Forecast get the same design improvement."
  status: resolved
  resolved_by: "0e3af25f (fixed directly at the owner's request, no gap plan)"
  reason: "User reported: This should be inside another card. also moon circle should be smaller. its too big. (clarified: second was home's 'events for today'; improve this design in forecast as well)"
  severity: cosmetic
  test: 12
  root_cause: "AstrEventList draws rows with no outer card (the earlier D-14 decision, now reversed by the owner), and AstrEventRow uses the default 55 round glyph tile. Home and Forecast share both."
  artifacts:
    - path: "lib/core/design/astr_event.dart"
      issue: "AstrEventList has no outer card; AstrEventRow mark is the default 55 tile"
    - path: "lib/features/events/presentation/widgets/events_of_today.dart"
      issue: "Documents no outer card"
    - path: "lib/features/forecast/presentation/widgets/upcoming_events_section.dart"
      issue: "Uses the same list and row"
  missing:
    - "The events section sits in an outer card with a smaller mark, in the shared component so Home and Forecast match"
