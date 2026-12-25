---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "11"
subsystem: catalogue-visibility
tags: [visibility, tiers, observing-windows, sky-samples, parity-vectors, python-dart-ts]
requires:
  - phase: 18-16
    provides: "keyed hourly sky samples and qualified trajectories (each with its own step)"
  - phase: 18-10
    provides: "detail page whose naked-eye verdict cell is still the pending stub"
provides:
  - "CatalogueVisibilityClassification.classify / .at and scoreCatalogueVisibility: one pure, reusable scorer"
  - "CatalogueVisibility (status, cause, tier, strong and usable durations and windows, chosen window, cloudIncluded, twilightEstimate, endedAt, clock)"
  - "CatalogueVisibilityTier, CatalogueVisibilityWindow, CatalogueVisibilityCause, CatalogueVisibilityStatus and the typed input (geometry with its step, magnitude with its kind, sky hours)"
  - "docs/data/object-visibility-vectors.json: 69 cases, 91 reference instants, shared by Python, Dart and the web port"
affects: [18-12, 18-13, 18-15]

actuals:
  tokens: 92800
  tasks: 1
  commits: 2
plan_head_before: 1addc07b05666e77e5dc157527639e3fc22d9398
plan_head_after: 4bdeeea0dc9d04f2b03540ff330fbaf045e91b0a

tech-stack:
  added: []
  patterns:
    - "Classify the night once, independent of display time, then project the classified intervals at any reference instant"
    - "Integer-millisecond intervals with floor(x + 0.5) crossings so three languages agree exactly"
    - "Vectors written by the Python reference with hand-written intent per case, so the expected value is predicted before it is computed"

key-files:
  created:
    - lib/features/catalog/domain/services/catalogue_visibility.dart
    - test/features/catalog/domain/services/catalogue_visibility_test.dart
    - scripts/astr_object_visibility.py
    - docs/data/object-visibility-vectors.json
    - website/src/lib/astr-object-visibility.ts
    - website/scripts/check-object-visibility.mjs
    - website/content/source/docs/data/object-visibility-vectors.json
    - website/content/source/scripts/astr_object_visibility.py
    - website/content/source/lib/features/catalog/domain/services/catalogue_visibility.dart
  modified:
    - website/content/planets-sky.mdx
    - website/content/source/manifest.json

key-decisions:
  - "Weakest-evidence classification: usable needs a dark hour, limiting-magnitude margin >= 0, altitude strictly above 10 and cloud <= 0.70; strong needs margin >= 1.0, altitude strictly above 30 and cloud <= 0.50. Cloud limits are AstrSkyModel.cloudUsableMax and cloudStarryMax"
  - "Bright-planet nautical-twilight estimate is usable-only: planet, magnitude <= 0, Sun <= -12 at mid-hour, altitude >= 10 (inclusive), cloud <= 0.70. It carries a twilightEstimate flag and no limiting magnitude"
  - "Weather is judged on the clear-sky baseline's usable hours: if any such hour has no forecast cloud the answer is the clear-sky layer labelled cloudIncluded=false; a gap in an hour the clear sky already rules out does not matter"
  - "Precedence of reasons: rated, then Too cloudy (a remaining clear interval ruled out by cloud), then ended (a past forecast-usable window), then Not visible"
  - "Extended sources (deep-sky, comet) and any magnitude kind other than visualApparent give incompatibleBrightness: no naked-eye verdict from H, M1 or integrated brightness. The Sun and satellites are unsupportedFamily"
  - "Unavailable causes are named in the order family, position or orbit, brightness, zone, sky coverage, night; no dark hour and no twilight estimate is noAstronomicalNight, not Not visible"
  - "The scorer reads each trajectory's own step; a gap longer than the step is calculationFailed and is never bridged. The magnitude is one number per night"
  - "Local label: until (floored to the minute) while the window is under way, from (ceiled) before it; the offset is read at the labelled instant, with a day offset from the reference's local day"

requirements-completed: [CAT-08]

coverage:
  - id: D1
    description: "Pure scorer classifying usable and strong intervals from typed altitude samples (own step), one compatible visual magnitude and the keyed hourly sky, with the Astr cloud limits, projected at a reference instant"
    requirement: CAT-08
    verification:
      - kind: unit
        ref: "test/features/catalog/domain/services/catalogue_visibility_test.dart (93 cases)"
        status: pass
      - kind: unit
        ref: "python3 scripts/astr_object_visibility.py --check"
        status: pass
      - kind: unit
        ref: "node website/scripts/check-object-visibility.mjs"
        status: pass
    human_judgment: false
  - id: D2
    description: "Strict five-tier ladder, chosen window separate from the rating, and Not visible, Too cloudy, ended and typed unavailable causes kept distinct, with a labelled clear-sky estimate for incomplete weather"
    requirement: CAT-08
    verification:
      - kind: unit
        ref: "test/features/catalog/domain/services/catalogue_visibility_test.dart#reasons stay distinct"
        status: pass
      - kind: unit
        ref: "node website/scripts/check-object-visibility.mjs (190 hand-written intent expectations)"
        status: pass
    human_judgment: false
  - id: D3
    description: "Whether the adopted thresholds, the bright-planet twilight estimate, the conservative treatment of extended sources and the one-magnitude-per-night model are the right product behaviour and match a real sky"
    verification: []
    human_judgment: true
    rationale: "Every number is a proposal adapted from a public reference app. Nothing was compared with an observation, a sky-quality meter, a provider answer or a device; the results are fixture behaviour and three-way calculation parity only."

