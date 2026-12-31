---
status: complete
phase: 19-forecast-and-migrated-screen-acceptance
source: [19-VERIFICATION.md]
started: 2026-12-29T08:58:35Z
updated: 2026-12-31T05:49:15.706Z
---

## Current Test

[testing complete]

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
result: issue
reported: "some dates like Dec 30 are truncating. Dates should never truncate."
severity: cosmetic

### 6. Seeing varies with conditions (reported during test 1)
expected: The seeing value reflects the conditions of the selected place and night.
result: issue
reported: "seeing is always \"Excellent\" no matter what."
severity: major

### 7. Cloud cover bar and Visibility card open Atmospherics (reported during test 2)
expected: Tapping the cloud cover bar or the Visibility card opens the Atmospherics sheet, the same as Explore, and each component has a pressed state.
result: issue
reported: "Two things we had before and i wanna bring it back with their components having a pressed state: hitting cloud cover bar, visibility card tapping them also opened atmospherics sheet same as hitting explore button."
severity: major

### 8. No pill when the Moon does not rise (reported during test 2)
expected: When the Moon does not rise on the date, the cell shows --:-- and no explanatory pill appears.
result: issue
reported: "remove the badge which says 'The Moon doesn't rise on this date.', --:-- is fine."
severity: cosmetic

### 9. Moon card opens its detail (reported during test 2)
expected: Tapping the Moon card opens the Moon detail that existed in an earlier version.
result: issue
reported: "Moon card should also tap to reveal the moon card which was there was in previous highlights i guess."
severity: major

### 10. Forecast rows show the visibility bar (reported during test 2)
expected: Each Forecast row shows a bar that fills according to visibility, as in the previous version.
result: issue
reported: "this forecast sucks, I liked the previous one. I liked the bar which fills up based on visibility. It was more clear to understand."
severity: major

### 11. Settings content is centre aligned (reported during test 4)
expected: On Settings, the contents sit centre aligned instead of towards the top.
result: issue
reported: "things are more top aligned. Things should be Center aligned. (clarified: first one was for settings)"
severity: cosmetic

### 12. Events of today sits inside a card, with a smaller moon circle, and Forecast events match (reported during test 4)
expected: On Home, Events of today sits inside another card and its moon circle is smaller; the events on Forecast get the same design improvement.
result: issue
reported: "This should be inside another card. also moon circle should be smaller. its too big. (clarified: second was home's 'events for today'; improve this design in forecast as well)"
severity: cosmetic

## Summary

total: 12
passed: 4
issues: 8
pending: 0
skipped: 0
blocked: 0

## Gaps

- gap_id: G-19-5
  truth: "The date button in the header always shows the whole date, for example Dec 30."
  status: failed
  reason: "User reported: some dates like Dec 30 are truncating. Dates should never truncate."
  severity: cosmetic
  test: 5
  artifacts: []
  missing: []
- gap_id: G-19-6
  truth: "The seeing value reflects the conditions of the selected place and night."
  status: failed
  reason: "User reported: seeing is always \"Excellent\" no matter what."
  severity: major
  test: 6
  artifacts: []
  missing: []
- gap_id: G-19-7
  truth: "Tapping the cloud cover bar or the Visibility card opens the Atmospherics sheet, the same as Explore, and each component has a pressed state."
  status: failed
  reason: "User reported: Two things we had before and i wanna bring it back with their components having a pressed state: hitting cloud cover bar, visibility card tapping them also opened atmospherics sheet same as hitting explore button."
  severity: major
  test: 7
  artifacts: []
  missing: []
- gap_id: G-19-8
  truth: "When the Moon does not rise on the date, the cell shows --:-- and no explanatory pill appears."
  status: failed
  reason: "User reported: remove the badge which says 'The Moon doesn't rise on this date.', --:-- is fine."
  severity: cosmetic
  test: 8
  artifacts: []
  missing: []
- gap_id: G-19-9
  truth: "Tapping the Moon card opens the Moon detail that existed in an earlier version."
  status: failed
  reason: "User reported: Moon card should also tap to reveal the moon card which was there was in previous highlights i guess."
  severity: major
  test: 9
  artifacts: []
  missing: []
- gap_id: G-19-10
  truth: "Each Forecast row shows a bar that fills according to visibility, as in the previous version."
  status: failed
  reason: "User reported: this forecast sucks, I liked the previous one. I liked the bar which fills up based on visibility. It was more clear to understand."
  severity: major
  test: 10
  artifacts: []
  missing: []
- gap_id: G-19-11
  truth: "On Settings, the contents sit centre aligned instead of towards the top."
  status: failed
  reason: "User reported: things are more top aligned. Things should be Center aligned. (clarified: first one was for settings)"
  severity: cosmetic
  test: 11
  artifacts: []
  missing: []
- gap_id: G-19-12
  truth: "On Home, Events of today sits inside another card and its moon circle is smaller; the events on Forecast get the same design improvement."
  status: failed
  reason: "User reported: This should be inside another card. also moon circle should be smaller. its too big. (clarified: second was home's 'events for today'; improve this design in forecast as well)"
  severity: cosmetic
  test: 12
  artifacts: []
  missing: []
