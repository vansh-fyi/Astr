---
phase: 17-iss-tracking-in-objects
plan: "02"
subsystem: ui
tags: [iss, catalogue, objects, identity, recents, norad, flutter, website]

requires:
  - phase: 15-catalogue-data-and-owned-cache
    provides: canonical ObjectId, Recents ownership, identity notes, installed-release fallback
  - phase: 12-catalogue-identity-and-lookup
    provides: ID scheme (opaque, never derived from a source key), lookup contract, alias-1 normaliser
provides:
  - "One canonical ISS identity (3HMYRPXSJMQGP) bound to NORAD 25544, answered by the bundled catalogue and the lookup contract"
  - "Exact local lookup on Objects for ISS, International Space Station and NORAD 25544"
  - "Documented working React and Flutter examples on the text-field page"
affects: [17-08, 17-09, 17-10, 18-catalogue-discovery]

estimate:
  tokens: 13000
actuals:
  tokens: 18266
  tasks: 2
  commits: 4
plan_head_before: f622a35633c8f80135444534c4edcf763096ce4f
plan_head_after: 44f49c798f916958783fa647b319cc5b37c9e7b1

tech-stack:
  added: []
  patterns:
    - "A screen reaches an exact local lookup through a provider, never by importing the data file"

key-files:
  created:
    - test/features/catalog/presentation/screens/iss_objects_route_test.dart
    - website/content/source/lib/features/catalog/presentation/screens/catalog_screen.dart
  modified:
    - lib/features/catalog/data/repositories/catalog_repository_impl.dart
    - lib/features/catalog/presentation/screens/catalog_screen.dart
    - lib/features/catalog/presentation/providers/catalog_repository_provider.dart
    - lib/features/catalog/data/legacy/legacy_catalog_lookup_adapter.dart
    - lib/features/catalog/data/artifacts/catalogue_release_reader.dart
    - lib/features/catalog/domain/repositories/i_catalog_repository.dart
    - website/content/components/text-field.mdx
    - website/src/components/app/playground.tsx
    - website/src/components/app/app-ui.css
    - docs/catalogue-spec.md

key-decisions:
  - "The ISS Astr ID is minted randomly with the ledger tool's mint_id and bound to NORAD 25544, not encoded from the number (D-08); it is not yet a ledger line"
  - "An exact name opens the page as soon as it is typed; the help line says so beforehand and a list row reopens it"
  - "Alias normalisation is the alias-1 name rule only: ASCII case and ASCII spacing; bare numbers, other numbers, NORAD25544 and longer text match nothing"
  - "The lookup contract resolves norad:25544 to the same ID, so later orbit work cannot mint a second identity"

patterns-established:
  - "A bundled identity with no seed slug is named in InstalledCatalogueRepository so an unreadable release cannot hide it"

requirements-completed: []  # Plan lists ISS-01. Left open on the dispatch's instruction: no ISS or CAT requirement is marked complete by this plan.

coverage:
  - id: D1
    description: "ISS typed on Objects opens the canonical detail route through the app router, with one visit; unrelated text opens and asks nothing"
    requirement: ISS-01
    verification:
      - kind: integration
        ref: "test/features/catalog/presentation/screens/iss_objects_route_test.dart#the Objects route"
        status: pass
    human_judgment: false
  - id: D2
    description: "The three names share one Recents slot across restart; the 40th other object evicts it, late writes are refused, bundled and noted facts stay"
    requirement: ISS-01
    verification:
      - kind: integration
        ref: "test/features/catalog/data/owned_cache/catalogue_recents_test.dart#the space station, whichever name opened it"
        status: pass
    human_judgment: false
  - id: D3
    description: "NORAD 25544 and the ID resolve to one identity in the lookup contract; a corrupt installed release still serves it"
    requirement: ISS-01
    verification:
      - kind: unit
        ref: "iss_objects_route_test.dart#identity; catalogue_release_test.dart#a block file removed after the release opened"
        status: pass
    human_judgment: false
  - id: D4
    description: "The lookup field and row as they look on the Objects screen and on the text-field page, narrow and desktop"
    requirement: ISS-01
    verification:
      - kind: manual_procedural
        ref: "Flutter test-engine renders and headless Chrome captures, reviewed by the executor"
        status: pass
    human_judgment: true
    rationale: "Owner sign-off, a physical device, Red Mode, large text and screen-reader behaviour were not checked"

duration: 29min
completed: 2026-12-20
status: complete
---

# Phase 17 Plan 02: ISS identity and Objects lookup Summary

**ISS, International Space Station and NORAD 25544 typed on Objects open one canonical detail route and take one Recents slot; the page shows no position or pass yet.**

## Performance

- **Duration:** about 29 min
- **Started:** 2026-12-20T16:51:09Z
- **Completed:** 2026-12-20
- **Tasks:** 2
- **Files changed:** 20 (835 insertions, 21 deletions)

## Accomplishments

- One Astr ID, `3HMYRPXSJMQGP`, answered by the bundled catalogue and by the lookup contract for `norad:25544`. It is in no category list and not in Popular.
- A "Find the ISS" field on Objects, built only from the existing Text field and List row. No new token, widget primitive, route, tab or background service.
- The text-field page shows the lookup with working examples, a playground control and excerpts of the real app source.

## Task Commits

