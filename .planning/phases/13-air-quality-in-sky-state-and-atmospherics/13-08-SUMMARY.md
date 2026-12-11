---
phase: 13-air-quality-in-sky-state-and-atmospherics
plan: "08"
subsystem: ui
tags: [design-system, flutter, react, cloud-bar, sky-hero, aqi, website]

requires:
  - phase: 13-air-quality-in-sky-state-and-atmospherics
    provides: toned AppPill/AstrPill, readout placeholder, list-row subtitle lines (plan 07)
provides:
  - AstrAqiCategory (band table, labels, tones, static standard) as the one owner, in astr_widgets.dart
  - AstrCloudAqi, AstrCloudBar.aqi, AstrConditionsCard.aqi (Flutter source)
  - AQI_STANDARD, aqiCategory, AppCloudAqi, AppCloudBar aqi foot, AppConditionsCard aqi, .app-cloudbar-aqi roles (React twin)
  - AppSkyHero and AstrSkyHero draw notes in the data state (partial disclosure)
  - cloud-bar, conditions-card and sky-hero pages and playground controls for every new state
affects: [13-09, 13-10, 13-11]

actuals:
  tokens: 21000
  tasks: 3
  commits: 3
plan_head_before: 036e65638738aeba225b0010b5c8f5fb305fe0fc
plan_head_after: 5d5b6b589f511814e34b7864d1bb6f161f758c79

tech-stack:
  added: []
  patterns:
    - "Optional foot on an existing component with its own state enum, never extending AstrCloudBarState"
    - "One owner of the AQI band table inside the mirrored design file because design files cannot import from lib/features"

key-files:
  created: []
  modified:
    - website/src/components/app/app-widgets.tsx
    - website/src/components/app/app-ui.css
    - website/content/flutter/astr_widgets.dart
    - website/content/components/cloud-bar.mdx
    - website/content/components/conditions-card.mdx
    - website/content/components/sky-hero.mdx
    - website/src/components/app/playground.tsx
    - website/src/mdx-components.tsx

key-decisions:
  - "AQI foot is its own block under the track with its own AstrDataState; the cloud percentage, track, head, error group and compact form are untouched and a null aqi draws exactly today's bar"
  - "Loading foot is one Semantics node (label US AQI loading, children excluded) rather than MergeSemantics, because merging would read the two child labels instead of one phrase"
  - "Web Retry uses AppBusyAction icon replay (AppIconTile sm inside the 55 hit target), the same part the event times use, so the foot's Retry has the documented hit area"
  - "Playground cloud-bar defaults to AQI data 42 so the new foot is visible; conditions-card AQI toggle defaults off so existing generated code is unchanged"

patterns-established:
  - "Docs-only client wrapper (AppCloudAqiRetryExample) for a preview that needs a working callback in server MDX"

requirements-completed: ["AIR-04", "AIR-05"]

coverage:
  - id: D1
    description: "Cloud-bar AQI foot (badge, five states, Retry rules, retryBusy) in the React twin and Flutter source; cloud meaning unchanged"
    requirement: "AIR-04"
    verification:
      - kind: unit
        ref: "cd website && npx tsc --noEmit && npm run lint"
        status: pass
      - kind: other
        ref: "dart analyze website/content/flutter/astr_widgets.dart"
        status: pass
      - kind: other
        ref: "website: npm run build, build:turbo, check, check -- --http prod"
        status: pass
    human_judgment: true
    rationale: "Visual and interaction judgement; the executor reviewed screenshots at 1440 and 500 wide, the owner has not. Composited text contrast and the 126 against 191 fit at w233 and 200 percent text are not measured here (plan 09 widget test). No Flutter widget test exists yet."
  - id: D2
    description: "Cloud-bar and conditions-card pages, previews and playground controls for every AQI state, generating both tabs"
    requirement: "AIR-04"
    verification:
      - kind: other
        ref: "website: npm run check (sections, one CodeTabs, excerpt symbols AstrAqiCategory, AstrCloudAqi, aqiCategory) and --http prod"
        status: pass
    human_judgment: true
    rationale: "Playground stepping (every state, value 162, narrow column, Retry press) was not driven interactively; only static screenshots of the previews were reviewed."
  - id: D3
    description: "Sky hero data-state notes for the partial disclosure and the Limited by haze cause, documented and previewed"
    requirement: "AIR-05"
    verification:
      - kind: other
        ref: "website: npm run check and --http prod; tsc, lint, dart analyze"
        status: pass
    human_judgment: true
    rationale: "Hero stack judged from one 500 wide screenshot; the 1440 wide screenshot was captured but not reviewed, and the playground haze and partial controls were not stepped."

