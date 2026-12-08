---
phase: 11-astronomy-contract-completion
plan: "07"
subsystem: astronomy
tags: [flutter, riverpod, astronomy, jpl, de442s, ephemeris, typed-outcomes, mockito, website, mdx]

requires:
  - phase: 11-astronomy-contract-completion
    provides: "Typed daily events, nights, curves and fixed directions on IQualifiedObservingEphemeris (11-01, 11-02, 11-14)"
  - phase: 11-astronomy-contract-completion
    provides: "Every feature caller already on qualifiedObservingEphemerisProvider (11-04, 11-05, 11-06, 11-09 to 11-12)"
provides:
  - "One typed observing interface: IQualifiedObservingEphemeris with init plus six site-qualified operations; IObservingEphemeris is its typedef alias"
  - "One provider identity: qualifiedObservingEphemerisProvider is the same object as observingEphemerisProvider over jplObservingEphemerisProvider"
  - "JplObservingEphemeris without coordinate-only methods or compatibility projections"
  - "End-to-end Object detail route regression on the default provider seam (unsupported and failed Moon markers keep their causes beside the required plot)"
  - "Boundary test against the retired methods, plus a pinned kernel asset, digest, size and NAIF mapping"
  - "Planets and the sky quotes the final interface and provider from source"
affects: [phase-11-verification, 11-13, astronomy, catalog, dashboard, splash, runtime-contracts, planets-sky]

actuals:
  tokens: 26553
  tasks: 2
  commits: 4
plan_head_before: ed7d2ac3b89ea2f0c04cf63fa10d44d654b876d5
plan_head_after: 60fb7f2e30d367afb2009a09404535856e41a8d1

tech-stack:
  added: []
  patterns:
    - "A stable public interface name is a typedef alias of the one typed interface, so migrated callers and mocks keep their type name"
    - "Two provider names, one provider object: overriding either name overrides both, so a test cannot give startup and features different ephemerides"
    - "A static inventory test fails if a retired observing method name is declared or called anywhere in lib, test, integration_test or scripts"

key-files:
  created: []
  modified:
    - lib/features/astronomy/domain/services/i_observing_ephemeris.dart
    - lib/features/astronomy/data/jpl_observing_ephemeris.dart
    - lib/features/astronomy/presentation/providers/observing_ephemeris_provider.dart
    - test/features/astronomy/data/jpl_observing_ephemeris_test.dart
    - test/features/astronomy/data/jpl_astro_engine_test.dart
    - test/features/astronomy/ephemeris_boundary_test.dart
    - test/features/splash/presentation/initialization_provider_test.dart
    - test/navigation/navigation_test.dart
    - test/features/dashboard/presentation/providers/tonight_highlights_provider_test.dart
    - test/features/dashboard/presentation/widgets/conditions_card_test.dart
    - test/features/dashboard/presentation/widgets/celestial_detail_sheet_test.dart
    - test/features/dashboard/presentation/widgets/moon_mini_card_test.dart
    - test/features/dashboard/presentation/widgets/atmospherics_sheet_test.dart
    - test/features/catalog/data/services/visibility_service_impl_test.mocks.dart
    - test/features/catalog/domain/services/visibility_service_test.mocks.dart
    - docs/runtime-contracts.md
    - website/content/planets-sky.mdx
    - website/content/source/manifest.json
    - website/content/source/lib/features/astronomy/data/jpl_observing_ephemeris.dart
    - website/content/source/lib/features/astronomy/domain/services/i_observing_ephemeris.dart
    - website/content/source/lib/features/astronomy/presentation/providers/observing_ephemeris_provider.dart

key-decisions:
  - "11-07: IQualifiedObservingEphemeris stays the declared interface (init plus the six site-qualified operations). IObservingEphemeris is a typedef alias of it, so the generated mocks and the migrated callers keep their type names"
  - "11-07: qualifiedObservingEphemerisProvider is the same provider object as observingEphemerisProvider. Startup and every feature caller read one JPL instance and one kernel load, and overriding either name overrides both"
  - "11-07: The coordinate-only methods and their projections are removed: calculateRiseSetTransit, the three raw curves, the moon value, getMoonPhase, getObservingNight and observingNightFor. A boundary test fails if any of them comes back. The Moon phase against CSPICE stays tested on JplAstroEngine.getMoonPhaseInfo"

patterns-established:
  - "Typed-only fakes: test doubles implement IQualifiedObservingEphemeris once (extends Fake or a full scripted typed fake) and override only qualifiedObservingEphemerisProvider"

requirements-completed: [AST-01, AST-02]

