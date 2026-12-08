---
phase: 11-astronomy-contract-completion
plan: "10"
subsystem: ui
tags: [flutter, riverpod, nextjs, design-system, astronomy, conditions-graph, atmospherics-sheet, accessibility]

requires:
  - phase: 11-09
    provides: AstrEventTimes, ConditionsCard.eventCells/timesNote/timesRetryable/retryTimes, AstrPill spoken, the cells-plus-pill and Retry owner rules
  - phase: 11-14
    provides: qualified observingNightAtSite, altitudeTrajectory and dailyEvents; Earth-rotation range to 2027-02-27; recoverable kernel retry
provides:
  - Typed night plot for the Atmospherics Conditions graph (nightPlotInputKeyProvider, nightPlotResultProvider, nightPlotMoonResultProvider, nightPlotMoonRisesResultProvider with NightRises)
  - ConditionsGraph.moonRises: certified moonrises only, each at its own time inside the night, below-zero standard rises placed by time
  - AstrGraphEmpty / AppGraphEmpty: the empty plot (grid, --:-- time slots, spinner while loading) for a missing required plot
  - One info pill under the graph (AtmosphericsSheet.graphNote) for the night, a missing Moon curve and an uncertified rise on the night's other date, with Retry only when recoverable
  - The sheet's four cells on the typed day (AstrEventTimes); legacy DayEvents and NightMoon.rise removed
affects: [11-05, 11-12, 11-13, verify-work 11]

actuals:
  tokens: 29004
  tasks: 2
  commits: 5
plan_head_before: 75b3115e882104ba8eca97f2c6ddf7c9687ad564
plan_head_after: f9421d207b4843d00dcf7e490f05630a4d9ccaef

tech-stack:
  added: []
  patterns:
    - "A graph's required plot that is missing keeps the frame with the empty plot; the reason is one short info pill under the graph with the full meaning spoken, never a status inside the frame"
    - "Optional layers and markers are separate keyed inputs; a missing marker is omitted, never estimated, and never removes the curve"
    - "Everything a graph is missing shares one pill, joined with a middle dot; anything the event cells already explain is not repeated"

key-files:
  created: []
  modified:
    - lib/features/dashboard/presentation/providers/home_facts_provider.dart
    - lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart
    - lib/features/dashboard/presentation/widgets/conditions_graph.dart
    - lib/core/design/astr_graph.dart
    - website/content/flutter/astr_graph.dart
    - test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart
    - test/features/dashboard/presentation/widgets/conditions_graph_test.dart
    - test/core/design/astr_graph_test.dart
    - docs/runtime-contracts.md
    - website/src/components/app/app-graphs.tsx
    - website/src/components/app/app-ui.css
    - website/src/components/app/playground.tsx
    - website/content/components/conditions-graph.mdx
    - website/content/components/graph-chrome.mdx
    - website/content/graphs.mdx

key-decisions:
  - "The graph reads its own typed night (observingNightAtSite), keyed by place, IANA zone, effective WGS84 height and source, and observing frame; the Prime View keeps the coordinate-only night and Moon curve (owner approved)"
  - "Owner correction at the tracer gate: a missing night keeps the empty frame (grid, --:-- time slots, spinner while loading) with one pill under the graph: Loading… (hidden, the spinner announces it), No night on this date, Not supported, Needs verified height, Not available; full meanings spoken; Retry beside it only when recoverable"
  - "Owner correction: an uncertified moonrise on the night's other date is named in the same pill (Moonrise unavailable after/before midnight); one on the selected date is left to the cells"
  - "A missing Moon curve is left out and named in the same pill; certified-only markers (owner approved)"
  - "The sheet's hourly rows read the same typed night as the graph"

patterns-established:
  - "AstrGraphEmpty/AppGraphEmpty for any graph whose required data is missing"
  - "GraphNote: one pill composed from parts, with spoken meanings and a single Retry target"

requirements-completed: [AST-01]