duration: "not clock-measured at start"
completed: 2026-12-25
status: complete
---

# Phase 18 Plan 11: Observing windows and five visibility tiers Summary

**A pure scorer that turns an object's altitude samples, one compatible visual magnitude and the night's hourly sky into usable and strong intervals, a strict Excellent-to-Very-poor rating, a separately chosen from/until window and four distinct reasons for having none, held to 69 shared cases by Python, Dart and a web port.**

## Performance

- **Tasks:** 1
- **Commits:** 2 (app, then website), plus the plan-metadata commit that follows this file
- **Files:** 4 app files, 7 website files (3 of them source mirrors)

## Accomplishments

- `CatalogueVisibilityClassification.classify` classifies a night once, independently of the display time. Strong and usable intervals are found per hour of sky and per span between altitude samples; a crossing of the 10 or 30 degree limit is a straight-line interpolation rounded to the millisecond. Disjoint intervals are kept, merged only when they touch, and clipped to the night. `.at(reference)` then projects them: the evaluated interval is what is left of the night from the reference (the whole night for an earlier reference), the five tiers are strictly "more than", and the window is chosen strong first, then one under way, then the longest, then the earliest.
- Both layers are computed on the same hours. The clear-sky baseline needs no weather. With a forecast cloud on every hour the baseline calls usable, the forecast answers; with a gap on any of them the answer is the clear-sky estimate and `cloudIncluded` is false. Not visible, Too cloudy, ended and unavailable are separate statuses with the precedence recorded above.
- Evidence is typed. Position, orbit, brightness, Zone, sky coverage and night each have a cause; H, M1, an integrated or other-band magnitude and any deep-sky or comet family never reach the limiting magnitude; the Sun and satellites are not scored; the polar and no-dark-hour case is `noAstronomicalNight`.
- A trajectory's own `step` is read (15 minutes for an engine curve, 5 for a small body); a gap longer than it, a short trajectory, a non-finite altitude or a sky that does not cover the night is refused, never bridged or extended.
- The local label (from rounds up, until rounds down) reads the observer's offset at the labelled instant, so a clock change is honoured, and reports the day offset from the reference's local day.
- Python reference (`scripts/astr_object_visibility.py --write/--check`) writes 69 cases and 91 reference instants; hand-written intent per case is asserted against the computation before anything is written. Dart tests and the web port reproduce every interval, rating, window, reason and clock label exactly.
- The science page gains an "Object visibility" section: limits table, symbol key, bright-planet estimate, two layers, strict ladder with worked numbers the check verifies, the window rule, the four reasons, evidence limits by family, and an open-items line. The real Dart and Python are excerpted in Implementation.

## Task Commits

1. **Task 1 (app):** `406df7d4` (feat) - scorer, Dart tests, Python reference, vectors
2. **Task 1 (website):** `4bdeeea0` (docs) - science page, web port and check, source manifest and mirrors

**Plan metadata:** the SUMMARY and STATE commits follow this file.

## Verification Results (actual)

- `flutter test --no-pub test/features/catalog/domain/services/catalogue_visibility_test.dart` - 93 passed (69 vector cases, 2 coverage and policy checks, 22 hand-written).
- `python3 scripts/astr_object_visibility.py --check` - ok, 69 cases, intent held, vectors identical.
- `node website/scripts/check-object-visibility.mjs` - 7 ok lines: parity for 91 reference instants, five deliberate breakages refused, 190 intent expectations, coverage of 5 statuses, 5 tiers and 9 causes, 8 page numbers, no payload or address, no network from the port.
- `node website/scripts/sync-source.mjs` and `--check` - 149 copies match.
- Website, in this order, after the last website change: `npx tsc --noEmit` rc 0; `npm run lint` rc 0; `npm run build` rc 0; `npm run build:turbo` rc 0; `npm run check` rc 0; `npm run check -- --http prod` rc 0 (pages 200, Chrome console clean, server log clean).
- Visual: the new section was viewed in headless Chrome screenshots at 1440 and 520 px wide (tables, math, symbol key and prose render; tables stack at narrow width). Screenshots are in the session scratchpad only and are not committed.
- Distinguish: fixture behaviour and calculation parity are tested. Physical accuracy, a real provider answer, a real sky and a device run are **not** covered.