coverage:
  - id: D1
    description: "One typed observing interface and one provider identity on the existing JPL adapter; the retired coordinate-only methods are gone"
    requirement: AST-01
    verification:
      - kind: unit
        ref: "test/features/astronomy/data/jpl_observing_ephemeris_test.dart#both provider names are one typed provider on one adapter with the UTC daylight policy"
        status: pass
      - kind: unit
        ref: "test/features/astronomy/ephemeris_boundary_test.dart#no Dart file declares or calls a retired coordinate-only observing method"
        status: pass
    human_judgment: false
  - id: D2
    description: "Object detail route on the default provider seam: an unsupported or failed Moon marker keeps its own cause and never removes the required geometric plot or reads as no moonrise"
    requirement: AST-02
    verification:
      - kind: integration
        ref: "test/features/astronomy/data/jpl_observing_ephemeris_test.dart#the Object detail route on the one typed provider an unsupported Moon marker never invalidates the geometric plot or reads as no moonrise"
        status: pass
      - kind: integration
        ref: "test/features/astronomy/data/jpl_observing_ephemeris_test.dart#the Object detail route on the one typed provider a failed Moon calculation keeps its own cause beside the same plot"
        status: pass
      - kind: integration
        ref: "test/features/astronomy/data/jpl_observing_ephemeris_test.dart#the Object detail route on the one typed provider with every input supported the Moon days and curve are computed"
        status: pass
    human_judgment: false
  - id: D3
    description: "Startup loads the kernel through the same typed provider the astronomy callers read, with no second JPL instance"
    requirement: AST-01
    verification:
      - kind: unit
        ref: "test/features/splash/presentation/initialization_provider_test.dart#loads the kernel through the one typed provider the astronomy callers read"
        status: pass
    human_judgment: false
  - id: D4
    description: "Typed-only test doubles and regenerated mocks; legacy adapter tests moved to the typed operations"
    requirement: AST-01
    verification:
      - kind: unit
        ref: "flutter test --no-pub (full suite: 1696 passed, 12 skipped)"
        status: pass
    human_judgment: false
  - id: D5
    description: "Bundled kernel identity (asset, SHA-256, size) and NAIF target mapping unchanged; Swiss still absent"
    requirement: AST-01
    verification:
      - kind: unit
        ref: "test/features/astronomy/ephemeris_boundary_test.dart#the bundled kernel keeps its qualified identity and target mapping"
        status: pass
    human_judgment: false
  - id: D6
    description: "Runtime contract and the Planets and the sky page describe and quote the final interface and provider"
    verification:
      - kind: other
        ref: "website (scratch copy): tsc, lint, build, build:turbo, check, check --http prod; real folder: node scripts/check-docs.mjs; sync-source --check 94 copies"
        status: pass
      - kind: manual_procedural
        ref: "scratchpad planets-impl-desktop.png and planets-impl-narrow.png (Implementation tab, 1440 and 520 wide)"
        status: pass
    human_judgment: false

duration: 17min
completed: 2026-12-04
status: complete
---

# Phase 11 Plan 07: Final typed observing interface Summary

**`IQualifiedObservingEphemeris` (init plus six site-qualified operations) is now the only observing interface. `IObservingEphemeris` is its typedef alias, and both provider names are one provider object over the JPL adapter. The coordinate-only methods and compatibility projections are deleted. An end-to-end test on the default provider seam shows that an unsupported or failed Moon marker keeps its own cause and never removes the Object's geometric plot.**

## Performance

- **Duration:** 17 min
- **Started:** 2026-12-04T06:27:54Z
- **Completed:** 2026-12-04T06:44:33Z
- **Tasks:** 2 (tracer, then auto)
- **Files modified:** 21

