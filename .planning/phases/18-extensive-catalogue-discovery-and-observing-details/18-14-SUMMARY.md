---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "14"
subsystem: design-system-search
tags: [flutter, react, search-group, scope-line, design-system, website-docs, accessibility]

requires:
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: 18-03 keyboard Search submit on the shared text field
provides:
  - AstrSearchGroup and AstrSearchGroupStatus (eleven statuses): a labelled region with the family heading, at most one quiet info pill under it, one small Retry only where trying again can recover, and the rows
  - AstrScopeLine: the one muted label line under the field, with an optional quiet info pill, empty text draws nothing
  - AppSearchGroup and AppScopeLine, the same behaviour on the website, with fixture playgrounds
  - Search group and Scope line component pages (Preview, Variants, one CodeTabs, API, tokens, Timing), route, nav, overview rows and check-docs coverage
affects: [18-15, 18-16, 18-17]

actuals:
  tokens: 24000
  tasks: 1
  commits: 2

plan_head_before: 9ce3dfcb625d76dc37b01dd441766f15310f2555
plan_head_after: 0c3580a66966c2e8241bd89217a43a9044ff4161

tech-stack:
  added: []
  patterns:
    - "A status line is exactly one quiet info pill plus an optional Retry beside it, never inside it; only the two statuses that name no service carry default words"
    - "A settled status is the only live region: Flutter Semantics(liveRegion), web a role=status span holding the spoken words with the drawn pill hidden from assistive technology"

key-files:
  created:
    - website/content/flutter/astr_search.dart
    - lib/core/design/astr_search.dart
    - test/core/design/astr_search_test.dart
    - website/content/components/search-group.mdx
    - website/content/components/scope-line.mdx
    - website/src/components/app/app-search.tsx
    - website/src/components/app/search-example.tsx
    - website/src/app/components/search-group/page.tsx
    - website/src/app/components/scope-line/page.tsx
  modified:
    - website/src/components/app/app-ui.css
    - website/src/components/app/component-playgrounds.tsx
    - website/src/lib/docs-nav.ts
    - website/content/components.mdx
    - website/scripts/check-docs.mjs
    - test/core/design/token_mirror_test.dart

key-decisions:
  - "The status line sits directly under the group heading, above the rows (the UI-SPEC says both 'under the heading' and 'after the last row' for the f8 gap; three statements and the empty-group case need the heading placement)"
  - "Retry shows only for timedOut, unavailable and partial, and only when the screen passes onRetry; while retryBusy the group shows its own searching pill and no Retry, with focus moved to the status line on the web"
  - "A settled status is announced once through a live region; searching and the scope line are never live, and rows are never live"
  - "Two props beyond the UI-SPEC list, retryLabel and busyText, because the Retry and the searching state must name their service (Retry JPL, Searching JPL)"

patterns-established:
  - "Fixture previews on a component page use made-up rows and statuses and say so; nothing is searched"

requirements-completed: [CAT-04]

coverage:
  - id: D1
    description: "AstrSearchGroup draws heading plus one quiet info pill with no empty card, keeps rows under partial and truncated pills, offers one small Retry (55 hit area, never in the pill) only for recoverable statuses, shows searching while a Retry runs, and announces only settled statuses"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "test/core/design/astr_search_test.dart#search group"
        status: pass
    human_judgment: false
  - id: D2
    description: "Group and scope line wrap in a single column at width 233 and 200 percent text with no horizontal scroll and a 55 Retry hit area; the scope line is muted label text, never live, and empty text draws nothing"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "test/core/design/astr_search_test.dart#scope line and Single column, wrap, Retry hit area 55, no horizontal scroll"
        status: pass
    human_judgment: false
  - id: D3
    description: "The website pages, React components, fixture playgrounds and check keep React and Flutter statuses and words identical, with the Flutter mirror byte-identical"
    requirement: CAT-04
    verification:
      - kind: other
        ref: "cmp website/content/flutter/astr_search.dart lib/core/design/astr_search.dart"
        status: pass
      - kind: other
        ref: "npm run check (searchComponentChecks) and npm run check -- --http prod"
        status: pass
    human_judgment: true
    rationale: "No human has looked at the components at 200% text in both implementations or under the red overlay; the web headless screenshots at 1280 and 520 wide were looked at once by the executor"

