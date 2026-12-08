---
phase: 11-astronomy-contract-completion
plan: "14"
subsystem: astronomy
tags: [jpl, de442s, observing-night, trajectories, kernel-retry, typed-outcomes, website-docs]

requires:
  - phase: 11-03
    provides: typed dailyEvents, qualified horizon search, recoverable kernel memo and its first retry test
  - phase: 11-08
    provides: shared AstronomyObserverSite, effective-height policy and position/phase qualification
provides:
  - observingNightAtSite / observingNightForSite on the complete local-noon frame (Task 1)
  - fixedDailyEvents for stored J2000 directions at -34 arcmin (Task 1)
  - altitudeTrajectory / fixedTrajectory returning AstronomyTrajectory as whole-interval claims (Task 2)
  - identity-guarded kernel memo, shared concurrent loads, a non-recoverable failure stays memoised (Task 2)
  - coordinate-only night and curve calls as compatibility projections of the typed operations
affects: [11-verify, home-facts, sky-verdict, tonight-highlights, visibility-graph, object-events, phase-19-forecast]

actuals:
  tokens: 27083      # chars/4 over git diff 423fca0..c811b6c (108,332 chars)
  tasks: 2
  commits: 5         # MEASURED: git rev-list --count 423fca0..HEAD
plan_head_before: 423fca01f9acffdf822d50decb7b24a77ec66b9a
plan_head_after: c811b6c715792b8ff3f3958ab9f575263839fc9a

tech-stack:
  added: []
  patterns:
    - "Whole-interval claims (nights, curves) go through _withQualifiedWindow: endpoint time limits, target kernel chain, then compute; unsupported inputs return before any load or sample"
    - "Coordinate-only IObservingEphemeris methods are projections of the typed operations via _coordinateSite and _legacyValue/_legacyCurve, throwing when the typed outcome is not computed"
    - "Kernel memo: one attempt shared by concurrent callers; only a recoverable failure of that same attempt is cleared"

key-files:
  created: []
  modified:
    - lib/features/astronomy/data/jpl_observing_ephemeris.dart
    - lib/features/astronomy/domain/services/i_observing_ephemeris.dart
    - lib/features/astronomy/domain/entities/astronomy_outcome.dart
    - lib/features/astronomy/domain/logic/observing_night_logic.dart
    - test/features/astronomy/data/jpl_observing_ephemeris_test.dart
    - test/features/astronomy/domain/logic/observing_night_logic_test.dart
    - docs/runtime-contracts.md
    - docs/astronomy-replacement.md
    - website/content/planets-sky.mdx
    - website/content/source/lib/features/astronomy/data/jpl_observing_ephemeris.dart
    - website/content/source/lib/features/astronomy/domain/logic/observing_night_logic.dart

key-decisions:
  - "A trajectory is a whole-interval claim: 15-minute samples from start plus an exact end sample; any unsupported endpoint or target segment is AstronomyDateUnsupported before sampling, and one thrown or non-finite sample is a non-recoverable calculation failure. Never shortened or partly filled."
  - "Daily rise/set markers stay separate from curves: a curve crossing a limit cannot remove crossings dailyEvents certified on the supported part of the day."
  - "The object graph's moon value (altitude x illumination) stays a compatibility projection off the typed contract; it additionally requires the Sun emission chain over the interval."
  - "Kernel memo clears only a recoverable failure of the same attempt; a FormatException/UnsupportedError kernel failure stays memoised so a malformed asset is not re-read per request (T-11-07)."
  - "Legacy curve projections keep the old 15-minute grid and drop an off-grid final sample, so existing callers see unchanged point sets."

patterns-established:
  - "Website excerpts: a Dart symbol must be matchable by the site's declaration pattern (no record-literal return type; declaration before any call site at <=2 indent)"

requirements-completed: [AST-01, AST-02]

