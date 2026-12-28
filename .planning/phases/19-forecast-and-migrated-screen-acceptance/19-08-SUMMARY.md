---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "08"
subsystem: design-system
tags: [flutter, design-system, event-list, date-column, website-first]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: "19-06 AstrEventRow and AppEventRow, the shared event row"
provides:
  - "AstrEventList, AstrEventGroup, AstrEventListState (Flutter, astr_event.dart) and AppEventList (React, app-event.tsx): the shared events section with six states and a date column"
  - "event-list.mdx page, playground event-list, check-docs event list checks, nav and overview entries"
affects: [19-16 Home Events of today, Forecast Upcoming events]

commits: 3
plan_head_before: dd4be887e85d01c5223470fd8da7cefd095dc2c3
plan_head_after: fb9c474077acf354ee0deb32aed3d32e087d99d1

actuals:
  tokens: 20000
  tasks: 2
  commits: 3

tech-stack:
  added: []
  patterns:
    - "New component website first (roles, React, Flutter source, page, playground, registration, check), then the byte-for-byte mirror and tests"
    - "Structural state rules (rows only in events and noNight) asserted in build(), not the constructor, because a list length cannot be read in a const expression"

key-files:
  created:
    - website/content/components/event-list.mdx
    - website/src/app/components/event-list/page.tsx
    - test/core/design/astr_event_list_test.dart
  modified:
    - website/content/flutter/astr_event.dart
    - lib/core/design/astr_event.dart
    - website/src/components/app/app-event.tsx
    - website/src/components/app/app-ui.css
    - website/src/components/app/component-playgrounds.tsx
    - website/src/lib/docs-nav.ts
    - website/scripts/check-docs.mjs
    - website/content/components.mdx

key-decisions:
  - "OPEN 8: a night without weather keeps its clear-sky tags with the note Clouds not included on each row; the list adds no section pill (owner answered defaults)."
  - "OPEN 9: captions as written. Home empty No events tonight, Forecast empty No events in these seven nights, Forecast no-night The sky does not get dark enough, Home no-night keeps The sky does not get dark enough tonight (owner answered defaults)."
  - "OPEN 10: the website page authors the date column within tokens (proposal); acceptance width 320 logical pixels (owner answered defaults)."
  - "The date column is at least 55 wide (AstrSize.mark), grows for large text, never wraps, draws the caller's case as given; sentence case is the proposal (the design system has no capitals label)."
  - "Narrow form: the date moves above its group as one line when the group is under 301 wide (55 column + 13 gap + 233 narrow column). 320 phones (278 content) therefore stack; 375 and wider sit side by side."
  - "A list-wide no-night is the noNight state (Home); a per-date no-night (Forecast) is the group's own note pill. Unsupported likewise: list-wide state for Home, group flag for a Forecast date."

requirements-completed: []  # UX-01 and UX-02 stay open: this plan supplies the shared section; the screens that use it are accepted by later plans

duration: 150 min
completed: 2026-12-28
---

# Phase 19 Plan 08: Event list Summary

The shared events section, built website first from existing parts: the Section header (with a Spinner while loading), event rows 8 apart, date groups 13 apart each with a date column once per group, six states that never share words, and a narrow form that puts the date above its group instead of squeezing a name.

## Owner decisions (Task 1, checkpoint resolved)

The owner chose `defaults` in the 19-08 decision dialog: OPEN-8 per-row note, OPEN-9 captions as written, OPEN-10 the page authors the date column and 320 is the narrow acceptance width. Rows are in `19-OWNER-DECISIONS.md` (commit 4be8bb79). The component, page, playground and tests obey them.

## What was built (Task 2, tracer)

