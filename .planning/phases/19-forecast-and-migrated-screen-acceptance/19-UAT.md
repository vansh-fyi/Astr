---
status: testing
phase: 19-forecast-and-migrated-screen-acceptance
source: [19-VERIFICATION.md]
started: 2026-12-29T08:58:35Z
updated: 2026-12-29T08:58:35Z
---

## Current Test

number: 1
name: Plus 10 with real weather, then Atmospherics at plus 6 and plus 4
expected: |
  Plus 10 shows a rating and a cloud value and opens Home on that night; plus 11 is static with one "Weather unavailable" pill; Atmospherics at plus 6 shows the haze note with no Retry, at plus 4 the note with the small Retry.
awaiting: user response

## Tests

### 1. Plus 10 with real weather, then Atmospherics at plus 6 and plus 4
expected: Plus 10 shows a rating and a cloud value and opens Home on that night; plus 11 is static with one "Weather unavailable" pill; Atmospherics at plus 6 shows the haze note with no Retry, at plus 4 the note with the small Retry.
result: [pending]

### 2. Text at 150 percent and at the largest size on a phone (Home, Atmospherics, Objects, Add location, Terms, Locations)
expected: Time cells stand two by two with whole labels; VISIBILITY above MOON, full width, nothing clipped; no overflow stripe on any screen; Objects status readable. Open findings 3.26 and 3.27 are at this combination.
result: [pending]

### 3. Terms failed save, and Add location no-match and failed search
expected: Toast "Couldn’t save your answer. Try again." and the person stays on Terms; "No results found" for a search with no match and "Couldn't search right now" for a failed search.
result: [pending]

### 4. Nine migrated screens plain and under the Settings Red Mode switch; map button on an Events of today row
expected: Each screen matches its documented states in Red Mode; Sky Map finds the object, unsupported kinds show the "Sky Map" toast.
result: [pending]

## Summary

total: 4
passed: 0
issues: 0
pending: 4
skipped: 0
blocked: 0

## Gaps