coverage:
  - id: D1
    description: "A valid geometric curve, a sibling event and unrelated weather survive an unsupported or indeterminate optional moonrise marker; through the production JPL adapter (London 2025-01-17) a certified rise is drawn and a failed span uncertifies it while the whole curve, the 09:46 moonset and the weather stay"
    requirement: AST-01
    verification:
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart#the graph keeps a valid curve apart from its markers (D-04, D-07)"
        status: pass
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart#the production adapter"
        status: pass
    human_judgment: false
  - id: D2
    description: "Certified rises from both local dates in order and only inside the night; a standard rise at -0.8 degrees geometric is drawn at its time on its label row without moving the curve, axes or size"
    requirement: AST-01
    verification:
      - kind: unit
        ref: "test/features/dashboard/presentation/widgets/conditions_graph_test.dart#certified moonrise markers (D-04, D-07)"
        status: pass
    human_judgment: false
  - id: D3
    description: "Every night outcome keeps the empty frame with its own pill and spoken words, Retry only for a recoverable failure (busy, single-press, quiet recovery); loading announced once; the pill joins a missing curve and a late uncertified rise"
    requirement: AST-01
    verification:
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart#a missing night keeps the empty frame and one pill (D-03, D-10, D-13)"
        status: pass
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart#one pill under the graph says what the cells cannot"
        status: pass
      - kind: unit
        ref: "test/core/design/astr_graph_test.dart#the empty plot keeps the graph height, the grid and --:-- time slots, with the spinner only while loading"
        status: pass
    human_judgment: false
  - id: D4
    description: "Task 2: supported no-night, unsupported whole night, recoverable failure and a supported night differ on one open sheet across dates with weather, zone, hourly rows, selected date and cells intact; a late night for a superseded date is dropped; 200% text in a 320-wide sheet wraps the pill and Retry under a fixed frame"
    requirement: AST-01
    verification:
      - kind: integration
        ref: "test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart#night outcomes stay distinct through date changes (Task 2: D-03, D-13)"
        status: pass
    human_judgment: false
  - id: D5
    description: "Website pages, playground, empty plot component and visual fit"
    verification:
      - kind: other
        ref: "cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod"
        status: pass
    human_judgment: true
    rationale: "Website screenshots viewed at 1440 and 520. App simulator, Red Mode, device screen reader and the website at 200% text were not captured."

duration: about 4h 20m wall time (13:03Z to 17:23Z) including the owner's tracer review and one correction round
completed: 2026-12-03
status: complete
---

# Phase 11 Plan 10: Atmospherics sheet and Conditions graph with independent typed markers Summary

**The Atmospherics graph now plots the typed observing night with the Moon's geometric curve and only certified moonrises as separate layers. A missing night keeps the empty frame with one short pill under the graph, and Retry is offered only when a new attempt can help.**

## Performance