coverage:
  - id: D1
    description: "Typed observing night qualifies the full local-noon frame, holds a separately eligible preceding night until sunrise, and never fabricates NoNight or a night from a clipped or unresolved frame (Task 1)"
    requirement: AST-01
    verification:
      - kind: unit
        ref: "test/features/astronomy/data/jpl_observing_ephemeris_test.dart#typed selection holds the preceding night until sunrise over a disjoint cutoff"
        status: pass
      - kind: unit
        ref: "test/features/astronomy/data/jpl_observing_ephemeris_test.dart#a partially failed polar-day calculation cannot certify NoNight"
        status: pass
      - kind: unit
        ref: "test/features/astronomy/data/jpl_observing_ephemeris_test.dart#the typed provider matches the independent 25-hour noon frame at a verified site"
        status: pass
      - kind: unit
        ref: "test/features/astronomy/domain/logic/observing_night_logic_test.dart"
        status: pass
    human_judgment: false
  - id: D2
    description: "fixedDailyEvents for stored J2000 directions at -34 arcmin with typed invalid input (Task 1)"
    requirement: AST-02
    verification:
      - kind: unit
        ref: "test/features/astronomy/data/jpl_observing_ephemeris_test.dart#stored fixed directions match independent standard-altitude rise and set"
        status: pass
    human_judgment: false
  - id: D3
    description: "Qualified altitudeTrajectory/fixedTrajectory: exact site, interval and end sample; covered vs unsupported intervals (time scale, Earth rotation, target kernel endpoint); typed cause on failed or non-finite samples; siblings and polar NoNight retained (Task 2)"
    requirement: AST-01
    verification:
      - kind: unit
        ref: "test/features/astronomy/data/jpl_observing_ephemeris_test.dart#qualified trajectories sample the exact site and interval, including an off-grid end"
        status: pass
      - kind: unit
        ref: "test/features/astronomy/data/jpl_observing_ephemeris_test.dart#a curve needs its whole interval supported, while disjoint daily markers stay"
        status: pass
      - kind: unit
        ref: "test/features/astronomy/data/jpl_observing_ephemeris_test.dart#a target kernel endpoint inside the curve is unsupported for that target only"
        status: pass
      - kind: unit
        ref: "test/features/astronomy/data/jpl_observing_ephemeris_test.dart#one failed or non-finite sample fails the whole curve with its cause; a sibling body still computes"
        status: pass
      - kind: unit
        ref: "test/features/astronomy/data/jpl_observing_ephemeris_test.dart#a supported polar no-night stays computed beside an unsupported curve"
        status: pass
    human_judgment: false
  - id: D4
    description: "Recoverable kernel retry: one recoverable failure then one genuine same-key successful load, concurrent callers share each load, unsupported date/height never load or retry, malformed kernel not re-read (Task 2)"
    requirement: AST-02
    verification:
      - kind: unit
        ref: "test/features/astronomy/data/jpl_observing_ephemeris_test.dart#a recoverable load failure is forgotten for one same-key Retry; concurrent calls share each load"
        status: pass
      - kind: unit
        ref: "test/features/astronomy/data/jpl_observing_ephemeris_test.dart#a malformed kernel is not re-read and never offers Retry"
        status: pass
      - kind: unit
        ref: "test/features/astronomy/data/jpl_observing_ephemeris_test.dart#input limits are typed before loading and a transient loader failure can be retried"
        status: pass
    human_judgment: false
  - id: D5
    description: "runtime-contracts, astronomy-replacement and Planets Sky describe the typed night, fixed-direction, curve and retry contracts; source excerpts resolve to the declarations"
    verification:
      - kind: other
        ref: "node website/scripts/sync-source.mjs --check (91 copies match); cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod"
        status: pass
    human_judgment: true
    rationale: "Prose accuracy and the rendered page were reviewed by the executor in desktop (1440) and narrow (520) screenshots; the owner has not reviewed the wording"

duration: "Task 1: prior session (committed 2026-12-03T04:54Z); continuation 15 min"
completed: 2026-12-03
status: complete
---

# Phase 11 Plan 14: Qualified Observing Nights and Trajectories Summary

**Whole-night and altitude-curve operations on the JPL adapter are typed whole-interval claims: complete local-noon frames for nights, exact-endpoint 15-minute curves for bodies and stored directions, and a kernel memo that retries only a recoverable failure while concurrent callers share one load.**

## Performance

- **Duration:** Task 1 ran in an earlier, interrupted session (commits at 2026-12-03T04:54Z). This continuation took 15 min.
- **Continuation started:** 2026-12-03T05:26:26Z
- **Completed:** 2026-12-03T05:41:35Z
- **Tasks:** 2 of 2
- **Files modified:** 11

## Accomplishments

