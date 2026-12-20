---
phase: 17-iss-tracking-in-objects
plan: "09"
subsystem: presentation
tags: [iss, objects-route, readout, disclosure-row, accessibility, flutter, unqualified-orbit]

requires:
  - phase: 17-iss-tracking-in-objects
    provides: "17-06 AstrDisclosureRow and Readout variants, 17-08 issTrackingProvider"
  - phase: 17-iss-tracking-in-objects
    provides: "17-07 is HALTED: no ISS element-age limit is qualified. 17-08 and this plan were built behind the hold on the owner's standing instruction (see Dependency override)"
provides:
  - "IssTrackingSection: next likely visible pass, position, upcoming passes and orbit provenance on the station's Objects details route"
  - "The route starts the projection only after its visit is recorded"
  - "No request to CelesTrak and no one-second clock while no orbit age limit exists (closes the 17-08 deferred item)"
  - "AstrSectionHeader.wrap and AstrScreenHeader.wrapTitle, off by default"
affects: [17-10, iss-orbit-age-limit]

estimate:
  tokens: 17500
  raw_tokens: 17500
  tasks: 2
  confidence: low
actuals:
  tokens: 33600  # chars/4 over the 134551-byte diff of the plan's four commits (lib, test, docs, website)
  tasks: 2
  commits: 4
plan_head_before: c64f4f0e79e61b6f5b27689432728581bea74e0b
plan_head_after: 6a54b23d597ded41115995bfc080e7104561b6ae
commits: 4

tech-stack:
  added: []
  patterns:
    - "a screen section reads one owned projection; a cause shared by several parts is told once per build (a told-causes set), never per region"
    - "pass identity is the peak instant: expansion survives same-input refresh; the scope control keeps one key so it keeps focus when it removes rows"
    - "an offset is written only where a clock time repeats or differs from the window's start offset"

key-files:
  created:
    - lib/features/catalog/presentation/widgets/iss_tracking_section.dart
    - test/features/catalog/presentation/screens/iss_tracking_route_cases.dart
  modified:
    - lib/features/catalog/presentation/screens/object_detail_screen.dart
    - lib/features/catalog/presentation/providers/iss_tracking_provider.dart
    - lib/features/catalog/data/services/satellite_observing.dart
    - lib/core/design/astr_screen.dart
    - docs/runtime-contracts.md
    - test/features/catalog/presentation/screens/iss_objects_route_test.dart
    - test/features/catalog/presentation/screens/object_detail_screen_test.dart
    - test/features/catalog/presentation/providers/iss_tracking_provider_test.dart
    - test/core/design/astr_screen_test.dart
    - website/content/flutter/astr_screen.dart
    - website/content/components/screen.mdx
    - website/content/components/readout.mdx
    - website/content/components/list-row.mdx

key-decisions:
  - "17-09: the shipped app shows the unavailable state on the station's route: --:-- slots, one 'Orbit accuracy not yet verified' pill, no pass rows, no orbit details. Every qualified state runs under the test-only SatelliteObserving.withElementAge"
  - "17-09: no ISS limit was enabled or assumed. While none exists the projection neither asks CelesTrak nor starts its clock (deferred 17-08 item: done, small, tested)"
  - "17-09: the 'paused until the app is updated' spoken sentence is not used; the provider-stop copy is 'Orbit updates paused'. No Retry control exists"
  - "17-09: pass rows use the words and order of the List row page examples (altitude, direction, weather, reason), with 'Ends NE' / 'Starts SW' for a clipped end, so the website and the app read the same"

requirements-completed: []  # ISS-01 to ISS-04 not marked, on the dispatch's instruction; no limit is qualified

coverage:
  - id: D1
    description: "Entering by ISS records the visit, then shows next pass start, altitude, direction, position and range from one qualified snapshot, matching the independent control"
    requirement: ISS-02
    verification:
      - kind: integration
        ref: "iss_objects_route_test.dart#entering by ISS records the visit, then shows the next pass, position and passes from one snapshot"
        status: pass
    human_judgment: false
  - id: D2
    description: "Unavailable, loading, offline, paused, elevation, date and calculation states with the Copywriting Contract words, one pill per cause, no Retry"
    requirement: ISS-04
    verification:
      - kind: integration
        ref: "iss_objects_route_test.dart#the app as shipped..., #no verified elevation..., #offline..., #each state of the contract..."
        status: pass
    human_judgment: false
  - id: D3
    description: "Zero passes, only other passes, unchecked visibility, clipped start and end, midnight, repeated local time, cloud lines, scope control, open pass through refresh, focus kept by the scope control"
    requirement: ISS-03
    verification:
      - kind: integration
        ref: "iss_objects_route_test.dart (groups 'the real route...' and 'states of the projection on the same route')"
        status: pass
    human_judgment: false
  - id: D4
    description: "A person has looked at the route, its wording and its layout, on a device, with VoiceOver or TalkBack, in Red Mode"
    requirement: ISS-03
    verification: []
    human_judgment: true
    rationale: "Only test-engine renders were reviewed (icons draw as boxes there); no device, simulator or screen reader was run"
  - id: D5
    description: "An enabled, qualified ISS element-age limit (D-01, D-02)"
    requirement: ISS-04
    verification: []
    human_judgment: true
    rationale: "17-07 is halted; none was assumed. The shipped app refuses."