duration: about 40 min
completed: 2026-12-25
status: complete
---

# Phase 18 Plan 14: Search group and scope line Summary

**A documented search result group (labelled region, one quiet info pill, one small Retry, rows kept) and scope line, built website first in React and Flutter, mirrored byte for byte, with 32 widget tests and a check that keeps both implementations' statuses and words equal.**

## Performance

- **Duration:** about 40 min (the start time was not captured; estimated from the previous plan's commit time)
- **Completed:** 2026-12-25T16:42Z
- **Tasks:** 1
- **Files modified:** 15 (9 created, 6 modified)

## Accomplishments

- `AstrSearchGroup` and `AppSearchGroup`: the family heading, then at most one quiet info pill, then the rows, f8 apart in one column. A status with no rows is the heading and the pill only; no rows and no status draws nothing. Eleven statuses (none, searching, timedOut, offline, rateLimited, unsupported, unavailable, partial, truncated, confirmedMiss, paused); only offline and truncated carry words of their own, the screen gives the rest. No count is drawn.
- One small replay Retry beside the pill (never inside it), in the 55 hit area, offered only for a timeout, an outage and a partial answer and only when `onRetry` is passed. While `retryBusy` the pill reads the searching words, the Retry is gone and the rows stay.
- Settled statuses are announced once (a live region holding the spoken words); searching, the scope line and the rows are never live.
- `AstrScopeLine` and `AppScopeLine`: the muted label-step line, wrapping, with an optional one pill, no Retry, nothing for empty text.
- Two website pages with fixture previews, a 12-state Variants playground (large text, narrow column, long text) and generated code for both tabs, registered in route, nav, overview and the check lists. The website Flutter file is the source of record; the app copy is byte-identical.

## Task Commits

1. **Task 1: Build the documented scope line and family group**
   - `a5dba67` feat(18-14): add the search group and scope line to the design system (app: `lib/core/design/astr_search.dart`, `test/core/design/astr_search_test.dart`, `test/core/design/token_mirror_test.dart`)
   - `0c3580a` docs(18-14): document the search group and scope line (website files and the Flutter source of record)

**Plan metadata:** committed separately (docs: complete plan)

## Files Created/Modified

- `website/content/flutter/astr_search.dart`, `lib/core/design/astr_search.dart` - `AstrSearchGroupStatus`, `AstrSearchGroup`, `AstrScopeLine`
- `test/core/design/astr_search_test.dart` - 32 cases; `token_mirror_test.dart` now lists `search`
- `website/src/components/app/app-search.tsx` - `AppSearchGroup`, `AppScopeLine`, `SEARCH_STATUS`
- `website/src/components/app/search-example.tsx` - made-up fixtures and the examples the pages draw
- `website/src/components/app/app-ui.css` - `.app-search-*`, `.app-scope-line`, and a large-text rule for the label step
- `website/src/components/app/component-playgrounds.tsx` - `search-group` and `scope-line` playgrounds
- `website/content/components/search-group.mdx`, `scope-line.mdx` and the two route pages, `docs-nav.ts`, `components.mdx`, `scripts/check-docs.mjs`

## Decisions Made

See `key-decisions`. No dependency was added and no network or provider call was made; every row and status on the pages is a made-up fixture.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Registered the playgrounds in `component-playgrounds.tsx`, not `playground.tsx`**
- **Found during:** Task 1
- **Issue:** The plan lists `playground.tsx` and `mdx-components.tsx`, but fixture playgrounds for component pages register in `COMPONENT_CONFIGS` in `component-playgrounds.tsx`, and the pages use the existing `ComponentPreview` and `Playground` components, so neither listed file needed a change.
- **Fix:** Edited `component-playgrounds.tsx`; added `search-example.tsx` for the fixtures.
- **Files modified:** website/src/components/app/component-playgrounds.tsx
- **Verification:** both builds and `npm run check` pass; the pages render.
- **Committed in:** 0c3580a

**2. [Rule 2 - Missing critical] Added CSS roles and a large-text rule to `app-ui.css`**
- **Found during:** Task 1
- **Issue:** `website/AGENTS.md` requires component roles in `app-ui.css`; the plan's file list omits it. The large-text preview class had no label step rule, so the scope line did not scale in the Large text example.
- **Fix:** Added `.app-search-group`, `.app-search-rows`, `.app-search-status`, `.app-scope-line` and `.app-large-text .app-label-md`, tokens only.
- **Files modified:** website/src/components/app/app-ui.css
- **Verification:** motion and token checks pass; screenshots reviewed.
- **Committed in:** 0c3580a

**3. [Rule 2 - Missing critical] Added `retryLabel` and `busyText` props and the token mirror entry**
- **Found during:** Task 1
- **Issue:** The UI-SPEC prop list has no way to name the service on the Retry (Retry JPL) or the searching pill (Searching JPL), which the spoken copy requires. `token_mirror_test.dart` did not cover the new design file.
- **Fix:** Both props are optional with defaults (`Retry`, `Searching`), documented as proposals; `search` added to the mirror test.
- **Files modified:** lib/core/design/astr_search.dart, website/content/flutter/astr_search.dart, test/core/design/token_mirror_test.dart
- **Verification:** tests and the new check pass.
- **Committed in:** a5dba67, 0c3580a

**4. [Rule 2 - Missing critical] Added `searchComponentChecks` to `check-docs.mjs`**
- **Found during:** Task 1
- **Issue:** Nothing held the React and Flutter statuses and words equal.
- **Fix:** New check: same eleven statuses in the same order, same default words, one Retry in each, no inline style, mirror byte-identical, page contract strings present.
- **Files modified:** website/scripts/check-docs.mjs
- **Verification:** `npm run check` passes with the new line.
- **Committed in:** 0c3580a

---

**Total deviations:** 4 auto-fixed (1 blocking, 3 missing critical). **Impact on plan:** one new support file and four small additions; no scope creep.

## Issues Encountered

- The first full-page run of the web build had a wrong relative log path in the shell, not a code failure; the build was rerun and passed.
- Flutter analyze reported a `comment_references` note and three `use_if_null_to_convert_nulls_to_bools` notes; all were fixed before the commit.

## Verification Results

| Command | Result |
| --- | --- |
| `cmp website/content/flutter/astr_search.dart lib/core/design/astr_search.dart` | identical |
| `flutter analyze` on the two design files and the test files | no issues |
| `flutter test --no-pub test/core/design/astr_search_test.dart` | 32 passed |
| `flutter test --no-pub test/core/design` | all passed (447 including the new cases) |
| Mutations: liveRegion always true; Retry without the status rule | the matching tests fail; restored |
| `node website/scripts/sync-source.mjs` and `--check` | 133 copies match |
| `npx tsc --noEmit`, `npm run lint` | clean |
| `npm run build`, `npm run build:turbo` | exit 0; both routes listed |
| `npm run check` | exit 0, including the new search check |
| `npm run check -- --http prod` | exit 0; pages 200, headless Chrome console clean, server log clean |

## Not Run

- The human check (both components at narrow and desktop widths, 200% text and Red Mode, in both implementations) was not performed by a person. The executor looked at headless Chrome screenshots of the two pages at 1280 and 520 wide, including the Large text and Narrow column example, before the last fixture tweak (long rows now pass `subtitleMaxLines` null). The website has no red overlay, so Red Mode was not captured; the Flutter app overlay was not run. No Flutter golden or device screenshot was taken, and no TalkBack or VoiceOver run was made.
- Live-region behaviour is asserted through Flutter semantics flags and the web markup only; no screen reader was used.
- The web focus move after a Retry has no browser test.

## Known Stubs

None. The fixtures on the pages are made up by design and are labelled so; no screen uses the components yet.

## User Setup Required

None - no external service configuration required.

## Threat Flags

None. T-18-14 is mitigated: one region, one pill and one separately labelled Retry, asserted by tests that count pills and Retries, check the spoken outcomes and check wrapping. No dependency was added (T-18-SC).

## Next Phase Readiness

The Objects screen plans can compose `AstrScopeLine` under the field and one `AstrSearchGroup` per family, passing the service-named words and `onRetry` only where trying again can help.

## Self-Check: PASSED

---
*Phase: 18-extensive-catalogue-discovery-and-observing-details*
*Completed: 2026-12-25*
