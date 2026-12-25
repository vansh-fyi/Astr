---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "09"
subsystem: catalogue-objects-ui
tags: [flutter, riverpod, objects-screen, sky-map, go-router, accessibility, website-docs]

requires:
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: 18-02 to 18-08 typed search snapshot, provider gate, controller, four adapters, portions; 18-14 search group and scope line; 18-03 field submit
provides:
  - buildCatalogueSearchView and CatalogueSearchView, the pure projection of the one search snapshot into scope line, groups, statuses, choices, suggestions and the whole-screen answer
  - Objects screen over the typed controller: five fixed groups, status pills with the small Retry, Search online, Choose what N is, Did you mean, one whole-screen answer
  - CatalogueHandoff (text and per-hand-over mark in the /catalog query) and the Objects side of the Sky Map hand-over
  - SkySearchOutcome (SkySearchTarget or SkySearchCatalogue) and the Sky Map footer row Search the full catalogue
affects: [18-10, 18-12, 18-13]

requirements-completed: [CAT-03, CAT-04]

actuals:
  tokens: 32000
  tasks: 2
  commits: 5

plan_head_before: 4936ec67
plan_head_after: 81da3e5575e61d732a3bc48c752e941c7ba338bf

key-files:
  created:
    - test/features/catalog/presentation/screens/catalogue_search_screen_test.dart
  modified:
    - lib/features/catalog/presentation/screens/catalog_screen.dart
    - lib/features/catalog/presentation/providers/catalogue_search_provider.dart
    - lib/features/sky_map/sky_map_screen.dart
    - lib/features/sky_map/sky_search.dart
    - lib/app/router/app_router.dart
    - docs/catalogue-spec.md
    - website/content/catalogue-paths.mdx
    - test/features/catalog/presentation/screens/iss_objects_route_test.dart
    - test/features/catalog/presentation/widgets/catalog_screen_test.dart
    - test/features/sky_map/sky_path_test.dart
    - test/features/sky_map/sky_search_test.dart

key-decisions:
  - "The screen draws only what buildCatalogueSearchView derives from the controller snapshot; no state is computed in the widget."
  - "A group's status is worded from its own service; outage, timeout, offline, pause, unsupported and not cleared are never a miss. No match is said only inside the scope its words name."
  - "The search repository reads Popular without Recents (cataloguePopularIndexProvider), so a visit does not rebuild it and wipe the running search."
  - "The Sky Map hands over with context.go, so the Map is left and Objects shows in its retained tab; the mark h is new per hand-over so identical text prefills again."
  - "The hand-over footer returns a typed SkySearchCatalogue outcome before any remember, guide or selection call."

patterns-established:
  - "Presentation projection: a pure function from search state to what the screen draws, tested without widgets"
  - "Opt-in evidence capture inside a test file (ASTR_CAPTURE_DIR), skipped otherwise"

coverage:
  - id: D1
    description: "Objects shows the five family groups in fixed order with independent status, Retry, scope line, Search online, namespace choice, Did you mean and one whole-screen answer"
    requirement: CAT-03
    verification:
      - kind: automated_ui
        ref: "test/features/catalog/presentation/screens/catalogue_search_screen_test.dart (32 cases)"
        status: pass
    human_judgment: false
  - id: D2
    description: "A digit-changed suggestion appears only after a validated complete scoped exact miss (local hit, late remote hit, pending, timeout, truncated, complete miss)"
    requirement: CAT-04
    verification:
      - kind: automated_ui
        ref: "catalogue_search_screen_test.dart#Did you mean"
        status: pass
    human_judgment: false
  - id: D3
    description: "Sky Map footer hands raw text to Objects: prefilled, no keyboard, online step once, history and selection untouched"
    requirement: CAT-03
    verification:
      - kind: automated_ui
        ref: "test/features/sky_map/sky_path_test.dart; sky_search_test.dart; catalogue_search_screen_test.dart#hand-over"
        status: pass
    human_judgment: false
  - id: D4
    description: "Visual review at narrowest width and under Red Mode, TalkBack and VoiceOver group announcement, device timing"
    verification: []
    human_judgment: true
    rationale: "Fixture screenshots exist but no device was available; screen readers were not run; timing is Phase 20"

duration: "about 3 h (estimate, not timed)"
completed: 2026-12-26
status: complete
---

# Phase 18 Plan 09: Objects search groups and Sky Map hand-over Summary