duration: not measured
completed: 2026-12-21
status: complete
---

# Phase 17 Plan 09: ISS position and passes on the Objects route Summary

**The station's Objects details route now leads with the next likely visible pass, the position, the chronological passes and the orbit's epoch and fetch time, all read from the one owned `issTrackingProvider` and drawn with the shared readout, disclosure row, pill and button. As the app ships it shows only the unavailable state (`--:--` and "Orbit accuracy not yet verified"), because no orbit age limit is qualified; every qualified state is exercised only under the test-only age window.**

## Dependency override

17-09 depends on 17-08, built behind the **halted** 17-07 (`17-07-SUMMARY.md`): no ISS element-age limit is qualified. The owner was asleep and had said to keep going, knowing 17-08 and 17-09 would be built behind the hold. So this plan builds the UI against the real provider and tests the qualified states with `SatelliteObserving.withElementAge`; **no limit was enabled or assumed** and no requirement is marked complete.

## What Was Built

- **`iss_tracking_section.dart`** (new). `IssTrackingSection(objectId, active)`.
  - *Next likely visible pass*: `Viewing starts` (site-local clock, day beneath), `Maximum altitude`, `Direction` at viewing start. Inside an interval it adds `Viewing now` (live) or `Viewing at selected time` (pinned) with the direction now. A start clipped at the window start reads `--:--` with `Viewing already in progress at window start` and no direction. Zero passes and "only other passes" use the two documented empty sentences. A pass that cannot be classified and has not ended before the first likely visible one makes the summary `--:--` with `Visibility could not be checked`.
  - *Position*: `Live position` / `Position at selected time` (with its date and time) and `Altitude`, `Azimuth` (+ compass), `Range`, with degrees and kilometres spoken in full. Not a live region, so ticks are not announced.
  - *Upcoming passes*: `Predictions through {local date and time}`, one `Times in UTC+x` pill, one disclosure row per pass that has not ended (chronological), `Show all passes` / `Show likely visible passes` (rendered only when other rows exist; reveals local rows, asks for nothing), an `Other passes` group, `Brightness unknown` once. Details: `Pass starts`, `Peak`, `Pass ends`, `Maximum altitude`, and each viewing interval's `Viewing starts` / `Viewing ends`, each with its direction; clipped bounds are `--:--` with `In progress at window start` / `Continues beyond predictions`.
  - *Orbit details*: `Orbit epoch` and `Fetched` (UTC) as separate cells, `Station manoeuvres can shift pass times.`, and `Offline · Saved orbit` / `Orbit updates paused` beside eligible values.
  - States: loading is the Readout Loading variant with one `Loading ISS data` pill; a refused part is `--:--` with one pill per distinct cause (`Verified elevation needed`, `Date not supported`, `Orbit data unavailable`, `Orbit data invalid`, `Orbit accuracy not yet verified`, `Orbit data too old`, `Offline · No saved orbit`, `Orbit updates paused`, `ISS calculation unavailable`), with the contract's spoken details.
  - Times are the observed place's zone; an offset is added only where a clock time repeats (clocks going back) or differs from the window's start offset; a time past local midnight shows its new date.
- **`object_detail_screen.dart`**: for the station only, subtitle `NORAD 25544`, wrapping title, the tracking section first, and no rise/set or visibility graph (the station has no sky position). The section is created after the visit settles (`recorder.settle(...).whenComplete`), so the projection's ownership is the visit's. Other objects are unchanged.
- **`iss_tracking_provider.dart` / `satellite_observing.dart`**: `SatelliteObserving.hasQualifiedElementAge(class)`; while the near-Earth class has no limit the projection answers `orbitUnqualified` at once, asks CelesTrak for nothing and starts no clock.
- **Design system (additive, default off)**: `AstrSectionHeader.wrap`, `AstrScreenHeader.wrapTitle`. The web headings already wrap; Flutter cut a long label or title with an ellipsis.

## Task Commits