- **Task 1 (de28b71, df0332f):** `observingNightAtSite` / `observingNightForSite` qualify the complete observer-local noon frame on the shared site, keep a separately eligible preceding night until sunrise across a disjoint cutoff, and return a typed unsupported date or calculation failure in place of a fabricated `NoNight` or night. `fixedDailyEvents` certifies stored J2000 directions at −34′ against the CSPICE-backed Quito fixture. Tests cover DST, polar topology, a missing height and invalid input.
- **Task 2 (01884b7):** `altitudeTrajectory` and `fixedTrajectory` return `AstronomyTrajectory`: 15-minute samples plus a sample exactly at the end, on the qualified site and height, with provenance. An interval crossing the UTC–TAI limit, the Earth-rotation limit or a target kernel segment is unsupported before anything is sampled. One thrown or non-finite sample fails the curve with its cause. Sibling bodies, disjoint daily markers and a computed polar `NoNight` are unaffected.
- **Kernel retry (01884b7):** the memo is identity-guarded and clears only a recoverable failure of the same attempt. Concurrent callers share each load. The new test proves one recoverable failure, then one genuine same-key load shared by three concurrent requests (two loads in total). Unsupported date and height never load. A malformed kernel is loaded once and reported as non-recoverable.
- The coordinate-only `calculate*Trajectory`, `getObservingNight` and `observingNightFor` are now projections of the typed operations. The curves keep their old 15-minute grid.

## Task Commits

1. **Task 1: Trace a qualified full-night request through the actual observing adapter**, from the earlier session
   - `de28b71` feat(11-14): qualify complete JPL nights and fixed-direction events
   - `df0332f` docs(11-14): document qualified observing nights and fixed directions