1. **Task 1: Open the station by ISS from Objects** - `bdafdbe` (app), `13ffc07` (website)
2. **Task 2: Prove alias normalisation and one durable ownership slot** - `3734798` (app), `44f49c7` (website)

No plan metadata commit: `.planning` is committed by the orchestrator. Nothing was pushed.

## Documentation and copies

- Specification: `docs/catalogue-spec.md`, section 9, "The exact lookup on Objects".
- Component pages: `website/content/components/text-field.mdx`, `list-row.mdx` (trailing glyph); `website/content/catalogue-paths.mdx` (the one object the seed answers without listing).
- Manifest copies: `catalog_screen.dart` added; `catalog_repository_impl.dart` and `i_catalog_repository.dart` resynced.
- No `lib/core/design` mirror changed.

## Verification

| Check | Result |
|---|---|
| `flutter analyze` on the two plan files and the new route test | no issues |
| Route and recents tests | 68 passed |
| Navigation, catalogue and app tests | 767 passed |
| Whole Flutter suite | 3008 passed, 12 skipped |
| `catalogue_id_ledger.py --check`, `--check-dart`, its tests | pass (49 lines, 34 entries, 16 tests) |
| `sync-source.mjs` and `--check` | pass, 128 copies |
| `tsc --noEmit`, `lint`, `build`, `build:turbo`, `check`, `check -- --http prod` | all exit 0 on the final content, after each website change |

- Task 2 tests were run before the two names were added: 6 failed, 5 for the missing names and 1 as a knock-on from the test before it.
- The corrupt-release test fails when the new fallback line is removed and passes with it.

## Visual review

- **App:** renders of the real router and screens by the Flutter test engine with the app's fonts, at 390x844 and 1280x800. These are not device or simulator screenshots. Sky maths and observer were test doubles, so list times are scripted. Reviewed: empty field, no exact match, each new name and `ISS` with its row, and the canonical detail page. Every name led to object `3HMYRPXSJMQGP`.
- **Website:** my own `next start` on port 3123, headless Chrome at 390 and 1440 wide, typed input included; no horizontal overflow, no console errors. The server and browser were stopped.
- The first website capture showed a missing chevron, unequal field and row widths and prose touching the examples. All three were fixed and recaptured.
- Captures are in the session scratchpad (`/private/tmp/claude-501/s/052942791630/scratchpad/shots-t1`, `shots-t2`, `web-t2`), which a reboot or cleanup can remove.

## Deviations from Plan

**1. Identity encoding (interpretation).** "Encode NORAD 25544 in existing ObjectId" was not done literally: an Astr ID is never derived from a source key (D-08). A random hosted ID is bound to the number instead, as the moon IDs were.

**2. [Rule 2] Lookup contract** (`bdafdbe`). `legacy_catalog_lookup_adapter.dart` resolves `norad:25544` and the ID. Without it the orbit repository would mint a second, device-scope ID for the station.

**3. [Rule 2] Unreadable installed release** (`bdafdbe`). `InstalledCatalogueRepository` would have answered `corrupt` for the station, which has no seed slug. It now falls back to the bundle.

**4. [Rule 1] Web list row** (`13ffc07`). A glyph passed as trailing content had no size, so no chevron showed. One role in `app-ui.css` draws it as Flutter's `trailingIcon` does.

**5. [Rule 3] Two old lint lines** (`bdafdbe`) in the plan's verify files made its `flutter analyze` command exit non-zero.

**6. Files beyond the plan's list:** the provider, domain record type, lookup adapter, release reader, `app-ui.css`, `mdx-components.tsx`, `list-row.mdx`, `catalogue-paths.mdx`, the manifest and `catalogue_release_test.dart`.

**7. Tracer gate not paused.** Task 1's tracer carries a `<human-check>`, which the executor rules would stop on. The plan is `autonomous: true` and the dispatch asked for every task with the executor's own visual review, so execution continued. No person has reviewed it.

**8. Commits on `main`.** The dispatch named `main` directly, as 17-01 did; the executor's protected-branch guard reports `main` as protected. No setting was changed.

## Issues Encountered

None open beyond the gates below. The first baseline test run showed 4 failures because one file was listed twice; the same set then passed.

## Open gates

- The ISS ID is not a line of the owner-approved ledger (WINDOWS entry added).
- Owner review of the lookup, including that typing an exact name opens the page at once.
- Device or simulator, Red Mode, large text, reduced motion and screen-reader checks: not run (WINDOWS entry added).
- The ISS detail page still shows the generic layout: `Distance N/A` and "Rise and set times need a sky position". 17-09 replaces it.
- That ASCII case and spacing is the whole alias rule is an assumption.
- ISS-01 stays unchecked in REQUIREMENTS.md. CAT-06 was checked in Phase 15 and was not touched.

## Next Phase Readiness

17-08 can take `kIssObjectId` and `kIssNoradNumber` from `catalog_repository_impl.dart`; `OrbitSolutionRepository.resolveExact` now finds this identity through the lookup contract (not yet exercised with an orbit).

## User Setup Required

None.

---
*Phase: 17-iss-tracking-in-objects*
*Completed: 2026-12-20*

## Self-Check: PASSED

The two created files and this summary exist; commits bdafdbe, 13ffc07, 3734798 and 44f49c7 are ancestors of HEAD.
