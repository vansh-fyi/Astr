---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "12"
subsystem: design-system
tags: [flutter, design-system, forecast, list-row, website-first]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: "19-08 event list (page, check and playground conventions)"
provides:
  - "AstrForecastDayRow (Flutter, astr_forecast.dart) and AppForecastDayRow (React): one Forecast night as a list row with sky state, one cause line, cloud value or --:-- and at most one pill"
  - "forecast-day-row.mdx page, playground forecast-day-row, check-docs forecast day row checks, nav and overview entries"
affects: [19-19 Forecast screen, 19-23 Forecast in-app capture]

commits: 3
plan_head_before: 684be8a7008e2e31f5e2be6d5575702a51f43a31
plan_head_after: ed8aa771f6c3bfbfe3b8ae60f600015ae8ad9a9b

actuals:
  tokens: 15000
  tasks: 2
  commits: 3

tech-stack:
  added: []
  patterns:
    - "A pressable-or-static row decided by the presence of one callback, so an uncovered night cannot select a night"
    - "Two subtitle lines in one string joined with a newline (Dart Text and CSS white-space: pre-line)"

key-files:
  created:
    - website/content/components/forecast-day-row.mdx
    - website/src/components/app/app-forecast-day-row.tsx
    - website/src/app/components/forecast-day-row/page.tsx
    - website/content/flutter/astr_forecast.dart
    - lib/core/design/astr_forecast.dart
    - test/core/design/astr_forecast_test.dart
  modified:
    - website/src/components/app/app-ui.css
    - website/src/components/app/component-playgrounds.tsx
    - website/src/lib/docs-nav.ts
    - website/scripts/check-docs.mjs
    - website/content/components.mdx
    - test/core/design/token_mirror_test.dart
    - .planning/phases/19-forecast-and-migrated-screen-acceptance/19-OWNER-DECISIONS.md

key-decisions:
  - "OPEN-2 (owner answered section5-default): title weekday or Today; subtitle lines date and state, then the cause; trailing column capped at f144 with the cloud value or --:-- and one pill; the Moon percent is dropped, the cloud percent stays."
  - "A row with no callback is a static AstrListRow at full strength; a loading row is static even if given a callback (a night that has not answered is not a night to choose)."
  - "The no-night words (The sky does not get dark enough) take the place of the state; no cause line is invented. The caller decides the cloud value and pill as for any night."
  - "The component holds the one placeholder --:-- and reads it as Unavailable (the word AstrTimeCell already uses); every other word comes from the caller."

requirements-completed: []  # UX-01 stays open: this plan supplies the component; the Forecast screen (19-19) uses it

duration: 60 min
completed: 2026-12-28
---

# Phase 19 Plan 12: Forecast day row Summary

The Forecast day row, built website first from the list row and the info pill only: the weekday or Today, a two-line subtitle (date and sky state, then the cause), and an end column capped at f144 holding the cloud value or `--:--` with at most one quiet info pill. A covered night is pressable; an uncovered night, a failed one and a loading one are static rows.

## Owner decision (Task 1, checkpoint resolved)

The owner chose `section5-default` for OPEN-2. The row is arranged as UI-SPEC section 5 says and carries no Moon percentage (the cause line names the Moon when it is the cause); the cloud percentage stays. Recorded in `19-OWNER-DECISIONS.md` (commit febd9c27).

## What was built (Task 2, tracer)

1. **Roles.** `.app-forecast-row`, `.app-forecast-row .app-row-copy > .app-label-sm { white-space: pre-line }` (keeps the line break before the cause), `.app-forecast-end` (column, f5 gap, max-width f144, end aligned) and its pill rule. Tokens only; braces balance.
2. **React.** `AppForecastDayRow({ title, date, state, cause, cloud, note, loading, selected, onClick })` composing `AppListRow` (title and subtitle show every line), `AppPill quiet info` and `AppSpinner`.
3. **Flutter.** `AstrForecastDayRow` with the same parameters composing `AstrListRow`, `AstrPill(quiet, info)` and `AstrSpinner`; trailing in a `ConstrainedBox(maxWidth: AstrSpace.f144)`. Constructor assertions: a loading row takes no values, a cause needs a state, and a missing cloud value needs its one note.
4. **Page.** `forecast-day-row.mdx` with nine previews (covered, selected, beyond coverage, weather failed, date not supported, no night, loading, longest words narrow, large text), the playground, one CodeTabs (React with its CSS, Flutter), the OPEN-2 statement, states, API, tokens table with the "app uses today" column, and Timing.
5. **Registration and check.** Route page, sidebar entry, overview row, `PAGES` and `LABELS`, and `forecastDayRowComponentChecks` (mirror equality, one list row and one pill per implementation, every line shown, static without callback and while loading, the same placeholder and spoken word, f144 cap in CSS and Flutter, no colour/size/weight literal, no star rating or Moon word in the component, page needles).
6. **Mirror and tests.** `cp` to `lib/core/design/astr_forecast.dart`; `token_mirror_test.dart` lists `forecast`; `astr_forecast_test.dart` has 23 cases: covered (title, subtitle lines, cloud value, one button, one press, selected without words, a covered night with a pill), beyond coverage (state, cause, `--:--`, exactly one quiet info pill, no cloud value, not a button, no tap or long-press action, full strength not Mag.m2, heard as Unavailable), weather failed, date not supported, no night, loading (spinner, no values) and loading with a callback, the three refusals, and the long-text matrix (320 and 377 wide at 1.0 and 2.0 text: no overflow, every line, trailing column at most f144; the row grows at 200 percent).