The two tasks share one widget; Task 2 (every state, the full list) cannot be separated from Task 1's tracer, so they were built and committed together (Deviation 1).

1. `fcc6e06` feat: `wrap` and `wrapTitle` on the section and screen headers (app)
2. `5bee3cc` fix: no element-set request and no clock while no limit exists (app)
3. `33c4d7b` feat: the ISS tracking on its Objects route (app, tests)
4. `6a54b23` docs: Readout, List row and Screen pages, Flutter source of the headers, two manifest copies (website)

No `.planning` file was staged. Nothing was pushed. No metadata commit (per the dispatch).

## Affected Documentation and Surfaces

| Surface | Change |
|---|---|
| Specification | `docs/runtime-contracts.md`: "As shipped" rewritten (no request, no clock), new "The route (Phase 17, plan 09)" bullet |
| Component pages | `readout.mdx`, `list-row.mdx` (use notes, "App uses today" rows), `screen.mdx` (wrap, wrapTitle) |
| Code and mirror | `website/content/flutter/astr_screen.dart` and `lib/core/design/astr_screen.dart` byte-identical |
| Manifest copies | `satellite_observing.dart`, `object_detail_screen.dart` resynced; `sync-source.mjs --check`: 130 copies match |
| Visual surface | Objects ISS route (app), List row and Readout pages (website) |

## Verification