## Accomplishments
- **Interface.** `i_observing_ephemeris.dart` declares one interface, `IQualifiedObservingEphemeris`: `init`, `dailyEvents`, `fixedDailyEvents`, `observingNightAtSite`, `observingNightForSite`, `altitudeTrajectory` and `fixedTrajectory`. `typedef IObservingEphemeris = IQualifiedObservingEphemeris`.
- **Provider.** `observingEphemerisProvider` watches `jplObservingEphemerisProvider`, and `qualifiedObservingEphemerisProvider = observingEphemerisProvider`. Startup's `init` and every feature caller read the same instance.
- **Adapter.** Deleted `calculateRiseSetTransit`, `calculateAltitudeTrajectory`, `calculateFixedObjectTrajectory`, `calculateMoonTrajectory` (the moon value), `getMoonPhase` and its private `_illumination`, `getObservingNight`, `observingNightFor`, `_legacyCurve`, `_legacyValue`, `_coordinateSite` and their helpers and imports. The shared event ordering, full-window preflight, geocentric independence and recoverable load retry are unchanged; the existing adapter tests still pass.
- **Regression.** Mars at Dehradun on 12 October 2026 follows the real `visibilityGraphStateProvider` route, overriding only the adapter. With the Moon's kernel segment ended early, both Moon days are `AstronomyDateUnsupported(kernel)` and the Moon curve is empty. The Mars curve, the night and both Sun days are still computed. With the Moon's evaluation failing, both Moon days are `AstronomyFailure(calculation)`. A supported control computes everything. In none of these cases does a Moon day come back computed with no moonrise.
- **Inventory and identity.** The boundary test fails on any declaration or call of a retired method anywhere in lib, test, integration_test or scripts. It also pins `assets/ephemeris/de442s.bsp`, its SHA-256 and its 32,701,440 bytes (checked on disk and in `pubspec.yaml`) and the NAIF mapping. The Swiss import and dependency checks are kept.
- **Startup.** A new test overrides the feature-facing name and shows that startup inits that same instance once, with no second JPL load.
- **Docs.** `docs/runtime-contracts.md` now covers startup through the one provider, day events through `dailyEvents` with the 11-04 pill wording, the single interface and provider, and the moon value computed from the typed curve. The Planets page prose is updated, and its Ephemeris service tab now quotes the interface and provider from source.

## Task Commits

1. **Task 1: Exercise and retain a real typed route with the nullable compatibility path removed** (tracer): `9785180` (feat, app + tests + runtime contract), `397713c` (docs, website prose + adapter mirror)
   - Tracer gate: interactive run, `end-of-phase`, automated-only verify. Re-ran the tracer tests (68 passed) and the sync (92 copies match), then continued.
2. **Task 2: Reconcile active event access in startup, generated fakes and source examples**: `3bbc280` (test, startup identity + regenerated mocks), `60fb7f2` (docs, manifest + interface/provider excerpts + mirrors)

**Plan metadata:** not committed (commit_docs false)

## Files Created/Modified
- `lib/features/astronomy/domain/services/i_observing_ephemeris.dart`: the one typed interface with `init`; `IObservingEphemeris` alias
- `lib/features/astronomy/data/jpl_observing_ephemeris.dart`: typed operations only
- `lib/features/astronomy/presentation/providers/observing_ephemeris_provider.dart`: one provider under two names
- `test/features/astronomy/data/jpl_observing_ephemeris_test.dart`: provider identity, CSPICE rise/set, curve, night and absence tests moved to the typed calls; Object detail route group
- `test/features/astronomy/data/jpl_astro_engine_test.dart`: position vs typed curve
- `test/features/astronomy/ephemeris_boundary_test.dart`: retired-method inventory, kernel identity and mapping
- `test/features/splash/presentation/initialization_provider_test.dart`: startup reads the shared typed provider
- `test/navigation/navigation_test.dart`: `FakeObservingEphemeris` rewritten as a scripted typed fake (site- and target-tagged provenance)
- `test/features/dashboard/...` (5 files): typed-only fakes, no duplicate provider override
- `test/features/catalog/**/*.mocks.dart` (2): regenerated with `init`
- `docs/runtime-contracts.md`, `website/content/planets-sky.mdx`, `website/content/source/manifest.json`, 3 source mirrors

## Decisions Made
See key-decisions. Making `IObservingEphemeris` the alias, not the declared class, keeps `@GenerateMocks([IQualifiedObservingEphemeris])` and every migrated caller untouched. The plan allows "a public IObservingEphemeris typed alias".

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Test files outside files_modified had to change**
- **Found during:** Task 1
- **Issue:** Once the alias existed, `implements IObservingEphemeris, IQualifiedObservingEphemeris` became `implements_repeated`, a compile error. With one provider identity, overriding both names in one scope trips Riverpod's duplicate-override assertion. `jpl_astro_engine_test.dart` called the removed curve.
- **Fix:** ScriptedSky and ControlledSky implement the interface once and keep their legacy helpers as private or deleted members. The duplicate `observingEphemerisProvider` overrides are removed from 5 dashboard tests. The astro engine test compares against the typed curve.
- **Files modified:** tonight_highlights_provider_test, conditions_card_test, celestial_detail_sheet_test, moon_mini_card_test, atmospherics_sheet_test, jpl_astro_engine_test
- **Verification:** affected suites 675 passed; full suite 1696 passed, 12 skipped
- **Committed in:** 9785180