duration: 14min
completed: 2026-12-08
status: complete
---

# Phase 13 Plan 08: AQI Cloud-Bar Foot and Hero Data-State Notes Summary

**An optional US AQI foot under the cloud track (toned badge, data/stale/loading/unavailable states, tiny Retry with loading-only retryBusy) with AstrAqiCategory as the single band-table owner, plus data-state hero notes for the haze disclosure, landed in the React twin, the Flutter source, three component pages and the playgrounds.**

## Performance

- **Duration:** 14 min
- **Started:** 2026-12-08T15:07:32Z
- **Completed:** 2026-12-08T15:21Z
- **Tasks:** 3
- **Files modified:** 8 (all website)

## Accomplishments

- `AstrAqiCategory` (good to hazardous; `fromUsAqi` over the AirNow bands; `label`; `tone` aurora green, sodium airglow x2, oxygen airglow x3; `static const standard = 'US AQI'`) and the immutable `AstrCloudAqi` (state, value asserted for data and stale, note, onRetry, retryBusy) in `astr_widgets.dart`. `AstrCloudBar.aqi` and `AstrConditionsCard.aqi` draw the foot only when non-null; `AstrCloudBarState` is still exactly data, loading, error.
- React twin: `AQI_STANDARD`, `aqiCategory`, `AppCloudAqi`, `AppCloudBar aqi`, `AppConditionsCard aqi` and token-only `.app-cloudbar-aqi` CSS roles; the badge never wraps, the note pill wraps and grows.
- Pages: cloud bar documents the foot (previews for Good 42, Unhealthy 162, stale, loading, unavailable with a working Retry, unsupported, narrow f233; usage, excerpts, DocNote, API and token rows); conditions card documents the passthrough with a preview; sky hero documents data-state notes with `Limited by haze` and both partial sentences.
- Hero: `AppSkyHero` and `AstrSkyHero` draw `notes` in the data state after Best time and the note, centred muted label, no icon, pill or Retry. Unavailable, loading and no-night are unchanged.
- Playgrounds: cloud bar gets AQI (six options), US AQI 0 to 500, AQI Retry offered; conditions card an AQI toggle; sky hero a Haze cause and a partial-note control; all generate both tabs.

## Task Commits

1. **Task 1: AQI foot in the React cloud bar, CSS and Flutter source** - `2db4a40` (feat)
2. **Task 2: Cloud-bar and conditions-card pages, previews, playgrounds** - `a1f1909` (feat)
3. **Task 3: Sky hero data-state notes** - `5d5b6b5` (feat)

**Plan metadata:** committed separately (docs: complete plan)

## Files Created/Modified

- `website/content/flutter/astr_widgets.dart` - AstrAqiCategory, AstrCloudAqi, _AstrCloudAqiFoot, AstrCloudBar.aqi, AstrConditionsCard.aqi, AstrSkyHero data-state notes
- `website/src/components/app/app-widgets.tsx` - AQI_STANDARD, aqiCategory, AppCloudAqiFoot, AppCloudBar aqi, AppConditionsCard aqi, AppSkyHero notes, AppCloudAqiRetryExample (docs only)
- `website/src/components/app/app-ui.css` - `.app-cloudbar-aqi*` roles
- `website/content/components/cloud-bar.mdx`, `conditions-card.mdx`, `sky-hero.mdx` - pages
- `website/src/components/app/playground.tsx` - controls and generated code
- `website/src/mdx-components.tsx` - registers AppCloudAqiRetryExample

## Decisions Made

