---
status: complete
phase: 10-current-baseline-and-runtime-consistency
source: 10-01-SUMMARY.md, 10-02-SUMMARY.md, 10-03-SUMMARY.md, 10-04-SUMMARY.md, 10-05-SUMMARY.md, 10-06-SUMMARY.md, 10-07-SUMMARY.md, 10-08-SUMMARY.md, 10-09-SUMMARY.md, 10-10-SUMMARY.md, 10-11-SUMMARY.md, 10-12-SUMMARY.md
started: 2026-11-07T16:05:00Z
updated: 2026-12-02T06:25:15Z
---

## Current Test

[testing complete]

## Tests

### 1. Cold Start Smoke Test
expected: Quit the app fully and clear ephemeral state. Launch from scratch on a simulator/device. Startup shows the real stage (Loading sky data, then Finding your location), then opens Home once usable without waiting for the zone warm-up. Home shows live conditions.
result: issue
reported: "It opened instantly for me, nothing came up actually and the startup screen does not have the logo.. but the lottie file which i asked to reject, I wanted it to have a startup animation like the logo fades in and then in a bouncy animation shrinks a bit with a pulse wave radiating outwards in deep space colour(blue) ring as if the logo is tapping on to it and then when the logo shrinks down for that bounce and radiates outwards, in headeing font "Astr" fades in below the logo and the whole screen fades out to show the home screen."
severity: major