## Deviations from Plan

**1. [Rule 3 - Environmental] `flutter analyze lib/features/catalog/domain/` exits 1.** It reports 6 info-level findings in files this plan did not touch (`entities/celestial_object.dart`, `graph_point.dart`, `time_range.dart`: avoid_equals_and_hash_code_on_mutable_classes). `flutter analyze` of `catalogue_visibility.dart` and its test reports "No issues found!". Because the plan's verify is an `&&` chain, its first command does not exit 0 in this repository for that reason; every later command in the chain was run separately and passed. I did not fix the pre-existing infos (scope boundary).

**2. [Rule 3 - Blocking] Source manifest additions.** The new page excerpts name `catalogue_visibility.dart`, `astr_object_visibility.py` and the vectors; the plan's `files_modified` lists the Python and vector mirrors but not the Dart mirror. All three were added to `website/content/source/manifest.json` and synced (commit `4bdeeea0`).

**3. [Rule 2 - Missing critical] Typed input for the sky and trajectory instead of a data-layer import.** The plan says the scorer receives values and has no dependency on the data-layer producer. `CatalogueVisibilityGeometry`, `CatalogueGeometrySample` and `CatalogueSkyHour` are the scorer's own value types; 18-12 maps `CatalogueTrajectory` and `SkySample` onto them. A test asserts the scorer imports nothing from a data layer, provider or clock.

**4. [Rule 2 - Missing critical] Worked-example page numbers are checked, not an app component.** The plan asks for an executable science example. No React component was added (none is in the plan's file list); the example is the checked vectors, the web port that replays them and the page numbers `check-object-visibility.mjs` verifies. `check-docs.mjs` does not call the new check (not in the file list); 18-13 runs it by name.

**Total deviations:** 4 (2 blocking/environmental, 2 missing-critical). **Impact:** no gate weakened; no scope change beyond mirrors.

## Issues Encountered

- `dart format` reflowed `if (x) return;` onto two lines, which trips `curly_braces_in_flow_control_structures`; braces were added.
- An early case intent (reference at 03:59 expected Excellent) was wrong by my own arithmetic (one minute left is Very poor); the intent assertion caught it and the case was corrected before the vectors were written.

## Known Stubs

None in this plan's code. The detail page's naked-eye verdict cell is still the 18-10 stub (`--:--` with `No naked-eye verdict yet`); wiring it, and the rows, is 18-12. Nothing reads the scorer yet.

## Threat Flags

None. T-18-11 is mitigated: the scorer accepts only typed current-input evidence, computes the clear-sky baseline separately from the forecast layer, and names incomplete or incompatible inputs (stale orbit, unknown or incompatible brightness, missing Zone or sky, missing weather) rather than scoring them. T-18-SC: no dependency was added.

## Open items (for the owner or later plans)

1. **18-12 assembly.** It must map `CatalogueTrajectory.samples` and `.step` and `SkySample` onto the scorer's input types, supply the visual magnitude with its kind, and the observer's UTC offset function. The detail-page stub is its to wire.
2. **Deep-sky and comet verdicts are withheld by design.** Any deep-sky or comet family reads `incompatibleBrightness` whatever label the magnitude carries, because an integrated or total magnitude of an extended source does not justify a naked-eye claim. Whether bright Messier-type objects should get a guarded verdict is a product decision, not made here.
3. **Comet and asteroid SPK ID** remains the open owner decision from 18-16; nothing was invented, so those rows still cannot reach a trajectory.
4. **Constants are proposals.** The 10 and 30 degree limits, the 0 and 1.0 magnitude margins, the twilight estimate and the one-magnitude-per-night model are adapted from a public reference app and not compared with any observation or device.
5. **Engine curves are 15 minutes**, not the five minutes the plan text assumes; the scorer reads the step, so no change is needed unless five-minute engine samples are wanted (an interface change outside this plan).
6. **Screenshots** exist only as scratchpad captures of the science page; no app screen changed, so no app screenshot applies.

## Next Phase Readiness

18-12 can assemble rows and detail from `CatalogueVisibilityClassification.classify` plus `.at`; the typed result is the one both read. No blocker.

## Self-Check: PASSED

- Files exist: `catalogue_visibility.dart`, its test, `astr_object_visibility.py`, `object-visibility-vectors.json`, `astr-object-visibility.ts`, `check-object-visibility.mjs` and the three mirrors.
- Commits `406df7d4` and `4bdeeea0` are ancestors of HEAD; `git rev-list --count 1addc07b..HEAD` was 2 before this file.
- Working tree: only the owner's `docs/next-steps.md` and `.planning/phases/19-*` remain uncommitted, as at the start.
