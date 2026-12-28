---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "14"
subsystem: event-visibility
tags: [dart, riverpod, events, visibility, scorer-reuse, docs]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: night-keyed night and sky-sample families (19-10), the event model and frame ownership (19-04)
provides:
  - "EventVisibility with seven distinct outcomes (informational, rated, notVisible, tooCloudy, ended, unavailable, noNight) mapped one to one from the Phase 18 scorer"
  - "EventVisibilityRule, kEventVisibilityRules and eventVisibilityRuleFor(EventType); CompositeObjectEventRule, InformationalEventRule, UnmodelledEventRule"
  - "compositeGeometry, faintestMagnitude, clipToAllowedWindow, skyHoursOverlapping, evaluateEventVisibility, eventReferenceFor"
  - "eventVisibilityFamily, eventVisibilityStateFamily, eventVisibilityInputKeyFamily, eventReferenceFamily, EventVisibilityGate (four in flight), eventCloudHoursFor"
  - "catalogueSkyHoursOf: the SkySampleSet to CatalogueSkyHour projection, now public"
  - "docs/celestial-events.md, Visibility evaluation section"
affects: [19-15, 19-17, 19-20, 19-21, 19-22, Home events of today, Forecast upcoming events, eclipse and meteor rules]

commits: 3
plan_head_before: daa3b2353ecb96b2ba6009da140f3e99418321fc
plan_head_after: 34dfc11109dc7911f176841b6bd0c42d9c8018b8

actuals:
  tokens: 26600   # chars/4 over the realized diff, excluding the generated website source mirror
  tasks: 2
  commits: 3

key-files:
  created:
    - lib/features/events/domain/entities/event_visibility.dart
    - lib/features/events/domain/logic/event_visibility_rules.dart
    - lib/features/events/presentation/providers/event_visibility_provider.dart
    - test/features/events/domain/event_visibility_rules_test.dart
    - test/features/events/presentation/event_visibility_provider_test.dart
    - docs/celestial-events.md
  modified:
    - lib/features/events/index.dart
    - lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart
    - .gitignore
    - website/content/source/lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart

key-decisions:
  - "The clip is applied outside the scorer: classify is handed the intersected interval as its night, a geometry sampled over exactly it and the sky hours that overlap it. The three-implementation scorer contract is untouched (catalogue_visibility_test.dart passes unchanged)."
  - "A settled evaluation does not depend on the reference instant. The gate caches the science once; EventVisibility.at(reference) re-projects it, so a clock tick moves the words and asks for nothing."
  - "The family is the Moon when every target is the Moon, a star (no bright-planet twilight estimate) when any target is a fixed direction, a planet otherwise; an event that looks at the Sun or at nothing is not scored."
  - "A type with no registered rule (eclipse, meteor shower) is UnmodelledEventRule (unavailable, unsupportedFamily), never rated with a star rule, until its own plan adds an entry to kEventVisibilityRules."

requirements-completed: []  # UX-01 and UX-02 stay open: this plan supplies the rating layer only; Home's Events of today and Forecast's Upcoming events that consume it are accepted by later plans

completed: 2026-12-28
---

# Phase 19 Plan 14: Event visibility evaluation Summary