### 2. Cloud bar spinner and inline recovery (10-01 D2)
expected: Changing place/date on Home shows the shared cloud spinner in the cloud bar in the first frame (no previous place's value). A failure shows neutral inline recovery with a working Retry. React docs and Flutter app look the same.
result: issue
reported: "Can't really see, things open up fairly quickly. [Tried airplane/wifi off] I turned the wifi back on but the app isn't picking the connection, keeps showing unavailable ... Okay, it just showed available thats cool. but i put the location at 1 degrees north and 1 degrees east, and it is showing unavailable... why ? isn't the algorithm designed in such a way that if its unavailable, it shows the lowest zone because we have rejected dark places in datapace so if we can't find zone in db, it is always a virtual zero light pollution area. This is a major bug."
severity: major

### 3. Manual and last-known location recovery (10-02 D2)
expected: When GPS fails, choosing manual or last-known location keeps the place identity, shows the recording age for last-known, and preserves a manually chosen time. The OS permission prompt time does not count against the GPS timeout.
result: issue
reported: "Works, but needs a secondary try again button on the top and this choose location button becomes primary below it. [location sheet] Now this is just horrible UI and UX, why should i scroll this much and so many redundant stuff, here. It should just have put two fixed buttons at the bottom of this sheet which said use last known location, same size and stuff on the right as and should have shown a simple list which is scrollable. So like: Scrollable list / [Enter location manually] / [Choose last known Location]. Also its kinda annoying and waste of space with bottom drawers only taking half of the screen space they should take much more, see sizing rules to increase it, atleast 1/3rd or more of the screen should have had filled but again see layout rules, those are binding more here. I found this problem with all drawers not just this."
severity: major

### 4. Dialog layout at 200% text and short height (10-03 D2)
expected: With text scale at 200% on a short screen, dialogs show heading, scrollable body, and stacked full-label actions without clipping. Barrier tap, Escape/back dismiss without choosing primary.
result: skipped
reason: "User: Idk how to check that."

### 5. OS prompts, pickers, app switch and genuine return (10-04 D6)
expected: On device/simulator: the OS permission prompt and date/location pickers held open past five minutes keep your selection. A short app switch (<5 min) keeps manual place and date. A genuine return after 5+ minutes resets both place and time to current.
result: pass

### 6. GPS-off dialog visual adequacy (10-05 D5)
expected: The GPS-off dialog reads well at desktop, narrow, 200% text on a short screen and under Red Mode (icon glyphs render properly with the real icon font).
result: pass

### 7. GPS-off flow on a real device (10-05 D6)
expected: With location services off: one dialog appears with Ignore before Understood. Understood re-reminds after 10 minutes; dismissing waits 10 minutes and is not Ignore; Ignore persists across relaunch; turning services on ends reminders; returning after a long absence gives one reminder.
result: pass

### 8. Spinner and startup previews (10-06 D4)
expected: Ring and star spinners and the startup loading/error/fallback previews look right at desktop/narrow, with reduced motion (still spinner named Loading), at 200% text, and legible under Red Mode.
result: pass

### 9. Native to usable startup sequence (10-07 D6)
expected: Cold and warm start, slow init, GPS prompt/denial/disabled, critical-error Retry, reduced motion and the fast path all reach a usable Home. (Native launch screen legacy glyph is a known pending artwork decision.)
result: pass

### 10. Retry-busy action, quiet hero and status (10-08 D2)
expected: Shared local Retry shows a busy state; sky hero and status refresh quietly; zero/one/many limitations read correctly in React, Flutter and the app mirror, incl. 200% text, reduced motion and Red Mode.
result: pass

### 11. Home gated on keyed verdict (10-08 D3)
expected: Changing Home place or date removes the previous verdict/background in the first frame, shows local limitation copy for partial/unsupported weather, Retry works once without duplicates, and recovery from unavailable is quiet.
result: pass

### 12. Keyed Home cards, sheets, graphs and highlights (10-09 deliverables 1-3)
expected: Card facts, times, moon phase and zone, the open Atmospherics and celestial sheets, night graph, hourly list and Tonight's highlights show loading in the first frame for a new place/date, never stale values, a -90 degree Moon, an empty forecast or an empty feed. Astronomy shows without waiting for weather. (Coverage block in 10-09-SUMMARY.md is malformed; deliverables kept as a human checkpoint.)
result: pass

### 13. Docs and live examples for changed Home regions (10-09 D4)
expected: Website docs and live examples for the changed Home regions render correctly at desktop/narrow, 200% text, Red Mode and reduced motion.
result: pass

### 14. Forecast docs and simulator view (10-10 D4)
expected: Forecast shows current and unsupported dates, partial facts, one busy local Retry, long labels and 200% text without clipping, in the simulator and docs at desktop/narrow.
result: issue
reported: "visually its alright but only 3 days forecast is being visible, I need +/- 10 days atleast on all yk log that in"
severity: major

### 15. Object detail through place/date changes (10-11 D6)
expected: Object detail follows object + place + date: pending first frame on place/date change, absent weather, pending/error/unsupported events and recovered Retry all read correctly; works at 200% text, Red Mode and reduced motion; component examples match.
result: pass

### 16. Graphs page and corrected altitude example (10-12 D2)
expected: Graphs page, graph helper pages and source manifest match the migrated app; the live altitude example uses a valid tone and its playground controls work at 200% text, Red Mode and reduced motion.
result: issue
reported: "graphs do not show up in atmospherics, rest is fine, graphs show up well [elsewhere]" Screenshot 2026-11-17 at 6.03.48 PM.png: iOS simulator, selected date Nov 19, Atmospherics sheet shows the legend (Cloud cover, Moon, Prime view, Now) over a blank chart area; Rise and set, Seeing, Darkness, Humidity and Temp render.
severity: major

### 17. RUN-01 / RUN-02 behaviour across Home, Forecast, object detail, GPS and startup (10-12 D5)
expected: On a simulator/device, observer-dependent regions across Home, Forecast, object detail, GPS recovery and startup behave consistently: identity-keyed loading, quiet same-input refresh, local Retry, no stale data from another place or date.
result: issue
reported: "fail, manual reload on pinching below loading is not keyed to selected location but resets to current location"
severity: major

### 18. Home top bar and layout (user-reported during test 3, not in a plan)
expected: Top bar is fixed-size and one spacing scale lower; logo centred; location pill and the arrows+date group are fixed, equal width; long location names truncate. Offline, the verdict area is visible with a Retry of adequate width. Home gives the sky state and statement more room per the sizing/spacing docs.
result: issue
reported: "Top nav bar has to be fixed in size and a scale lower according to our spacing rules. The logo has to be in the centre; the current location pill should match the width of the arrow keys + date picker group (the two red-boxed areas: fixed and equal in width). Logo size is fine but date picker and location go one scale down. Truncate the location if it doesn't fit the pill. Second, the weather verdict is not visible on internet off and the retry button that shows up is too thin, it should be a scale wider. Then the Home layout is too cramped right now, I want the Sky state, the statement etc. to take some more space, using the sizing and spacing guidelines in documentation."
severity: major

## Summary

The counts below describe the original walkthrough. The final disposition follows the simulator acceptance record.

total: 18
passed: 10
issues: 7
pending: 0
skipped: 1
blocked: 0

## Gaps

- gap_id: G-10-1
  truth: "Cold start shows the startup screen with real stages (Loading sky data, Finding your location) and opens Home once usable"
  status: resolved
  reason: "User reported: opened instantly, no startup screen content; no logo; the rejected Lottie file is shown instead of the requested animation (logo fades in, bouncy shrink with a deep-space-blue pulse ring radiating outward like the logo tapping it, 'Astr' in heading font fades in below, whole screen fades out to Home)"
  severity: major
  test: 1
  artifacts: []
  missing: []
- gap_id: G-10-2
  truth: "After connectivity returns, the unavailable state recovers promptly without the user having to act"
  status: resolved
  reason: "User reported: turned wifi back on, app kept showing unavailable for a while, then showed available on its own"
  severity: minor
  test: 2
  artifacts: []
  missing: []
- gap_id: G-10-3
  truth: "A place with no row in the zone table is treated as implicit Zone 1 (dark site), so Home shows a verdict instead of 'No verdict / Light-pollution information is unavailable'"
  status: resolved
  reason: "User reported: at 1N 1E Home shows No verdict, Visibility Unavailable / Not covered; owner expects absent cell = virtual zero-light-pollution zone because dark places are not stored in the database"
  severity: major
  test: 2
  root_cause: "PRELIMINARY (from reading code, not yet a debug session): Phase 10 deliberately inverted the rule. cloudflare/worker.js:115 returns 404 reason missing_coverage for an absent cell; cached_zone_repository.dart maps it to Availability.missingCoverage; sky_verdict_provider.dart and visibility_mini_card.dart ('Not covered') withhold the verdict; tests assert 'never as Zone 1'. Same rule is in docs/runtime-contracts.md:237, cloudflare/README.md:38, .planning/PROJECT.md:65. It contradicts website/content/light-pollution.mdx:34,100 and zone-scale.mdx:112 (absent cell = implicit zone 1, sky brightness 22.0) and the blueprint (zones.db stores only lit cells)."
  artifacts:
    - path: "cloudflare/worker.js"
      issue: "absent cell answers 404 missing_coverage instead of implicit zone 1"
    - path: "lib/features/data_layer/repositories/cached_zone_repository.dart"
      issue: "missingCoverage mapped to unavailable"
  missing:
    - "Owner decision recorded: absent cell = Zone 1 for the validated global table, while transport failure/timeout/offline stay unavailable"
    - "Reconcile docs/runtime-contracts.md, cloudflare/README.md, PROJECT.md science rule with the website light-pollution/zone-scale pages"
    - "Update tests that assert missing coverage never yields Zone 1"
- gap_id: G-10-4
  truth: "Top bar: fixed size, one spacing scale lower; logo centred; location pill and arrows+date group fixed and equal width; location truncates when it does not fit"
  status: resolved
  reason: "User reported (screenshot Screenshot 2026-11-07 at 10.30.24 PM.png): pill and date group differ in width, logo is off-centre, controls too large; logo size is fine"
  severity: major
  test: 18
  artifacts: []
  missing: []
- gap_id: G-10-5
  truth: "With the internet off, the verdict area stays visible and its Retry is one scale wider"
  status: resolved
  reason: "User reported: weather verdict not visible with internet off; the Retry button that shows is too thin"
  severity: major
  test: 18
  artifacts: []
  missing: []
- gap_id: G-10-6
  truth: "Home layout gives the sky state and statement more space, using the documented sizing and spacing scale"
  status: resolved
  reason: "User reported: Home is too cramped; wants the sky state and statement to take more room"
  severity: minor
  test: 18
  artifacts: []
  missing: []
- gap_id: G-10-7
  truth: "Home GPS-failure state is a centred popup card (the shared dialog component, like the Terms acceptance dialog on first run) with a secondary Try again button on top and Choose location as the primary button below it, not inline text over the Home cards"
  status: resolved
  reason: "User reported (later addition): messages like Choose location should be in a proper centred popup card component, like the Terms acceptance dialog on first app run. Also: works, but needs a secondary try again on top, with choose location becoming primary below it. Observed in screenshot 10:38:23 PM (not reported by user): the failure title overlaps the 'Reading the sky' text and spinner, and the Choose location button sits over the Tonight card."
  severity: minor
  test: 3
  artifacts: []
  missing: []
- gap_id: G-10-8
  truth: "Location sheet is a simple scrollable list with two fixed bottom buttons of equal size: Enter location manually and Choose last-known location; no redundant sections or long scroll"
  status: resolved
  reason: "User reported: horrible UI/UX, too much scrolling and redundant content (Current Location row, Couldn't find your location block, Previous selection, Last-known location). Screenshots 10:39:16/10:39:31/10:39:46 PM. Also visible, not reported: 'Recorded 1 minutes ago' pluralisation."
  severity: major
  test: 3
  artifacts: []
  missing: []
- gap_id: G-10-9
  truth: "Bottom drawers across the app fill substantially more of the screen, sized by the binding sizing and layout rules (user: at least a third or more of the screen)"
  status: resolved
  reason: "User reported: bottom drawers only take half of the screen space; this affects all drawers, not only the location sheet"
  severity: minor
  test: 3
  artifacts: []
  missing:
    - "Cross-cutting: every sheet/drawer component, so fix belongs in the shared sheet component and website docs first, then the app"
- gap_id: G-10-10
  truth: "Cloud bar 'Weather unavailable' message and its Retry stick to the right of the container, exactly as in the React documentation"
  status: resolved
  reason: "User reported: perfect in the React documentation but the Flutter app is not faithful to it; the Retry + Weather unavailable block should stick to the right of the container but does not"
  severity: major
  test: 2
  artifacts: []
  missing: []

- gap_id: G-10-11
  truth: "Forecast shows at least +/-10 days around the selected date, on every surface (simulator and docs)"
  status: deferred
  reason: "User reported: visually alright but only 3 days of forecast are visible; wants at least +/-10 days on all"
  severity: major
  test: 14
  root_cause: "PRELIMINARY: Phase 10 decision 10-10 deliberately limits supported weather nights to today +/-2 (five nights); nights outside read unsupported with no Retry. Owner now wants a wider window (+/-10), which is a scope change to the weather supported-window rule, not a rendering bug. Open-Meteo forecast horizon (past_days / forecast_days) must be checked for +/-10."
  artifacts: []
  missing:
    - "Owner decision recorded: supported window widens to +/-10 days"
    - "Update supported-window rule in docs/runtime-contracts.md, website pages, and Worker/app request params"
    - "Forecast screen and docs examples show 21 nights"
  debug_session: ""

- gap_id: G-10-12
  truth: "The Atmospherics sheet shows its night graph (cloud cover, Moon, Prime view, Now) for the selected place and date"
  status: resolved
  reason: "User reported: graphs do not show up in Atmospherics; graphs elsewhere show up well. Screenshot shows the legend over an empty chart area."
  severity: major
  test: 16
  root_cause: "ConditionsGraph used a childless CustomPaint with no size. Under the loose width constraints of the sheet's centred Column it collapsed to zero width (test: 0.0 wide without the fix), so the frame and graph reserved the height and painted nothing. The visibility graph elsewhere passes an explicit width, which is why graphs elsewhere worked."
  artifacts:
    - path: "lib/features/dashboard/presentation/widgets/conditions_graph.dart"
      issue: "CustomPaint without size collapses to zero width under loose constraints"
  missing: []
  debug_session: ""
  fix: "CustomPaint(size: Size.infinite) plus a loose-constraint width test (conditions_graph_test.dart). Fixed in working tree 2026-11-17; not confirmed on a device."

- gap_id: G-10-13
  truth: "Pull-to-refresh on Home reloads the selected place and date, keeping the manual selection (identity-keyed, RUN-01/RUN-02)"
  status: resolved
  reason: "User reported: manual reload by pinching (pull) below loading is not keyed to the selected location but resets to the current location"
  severity: major
  test: 17
  root_cause: "Home's onRefresh always called astrContextProvider.refreshLocation(explicitCurrent), which re-acquires the device fix and replaces the context, dropping a manually chosen place."
  artifacts:
    - path: "lib/features/dashboard/presentation/home_screen.dart"
      issue: "onRefresh re-acquired GPS regardless of SelectionOrigin"
  missing: []
  debug_session: ""
  fix: "onRefresh skips refreshLocation when the observer's origin is SelectionOrigin.manual and refreshes weather only. Fixed in working tree 2026-11-17; no Home widget test covers the pull, so it is untested and not confirmed on a device. A last-known place still re-acquires on pull (not reported; owner call)."

## Fix Status (quick task 261107-vnt, 2026-11-08)

At this checkpoint, the changes still needed owner confirmation. See the simulator acceptance entry below for the outcome.

| Gap | Built | Still to confirm on a device |
|---|---|---|
| G-10-1 | AstrStartup sequence wired from cold start | Animation timing, ring, wordmark, fade to Home |
| G-10-2 | Offline/timeout retry 3/5/8/13/21 s plus recovery on reconnect | Wifi off then on |
| G-10-3 | Absent cell is implicit Zone 1 (app accepts 404 `missing_coverage` and 200 `implicit`) | 1°N 1°E shows a verdict; Worker not deployed |
| G-10-4 | Top bar equal flanks, centred logo, truncating pill | Look at the bar |
| G-10-5 | Did not reproduce, nothing changed | Reproduce offline on a simulator |
| G-10-6 | Hero region 0.618 of the viewport with f55/f21/f34 gaps | Look at Home |
| G-10-7 | GPS failure is a centred AstrDialog, Try again above Choose location | Turn GPS off |
| G-10-8 | Location sheet is a list plus two fixed equal buttons | Open the sheet |
| G-10-9 | Tall sheets about 85.4% with snaps | Open any drawer |
| G-10-10 | Cloud bar trailing group right-aligned | Offline cloud bar |

Also fixed after the plans: `AstrListRow` end group now wraps (commit 0aeb35e) and the stale line in `docs/next-steps.md`.

## 2026-12-02 simulator acceptance

The owner confirmed the Phase 10 simulator checklist passed. This confirmation closes the Phase 10 simulator gate. The original walkthrough results above remain as recorded. The reconciliation ledger records the automated checks.

| Scenario | Automated or earlier evidence | Owner-confirmed simulator checklist |
|---|---|---|
| G-10-12 Atmospherics graph | The chart gets a finite, non-zero width under the sheet's loose constraints. A widget regression covers the original failure. | Open Atmospherics on a night with available data and verify the chart and its layers render. |
| G-10-13 Home pull-to-refresh | A widget drag refreshes weather once, keeps the manual observer and night, and makes no device-location call. | Choose a manual location and a different night, pull down on Home and verify the selection stays put. |
| Calendar and manual location entry | Widget coverage includes calendar month boundaries, the observing place's date, real navigation on a denied GPS fix, and saving a manual place. Both recovery dialogs defer behind detail screens. | Open the calendar, pick a date, and verify the selected night. From failed acquisition go to Choose location → Enter location manually, then save a place. |
| G-10-1–G-10-10 earlier UAT | Follow-up fixes and prior results are recorded above. The current offline widget regression shows No verdict, the reason and a wide Retry. | Confirm the remaining startup, reconnect, absent-zone, Home layout, GPS, and sheet checks from the table above. Repeat offline and reconnect on the simulator. |
| Mobile accessibility | Automated coverage exists for dialogs, reduced motion and large text. | Confirm 200% text, Red Mode, reduced motion and screen-reader focus on the affected mobile surfaces. |
| Bottom nav balance and hit areas | Flutter widget measurements verify mirrored side pairs. The side pairs are 89 dp centre-to-centre at the full 377 dp bar width. The Flutter regression taps each slot's outer margin at 100% and 200% text. | Check the balance and tap margins in the app on the simulator. |

Forecast's ±10-day weather request (G-10-11) stays with Phase 19. The calendar's selection range is separate. Physical-device release qualification remains in Phase 20.

**Final disposition:** G-10-1 through G-10-10 and G-10-12 through G-10-13 are resolved for Phase 10. G-10-11 is deferred to the Phase 19 Forecast scope.