2. **Task 2: Extend qualified trajectory and retry paths on the same observing service**
   - `01884b7` feat(11-14): qualify whole-interval trajectories and recoverable kernel retry
   - `f0ed98f` fix(11-14): let the night excerpts resolve to their declarations (deviation 2, fixes Task 1's website excerpt)
   - `c811b6c` docs(11-14): document whole-interval curves and kernel retry

**Plan metadata:** not committed (`commit_docs: false`; `.planning/` stays unstaged by owner rule)

## Files Created/Modified

- `lib/features/astronomy/data/jpl_observing_ephemeris.dart`: qualified nights and fixed events (T1); typed curves, legacy curve projections and identity-guarded kernel memo (T2); legacy night projections moved after the typed methods (fix)
- `lib/features/astronomy/domain/services/i_observing_ephemeris.dart`: `fixedDailyEvents` and the night methods (T1); `altitudeTrajectory` and `fixedTrajectory` (T2)
- `lib/features/astronomy/domain/entities/astronomy_outcome.dart`: `AstronomyTrajectory` and `AstronomyAltitudeSample` (T2)
- `lib/features/astronomy/domain/logic/observing_night_logic.dart`: `observingNightDates` / `observingNightFromCrossings` (T1); `ObservingNightDates` typedef (fix)
- `test/features/astronomy/data/jpl_observing_ephemeris_test.dart`: night and fixed-direction tests (T1); 7 curve and retry tests plus a `_ShortenedKernel` fake (T2)
- `test/features/astronomy/domain/logic/observing_night_logic_test.dart`: pre-dawn frame test (T1)
- `docs/runtime-contracts.md`: "Phase 11 observing night and fixed directions" (T1), "Phase 11 trajectories and kernel retry" (T2)
- `docs/astronomy-replacement.md`: "Qualified observing-night boundary" (T1), "Qualified trajectory boundary" (T2)
- `website/content/planets-sky.mdx` and the two `content/source` mirrors: night and fixed-direction prose (T1); "Altitude curves" subsection, Time and place, What is still open, and excerpts for `_ready`, `altitudeTrajectory` and `fixedTrajectory` (T2)

## Decisions Made

See `key-decisions` above. In short:
- Curves are all-or-nothing claims over the whole requested interval. Daily rise and set markers may still be partial.
- The object graph's moon value stays a compatibility projection, kept off the typed contract.
- A non-recoverable kernel failure stays memoised, which mitigates T-11-07.

## Deviations from Plan

### Execution interruption and continuation

The first executor completed and committed Task 1 (`de28b71`, `df0332f`), then its session ended before Task 2 and before this SUMMARY. The user chose to resume at Task 2. Task 1's Flutter verify was rerun before any change and passed (31 tests). Task 1's commits were not redone, reverted or amended. It is not known whether the earlier session ran Task 1's tracer website gate, but deviation 2 shows that gate could not have passed.

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Typed curves needed a domain value type**
- **Found during:** Task 2
- **Issue:** The plan's file list had no type for a qualified curve. `GraphPoint` belongs to the catalogue feature.
- **Fix:** Added `AstronomyTrajectory` and the `AstronomyAltitudeSample` record to `astronomy_outcome.dart`, and the two methods to `IQualifiedObservingEphemeris`. No existing fake implements that interface.
- **Files modified:** `astronomy_outcome.dart`, `i_observing_ephemeris.dart`
- **Committed in:** `01884b7`

**2. [Rule 1 - Bug, from Task 1] Planets Sky excerpts broke the website build and quoted call sites**
- **Found during:** Task 2 website verification
- **Issue:** `df0332f` set the Night window excerpt to `observingNightDates`. Its record-literal return type `({DateTime today, DateTime? preceding})` does not match the site's Dart declaration pattern, so `/planets-sky` failed to prerender in both the webpack and Turbopack builds (`Symbol "observingNightDates" not found`). Separately, `observingNightAtSite` and `observingNightForSite` resolved to the earlier `_legacyValue(await observingNightAtSite(...` call lines, not to their declarations. The build does not catch that, but the page showed the wrong code.
- **Fix:** A new commit, not an amendment. It names the record `ObservingNightDates` (a typedef, no behaviour change) and moves the two coordinate-only night projections below the typed methods. The site extractor and check script were not touched.
- **Files modified:** `observing_night_logic.dart`, `jpl_observing_ephemeris.dart` (plus their synced mirrors in `c811b6c`)
- **Verification:** Every excerpt symbol now resolves to its declaration (checked with the extractor's regex and in the rendered HTML). All six website gates pass.
- **Committed in:** `f0ed98f`

**3. [Rule 2 - Missing critical, T-11-07] A malformed kernel was re-read on every request**
- **Found during:** Task 2
- **Issue:** The 11-03 memo dropped every failed attempt. A `FormatException` or `UnsupportedError` kernel (already reported as non-recoverable) therefore re-read the 32 MB asset on each call. The reset was also not tied to the attempt that failed.
- **Fix:** An identity-guarded memo that clears only a recoverable failure of the same attempt.
- **Verification:** Test "a malformed kernel is not re-read and never offers Retry" (loads once across two requests).
- **Committed in:** `01884b7`

---

**Total deviations:** 3 auto-fixed (1 blocking, 1 bug in Task 1's committed docs, 1 missing critical), plus the recorded interruption.
**Impact on plan:** All three were needed for Task 2's verify gates and the threat-register mitigation. There was no scope creep. Legacy curve outputs are unchanged on the 15-minute grid.

## Verification Evidence

| Check | Result |
| --- | --- |
| Baseline before changes: night logic + JPL adapter tests | 31 passed |
| Task 2 verify: `flutter test --no-pub` on both files | 38 passed |
| `flutter test --no-pub test/features/astronomy/` | 50 passed |
| Full Flutter suite (rerun on final HEAD) | 1,546 passed, 12 skipped, 0 failed |
| `flutter analyze` on `lib/features/astronomy/{data,domain}` and the test file | No issues (4 pre-existing findings in `presentation/providers/astronomy_provider.dart`, not touched) |
| `node website/scripts/sync-source.mjs` and `--check` | 91 copies match |
| `npx tsc --noEmit`, `npm run lint` | pass |
| `npm run build`, `npm run build:turbo` | Failed first on Task 1's excerpt (deviation 2); pass after `f0ed98f` |
| `npm run check`, `npm run check -- --http prod` (local server on 127.0.0.1) | pass: all pages 200, clean headless Chrome console and server log |
| `git diff --check` over the Task 2 commits | clean |
| Python/Dart reference comparison | Not applicable: no specification or reference implementation changed |

**Screenshots reviewed:** `/planets-sky` served locally from the production build, at 1440 px (Method today through the Moon section, including the new Altitude curves subsection) and at 520 px (method tables and prose reflow). Both rendered correctly. **Visual contracts:** none affected. Only prose and source excerpts changed, with no component, token, style or graph change.

**Not run:** simulator or physical-device runs (none needed for a data-layer change). No production endpoint was called.

## Issues Encountered

- The website's Dart symbol pattern allows any indentation through its space-containing prefix class, so a private helper such as `_trajectory` would resolve to a call site. Only public entry points and `_ready` (verified to resolve to their declarations) are quoted.

## Known Stubs

None. Screen callers still use the coordinate-only compatibility calls. This is documented as migration in progress ("Keep the compatibility projection compiling until all feature migrations close"), not a stub.

## User Setup Required

None. No external service configuration is required.

## Next Phase Readiness

- The typed night, fixed-event and curve operations are available on `qualifiedObservingEphemerisProvider` for feature migration (Home facts, sky verdict, highlights, visibility graph, object events).
- The legacy curves now enforce the qualified range (2000-01-01 to 2027-02-27 UTC for Earth rotation). Requests beyond it throw and surface as failures. Callers' date selection near the end of the range should show "Date not supported" once they migrate to the typed outcomes.

---
*Phase: 11-astronomy-contract-completion*
*Completed: 2026-12-03*

## Self-Check: PASSED