**2. [Rule 3 - Blocking] build_runner deleted tracked generated files**
- **Found during:** Task 2
- **Issue:** `dart run build_runner build --delete-conflicting-outputs --build-filter=...` had no prior asset graph. It deleted 30 declared outputs (`.g.dart`, `.freezed.dart`, `.mocks.dart`) and regenerated only the two filtered mocks.
- **Fix:** Restored each deleted tracked file with `git checkout -- <file>`; the `.planning` deletions that were already there were left alone. Only the two intended mocks changed, adding one `init` override each.
- **Verification:** `git status` shows only the intended changes; full suite green
- **Committed in:** 3bbc280 (mocks only)

**3. [Scope] The Moon illumination CSPICE test moved off the adapter**
- `getMoonPhase` was a legacy method, so its adapter test was removed. The same `moon_illumination_reference.json` fixture is still checked to 1e-6 by `jpl_astro_engine_test.dart#Moon illumination matches CSPICE phaseq`, on `getMoonPhaseInfo`, which owns the phase. The duplicate legacy star-curve test was dropped because the typed Vega check in the trajectory test covers it.

**4. [Owner docs] runtime-contracts Day events line corrected**
- The line still named `dayEventsStateProvider`, `calculateRiseSetTransit` and "cells read Unavailable". It now names `dayEventSlotsStateProvider` and `dailyEvents`, and describes `--:--` plus one info pill (11-04 owner rule).

**5. [Scope] website/content/source/manifest.json was not in files_modified**
- Needed so the Planets page can quote the final interface and provider ("published code samples match the final active provider"). The website rules require the manifest entry before a page quotes a file.

---

**Total deviations:** 2 blocking fixes, 3 scope or doc notes. **Impact:** no production behaviour change beyond the removal; every fix was needed for the signature switch or keeps the docs accurate.

## Issues Encountered
- Website gates ran in a scratch copy (APFS clone of `website/` without `.next`, plus the 94 manifest originals), because the owner's `next dev` (pid 50391/50392) uses `website/.next`. The scratch copy has no git, so its check skipped the tracked-font step. `node scripts/check-docs.mjs` was therefore also run in the real `website/` folder (read-only, exit 0, "no Satoshi font files are tracked by git"). My `next start` on port 3123 for the screenshots was stopped; the owner's server was not touched.
- Observed, not changed: the docs site's right column and mobile header show App Store, Google Play and "Buy me a coffee" / "Support me" buttons. `website/AGENTS.md` rules out donation links. These buttons are already committed and outside this plan; flagged for the owner.
- Logged to deferred items: the table in `docs/astronomy-replacement.md` still lists "Typed event outcomes in the interface; observer height" as remaining for `observingEphemerisProvider`. That is stale since 11-01/11-07, but the doc is outside this plan's files.

## Verification (actual results)
- Tracer verify `flutter test --no-pub test/features/astronomy/ ... navigation_test.dart`: **68 passed** (re-run at the gate)
- Task 2 verify set plus `test/features/catalog`: **166 passed**
- Affected suites (astronomy, catalog, dashboard, splash, navigation, app): **675 passed**
- Full suite `flutter test --no-pub`: **1696 passed, 12 skipped, 0 failed**
- `flutter analyze` on the changed Dart files: no errors or warnings. The remaining infos are on lines this plan did not change. The changed lib files: **No issues found**
- `node website/scripts/sync-source.mjs` + `--check`: **92** copies after Task 1, **94** after Task 2, all match
- Website, scratch copy, in order, both times: `tsc --noEmit` OK, `lint` exit 0, `build` (webpack) exit 0, `build:turbo` exit 0, `check` exit 0, `check -- --http prod` exit 0 ("all pages return 200", headless Chrome console clean, server log clean; local `next start`, no production endpoint)
- Screenshots reviewed: Planets Implementation tab at 1440 and 520 wide. Both excerpts render with doc comments, and the narrow view wraps without overflow.
- `git diff --check ed7d2ac..HEAD`: clean
- Not run: simulator or device; no UI changed in this plan.

## User Setup Required
None - no external service configuration required.

## Next Phase Readiness
- The only plan left in Phase 11 without a summary is 11-13. AST-01 and AST-02 are shared with it, so `requirements.ready-ids` held them back (0/2 ready). They are marked once 11-13 lands.
- Every active caller is on the one typed provider with the existing JPL instance identity.

---
*Phase: 11-astronomy-contract-completion*
*Completed: 2026-12-04*

## Self-Check: PASSED
