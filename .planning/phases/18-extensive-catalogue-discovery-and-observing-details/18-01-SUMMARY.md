---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "01"
subsystem: catalogue-search
tags: [flutter, riverpod, objects-search, recents, text-field, website-docs]

requires:
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: ObjectId, legacy ID ledger, alias key normaliser
  - phase: 15-catalogue-artifacts-and-owned-caches
    provides: Recents ledger (40 objects, newest first), identity notes
  - phase: 17-iss-tracking-in-objects
    provides: the station's Astr ID, its three exact names, exactIssMatch
provides:
  - catalogueSearchProvider and CatalogueSearch: synchronous local search over Popular metadata and the station's exact names, grouped by family
  - Objects screen with one search field, Recents then Popular when empty, explicit row selection
  - the Objects search example and scope statement on the text-field website page
affects: [18-02, 18-03, 18-04, 18-09, 18-10, 18-12, 18-13, 18-14]

actuals:
  tokens: 27000
  tasks: 2
  commits: 4

plan_head_before: f36755bfa2b1c98e392d5dbf72cbc85a534a3c92
plan_head_after: 9377b20

tech-stack:
  added: []
  patterns:
    - "A search result is a row; opening is an explicit tap and the detail route entry is the only visit writer"
    - "Local search reads one in-memory index rebuilt from Popular and the Recents ledger; each edit answers in the same frame"

key-files:
  created:
    - lib/features/catalog/presentation/providers/catalogue_search_provider.dart
    - website/content/source/lib/features/catalog/presentation/providers/catalogue_search_provider.dart
  modified:
    - lib/features/catalog/presentation/screens/catalog_screen.dart
    - lib/features/catalog/data/repositories/catalog_repository_impl.dart
    - lib/features/catalog/presentation/providers/catalog_repository_provider.dart
    - test/features/catalog/presentation/screens/iss_objects_route_test.dart
    - test/features/catalog/presentation/widgets/catalog_screen_test.dart
    - test/navigation/navigation_test.dart
    - docs/catalogue-spec.md
    - website/content/components/text-field.mdx
    - website/content/components/list-row.mdx
    - website/src/components/app/playground.tsx
    - website/src/mdx-components.tsx
    - website/content/source/manifest.json

key-decisions:
  - "Today's search scope is stated exactly on the page: Popular objects by name and Messier/NGC/IC/PGC designation, and the station by its three exact names; nothing fuzzy, no provider, no installed index yet"
  - "A designation matches only letter-led text, so a bare number names nothing (D-06); the station matches only exactly, never by prefix, to keep Phase 17's rule"
  - "Constellations is a sixth group heading after the five of D-02, because Popular holds constellations and UI-SPEC names no home for them"
  - "Solar-system membership comes from the ledger family (Sun and Moon included), not the seed's CelestialType"

patterns-established:
  - "catalogueSearchProvider rebuilds when Popular loads or the Recents ledger changes; the screen owns the query text"

requirements-completed: [CAT-03, CAT-04]

coverage:
  - id: D1
    description: "An M31 or NGC 224 edit synchronously shows the Andromeda Galaxy row; a tap opens its canonical /catalog/<id> detail with its observer readout settled and exactly one recent; clearing or editing alone writes no visit"
    requirement: CAT-03
    verification:
      - kind: integration
        ref: "test/features/catalog/presentation/screens/iss_objects_route_test.dart#M31 and NGC 224 show the Andromeda Galaxy at once; a tap opens its detail with one visit"
        status: pass
    human_judgment: true
    rationale: "The plan's human-check (the real Objects-to-detail transition, narrow and desktop examples) was not performed by the executor"
  - id: D2
    description: "The empty field lists Recents (newest first, omitted when empty) before Popular; the station's three names are one exact row that opens only on tap and keeps one Recent across a restart"
    requirement: CAT-04
    verification:
      - kind: integration
        ref: "test/features/catalog/presentation/screens/iss_objects_route_test.dart#an empty field lists Recents, newest first, before Popular; nothing before the first visit"
        status: pass
      - kind: integration
        ref: "test/features/catalog/presentation/screens/iss_objects_route_test.dart#the three station names are one Recent that survives a restart"
        status: pass
      - kind: unit
        ref: "test/features/catalog/presentation/widgets/catalog_screen_test.dart"
        status: pass
    human_judgment: true
    rationale: "Group ordering, long alias wrapping and the ISS handoff were not inspected on screen; no screenshots were taken"

duration: 21 min
completed: 2026-12-25
status: complete
---

# Phase 18 Plan 01: Objects search tracer Summary

**The Objects field now searches Popular metadata and the station's exact names synchronously, shows Recents then Popular when empty, and opens an object's canonical detail route only on a tap, with the route entry as the one visit writer.**

## Performance