- **Duration:** about 4h 20m wall time (2026-12-03T13:03:36Z to 17:23:14Z), including the owner's tracer review and one correction round
- **Tasks:** 2 of 2 (Task 1 tracer plus the owner's correction; Task 2)
- **Files modified:** 18 (measured with `git diff --name-only` from the ledger base)

## Accomplishments

- **Typed night plot.** `nightPlotInputKeyProvider` keys the graph by place, IANA zone, effective WGS84 height and its source, and observing frame. Three providers each keep their own typed outcome:
  - `nightPlotResultProvider`: the night, from `observingNightAtSite`;
  - `nightPlotMoonResultProvider`: the Moon's geometric curve over the whole night, from `altitudeTrajectory`;
  - `nightPlotMoonRisesResultProvider`: `NightRises`, the certified rises from both local dates the night spans, plus the dates whose rise is unsettled.
- **Markers.** `ConditionsGraph.moonRises` draws each certified rise at its own time, strictly inside the night and in time order. A standard rise below 0° geometric is placed by its time and never moves the curve or the scale. An uncertified rise is left out, never estimated.
- **Missing night (owner correction).** The frame keeps `AstrGraphEmpty`: the grid, `--:--` time slots, and the spinner while loading. One info pill sits under the graph:

  | Night | Shown | Heard |
  | --- | --- | --- |
  | Loading | Loading… | nothing (the spinner announces loading) |
  | Polar day | No night on this date | No night on this date. The Sun does not set here on this date, so there is no night |
  | Date not supported | Not supported | Night not supported for this date |
  | Height required | Needs verified height | The night needs a verified observer height |
  | Failed | Not available | Night not available |

  Retry sits beside the pill only for a recoverable failure. It is busy and single-press while it runs, and the graph comes back quietly.
- **The same single pill** also names a missing Moon curve, and an uncertified rise on the night's other date ("Moonrise unavailable after midnight" or "before midnight"). When there are several, they are joined with " · ". A rise missing on the selected date is left to the cells.
- **Cells.** The sheet's four rise and set cells are now the typed day in `AstrEventTimes`, through the conditions card's helpers. Legacy `DayEvents` and `dayEventsStateProvider` are removed, and so is `NightMoon.rise`. As a result, a failed rise lookup no longer discards the Prime View's curve.
- **Website.**
  - `AppConditionsGraph` takes `moonRises`. `AppGraphEmpty` and `.app-graph-wait` are new, and `.app-graph-region` is added.
  - The Conditions graph page has a States section: the outcome table, the layer rules, why a marker can sit below the baseline, and the owner decision.
  - The Graph chrome page documents the empty plot. The Graphs page wording is updated.
  - The playground shows the Night, Moon rise and Moon altitude variants, with a working busy Retry.

## Task Commits

1. **Task 1: Trace a valid geometric curve through the Conditions graph with an indeterminate marker (tracer)**
   - `d151160` (feat, app) and `a2f3da2` (docs, website)
   - Owner correction (empty frame with one pill; late uncertified rise named in the pill): `bdecf86` (fix, app) and `8d9c4a1` (docs, website)
2. **Task 2: Verify Home graph night and local failure distinctions**
   - `f9421d2` (test, app)

The measured count from the ledger is 5 commits (`git rev-list --count 75b3115..HEAD`).

**Plan metadata:** not committed. `commit_docs` is false and `.planning` stays uncommitted by owner rule.

## Files Created/Modified

- `lib/features/dashboard/presentation/providers/home_facts_provider.dart`: the typed night plot providers and `NightRises`; `DayEvents` and `NightMoon.rise` removed
- `lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart`: the graph region (frame with graph or empty plot, then the pill and Retry), `graphNote`, `GraphNote`, `GraphRetry`, `retryNight`, `retryMoonCurve`, and the typed `AstrEventTimes`
- `lib/features/dashboard/presentation/widgets/conditions_graph.dart`: `moonRises` and `risesInside`
- `website/content/flutter/astr_graph.dart`, mirrored byte for byte to `lib/core/design/astr_graph.dart`: `AstrGraphEmpty`
- Tests: `atmospherics_sheet_test.dart` (a typed `PlotSky` fake plus production-adapter tests), `conditions_graph_test.dart`, `test/core/design/astr_graph_test.dart`
- `docs/runtime-contracts.md`: the Atmospherics graph contract
- Website: `app-graphs.tsx`, `app-ui.css`, `playground.tsx`, `conditions-graph.mdx`, `graph-chrome.mdx`, `graphs.mdx`, and three synced source copies

## Decisions Made

- The night is the graph's required plot. The Moon curve, the rise markers, the cloud and the Prime View are its layers.
- The owner approved certified-only markers, leaving out a missing curve, the shared event cells, and keeping the Prime View on the coordinate-only night.
- The owner's correction is applied as described above. It is recorded on the Conditions graph page as an owner decision dated 3 December 2026.
- There is no Sun marker: the Conditions graph's edges are sunset and sunrise.
- The empty plot's time slots read `--:--`, following the rule that a value slot shows only a time or `--:--`.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1: bug] A rise failure discarded the Prime View's curve**
- **Found during:** Task 1
- **Issue:** `nightMoonResultProvider` looked up the moonrise inside the same try/catch as the curve. This is the failure RESEARCH flagged.
- **Fix:** The rise lookup was removed from `NightMoon`. The graph's markers now come from their own typed provider.
- **Commit:** d151160

**2. [Scope] Files outside the plan's list**
- `docs/runtime-contracts.md` records the changed contract.
- `website/content/graphs.mdx` and `graph-chrome.mdx` explain the curve versus the standard rise, and document the empty plot.
- `astr_graph.dart` and its mirror, plus `test/core/design/astr_graph_test.dart`, hold the shared `AstrGraphEmpty` the owner asked for, with its widget test.

**3. [Owner correction] Statuses in the frame replaced by the empty plot and one pill**
- Applied after the tracer gate, in website, then mirror, then screen order.
- The in-frame status role (`.app-graph-region .app-og-plot:has(> .app-status)`) and its words were removed.

**Total deviations:** 1 auto-fixed bug, 1 scope note, 1 owner correction. **Impact:** within the documented component contract.

## Verification (final, actual results)

- **Plan verify tests** (`conditions_graph_test` + `atmospherics_sheet_test`): 41 passed.
- **Design tests** (`astr_graph_test`, `token_mirror_test`, `token_guard_test`): 16 passed.
- **Dashboard and design folders:** 724 passed, on the run before the Task 2 tests.
- **Full `flutter test`, final:** 1633 passed, 12 skipped, 0 failed (baseline 1609 / 12 / 0).
- **Scoped `flutter analyze`** on all changed lib, design and test files: no issues.
- **Other checks:** `git diff --check` is clean. `node website/scripts/sync-source.mjs` plus `--check` report 91 copies matching.
- **Website gates, in order, after the last website change (the owner correction):** `npx tsc --noEmit` 0, `npm run lint` 0, `npm run build` 0, `npm run build:turbo` 0, `npm run check` 0, `npm run check -- --http prod` 0 (all pages 200, Chrome console clean, server log clean). Task 2 changed only a test file.
- **Servers:** my `:3111` `next start` and the check's `:3107` are stopped. The owner's `:3000` was left alone.

## Screenshots reviewed

All taken with headless Chrome over CDP against my own `next start` on 127.0.0.1:3111.

- **Empty frame (after the correction):**
  - Loading at 1440 and 520. The grid, `--:--` slots, a centred spinner (`role=status`, "Loading") and a hidden "Loading…" pill, checked in the DOM.
  - No night at 1440 and 520.
  - Date not supported at 1440, on the Flutter tab.
  - Height required at 520.
  - Failed, recoverable at 520, and at 1440 after pressing Retry: the button disabled and in progress beside the pill.
  - The joined pill with Retry at 520: "Moon altitude unavailable · Moonrise unavailable after midnight".
  - The States section at 1440.
- **Before the correction:** the data state at 1440 and 520 (marker at 21:30), the curve pill with Retry, the States section at 1440 and 520, and the Graphs page conditions section at 1440 and 520.
- **Not captured:** app simulator, Red Mode, device screen reader, the website at 200% text, and keyboard and focus checks on the web.

## Issues Encountered

- `dart format` reflowed unrelated lines in `home_facts_provider.dart`. I restored them so the diff holds only this plan's changes.
- An API rate limit cut the session after the correction gates. I resumed from the committed state; there was no lost work.

## Next Phase Readiness

- 11-05 (object detail events and visibility graph) can reuse `AstrGraphEmpty`, the one-pill rule and the certified-only marker pattern.
- Still open: simulator review of the Atmospherics sheet, plus Red Mode, VoiceOver/TalkBack and 200% text on device.

## Self-Check: PASSED

- FOUND: lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart
- FOUND: lib/features/dashboard/presentation/providers/home_facts_provider.dart
- FOUND: lib/features/dashboard/presentation/widgets/conditions_graph.dart
- FOUND: lib/core/design/astr_graph.dart (byte-identical to website/content/flutter/astr_graph.dart)
- FOUND: website/content/components/conditions-graph.mdx
- FOUND commits: d151160, a2f3da2, bdecf86, 8d9c4a1, f9421d2 (all ancestors of HEAD)
