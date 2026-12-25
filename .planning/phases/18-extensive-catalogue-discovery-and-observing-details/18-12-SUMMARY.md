---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "12"
subsystem: catalogue-visibility-presentation
tags: [riverpod, visibility, objects-rows, guidance-card, scheduler, observer-clock]
requires:
  - phase: 18-11
    provides: "pure CatalogueVisibilityClassification (classify once, project at any reference)"
  - phase: 18-16
    provides: "skySamplesResultProvider (keyed hourly sky) and CatalogueVisibilityTrajectories (qualified geometry with its own step)"
  - phase: 18-17
    provides: "AstrListRow.visibility (AstrRowVisibility)"
  - phase: 18-15
    provides: "AstrGuidanceCard"
provides:
  - "catalogueVisibilityProvider / catalogueVisibilityScienceProvider: one shared result, classified once per scientific key and reprojected at the observer clock"
  - "CatalogueVisibilityScheduler: 4 active, LRU cache of 64, shared in-flight keys, detail first, unwanted work dropped"
  - "catalogueRowTagProvider: the Objects row tag, asked only for built rows"
  - "Detail guidance card in place of the 18-10 stub"
affects: [18-13]

actuals:
  tokens: 70000
  tasks: 1
  commits: 2
plan_head_before: 435d35c087baf9fd7a2bf2769064ffc2cd63b2ab
plan_head_after: 7482131353bd3a310a024ebe76d2ccfd6a2113a2

tech-stack:
  added: []
  patterns:
    - "Science layer (no clock, keyed, cached) and projection layer (observer reference instant) kept apart so a tick never repeats geometry or weather"
    - "A select() on the sky provider compares by content fingerprint, so the shared night inputs re-running every minute notifies nobody"

key-files:
  created:
    - lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart
    - test/features/catalog/presentation/providers/catalogue_visibility_provider_test.dart
    - website/content/source/lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart
  modified:
    - lib/features/catalog/presentation/screens/catalog_screen.dart
    - lib/features/catalog/presentation/screens/object_detail_screen.dart
    - test/features/catalog/presentation/screens/catalogue_search_screen_test.dart
    - test/features/catalog/presentation/screens/object_detail_screen_test.dart
    - test/features/catalog/presentation/screens/iss_objects_route_test.dart
    - docs/catalogue-spec.md
    - website/content/planets-sky.mdx
    - website/content/components/list-row.mdx
    - website/content/source/manifest.json

key-decisions:
  - "Instant mode (live or selected) is not part of the scientific key: the night, not the reference instant, is what the classification stands on. Mode changes reproject only"
  - "Scientific key = canonical ID + subject facts + observer key (place, zone, effective height and source, civil night) + a content fingerprint of the sky set (Zone ratio, Moon, per-hour limit, darkness, cloud with saved time)"
  - "A failed calculation is never cached; a deterministic unavailable cause is"
  - "Ended is its own row label and card state (Ended at 00:55); it uses the last usable window's end, so it can read minutes after the strong window's `until`"
  - "Saved-forecast disclosure is keyed on the sky set's stale availability and the oldest forecast-hour saved time; no age threshold is invented"
  - "Planets use the catalogue's stored magnitude as a visual apparent magnitude, matching the Magnitude readout on the same page"
  - "Rows of satellites, small bodies, constellations, the Sun and unopened online results draw no tag; a deep-sky row says its brightness cannot be compared"
  - "noPosition detail keeps the 18-10 `--:--` readout with no second pill (the page's one pill is under Position); every other guidance state is the card"

requirements-completed: [CAT-08]

coverage:
  - id: D1
    description: "One shared visibility result for rows and detail; from, until and ended follow the observer clock from one scientific snapshot with unchanged geometry and weather call counts"
    requirement: CAT-08
    verification:
      - kind: integration
        ref: "test/features/catalog/presentation/providers/catalogue_visibility_provider_test.dart#a tick reprojects the cached intervals"
        status: pass
      - kind: automated_ui
        ref: "test/features/catalog/presentation/screens/catalogue_search_screen_test.dart#identity first, then one result"
        status: pass
    human_judgment: false
  - id: D2
    description: "Not visible, Too cloudy, Ended and unavailable causes distinct; omitted or saved clouds disclosed in the one pill; unknown brightness is --:-- plus Brightness unknown with no verdict"
    requirement: CAT-08
    verification:
      - kind: integration
        ref: "catalogue_visibility_provider_test.dart (the cases the surfaces must tell apart) and catalogue_search_screen_test.dart (shared visibility group)"
        status: pass
    human_judgment: false
  - id: D3
    description: "Bounded work: at most four active, detail first, shared keys, bounded cache, superseded and late work dropped"
    verification:
      - kind: unit
        ref: "catalogue_visibility_provider_test.dart#bounded work (T-18-12)"
        status: pass
    human_judgment: false
  - id: D4
    description: "Look, wording and reading of the tag and card with keyboard, screen readers, narrow layout, 200% text and Red Mode"
    verification: []
    human_judgment: true
    rationale: "Fixture screenshots only; no device, TalkBack or VoiceOver was used, and the wording is the owner's call"

duration: "not clock-measured"
completed: 2026-12-26
status: complete
---

# Phase 18 Plan 12: Shared visibility on Objects rows and detail Summary

**Rows and the detail page now read one visibility result: identity first, a quiet tag while it settles, then the 18-11 scorer's rating with a separate local from/until window (or Not visible, Too cloudy, Ended, an unavailable cause), classified once per scientific key and only reprojected as the observer clock moves.**

## Accomplishments

