---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "10"
subsystem: catalogue-object-detail
tags: [flutter, riverpod, object-detail, identity-notes, recents, sky-map, go-router, website-docs]

requires:
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: 18-09 Objects screen, source-keyed rows opening /catalog/{source identity}, Sky Map hand-over; 18-02 to 18-08 candidates, portions and provider gate
provides:
  - CatalogueSavedIdentityLookup (installed then noted identities, every family, redirects followed) and resolveRoute, the one place a chosen source identity is bound
  - CatalogueCandidateSnapshot and catalogueRouteCandidatesProvider, how the Objects screen offers the chosen row to the route
  - CatalogueDetailIdentity and ObjectDetailState.identity/resolved/routeProblem, identity first with aliases and source
  - catalogueDetailSectionsProvider (position, events, guidance) keyed by observer inputs
  - CatalogueVisitRecorder.settleResolved and CatalogueDetailSnapshot (kind detail under the settled ticket)
  - /sky-map?satellite={NORAD} hand-over
affects: [18-11, 18-12, 18-13, 18-15, 18-16]

requirements-completed: [CAT-08]

actuals:
  tokens: 60000
  tasks: 2
  commits: 3

plan_head_before: d8115b9c9cc4a600beabb8289438b6762d608b23
plan_head_after: 1f365998be138b1e85e0636016e3561bb99322d0

key-files:
  created:
    - lib/features/catalog/data/owned_cache/catalogue_detail_snapshot.dart
    - lib/features/catalog/presentation/providers/catalogue_detail_sections_provider.dart
    - test/features/catalog/presentation/providers/catalogue_saved_identity_lookup_test.dart
  modified:
    - lib/features/catalog/presentation/providers/catalog_lookup_provider.dart
    - lib/features/catalog/presentation/providers/object_detail_notifier.dart
    - lib/features/catalog/presentation/providers/catalogue_recents_provider.dart
    - lib/features/catalog/presentation/providers/catalogue_search_provider.dart
    - lib/features/catalog/presentation/screens/object_detail_screen.dart
    - lib/features/catalog/presentation/screens/catalog_screen.dart
    - lib/features/sky_map/sky_map_screen.dart
    - lib/app/router/app_router.dart
    - docs/runtime-contracts.md
    - website/content/planets-sky.mdx
    - test/features/catalog/presentation/screens/object_detail_screen_test.dart
    - test/features/catalog/presentation/providers/object_input_state_test.dart
    - test/features/catalog/presentation/screens/iss_objects_route_test.dart
    - test/features/catalog/presentation/screens/catalogue_search_screen_test.dart
    - test/features/sky_map/sky_path_test.dart

key-decisions:
  - "The repository answers first, as before; only a miss (missingCoverage, confirmedAbsence) goes on to resolveRoute, so every listed object and every existing status keeps its behaviour."
  - "A source identity is bound only at the route entry for an explicit selection, through readOrBind: provider namespace (gaia_dr3, sbdb, norad), valid key, the family the namespace names, and a named search service. A name alone never mints; a device ID is never rebuilt from a candidate."
  - "The candidate reaches the route through a bounded registry (catalogueRouteCandidatesProvider), not GoRouter extra, so the notifier family key and the existing overrides are unchanged and a restored link simply has none."
  - "The live-position refresh timer belongs to the screen (cancelled with the route), not to a provider: a provider timer outlived disposed trees in tests."
  - "Guidance is derived from the position and magnitude; the naked-eye verdict is not computed here (later plans), so the cell reads --:-- with 'No naked-eye verdict yet'."

patterns-established:
  - "Identity first: a route publishes ObjectDetailState.identity before any observer-dependent region settles"
  - "Typed route refusal: a CatalogueRouteProblem is never a miss, has no Retry and writes no visit"
  - "A second SkyMapScreen cannot be built in a second testWidgets of one run (its sky assets do not load again); Map scenarios run inside one test"

coverage:
  - id: D1
    description: "Detail shows identity (name, aliases, family, source, magnitude or --:-- with one pill) in the first frame; position, events and guidance each load, settle and fail on their own for the selected observer"
    requirement: CAT-08
    verification:
      - kind: automated_ui
        ref: "test/features/catalog/presentation/screens/object_detail_screen_test.dart#progressive detail (18-10)"
        status: pass
      - kind: unit
        ref: "test/features/catalog/presentation/providers/object_input_state_test.dart#detail sections"
        status: pass
    human_judgment: false
  - id: D2
    description: "Late old-place, old-date or old-time replies are rejected; the old key's regions return to Loading at once; the identity and the visit are unchanged"
    requirement: CAT-08
    verification:
      - kind: unit
        ref: "object_input_state_test.dart (Completer races: place, date, quiet same-key reload)"
        status: pass
      - kind: automated_ui
        ref: "object_detail_screen_test.dart#a new place returns the observer-dependent regions to Loading"
        status: pass
    human_judgment: false
  - id: D3
    description: "A Gaia star, a JPL small body and a portion-only deep-sky identity reopen from Recents after a cold offline restart with the same ID, name, family and alias, zero transport calls and one visit; alias replay, duplicate tap, evicted detail, expired detail and refused writes are typed"
    requirement: CAT-08
    verification:
      - kind: integration
        ref: "object_detail_screen_test.dart#a chosen identity survives a cold, offline restart (5 cases)"
        status: pass
      - kind: unit
        ref: "catalogue_saved_identity_lookup_test.dart (13 cases)"
        status: pass
    human_judgment: false
  - id: D4
    description: "Other satellites show identity only, one shared pill and a Show on Sky Map action; the Map selects the exact NORAD satellite only where its provisional position is usable; the ISS route is unchanged"
    requirement: CAT-08
    verification:
      - kind: automated_ui
        ref: "object_detail_screen_test.dart#identities without an object; sky_path_test.dart#a satellite handed over from Objects"
        status: pass
      - kind: integration
        ref: "iss_objects_route_test.dart, iss_tracking_route_cases.dart (existing, one lookup assertion split)"
        status: pass
    human_judgment: false
  - id: D5
    description: "Visual review of the detail states at 320 wide, 200 percent text and Red Mode; TalkBack and VoiceOver; device timing"
    verification: []
    human_judgment: true
    rationale: "Fixture screenshots only (real fonts, fake sources); no device, no screen reader, no frame timing"