- **Duration:** 21 min
- **Started:** 2026-12-25T15:00:14Z
- **Completed:** 2026-12-25T15:22:00Z
- **Tasks:** 2 (Task 1 tracer, Task 2 auto)
- **Files modified:** 16 (plus the plan's SUMMARY and the windows ledger)

## Accomplishments

- `catalogueSearchProvider` (`CatalogueSearch.search`) ranks exact, prefix and word-prefix matches over the bundled Popular objects and their ledger designations (`M31`, `NGC 224`), groups them by family in a fixed order, and answers in the frame of the edit with no network.
- Tapping a row pushes `/catalog/<canonical Astr ID>`; the existing route-entry writer records the one visit. Typing, clearing and editing record none (asserted).
- The empty field lists the Recents ledger (omitted while empty) then Popular under its families. The category chips and the separate `_IssLookup` field and auto-open are gone; ISS, International Space Station and NORAD 25544 are one exact row, one canonical route and one Recents slot, kept after a restart.
- The text-field page and its React/Flutter live example now state the exact current search scope and show the empty, Recents, alias, prefix, station and no-match states.

## Task Commits

1. **Task 1: Trace one Popular object from text edit to observer detail** (tracer) - `87684ea` app (feat), `c6dbabb` website (docs)
2. **Task 2: Keep ISS aliases and show Recents before Popular** - `645f9cb` app (feat), `9377b20` website (docs)

**Plan metadata:** committed after this file (docs: complete plan).

## Verification Results (actual)

Task 1 gate, run on the final Task 1 tree: `flutter analyze` on both files (No issues); `flutter test` iss_objects_route_test and catalog_screen_test (51 passed); `sync-source.mjs` and `--check` (131 copies match); `tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod` all exit 0 (prod: all pages 200, console and server log clean).

Task 2 gate, run on the final tree: `flutter analyze` of the changed lib and test files (No issues); `flutter test` iss_objects_route_test, catalogue_recents_test, catalog_screen_test (115 passed); `test/navigation` (passed); the same sync and website chain, all exit 0. The full `flutter test --no-pub` suite passed: 3212 passed, 12 skipped, 0 failed. A whole-repo `flutter analyze` was not run (belongs to 18-13); the analyzer's 34 pre-existing infos under lib/features/catalog are not from this plan.

## Files Created/Modified

See the frontmatter. The new provider is `lib/features/catalog/presentation/providers/catalogue_search_provider.dart`.

## Decisions Made

See `key-decisions`. Search is deliberately narrow: no installed index, no Sesame/JPL/SATCAT, no typo suggestions, no scope line, no keyboard Search action, no `AstrSearchGroup`; those belong to plans 18-02 to 18-14.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Tests and a doc that asserted the removed behaviour**
- **Found during:** Tasks 1 and 2
- **Issue:** `test/features/catalog/presentation/widgets/catalog_screen_test.dart` (category chips) and `test/navigation/navigation_test.dart` (the title `Celestial Objects`) asserted the category browse and old header that the plan removes; `docs/catalogue-spec.md` described the auto-open lookup.
- **Fix:** Rewrote the screen test for the new empty state, changed the navigation assertion to the new subtitle, and rewrote the spec paragraph to the selection behaviour.
- **Files modified:** the three files above. **Committed in:** `645f9cb`

**2. [Rule 3 - Blocking] Small supporting changes outside the plan's file list**
- `kIssObject` made public (was `_issObject`) so the search reuses the one station object; the unused `exactObjectLookupProvider` removed; `list-row.mdx`, `mdx-components.tsx` and `manifest.json` updated for the renamed example and the new quoted source file. **Committed in:** `87684ea`, `c6dbabb`

**3. [Plan gap] Constellations heading**
- UI-SPEC fixes five groups; Popular holds constellations, so a sixth heading, Constellations, follows them. Recorded as a decision; plan 18-14 may revisit.

**4. [Process] Tracer human-check not run**
- The tracer carries a `<human-check>` and `human_verify_mode` is `end-of-phase`; the plan is `autonomous: true` and cannot take a mid-plan checkpoint. The automated tracer verify was run end to end and passed; the human check is deferred to verify-work and logged in `.planning/WINDOWS.md` as an unrun verify. Screenshots at narrow and desktop width, 200% text and Red Mode were **not taken**; TalkBack and VoiceOver were not run.

**5. [Process] Commits on `main`**
- The git base-branch check reports `main` as protected. The orchestrator explicitly ran this as a sequential executor on `main`, so commits were made there as instructed.

---

**Total deviations:** 5 (2 Rule 3 fixes, 1 plan gap, 2 process notes)
**Impact on plan:** None on behaviour. Items 1 and 2 follow from removing the browse and lookup the plan names.

## Issues Encountered

- A first failing test left a Hive box open and made the next test time out; fixing the failing assertion (the route key is the seed slug after `routeObjectKey`, while the URI carries the canonical ID, which is now asserted) removed it.
- `ObjectListItem` and `CatalogNotifier` are no longer used by any screen; they and their tests were left in place (out of scope) and can be removed in a later plan.

## Known Stubs

None. `.planning/WINDOWS.md` carries one `unrun-verify` entry for the human checks above.

## Threat Surface

T-18-01 (noncanonical alias or edit changes identity or writes a false visit): mitigated. Rows resolve to a canonical ID before routing, the existing route-entry visit writer is the only writer, and tests assert canonical routes, one slot for three station names and no visit from editing or clearing. T-18-SC: no dependency added.

## Open Evidence

Fixture-only: every check ran against bundled data and the local router; no provider, bucket or network was contacted. Not run: human-check items, screenshots, assistive technology, device or Red Mode review (Phase 20 owns device qualification).

## Next Phase Readiness

Ready for 18-02: `CatalogueSearch` is the seam to extend with the installed index, namespaced designation routing and typo candidates. The screen still lacks the scope line, group status lines and keyboard Search action, which later plans add through documented components.

## Self-Check: PASSED

Created files exist; commits `87684ea`, `c6dbabb`, `645f9cb`, `9377b20` are on `main`.

---
*Phase: 18-extensive-catalogue-discovery-and-observing-details*
*Completed: 2026-12-25*