## Verification (real results)

- `cmp website/content/flutter/astr_forecast.dart lib/core/design/astr_forecast.dart`: identical.
- `flutter analyze` on the two Dart files, the test and token_mirror_test: No issues found.
- `flutter test --no-pub test/core/design`: All tests passed (+562, 9 skipped evidence captures that need ASTR_CAPTURE_DIR); `astr_forecast_test.dart` ran 23 cases.
- `rg "Color\(0x|Colors\.|fontSize:|fontWeight:" lib/core/design/astr_forecast.dart`: no matches (the check script asserts it).
- `node website/scripts/sync-source.mjs` and `--check`: 147 source copies match (no tracked file changed).
- website: `npx tsc --noEmit` ok, `npm run lint` clean, `npm run build` exit 0 (lists /components/forecast-day-row), `npm run build:turbo` exit 0, `npm run check` exit 0 including the new forecast day row check, `npm run check -- --http prod` exit 0 (pages 200, console clean, server log clean).
- Looked at the page in headless Chrome at 1400 and 500 wide (a server I started on port 3055 and stopped). All nine previews and the playground read correctly. At the 233 narrow column with the longest words the weekday breaks inside the word (Wednes/day) rather than clipping; the page says so.
- Not run: any in-app simulator capture (the plan assigns it to 19-23 when the Forecast screen first uses the row); a real-device view; the Forecast screen was not touched, so it still draws the old row.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Unavailable reading test measured the wrong node**
- **Found during:** Task 2 (first test run)
- **Issue:** The row's merged semantics hide the individual label from `bySemanticsLabel`.
- **Fix:** The test asserts the Text's semantics label and that the row's one name contains it.
- **Files modified:** test/core/design/astr_forecast_test.dart

**2. [Notice] Differences from the plan text**
- `website/src/mdx-components.tsx` and `website/src/app/components/page.tsx` needed no change (no new MDX element; the overview is `content/components.mdx`, which got the row), as in 19-08.
- The title also shows every line (`titleMaxLines` null), not only the subtitle, so a weekday never ends in an ellipsis at 200 percent text; the plan's "no clipping" requires it.
- A loading row is static even when given `onPressed` (the plan names the row's pressability only for covered nights).
- `--:--` carries the spoken word Unavailable (reused from `AstrTimeCell`), an addition the plan did not name.
- Commit order: website commit first (website-first pipeline), then the app mirror and tests, then the decision row was committed before both.

## Known Stubs

None.

## Threat Flags

None new. T-19-07 mitigated and tested: a row given no callback has no tap or long-press semantics and ignores touches, and a loading row is static even with a callback, so an uncovered night cannot call the screen's night selection. T-19-SC: nothing was installed.

## Notes for later plans

- 19-19 must pass `onPressed` only for covered nights, and must supply every word: the state from `HomeSkyHero.stateLabel`, the cause from `causeLabel`, the pill from `limitLabel` (`Weather unavailable` beyond coverage, `Weather unavailable for this time` when failed, `Date not supported`), the cloud text such as `Cloud 32%`, and the weekday or Today. The shared Retry stays the screen's.
- A no-night night that is also beyond coverage has one pill; the screen chooses it (the component takes one `note`). The page does not decide this.
- OPEN 7 (where a tap goes and whether the selected night is marked) is not this component's: `selected` exists but adds no words.
- The Forecast screen still draws the old row with the star rating and Moon fact until 19-19.

## Self-Check: PASSED

- Files exist: forecast-day-row.mdx, app-forecast-day-row.tsx, astr_forecast.dart (website and lib), astr_forecast_test.dart, route page.
- Commits exist: febd9c27, 98f1103e, ed8aa771.