| Check | Result |
|---|---|
| `flutter analyze lib/features/catalog/presentation` (the Task 1 command) | exit 0, no issues |
| `flutter analyze lib/features/catalog` (the Task 2 command) | **exit 1: 39 infos, all in data/domain files this plan did not touch** (see Deferred). None in a changed file |
| `iss_objects_route_test.dart` (the plan's file; runs the 17-02 tests and the new cases) | 38 passed |
| `object_detail_screen_test.dart` | 34 passed |
| `iss_tracking_provider_test.dart` | 21 passed |
| `astr_screen_test.dart` | 42 passed |
| `flutter test --no-pub` (whole suite) | 3174 passed, 12 skipped, 0 failed |
| `node website/scripts/sync-source.mjs` and `--check` | ok, 130 copies match |
| Website `tsc --noEmit`, `lint`, `build`, `build:turbo`, `check` (serialised, no dev server was running) | all exit 0 |
| `npm run check -- --http prod` | **not run**: it requests the production site, and this run's rule is no production request |

Mutation checks, each restored after: opening the section before the visit settles, removing the unqualified request guard, telling a shared cause in every region, and re-keying the scope control each made a test fail.

## Visual review

Real narrow, desktop and large-text renders of the station's route (the real `ObjectDetailScreen`) were taken with the **Flutter test engine** and the app's own Satoshi and Inter fonts, then viewed: narrow (390) and desktop (1200) with a valid synthetic orbit, collapsed and with one pass open plus the other group, the shipped unavailable state, 150 percent text at 390, 200 percent at 320, and the app's `RedModeOverlay`. **Limits of these renders:** icon glyphs (chevrons, the info mark, the back arrow) are drawn as boxes because the icon font is not loaded in the test engine; they are not a device or simulator render. What they showed: no horizontal overflow, the full title ("International Space Station", broken inside the word at 150 percent) and full timestamps, one pill in the unavailable state, readable words under Red Mode (the quiet outline button is dim but its words remain).

The website's List row and Readout pages were captured with headless Chrome on the built site at 1440 and 500 px (the Disclosure "Likely visible" row and the ISS "Next pass" readouts): no page or stage overflow, no clipped text, no console error. I looked at the narrow row and the desktop readout captures. The app's pass rows were then aligned to those examples' wording and order.

Captures: `/private/tmp/claude-501/s/052942791630/scratchpad/17-09/app` (`v2-*` are after the wording change) and `.../17-09/web`. A reboot or cleanup can remove them. The server and browser the capture script started were stopped. The temporary capture test was deleted.

## Provenance

The only orbit is the made-up 51.6 degree set of `test/fixtures/ephemeris/iss_visibility.json`, whose passes and viewing intervals were computed with CSPICE and ERFA in 17-05, an independent control. Hero times and compass points are compared with it (04:39, ESE). The rows, ambiguity and midnight cases use made-up passes. No provider or Astr endpoint was contacted: the transport, clocks, site, place and forecast are test doubles and the Hive boxes are real in a temporary directory.

## Decisions Made

- The station's route omits the rise/set cells and the visibility graph: the station has no sky position, and they would read "Rise and set times need a sky position". The type pill, icon and the `Details` grid remain as before (see Deferred).
- Cloud cover and weather sit in the row's subtitle line in the website's order; clipped ends are said by the note pills under the row, not repeated.
- The pass list shows only passes that have not ended at the shared instant, so the live list drops a pass when it ends.
- A cause told once per build: the next-pass region carries the shared pill, the position and pass regions keep their placeholders.

## Deviations from Plan

**1. [Interpretation] Tasks 1 and 2 committed together.** One widget file holds the tracer and every state; the tracer gate was met by running the route test (real graph) before adding the other states.

**2. [Rule 3 - Blocking] A 17-02 test would have broken.** The 17-02 route test opens the station through the real router; the new route started a real one-second `Stream.periodic` and a pending timer. Instead of editing that test, the projection starts no clock while no limit exists (also a battery saving). That test is unmodified; my cases are defined in `iss_tracking_route_cases.dart` and called from its `main`.

**3. [Rule 2 - Missing critical] Wrapping headings.** `AstrSectionHeader` and `AstrScreenHeader` cut a long label or title (`maxLines`, ellipsis), contradicting "no truncation at large text". Added `wrap` and `wrapTitle` (default off, existing behaviour unchanged), documented on the Screen page, mirrored byte for byte.

**4. [Open gate, from 17-04] "paused until the app is updated" is not used.** The UI-SPEC's spoken detail for a long-lived stop is false under the app's CelesTrak policy (an update lifts no stop). The route says only "Orbit updates paused". No Retry control.

**5. [Deferred item 3 of the dispatch] Done.** No request while the orbit is unqualified, with a test that the app as shipped asks the transport for nothing and starts no ticker.

**6. Mistake, corrected before any commit.** My first test file overwrote the existing `iss_objects_route_test.dart` (17-02's tests). I restored it from git and moved my cases to `iss_tracking_route_cases.dart`; the final diff of that file is four added lines.

**7. Files beyond the plan's list:** `iss_tracking_route_cases.dart`, `iss_tracking_provider.dart`, `satellite_observing.dart`, `astr_screen.dart` (+ test, website copy), `screen.mdx`, `runtime-contracts.md`, `object_detail_screen.dart` (listed), `object_detail_screen_test.dart` (listed).

**Total deviations:** 1 Rule 3, 1 Rule 2, 5 other.

## Known Stubs

None. Nothing is hard-coded to empty: the unavailable state is the typed refusal of the real provider, and the orbit details are absent because none is asked for.

## Open Gates

| Gate | State |
|---|---|
| ISS element-age limit (D-01, D-02) | **Open.** 17-07 halted; the shipped app shows `--:--` and "Orbit accuracy not yet verified". The qualified screens have been seen only with the test-only limit and synthetic data |
| ISS-01 to ISS-04 | Not marked complete |
| UI-SPEC "Orbit updates are paused until the app is updated" (17-04 gate 2) | Not used; the UI-SPEC line still needs correcting |
| CelesTrak policy permission for the 500/503 retry (17-04 gate 1) | Open, unchanged; no Retry control |
| Device or simulator, VoiceOver, TalkBack, Red Mode on the real app | **Not run**; test-engine renders only, icons missing in them |
| `npm run check -- --http prod` | Not run (no production request this run) |
| A person's review of the screen, its wording and the "Times in UTC+x" pill (not in the contract) | Not done |
| Cloud basis, live cadence, 6 hour window roll (17-08 choices) | Still need owner review |

## Deferred Issues

- `flutter analyze lib/features/catalog` exits 1 on 39 infos in `data/artifacts`, `data/owned_cache`, `domain/entities` and `lib/core/design` (comment references, curly braces, forEach, mutable `==`). Pre-existing, outside this plan; the Task 2 command in the plan cannot pass until they are cleared. Logged in `deferred-items.md`.
- The station's route still shows the generic type pill, fallback icon and a `Details` grid with `Distance N/A`. They predate this plan and are outside its contract.

## Threat Surface

T-17-09 mitigated: the section renders the keyed projection only; the route test proves a place change shows no row of the old place and that the orbit is not asked again, and the provider tests (17-08) prove late answers are dropped. T-17-SC: no package added. No new endpoint, auth path or schema; the plan removes a request.

## Next Phase Readiness

17-10 can verify the route as above. Before any prediction can show in the shipped app, 17-07's age-limit decision is needed. The owner should look at the route on a device in Red Mode and with a screen reader.

---
*Phase: 17-iss-tracking-in-objects*
*Completed: 2026-12-21*

## Self-Check: PASSED

`iss_tracking_section.dart` and `iss_tracking_route_cases.dart` exist; commits `fcc6e06`, `5bee3cc`, `33c4d7b` and `6a54b23` are ancestors of HEAD (checked below).