duration: "about 4 h (estimate, not timed)"
completed: 2026-12-26
status: complete
---

# Phase 18 Plan 10: Progressive object detail and the satellite hand-over Summary

**The detail page now shows a validated identity in the first frame and settles position, events and guidance independently for the selected observer, binds a search-chosen source identity once so it reopens offline from Recents with one stable ID, and hands other satellites to the Sky Map by exact NORAD number.**

## Performance

- **Tasks:** 2 of 2
- **Commits:** 3 (app feature, app Map hand-over, website docs), plus the plan metadata commit
- **Files:** 26 changed in `lib`, `test`, `docs`, `website` (4,420 insertions, 117 deletions)

## Accomplishments

- Identity first: name, family image and pill, `Also known as ...`, and the readouts Family, Magnitude (to one decimal, or `--:--` with one `Brightness unknown` pill) and Source. The invented `Distance` readout (`Variable`, `N/A`) is removed.
- Sections: `catalogueDetailSectionsProvider` with position (planet from the engine, listed star from its record and motion, any stored direction as a fixed direction), the existing typed events, and a derived guidance state. Keys carry place, IANA zone, effective height and source, and the selected instant; a live position has none and refreshes every 30 s under the same key, owned by the screen. Unsupported date, missing verified height and failure are separate limits; Retry is the small replay icon only when recoverable.
- Route identity: `CatalogueSavedIdentityLookup` (installed, then notes, redirect-aware, every family) and `resolveRoute`. `/catalog/{source identity}` from 18-09 now resolves: a candidate from the chosen row is validated and bound once through `readOrBind`; a restored link opens only what a note holds; typed refusals (`Not saved on this device`, `This result can't be opened`, `Couldn't keep this object`) write no visit.
- One visit: `settleResolved` records it from the resolved record (aliases validated, provider first, nothing from the legacy ID table) and keeps a compact `detail` snapshot under the settled ticket, only when the visit was retained. On reopen it is validated and trusted for 30 days (unmeasured proposal); expired or evicted, the source reads `Saved on this device`.
- Other satellites, moons, small bodies, notes with no direction: identity plus `--:--` regions and exactly one pill; `Show on Sky Map` for an exact NORAD identity. The station keeps `IssTrackingSection` first with no second Position or Guidance.
- Sky Map: `/sky-map?satellite=N` (exact NORAD only). The Map's own layer selects the satellite where its provisional position is usable, else says `Satellite position unavailable on the Map` and centres nothing. Objects fetches and computes nothing.
- Docs: `docs/runtime-contracts.md` (as built), website `planets-sky` section `The detail page` with excerpts of the sections provider, the saved identity lookup and the notifier; mirrors and manifest refreshed.

## Task Commits