**The Objects screen now draws the typed catalogue search (five fixed groups with their own status and Retry, scope line, explicit Search online and namespace choices, tap-only Did you mean, one whole-screen answer), and the Sky Map hands its raw text over through a typed footer outcome and a URI-encoded query.**

## Performance

- **Tasks:** 2 of 2
- **Commits:** 5 (plus the plan metadata commit)
- **Files modified:** 12 (3 app source files plus router, 6 test files, spec, website page and 4 refreshed mirrors)

## Accomplishments

- `buildCatalogueSearchView` turns the controller snapshot into: a scope line naming only what answered; groups Stars, Deep sky, Solar system, Small bodies, Satellites with one status pill each (Searching, took too long, Couldn't reach, Offline, busy, paused, can't search this way, not available, first 50, No match in X) and the small Retry only for timeouts and outages; Search online rows (disabled and `Not available` when the family is not cleared); `Choose what N is` limited to namespaces that can hold the number; `Did you mean` rows; and one whole-screen answer (No match, Offline, Search unavailable). A failed or pending service is never worded as a miss.
- A digit-changed suggestion is shown only when the exact identity is a confirmed miss (belt and braces over the snapshot). Cases tested: local hit, late remote hit, pending, timeout, truncated, validated complete miss.
- The screen keeps running searches alive: the repository now reads Popular without Recents, so opening an object does not wipe results; when the repository is rebuilt the screen restarts the search once, after Popular has loaded.
- Settled online answers with rows are announced once, politely (`Small bodies: 2 results`), only where the platform supports announcements; settled statuses are also live regions through `AstrSearchGroup`.
- Sky Map: `SkySearchSheet` shows `Search the full catalogue` for any non-empty text, with or without Map hits, and closes with `SkySearchCatalogue(raw text)`. The Map then calls `context.go('/catalog?q=<encoded>&h=<mark>')` before any history, selection or camera change. Objects prefills, never focuses, and submits once as if the person had pressed Search (a bare name still waits for a choice).
- Docs: spec section 5 (Objects screen as built, hand-over), website lookup-paths page section `The Objects screen and the Sky Map hand-over` with source excerpts; mirrors refreshed by sync.

## Task Commits

1. **Task 1: grouped discovery, typed states and explicit choices** - `8043061f` app (feat), `9f87f103` website (docs)
2. **Task 2: raw Sky Map text to Objects, URI-safe** - `9195b4c6` app (feat), `311a586c` website (docs)
3. **Fixture identity and opt-in screenshot capture** - `81da3e55` (test)

The Objects-side receiver of the hand-over (`CatalogueHandoff`, router wiring, field prefill) was committed with Task 1 because the screen state owns the field and controller; Task 2 added the Sky Map sender and its tests. **Plan metadata:** committed after this file (docs: complete plan).

## Verification Results (actual)

- `flutter analyze` on `lib/features/catalog/presentation`, `lib/features/sky_map`, `lib/app/router/app_router.dart`: no errors or warnings (infos only, the router ones pre-existing).
- `flutter test` on `test/features/catalog`, `test/features/sky_map`, `test/navigation`: 1280 passed, 3 skipped (the opt-in screenshot group, skipped when no capture directory is set). Earlier full run of `test/features/catalog test/navigation test/app`: 1298 passed.
- Website: `sync-source` and `--check` ok (142 copies); `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod` all passed (the http check includes the headless Chrome console and server log), for Task 1 and again for Task 2. Builds were serialized; no other website process was running.
- Not run: TalkBack, VoiceOver, any device, lowest-device frame timing (Phase 20), any live provider or Worker call (all fixture-only).

## Evidence captured (fixture, not device)

Real screen, real fonts and icons, fake sources, written by the opt-in group in `catalogue_search_screen_test.dart` (`ASTR_CAPTURE_DIR=<dir> flutter test ... --plain-name "evidence captures"`). Nine states (cleared, populated, ambiguous number, ambiguous name, partial, offline, not available, unavailable, hand-over) at 390x844, at 320x640, and at 320x640 under the Red Mode overlay: 27 PNGs in `/private/tmp/claude-501/s/676086392110/scratchpad/shots/` (for example `narrow-5-partial.png`, `narrow-red-6-offline.png`, `normal-5-partial.png`). Website page screenshots at 1280 and 390 wide: `/private/tmp/claude-501/s/676086392110/scratchpad/webshots/catalogue-paths-1280.png` and `catalogue-paths-390.png` (headless Chrome). I looked at the partial, offline (Red Mode), ambiguous number, not-available, cleared and hand-over captures; states read correctly and Red Mode keeps words and marks. These are scratchpad files, not committed.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Opening an object wiped the running search**
- **Found during:** Task 1 (existing route tests)
- **Issue:** the controller depended on the repository, which depended on the Popular index built with Recents; a visit rebuilt both and the results vanished on return.
- **Fix:** `cataloguePopularIndexProvider` (no Recents) feeds the repository; the screen restarts the search once after Popular loads or the repository is rebuilt, so services are not asked by a search about to be replaced.
- **Files:** catalogue_search_provider.dart, catalog_screen.dart. **Commit:** 8043061f