1. **Roles.** `.app-event-list` (a size container), `.app-event-groups`, `.app-event-group` and `.is-dated`, `.app-event-rows`, `.app-event-date`, `.app-event-status`, `.app-event-pill`, and one `@container (max-width: 300px)` rule for the stacked date. Tokens only (the container query uses a pixel threshold, as the two existing `@container` rules do, because a container condition cannot read a variable).
2. **React.** `AppEventList({ title, state, groups, caption, onRetry, retryLabel })` with `EventListState`, `EventGroup`, and the two fixed words as exports. A dated group is a `section` labelled by the full date with the column `aria-hidden`.
3. **Flutter.** `AstrEventListState`, `AstrEventGroup`, `AstrEventList` in `astr_event.dart`. A dated group is `Semantics(container, explicitChildNodes, label)` around a `LayoutBuilder` choosing beside or above; the column is `ExcludeSemantics`. Failure shows `AstrPill(quiet, info)` and `AstrBusyAction(icon: TablerIcons.rotate)` only with `onRetry`. The side-by-side rule is `_besideWidth = AstrSize.mark + AstrSpace.f13 + AstrLayout.w233`.
4. **Page.** `event-list.mdx` with 14 previews, the playground (state, date column, Clouds not included, retry, large text, narrow), one CodeTabs, a state table with the words, API reference and tokens table with the "app uses today" column, Timing. Design choices that are not measurements are marked Proposal.
5. **Registration and check.** Route page, sidebar entry, overview row, `PAGES` and `LABELS`, and `eventListComponentChecks` (mirror equality, six states and failure and unsupported words in both implementations, section header and spinner, Retry only when recoverable, rows only in the allowed states, labelled region and hidden column, narrow rule matches in CSS and Flutter, the list draws no row of its own, page needles).
6. **Tests.** `astr_event_list_test.dart`, 26 cases: loading (spinner, no rows, rows refused), events (date once per group, one left edge across rows and groups, gaps 8 and 13, one event or many, order, flat group, labelled region with the date heard once, per-row note and no section pill), empty (caption, no rows, no pill, rows refused), failure (existing words as a quiet info pill, never the empty caption, Retry only with a callback and called once), unsupported (list pill and per-date pill, never the empty or failure words), no night (Home pill under the header with informational rows kept, a Forecast date's own pill), and narrow and large text (320 wide at 1.0 and 2.0 text: date one line above, no overlap with mark or map; 360 wide at 2.0 text: column never wraps and never touches a row; the 300 and 301 boundary).

## Verification (real results)

- `cmp website/content/flutter/astr_event.dart lib/core/design/astr_event.dart`: identical.
- `flutter analyze` on the two Dart files and the test: No issues found.
- `flutter test --no-pub test/core/design`: All tests passed (+539, 9 skipped evidence captures that need ASTR_CAPTURE_DIR); `astr_event_list_test.dart` ran 26 cases.
- `rg "Color\(0x|Colors\.|fontSize:|fontWeight:" lib/core/design/astr_event.dart`: no matches.
- `node website/scripts/sync-source.mjs` and `--check`: 150 source copies match.
- website: `npx tsc --noEmit` ok, `npm run lint` clean, `npm run build` exit 0 (lists /components/event-list), `npm run build:turbo` exit 0 (one existing Turbopack tracing warning from `web-source.ts`, unrelated), `npm run check` exit 0 including the new event list check, `npm run check -- --http prod` ok (pages 200, console clean, server log clean). Run after the final edit to every file in the commits.
- Looked at the page in headless Chrome at 1400 wide and at 500 wide (a server I started and stopped). The dated list, flat list, per-row note, loading, both empty captions, failure with and without Retry, unsupported (list and per date), no night (list and per date), the 233 narrow column (date above, one line) and large text all read correctly.
- Not run: an in-app simulator capture of the section (plan 19-16 owns it, when Home and Forecast first use the list); a real-device 320 wide review (the 320 case is a widget test at 278 content width).

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] A list length cannot be asserted in a const constructor**
- **Found during:** Task 2 (first test run; compile error)
- **Issue:** `rows.length` and `groups.length` in a const constructor assert are not constant, so a `const AstrEventList(...)` or `const AstrEventGroup(...)` with a const list failed to compile.
- **Fix:** The "only events and noNight draw rows" and "an unsupported date has no rows" assertions moved into `build()` (still debug assertions, tested through the widget tree); the date-given-whole and caption-needed assertions stay in the constructors.
- **Files modified:** website/content/flutter/astr_event.dart, lib/core/design/astr_event.dart, test/core/design/astr_event_list_test.dart
- **Commit:** 6f9318c6 and fb9c4740

**2. [Rule 1 - Bug] The event row check refused the list's Retry**
- **Found during:** Task 2 (`npm run check`)
- **Issue:** The existing 19-06 check forbade any `onClick` in `app-event.tsx` apart from the map button; the file now also holds the list, whose Retry is a control.
- **Fix:** The check is scoped to the row's own text (up to `export type EventListState`). No assertion was loosened for the row; the list has its own check.
- **Files modified:** website/scripts/check-docs.mjs
- **Commit:** 6f9318c6

**3. [Notice] File list and signature differences**
- `website/src/mdx-components.tsx` and `website/src/app/components/page.tsx` needed no change (no new MDX element; the overview is `content/components.mdx`, which got the row). The playground lives in `component-playgrounds.tsx`.
- `dateColumn` is not a prop: a group's date is given whole (label, weekday, day, month) or not at all, so Home's flat group and Forecast's dated groups are told apart by the data and no illegal combination exists.
- The row's playground code builders were factored into `eventRowReact` and `eventRowDart` so the Event row and Event list pages read one table; the Event row page output is unchanged except that an informational row with no time no longer prints an empty `time=""`.
- The failure and unsupported words are fixed in the component (shared by both screens), and the empty and no-night captions are passed in by the screen.

## Known Stubs

None.

## Threat Flags

None new. T-19-06 mitigated and tested: each of empty, failure, unsupported and no night has its own words, a failure never renders the empty caption or the unsupported words, an unsupported date never renders the failure words, and rows are refused in every state except events and no night. T-19-SC: nothing was installed.

## Notes for later plans

- 19-16 (Home) and the Forecast plan should pass the Home flat group with no date and `noNight` with the existing Home words; a Forecast date with no darkness uses the group `note`, and an unsupported date uses `unsupported: true`.
- A screen must show `loading` in the same frame as a place or night change; the list refuses rows in that state, so a stale list cannot be drawn.
- The date column's width is not shared across groups once text is large (each group's column grows to its own words); at ordinary text every group is 55.
- The side-by-side rule is by width only, not by text scale. At 200 percent text on a 360-wide phone the date sits beside the rows and the name column is narrow; the plan's 320 and large-text acceptance is the stacked form. If the owner prefers stacking from a text scale, that is a change to this one rule.
- The page's "app uses today" cells say "Not used by a screen yet"; update them when 19-16 migrates Home.

## Commits

- 4be8bb79 docs(19-08): record the owner's events list answers OPEN-8, OPEN-9 and OPEN-10
- 6f9318c6 docs(19-08): document the event list and its date column, website first
- fb9c4740 feat(19-08): AstrEventList, the events section with its date column, mirrored byte for byte

Website and app changes are separate commits; no root `CLAUDE.md` file was staged and no file outside the plan's list was touched.

## Self-Check: PASSED

All three commits are ancestors of HEAD; the mirror pair is byte-identical; all named files exist.