1. **Task 1: identity at once, independent sections, offline reopen** - `c0fabb77` (feat; includes the detail screen's Map button, runtime contract doc and all tests)
2. **Task 2: Sky Map hand-over by NORAD** - `b7bcf2a6` (feat)
3. **Website docs and mirrors** - `1f365998` (docs)

**Plan metadata:** committed after this file (docs: complete plan).

## Verification Results (actual)

- `flutter analyze lib/features/catalog/presentation/ lib/features/sky_map lib/app/router/app_router.dart`: no errors or warnings (7 infos, pre-existing style).
- Plan commands: `flutter test --no-pub` on `object_input_state_test`, `object_detail_screen_test`, `catalogue_orbit_integration_test`, `iss_objects_route_test`, `sky_search_test`: 191 passed, 3 skipped (opt-in capture group).
- Wider run, `test/features/catalog test/features/sky_map test/features/dashboard test/navigation test/app test/core/design`: 2801 passed, 3 skipped, 0 failed (the opt-in capture group was added afterwards; `object_detail_screen_test.dart` was re-run green, 57 passed and 3 skipped).
- Website: `sync-source` and `--check` (144 copies), `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod` (headless Chrome console and server log clean): all passed. Serialized; no other website process was running.
- Not run: TalkBack, VoiceOver, any device, frame timing (Phase 20), any live Sesame, VizieR, ESA Gaia, JPL, CelesTrak or Worker call (all fixture-only; the offline-restart tests install a transport that fails the test if asked, count 0).

## Evidence captured (fixture, not device)

Opt-in group `evidence captures` in `object_detail_screen_test.dart` (`ASTR_CAPTURE_DIR=<dir> flutter test ... --plain-name "evidence captures"`): five states (loading, settled, position unavailable, brightness unknown, another satellite) at 390x1500, 320x1700 and 320x1700 under Red Mode, 15 PNGs in `/private/tmp/claude-501/s/676086392110/scratchpad/shots18-10/` (for example `normal-2-settled.png`, `normal-5-satellite.png`, `narrow-red-5-satellite.png`). I looked at `normal-2-settled.png` and `normal-5-satellite.png`: regions, pills and the Map button read as specified. The test image for Mars is a flat red square and the satellite family image did not decode in the test engine (blank); neither is a layout fault. A top-of-page website capture is at `/private/tmp/claude-501/s/676086392110/scratchpad/webshots/planets-sky-detail-1280.png`; the new section was not separately reviewed visually. Scratchpad files, not committed.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] A provider-owned refresh timer outlived disposed trees**
- **Found during:** Task 1 (full ISS route tests)
- **Issue:** the live-position refresh was a `Timer` inside the provider; widget tests with a long-lived container failed with a pending timer.
- **Fix:** the screen owns a periodic timer (cancelled in `dispose`) that invalidates the same key; test added for the refresh and for a chosen time not refreshing.
- **Commit:** c0fabb77

**2. [Rule 3 - Blocking] Existing tests assumed the screen never asks the lookup for an ID**
- **Issue:** the detail route now legitimately asks `resolveId` for the canonical ID it was entered with (plan requirement); `iss_objects_route_test.dart` counted any ID ask as a search violation, and several tests counted every `--:--` or info pill on the page.
- **Fix:** `_CountingLookup` splits `calls` (search asks) from `ids` (opened routes) and asserts no ID is asked before a tap; event-region assertions are scoped to `AstrEventTimes`; the station test drops the removed `Details` header.
- **Commit:** c0fabb77

### Plan items not delivered as written

- **Comet and asteroid position on the detail page (open item).** The plan says dynamic objects within validity use the typed observing service. Search candidates carry a designation (`sbdb:{normalised designation}`), while an exact orbit request needs the SBDB SPK ID, so no orbit can be resolved for a chosen small body. Position reads `--:--` with `Orbit data not loaded`; nothing is fetched or propagated. Resolving this needs the SPK ID carried by the discovery candidate. Recorded in `.planning/WINDOWS.md`.
- **Naked-eye verdict.** Computed by 18-11/18-12; here the guidance cell is `--:--` with `No naked-eye verdict yet` (a known stub, recorded in the ledger). The shared `AstrGuidanceCard` does not exist yet (18-15), so the region is drawn with the existing Readout and Pill.
- **Stale-orbit case.** No orbit is held by the detail page, so the "stale orbit" test case is the family limit test (`orbitNotVerified`, `orbitNotLoaded`); the age-limit behaviour stays in the 16/17 satellite and ISS suites, unchanged.
- **Row-title ellipsis (`AstrListRow` `titleMaxLines`, flagged in 18-09).** Out of this plan's scope (a design-system component change through the website first); still open.
- **Two commits instead of strictly per task:** the Map button belongs to Task 2 behaviour but lives in the detail screen file committed with Task 1.

**Total deviations:** 2 auto-fixed (1 bug, 1 blocking), 3 plan items open. **Impact:** no scope creep; the open items are recorded below.

## Known Stubs

- `CatalogueGuidanceState.verdictPending` (`catalogue_detail_sections_provider.dart`): verdict cell `--:--` with `No naked-eye verdict yet` until 18-11/18-12. Ledgered.

## Open items

- Owner/product: SPK ID on SBDB candidates so a chosen comet or asteroid can resolve an orbit (see above).
- The 30-day trust window of the kept detail and the 16-snapshot candidate registry are unmeasured proposals.
- Device evidence: visual review at 320 wide, 200 percent text and Red Mode on a phone, TalkBack and VoiceOver, timing (Phase 20).
- `ISS` NORAD passed to `/sky-map?satellite=25544` routes to the existing station search; it is reachable only by a hand-written link (the detail page never sends it) and has no test.
- `AstrListRow` `titleMaxLines` (18-09 note) not handled.

## Threat Flags

None new. The `/sky-map?satellite=` query is parsed only as an exact NORAD number (T-18-10: sections keyed on current inputs, ISS policy retained).

## Self-Check: PASSED

Created files exist (`catalogue_detail_snapshot.dart`, `catalogue_detail_sections_provider.dart`, `catalogue_saved_identity_lookup_test.dart`, this file); commits `c0fabb77`, `b7bcf2a6`, `1f365998` are ancestors of HEAD; `git rev-list --count d8115b9c..HEAD` is 3.