**2. [Rule 3 - Blocking] Existing route tests assumed the screen never asks the lookup or the orbit clients**
- **Issue:** the new search legitimately asks the exact lookup for an explicit designation and reads the Sky Map's saved active satellites through the orbit clients.
- **Fix:** `iss_objects_route_test.dart` now records asks, answers `unavailable`, allows explicit designations only (still failing on any ID or raw-text ask), and injects an absent saved copy so the orbit-client counter keeps proving no provider is built. `catalog_screen_test.dart` now settles real reads before asserting `No match`.
- **Commit:** 8043061f

**3. [Rule 1 - Bug] Chosen-family name search had no pending state**
- **Issue:** the repository holds no placeholder for a name searched online by family, so a pending or retrying group disappeared.
- **Fix:** the view synthesises `Searching {service}` for the chosen family until it answers.
- **Commit:** 8043061f

### Scope and ordering notes

- The hand-over receiver was built with Task 1 (see above). The Sky Map sender, `SkySearchOutcome` and the footer live in `sky_search.dart`, which the plan did not list but which owns `SkySearchSheet`.
- The hand-over uses `context.go`, not `push`: a push of a shell location from the top-level `/sky-map` route would create a second shell with a fresh Objects branch, while `go` reuses the retained tab. The user-visible effect is that the Map is left.
- One explicit online service at a time: the controller from 18-04 replaces the family on each choice, so choosing another family drops the earlier family's online group.

**Total deviations:** 3 auto-fixed (2 bugs, 1 blocking). **Impact:** necessary for correctness; no scope creep.

## Known gaps and open items

- **Row titles ellipsise.** The shared `AstrListRow` draws its title on one line. At 320 wide, `International Space Station` shows as `International Space ...` and `C/2025 R3-A (PANSTAR...)`. The matched designation and kind stay whole in the wrapping subtitle (`C/2025 R3-A · Small body`) and in the spoken label, but a title can still hide the end of a long name. UI-SPEC asks that nothing hide a distinguishing suffix; the fix is a `titleMaxLines` prop through the design-system pipeline (website page and React first, mirror, test). Not done here.
- **Deferred, pre-existing:** the empty-field Popular rows (leading image beside a `Mag` pill) overflow `AstrListRow` by 12 px at 320 wide and 200 percent text, and grow very tall (up to 590 px for Sirius). Confirmed identical with the screen as it was at HEAD before this plan. The new search states themselves overflow nothing at that size (tested).
- A row from a service or portion with no canonical Astr ID opens `/catalog/{source identity, encoded}`; its detail page is plan 10.
- `AstrListRow`'s semantic node also merges its children text after the `semanticLabel` (the spoken label is correct first, then the visible text repeats). Pre-existing in the component.
- Manual TalkBack and VoiceOver run, device screenshots, narrow-device and Red Mode review on hardware, and frame timing were not done (backstops; timing is Phase 20). Fixture captures above are the only visual evidence.
- Production state: no discovery operation is cleared, so Search online rows read `Not available` and disabled, and explicit designations of those families show `... search not available`; no live service was contacted.

## Threat flags

None beyond the plan's threat model. T-18-09 mitigated: the text is URI-encoded through `Uri(queryParameters)`, the sheet returns a distinct typed outcome, existing stateful branches are reused, and the submit happens once per hand-over (tested, including a repeat served from the absence cache).

## Self-Check

- Created file present: `test/features/catalog/presentation/screens/catalogue_search_screen_test.dart` FOUND.
- Commits 8043061f, 9f87f103, 9195b4c6, 311a586c, 81da3e55 are ancestors of HEAD.
- No stubs added; no secrets staged; `docs/next-steps.md` and phase 19 untouched.

## Self-Check: PASSED