**An event is rated on its common opportunity (allowed window, night and every target's window intersected) through the unchanged Phase 18 scorer, with seven distinct outcomes, a keyed bounded provider, and the rules written down.**

## What was built

- **Task 1 (tracer), 23c1a7ca.** `EventVisibility` and `EventVisibilityStatus`; the rule layer. `compositeGeometry` takes the pointwise minimum altitude on the instants every target shares and returns null (a failed calculation) when fewer than two instants are shared or a gap exceeds the coarsest step, so a gap is never bridged and a target is never padded. `faintestMagnitude` takes the dimmest target and lets an unknown or non-visual brightness win so the scorer names it. `clipToAllowedWindow` intersects the allowed window with the night. `CompositeObjectEventRule` returns noNight, notVisible (empty clip) or builds `CatalogueVisibilityInput` for the clip and calls `classify`; `EventVisibility.projected` maps the scorer's statuses one to one. `eventReferenceFor` states the reference rule. 25 pure tests.
- **Task 2, 50a8c717 (app) and 34dfc111 (website mirror).** `eventVisibilityFamily` (key: place, zone, effective height and source, frame, model `event-visibility-1`, event id as identity), `eventVisibilityStateFamily` (`settledForKey`, then projected at the current reference), `EventVisibilityGate` (four at once, one shared in-flight evaluation per key, least-recently-used cache, a failed calculation never remembered), `eventCloudHoursFor` (hour by hour with `WeatherGuidanceEligibility`, an uncovered hour stays null). `catalogueSkyHoursOf` is the projection the Objects assembler already did inline, now public and used by both. `docs/celestial-events.md` records the intersection rule, composite geometry, the clip and why, the reference rule, the secondary-frame rule, the outcomes, the weather limits and the registry. 19 provider tests.

## Tracer gate

Task 1 was `type="tracer"`; the mode is interactive with `human_verify_mode` end-of-phase and an automated-only verify, so the verify was re-run before expanding: `flutter analyze lib/features/events` clean, `event_visibility_rules_test.dart` plus `catalogue_visibility_test.dart` 118 cases passed. Task 2 followed.

## Verification (real results)

- `flutter analyze lib/features/events lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart test/features/events`: no issues.
- `flutter test --no-pub test/features/events test/features/catalog/presentation/providers/catalogue_visibility_provider_test.dart test/features/catalog/domain/services/catalogue_visibility_test.dart`: 223 passed, 0 failed (Objects visibility provider and scorer suites unchanged).
- Whole repository `flutter test --no-pub`: 4114 passed, 30 skipped (the pre-existing FFI skips), 0 failed (4070 before this plan).
- Mutation check: raising the gate bound from four to nine made "at most four evaluations run at once" fail (expected 4, actual 8), so the bound is real.
- Acceptance greps: `rg "scripts/astr_object_visibility|astr-object-visibility" lib/features/events` returns nothing; no scorer file was edited; no threshold or word list is copied into `lib/features/events`.
- Website: `sync-source.mjs` (150 copies) then `--check` ok, `npm run check` ok.
- Not run: no simulator capture (no screen changed; the plan states none is required). No production service was called. The provider tests run over the real shared sky with a scripted ephemeris, weather and clock; nothing here was compared with an observation.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] docs/celestial-events.md did not exist and `docs/*` is gitignored**
- **Found during:** Task 2 (the plan lists the file as modified; plan 19-07, which creates it, is paused at an owner checkpoint).
- **Issue:** the file could not be added to and `git status` hid it.
- **Fix:** created it with a short purpose line and the Visibility evaluation section, and whitelisted it in `.gitignore` (`!docs/celestial-events.md`, beside the other tracked docs) instead of force-adding. Plan 19-07 must extend this file, not recreate it.
- **Commit:** 50a8c717

**2. [Rule 1 - plan wording] The request carries the event, not only its id**
- **Issue:** the plan keys the family by "a record of frame date and event id", but no events provider exists yet to look an event up by id, so an id alone cannot be evaluated.
- **Fix:** `EventVisibilityRequest = ({DateTime frameDate, CelestialEvent event})`. The cache and the `CurrentInput` key still carry the event id as identity, and the event's value is part of the gate key, so a recomputed event with the same id is a new evaluation.

**3. [Rule 3] `catalogueSkyHoursOf` did not exist**
- **Issue:** the plan says to make the projection public "only if it is private"; it was inline in `assembleCatalogueVisibility`, not a function.
- **Fix:** extracted it as a public function with no change of behaviour; the assembler calls it. The Objects provider tests pass unchanged. The website source mirror was refreshed in its own commit.

### Plan wording adjusted (not bugs)

- `nightKeyFor` takes `(site, frameDate, {model})` (19-10), not the plan's `(observer, site, frameDate, ...)`.
- The magnitude chain is `qualifiedAstroEngineProvider.getPositionForSite(...).magnitude` at the middle of the clip; a fixed direction or an engine failure gives an unknown brightness, which the scorer reports as `unknownBrightness`.
- The entity imports `CatalogueVisibilityScience` from the catalogue presentation file, as the plan's key link states; it is the type Objects words are built from. If a later plan wants the domain free of presentation imports, that type is the one to move.

## Notes for later plans

- The secondary-frame rule (a non-occurrence frame lists the event only when its clipped opportunity is rated or Too cloudy; a Not visible secondary is dropped) is written in `docs/celestial-events.md` but not coded here: this plan supplies the status per frame, and the lists apply the rule with `eventsOwnedBy(includeOverlap: true)`.
- `cloudHours` and `localWindow` are carried in `EventVisibilityInput` for the eclipse rule; the composite object rule reads neither.
- 19-17 and later: the multi-target disjoint-window tests live in `event_visibility_rules_test.dart`; the UI-consideration `verification: backstop` item (disjoint windows) is covered by "targets up at different times have no common window and read Not visible".

## Known Stubs

None. `UnmodelledEventRule` is a deliberate typed refusal for the eclipse and meteor types until their plans add rules; it is not a placeholder that reaches a screen.

## Threat Flags

None. T-19-20 is mitigated as planned: results carry the place-and-night key plus the event id and are read through `settledForKey`; a superseded build is checked before and after its awaits; tests cover a place change, a date change and a late reply; weather absence is never mapped to Too cloudy. T-19-SC: nothing was installed.

## Deferred Issues

None from this plan.

## Self-Check: PASSED

- Files present: the three lib files, both test files, `docs/celestial-events.md`, `.gitignore` whitelist.
- Commits present on main: 23c1a7ca, 50a8c717, 34dfc111.
