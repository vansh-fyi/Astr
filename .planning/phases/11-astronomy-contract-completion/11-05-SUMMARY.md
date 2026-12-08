---
phase: 11-astronomy-contract-completion
plan: "05"
subsystem: catalog-ui
tags: [flutter, riverpod, nextjs, design-system, astronomy, object-detail, objects-list, celestial-sheet, retry, accessibility]

requires:
  - phase: 11-11
    provides: Home's one qualified night; the qualified seams (dailyEvents, fixedDailyEvents) on the shared site
  - phase: 11-09
    provides: AstrEventTimes / AppEventTimes, ConditionsCard.eventCells / timesNote / timesRetryable / retryTimes
  - phase: 11-10
    provides: the one-pill-under-the-graph rule and AstrGraphEmpty
provides:
  - objectEventsResultProvider on the qualified typed day (planets, Sun and Moon via dailyEvents; stored RA/Dec via fixedDailyEvents at -34'), keyed by the shared site, effective height and civil date
  - objectDayMismatch: a computed day is shown only for its own civil date, site and kind of target
  - Object detail RISES/SETS in the shared AstrEventTimes (new `events` cells), one pill, Retry only when recoverable
  - Objects list rows worded from the same typed day
  - Celestial sheet TRANSIT/SET as --:-- plus one pill, with the small Retry
  - Owner rules: the Retry beside an info pill is the small replay icon; a running Retry is the component's Loading variant; a busy Status is the spinner alone; no busy look anywhere
affects: [11-12, 11-13, verify-work 11]

actuals:
  tokens: 85700
  tasks: 2
  commits: 11
plan_head_before: 9b7a444256e814a9d161e843a865414361117723
plan_head_after: ab4881e5bbc62cdc8317b0b661e497f5871eadb5

tech-stack:
  added: []
  patterns:
    - "A row of event cells other than the day's four uses AstrEventTimes(events: [AstrEventTime(label, value)]) with ConditionsCard.eventCells(subject:) and ConditionsCard.eventsNote(all:)"
    - "The Retry beside an info pill is AstrBusyAction(icon: CupertinoIcons.arrow_counterclockwise) / AppBusyAction icon=\"replay\": a 34 space-grey tile in a 55 hit target"
    - "retryBusy routes to the component's own Loading render path; AstrBusyAction has no busy state"
    - "A keyed result is checked against the inputs captured before its await (site, instant, target) before it is shown"

key-files:
  created: []
  modified:
    - lib/features/catalog/presentation/providers/rise_set_provider.dart
    - lib/features/catalog/presentation/screens/object_detail_screen.dart
    - lib/features/catalog/presentation/widgets/object_list_item.dart
    - lib/features/catalog/presentation/widgets/visibility_graph_widget.dart
    - lib/features/dashboard/presentation/widgets/conditions_card.dart
    - lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart
    - lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart
    - lib/core/design/astr_widgets.dart
    - lib/core/design/astr_feedback.dart
    - docs/runtime-contracts.md
    - website/content/flutter/astr_widgets.dart
    - website/content/flutter/astr_feedback.dart
    - website/src/components/app/app-widgets.tsx
    - website/src/components/app/app-feedback.tsx
    - website/src/components/app/app-icons.tsx
    - website/src/components/app/app-ui.css
    - website/src/components/app/playground.tsx
    - website/src/components/app/component-playgrounds.tsx
    - website/content/components/object-graph.mdx
    - website/content/components/conditions-card.mdx
    - website/content/components/conditions-graph.mdx
    - website/content/components/moon-card.mdx
    - website/content/components/status.mdx
    - website/content/components/readout.mdx
    - website/content/components/icon-tile.mdx
    - website/content/components/pill.mdx
    - website/content/components/sky-hero.mdx
    - website/content/planets-sky.mdx

key-decisions:
  - "Object events are the qualified typed day on the observer's civil date for every object, so fixed objects no longer follow the observing-night frame; the 0-degree trajectory interpolation is gone"
  - "AstrEventTimes/AppEventTimes take `events` for other cells; ConditionsCard.eventCells takes `subject` and eventsNote generalises timesNote (with an `all` phrase)"
  - "Missing catalogue coordinates keep their own words (Rise and set times need a sky position; No sky position in a row), separate from calculation outcomes"
  - "Owner, 4 Dec 2026: the Retry beside an info pill is the small replay icon (AppIconTile sm, space grey, in AppHitTarget, like AppTextFieldClear)"
  - "Owner, 4 Dec 2026: once Retry is pressed the component draws exactly its Loading variant until the answer; a busy Status is the spinner alone; AstrBusyAction/AppBusyAction have no busy state"
  - "Owner approval with recommendations: the Atmospherics graph Retry is the small icon; the celestial sheet's TRANSIT/SET are --:-- plus one pill"
  - "A computed object day must match the captured civil date, site and kind of target, or it is a calculation failure without Retry (objectDayMismatch)"

requirements-completed: [AST-01]

coverage:
  - id: D1
    description: "Typed object day on the production route: Tokyo moonrise with confirmed absent moonset, Sirius rising twice in London's civil day at -34', a certified sunrise beside an unresolved span, a date past the qualified range"
    requirement: AST-01
    verification:
      - kind: integration
        ref: "test/features/catalog/presentation/screens/object_detail_screen_test.dart#the production route: the real typed provider on the JPL adapter"
        status: pass
    human_judgment: false
  - id: D2
    description: "Detail RISES/SETS: times, loading, indeterminate vs confirmed absence, whole day, unsupported, height, recoverable Retry showing Loading, final failure, no sky position, new place, 200% text"
    requirement: AST-01
    verification:
      - kind: integration
        ref: "test/features/catalog/presentation/screens/object_detail_screen_test.dart#rise and set: the object's typed day"
        status: pass
      - kind: unit
        ref: "test/features/catalog/presentation/providers/object_input_state_test.dart#rise and set: the typed day"
        status: pass
    human_judgment: false
  - id: D3
    description: "Task 2: wrong site/date/target rejected, date race, changed-key race on the detail and the list row with an indeterminate sibling"
    requirement: AST-01
    verification:
      - kind: unit
        ref: "test/features/catalog/presentation/providers/object_input_state_test.dart#consistent across selection changes (11-05 Task 2)"
        status: pass
      - kind: integration
        ref: "test/features/catalog/presentation/screens/object_detail_screen_test.dart#the typed provider across selection changes (11-05 Task 2)"
        status: pass
      - kind: integration
        ref: "test/features/catalog/presentation/widgets/object_list_item_test.dart#the row reads the same typed day as the detail and drops a superseded place (11-05 Task 2)"
        status: pass
    human_judgment: false
  - id: D4
    description: "Celestial sheet TRANSIT/SET: --:-- plus one pill, absence in plain words, Retry only when recoverable, Loading while it runs"
    requirement: AST-01
    verification:
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/celestial_detail_sheet_test.dart#the object's own TRANSIT and SET (11-05)"
        status: pass
    human_judgment: false
  - id: D5
    description: "Shared components and website: AstrEventTimes events, the small replay Retry, Loading on Retry, spinner-only busy Status, playgrounds and pages"
    verification:
      - kind: unit
        ref: "test/core/design/astr_widgets_test.dart, test/core/design/astr_feedback_test.dart, test/core/design/token_mirror_test.dart"
        status: pass
      - kind: other
        ref: "cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod"
        status: pass
    human_judgment: true
    rationale: "The owner approved the website at the tracer checkpoint. App simulator, Red Mode, device screen reader and 200% text on the website were not captured."

duration: about 11h 24m wall time (2026-12-03T17:52Z to 2026-12-04T05:17Z), including three owner review rounds at the tracer checkpoint
completed: 2026-12-04
status: complete
---

# Phase 11 Plan 05: Object rise and set on the qualified typed day Summary

**An object's rise and set now come from the qualified typed day on the observer's civil date: planets, the Sun and the Moon from `dailyEvents`, and stored sky directions from `fixedDailyEvents` at −34′. The 0° curve interpolation is gone. The detail screen, the Objects list and the celestial sheet show certified times, confirmed absences, indeterminate slots and unsupported or failed days separately, and each result is checked against its own key before it is shown. Along the way, the owner set two rules for the whole app: the Retry beside an info pill is a small replay icon, and a running Retry is the component's own Loading variant.**

## Performance

- **Duration:** about 11h 24m wall time (2026-12-03T17:52:38Z to 2026-12-04T05:16:43Z). This includes three owner review rounds at the tracer checkpoint.
- **Tasks:** 2 of 2. Task 1 is the tracer plus four owner corrections; Task 2 followed.
- **Files modified:** 48, measured with `git diff --name-only 9b7a444..HEAD`.

## Accomplishments

### Provider

`objectEventsResultProvider` returns `ObjectEvents(day)`, a typed `AstronomyOutcome<DailyAstronomyEvents>`.
- It is keyed by the shared site (place, IANA zone, effective height and its source), the civil date and the object.
- Missing RA/Dec stays `ObjectInputUnsupported`.
- An escaped exception becomes a calculation failure without Retry.
- `ObjectEvents.rise`, `set` and `transit` are convenience getters that return certified values only.
- **Task 2:** `objectDayMismatch` rejects a computed day that is for another civil date, another site or another kind of target.

### Object detail

RISES and SETS use the shared `AstrEventTimes` with its new `events` cells.
- Each cell shows a time or `--:--`.
- One pill under the cells uses the conditions card's words, with the object's name in a confirmed answer.
- The small Retry appears only for a recoverable failure; while it runs the cells show Loading.
- The UTC offset pill is kept.

### Objects list rows

Rows word the same day: "Rises 21:04 · No set today · UTC+5:30", "Rises 21:04 · Set unavailable", "Stays above the horizon", "Date not supported", "Needs verified height", "Rise and set unavailable", "No sky position".

### Celestial sheet

TRANSIT and SET are the object's typed day.
- Each readout shows a time or `--:--`.
- One pill under the grid explains, for example "Jupiter doesn't set today" or "Transit and set not supported for this date".
- The small Retry appears only when recoverable, and Loading shows while it runs.

### Shared components (website first, then the mirror)

- `AstrEventTime` and `AppEventTime`.
- `AstrBusyAction(icon:)` and `AppBusyAction icon`.
- `AppIconTile describedBy`.
- `retryBusy` now draws the Loading variant in the event times, the Moon card and the sky hero.
- A busy `AstrStatus` / `AppStatus` is the spinner alone.
- The busy state is removed from `AstrBusyAction` / `AppBusyAction`, including `.app-busy-note`.

### Screens using the Loading-on-Retry rule

- **Atmospherics graph:**
  - Retrying the night shows the night's Loading variant.
  - Retrying the curve shows a pending layer.
  - Its Retry is the small icon.
- **Visibility graph:** shows "Calculating visibility" while its Retry runs.

### Website

- The object-graph page has a "Rise and set" section and playground states. Pressing Retry shows Loading for `TIME.f144`, then the failure returns.
- The Status, Pill, Icon tile, Conditions card, Conditions graph, Moon card, Sky hero, Readout and Planets and sky pages are updated.
- The "Retry in progress" toggles are removed.

## Task Commits

1. **Task 1 (tracer): trace daily object rise/set from the qualified engine into the existing detail rows.** `87bd144` (feat, app), `e8e8483` (docs, website).
   - **Owner correction 1:** the Retry becomes a very small replay icon. `739be94` (fix, app), `2695915` (docs, website).
   - **Owner correction 2:** "Retry in progress is not changing anything", so the toggle was gated to the recoverable state. `b7833ab` (docs, website).
   - **Owner correction 3:** "retry in progress variants should be exactly same as loading variant". `b8a3199` (fix, app), `0f5fb56` (docs, website).
   - **Owner approval with recommendations:** no busy look anywhere, the Atmospherics graph Retry becomes the icon, and the celestial TRANSIT/SET readouts become `--:--` plus a pill. `2fd6f7b` (fix, app), `a9d9627` (docs, website). The "Retry in progress" toggle that correction 2 gated was removed in correction 3, and the unused gate code in `a9d9627`.
2. **Task 2: keep object list and detail event projections consistent across selection changes.** `f6b7eeb` (feat, app), `ab4881e` (docs, website).

The ledger measures 11 commits (`git rev-list --count 9b7a444..HEAD`). Plan metadata was not committed: `commit_docs` is false.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 — blocking] The shared event times needed other cells**
- **Found during:** Task 1.
- **Fix:** `AstrEventTimes`/`AppEventTimes` gained `events`. `ConditionsCard.eventCells` gained `subject`, and `eventsNote` was added (it later gained `all`). Everything went through the website first.
- **Commits:** `87bd144`, `e8e8483`, `2fd6f7b`.