- `catalogueVisibilityScienceProvider` pairs `CatalogueVisibilityTrajectories` geometry with the keyed `skySamplesResultProvider`, validates model, place and night, maps `SkySample` and the trajectory (with its own step) onto the scorer's types and classifies the night once. `catalogueVisibilityProvider` projects it at the observer's reference instant (live clock or selected time) and words both surfaces.
- `CatalogueVisibilityScheduler`: four active calculations, 64-entry LRU, one shared in-flight job per key, detail first, queued work nobody wants is dropped before it starts, late answers are not delivered. Failed calculations are not cached.
- A `select()` over the sky provider compares by content fingerprint. The shared night inputs re-run every minute (the context ticks), so without it every row would recompute each minute.
- Rows (`_HitRow`) ask only because they were built and draw `AstrRowVisibility`; the spoken row name carries the tag and window once. The detail's guidance region is `AstrGuidanceCard` (Visible now, Visible at, Best at, Not observable, Too cloudy, Ended at, unavailable with its one pill and a Retry only where it can help, unknown brightness), replacing the 18-10 stub.
- Tests: 20 provider cases (real assembler and real scorer over the real shared sky, fakes only for ephemeris, weather and clock), 8 route cases in the Objects screen test (Objects row opens its detail; from/until/ended across the clock with one geometry assembly and one forecast read; no window; cloud-only; gap; unknown; no-model rows; reverse completion after a night change), detail card cases, and opt-in captures.

## Task Commits

1. **Task 1 (app):** `716fe6d6` (feat) - provider, row and detail wiring, tests
2. **Task 1 (docs and website):** `74821313` (docs) - catalogue spec, science page section and excerpts, list row page (Ended label), source manifest and mirrors

## Verification Results (actual)

- `flutter analyze lib/features/catalog/presentation/`: No issues found.
- `flutter test --no-pub` on `catalogue_search_screen_test`, `object_detail_screen_test`, `catalogue_visibility_provider_test`, `iss_objects_route_test`: all passed. Wider `test/features/catalog test/features/dashboard test/core/design test/app test/navigation`: 2998 passed, 18 skipped (opt-in captures), 0 failed.
- `node website/scripts/sync-source.mjs` and `--check`: 150 copies match.
- Website, in order after the last website change: `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod`: all rc 0 (all pages 200, Chrome console and server log clean). Serialized; no other website process.
- Not run: device, TalkBack, VoiceOver, any live provider or Worker (all fixture-only).

## Evidence captured (fixture, not device)

`ASTR_CAPTURE_DIR=<dir> flutter test test/features/catalog/presentation/screens/catalogue_search_screen_test.dart --plain-name "visibility evidence captures"` writes 33 PNGs (real fonts) to `/private/tmp/claude-501/s/676086392110/scratchpad/shots18-12/` at 390 wide, 320 wide with 200% text and 320 wide 200% under Red Mode: rows and detail before, inside and after the window, Too cloudy, Not visible and Clouds not included. I viewed normal rows and detail (tag and window wrap under the subtitle, card reads Best at 22:55 with its reason), the narrow 200% rows (tag, window whole, wrapping) and the narrow Red Mode detail (words and marks remain; the quiet pill is dim). Scratchpad only, not committed.

## Deviations from Plan

**1. [Rule 3 - Blocking] Existing screen tests drove the real observer stack.** Rows now watch the shared providers; five test files that mount the Objects screen needed `catalogueRowTagProvider` (and the detail test `catalogueVisibilityProvider`) overridden so they stay identity-only. Plan files list three of the four test files; `iss_objects_route_test.dart` was added.

**2. [Rule 2 - Missing critical] Detail Retry and the `Ended` reading.** The plan names no Retry or Ended wording; both are required by D-16 and the card contract and were added with tests.

**3. [Rule 4-adjacent, not taken] Planet magnitude.** Plan photometry for planets would be a model estimate for the night; I used the stored value so the verdict matches the Magnitude readout. Recorded as an open item.

**4. Row evidence of the plan's `docs` file only.** `docs/catalogue-spec.md` and the website excerpts were committed with the website commit.

## Open items

1. **Pre-existing overflow on the detail page at 320 wide and 200% text** (RenderFlex 18 px right). It occurs with the guidance card absent, so it is not from this plan; region not identified.
2. **18-09 row title ellipsis (`titleMaxLines`) still open and now visible in captures:** at 320 wide, 200% text, with Mag pill and chevron the title reads `S...` and the subtitle breaks per character (`narrow-200-1-rows-from.png`). A design-system change (website first); not in scope.
3. **Popular groups build all their rows together**, so "displayed rows only" holds per list item (the ListView builds items lazily) not per row; the scheduler bounds the work either way.
4. **Planet brightness** is the stored value, not a per-night estimate.
5. **Comet and asteroid geometry** is not wired: no SPK ID exists on search candidates (owner decision; nothing invented). Those rows draw no tag and the detail keeps its 18-10 limit.
6. **Constants and words are proposals** (cache 64, 4 active, `ended` uses the usable window's end); nothing compared with a real sky, device, TalkBack or VoiceOver. Fixture rows all share one scripted profile, so every Popular star reads the same tag in captures.
7. `kLivePositionRefresh` and other 18-10 items untouched.

## Known Stubs

None. The 18-10 `No naked-eye verdict yet` stub is replaced. `CatalogueGuidanceState.verdictPending` remains as the sections provider's state name (the screen decides the card).

## Threat Flags

None new. T-18-12 mitigated: bounded admission and cache, shared keys, late and superseded work dropped (tests in `bounded work`). T-18-SC: no dependency added.

## Self-Check: PASSED

Created files exist; commits `716fe6d6` and `74821313` are ancestors of HEAD; `docs/next-steps.md` and `.planning/phases/19-*` untouched; `.planning` not staged in task commits.