See key-decisions. The three UI-SPEC open items (oxygen airglow tint also colours errors, `--` as default for all readouts, number-only badge) are unchanged and remain owner review items; the 12 h stale threshold, 0.05 default and Above tested range guard are not touched here.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] A working Retry preview needed a client wrapper**
- **Found during:** Task 2
- **Issue:** The gallery must show "unavailable with Retry" but MDX is server-rendered and cannot pass an `onRetry` function to a client component.
- **Fix:** Added docs-only `AppCloudAqiRetryExample` (working Retry, loading foot for TIME.f144, then the failure returns; `narrow` variant) in `app-widgets.tsx` and registered it in `src/mdx-components.tsx` (not in the plan's file list).
- **Verification:** tsc, lint, both builds, `npm run check`, prod HTTP check pass.
- **Committed in:** `a1f1909`

**2. [Process] Three commits rather than the single website commit the plan's closing note names**
- Per-task commits per the executor protocol; no `.planning` or root `CLAUDE.md` staged; no source copies staged (sync produced no diff).

**3. [Interpretation] Loading foot semantics and web Retry component**
- The plan says "one MergeSemantics node"; I used `Semantics(container, label, excludeSemantics)` so the single phrase `US AQI loading` is read (MergeSemantics would join the child labels). The web Retry is `AppBusyAction icon="replay"` (an `AppIconTile` sm in the 55 hit target) rather than a bare `AppIconTile`, matching the event-times Retry.

**Total deviations:** 3 (1 blocking fix, 1 process, 1 interpretation). **Impact:** none on scope or contract.

## Verification (each step run, results)

- `node scripts/sync-source.mjs`: run, 97 files, no diff.
- `npx tsc --noEmit`: run, pass. `npm run lint`: run, pass.
- `npm run build` (webpack): run, pass. `npm run build:turbo`: run, pass.
- `npm run check`: run, exit 0 (globals.css hash, check script, vectors unchanged; excerpt symbols resolved).
- `npm run check -- --http prod`: run, pass (all pages 200, Chrome console clean, server log clean).
- `dart analyze website/content/flutter/astr_widgets.dart`: run, no issues (after Tasks 1 and 3).
- Screenshots (headless Chrome): cloud-bar page at 1440 and 500 wide, sky-hero at 500 wide reviewed: foot sits under the track, badge on one line, note wraps and Retry stays beside it in the f233 frame, hero notes are centred muted lines under Best time. The 1440 sky-hero shot and the conditions-card 500 shot were captured but not reviewed. The playground was not stepped interactively and the human-check items in Tasks 2 and 3 remain for the owner.
- Composited text contrast of the toned pill and the 126 against 191 fit at w233 and 200 percent text: **not measured** (plan 09 widget test).
- Flutter widget tests, `flutter analyze` of the mirror: **not run** (mirror is plan 09; `diff -q` with `lib/core/design` will report differences until then).
- Acceptance greps: no hex, `rgb(`, `Colors.`, numeric `EdgeInsets`, pixel literal or `fontSize` added (diff grep clean); no stop, scale or check edited.

## Issues Encountered

- Unrelated uncommitted changes appeared in the tree during execution (`lib/core/design/astr_calendar.dart`, `test/app/router/night_picker_sheet_test.dart`, `website/content/components/night-calendar.mdx`, `website/content/flutter/astr_calendar.dart`). They are not from this plan and were left unstaged and untouched.
- The prod server started for screenshots was stopped afterwards; no dev server was running.

## Known Stubs

None. No screen passes `aqi` or hero `notes` yet; that wiring is plan 10 and is stated in the pages' "app uses today" columns.

## Threat Flags

None. No endpoint, auth path, file access or package added.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness

- Plan 09 must mirror `astr_widgets.dart` (and `astr_list.dart` from plan 07) byte for byte into `lib/core/design/`, run `flutter analyze`, and add widget tests: AstrAqiCategory edges 50/51, 100/101, 150/151, 200/201, 300/301, badge states and spoken labels, the foot at `AstrLayout.w233` and 200 percent text, toned-pill contrast at least 4.5 to 1, hero data-state notes.
- Plan 10 supplies `AstrCloudAqi` from the keyed air-quality input in `ConditionsCard`, and the hero notes and haze cause in `HomeSkyHero` (`'haze' => 'Limited by haze'`).

## Self-Check: PASSED

- Modified files exist (all 8 listed paths found); commits `2db4a40`, `a1f1909`, `5d5b6b5` are ancestors of HEAD.

---
*Phase: 13-air-quality-in-sky-state-and-atmospherics*
*Completed: 2026-12-08*