**2. [Rule 3 — blocking] Callers of the old `ObjectEvents` shape**
- **Found during:** Task 1.
- **Fix:** test doubles in `celestial_detail_sheet_test` and `highlights_feed_test` were moved to typed days.

**3. [Rule 3 — blocking] Callers of the removed busy state**
- **Found during:** correction 4.
- **Fix:** `visibility_graph_widget.dart` (11-12's file) now routes its Retry to its Loading variant. Tests in Forecast, Home, the sky hero and the Moon card were updated.

**4. [Scope] Files outside the plan's list**
- `docs/runtime-contracts.md`.
- `conditions_card.dart`, `celestial_detail_sheet.dart`, `atmospherics_sheet.dart`, `visibility_graph_widget.dart`.
- `astr_feedback.dart` and its mirror.
- Website pages: status, pill, icon-tile, conditions-card, conditions-graph, moon-card, sky-hero, readout, planets-sky.
- All of these are required by the owner corrections or by AGENTS.md documentation rules.

### Owner corrections

These are recorded under Task Commits: four corrections and the final approval.

**Total deviations:** 3 auto-fixed (blocking), 1 scope note, 4 owner corrections. **Impact:** all within AST-01 and the documented component contracts. The owner-directed behaviour change (Loading on Retry, no busy look) applies app-wide.

## Verification (actual results, final)

- **Plan verify tests:** `object_input_state_test` and `object_detail_screen_test` pass. The catalog folder: 116 passed.
- **Full `flutter test`:** 1676 passed, 12 skipped, 0 failed (baseline 1657/12/0).
  - Earlier runs: 1668 after Task 1 and corrections 1 to 3; 1672 after correction 4.
- **Scoped `flutter analyze`:** no issues in the changed lib and design files. Changed tests have no errors or warnings.
- **Diff and sync:** `git diff --check` is clean on every staged set. `sync-source` plus `--check` report 92 copies matching. The design mirrors (`astr_widgets.dart`, `astr_feedback.dart`) are byte-identical.
- **Website gates, in order, after each website change** (final run after Task 2): `tsc` 0, `lint` 0, `build` 0, `build:turbo` 0, `check` 0, `check --http prod` 0. All pages 200; Chrome console and server log clean.
- **Servers:** my `:3111` and the check's `:3107` are stopped. The owner's `:3000` was never touched.

## Screenshots reviewed

All taken with headless Chrome against my own `:3111`.

| When | Screens and widths | What I checked |
| --- | --- | --- |
| Task 1 | object-graph playground: both times (1440), No set (520), failed recoverable (1440), Retry busy (520), loading (520), Stays up (1440), and the Rise and set section (1440) | Cells, the pill, Retry and the new section render correctly |
| Correction 1 | object-graph, conditions-card and moon-card at 1440 and 520 | The small replay tile beside or on the pill |
| Correction 2 | The same three playgrounds at 1440 and 520 | Toggle off and on; the dim measured at opacity 0.3981 |
| Correction 3 | The same three playgrounds, before and after pressing Retry, at 1440 and 520 | After pressing, each matches the "Loading" option. I opened the 1440 images and the object-graph 520 image (its cells sit under the site header there); the other 520 shots were checked through the page's own state, not by eye |
| Correction 4 | Conditions graph with the icon Retry (1440); Status before (1440) and after pressing Retry (520, spinner alone) | Icon Retry beside the pill; busy Status is the spinner only |

**Not captured:** the app simulator, Red Mode, a device screen reader, and the website at 200% text.

## Issues Encountered

**200% text at 320 px.** The object detail screen overflows by 14 px at 320 px wide and 200% text, even while its events load, so the overflow comes from another region. This existed before this plan. The 200% test uses a 390 px phone width.

**Layout shift on Retry.** When Retry is pressed, the pill and Retry disappear for the Loading variant, so the event times block gets shorter while loading. This matches the existing Loading variant.

## Known Stubs

None. The playground replies are documented controlled examples.

## Next Phase Readiness

- **11-12 (visibility graph):** it can build on its Retry now showing Loading and on the qualified seams.
- **11-13:** still needs to reconcile the release-checks line in `docs/runtime-contracts.md` that says null events read as unknown.
- **Still open:** simulator review, Red Mode, VoiceOver/TalkBack, and 200% text on device.

## Self-Check: PASSED

- FOUND: lib/features/catalog/presentation/providers/rise_set_provider.dart
- FOUND: lib/features/catalog/presentation/screens/object_detail_screen.dart
- FOUND: lib/features/catalog/presentation/widgets/object_list_item.dart
- FOUND: lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart
- FOUND: lib/core/design/astr_widgets.dart and lib/core/design/astr_feedback.dart (byte-identical to website/content/flutter)
- FOUND: website/content/components/object-graph.mdx
- FOUND commits (all ancestors of HEAD): 87bd144, e8e8483, 739be94, 2695915, b7833ab, b8a3199, 0f5fb56, 2fd6f7b, a9d9627, f6b7eeb, ab4881e
