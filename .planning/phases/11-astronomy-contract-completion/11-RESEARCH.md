# Phase 11 · Astronomy contract completion research

**Researched** 2026-12-02

**Domain** Offline topocentric ephemerides, horizon events, observer state

**Confidence** High for the code and current timing standards examined. The new operational envelopes remain to be qualified.

<user_constraints>

## User Constraints (from CONTEXT.md)

## Implementation decisions

### Event outcomes

- **D-01** Distinguish computed crossings, confirmed absence, unsupported dates, and calculation failures. Show confirmed absence in the event row. Use “No rise today” or “No set today” for the observer’s current local date and date-appropriate wording for other dates. Use “Stays above the horizon” or “Stays below the horizon” only with a confirmed whole-day result under the standard event convention.
- **D-02** When only one crossing occurs, keep its time in the observing place’s time zone and show date-specific absence for the other event.
- **D-03** Show “Date not supported” locally when the date falls outside qualified coverage. Offer a local Retry only for a recoverable calculation failure. Keep content with independently valid inputs visible.
- **D-04** Keep a valid visibility curve when the body stays above or below the event horizon. Omit absent event markers and keep the explanation in the event rows. Retain the existing distinct polar-day no-observing-night state for night-dependent views.

### Horizon convention

- **D-05** Adopt the documented standard event thresholds on geometric topocentric centre altitude. Use −0.8333° for the Sun, −34′ minus the topocentric lunar semidiameter for the Moon, and −34′ for planets and stars.
- **D-06** A rise or set requires a crossing. A touch that stays on the same side produces no time or marker. Qualify the search before it reports confirmed absence, including short crossing pairs near grazing cases.
- **D-07** Keep existing altitude curves geometric. Explain on the relevant science and graph pages why a standard rise/set marker can occur below 0° geometric altitude. Keep the graph layout.

### Observer height

- **D-08** Use the same verified ellipsoidal height consistently for site-dependent astronomy for the shared observer. Carry the datum and provenance through the engine boundary. Weather-grid mean-sea-level elevation requires a verified datum conversion before it can supply ellipsoidal height.
- **D-09** When verified ellipsoidal height is unavailable, allow 0 m on WGS84 only for cases that independent checks qualify against the accuracy target. Carry the assumption in result provenance and document it on the science page. An ordinary result using a qualified fallback needs no extra status message.
- **D-10** If the missing height puts a result outside verified fallback limits, explain locally that the result requires verified height and keep independently supported astronomy visible.

### Time and date support

- **D-11** Retain UT1 = UTC wherever independent checks qualify it against the accuracy target. Document the approximation, its limits, and the distinct roles of UTC, TAI, TT, TDB, and UT1. Preserve offline operation without a live Earth-orientation feed.
- **D-12** Require a verified UTC-to-TAI offset for the requested instant. If the bundled time data cannot verify the date, report “Date not supported” locally and preserve the selected date and independently supported content. Extend support when verified time data ships. Kernel coverage and the qualified accuracy range also constrain support.
- **D-13** Require full operation coverage for whole-night claims. When coverage ends during a requested interval, mark whole-night results unsupported and retain independently valid facts or instants. Whole-day event absence likewise requires coverage of the entire local civil day.
- **D-14** Keep shared calendar selection independent of astronomy coverage. Apply date limits to affected astronomy results and let other features apply their own coverage.

### Research and planning

- Select reference cases, fixture sources and implementation details within the approved policies. Define operation-specific validity and accuracy limits before claiming support. Include polar and near-grazing cases, single and multiple crossings where applicable, civil-day boundaries, DST, and verified and fallback height cases. Separate independent reference comparisons from formula parity.
- Update the applicable API, science, component and source-backed examples alongside implementation. Follow the existing website-to-shared-Flutter-to-screen pipeline for affected UI states and keep React and Flutter examples aligned.

## Deferred scope

- Phase 19 owns nightly Forecast model acceptance. Phase 20 owns physical-device release qualification, including timing.
- Catalogue expansion, ISS tracking, and twilight remain in their existing roadmap positions.

</user_constraints>

## Summary

Keep the bundled JPL engine and qualify its public operations. Ship one production slice through the typed daily-event boundary, shared observer, and one existing presentation surface before expanding to the other callers. Establish an evidence table by operation, target, time span, and observer height policy. Separate three questions that can have different answers for the same selected date: is UTC–TAI known, is the required Earth rotation accurate enough, and are all needed JPL segments covered?

The date distinction became material during this research. IERS Bulletin C 72 establishes the continuing 37-second TAI−UTC offset from 2017 and announces no leap second at the end of December 2026. The subsequently adopted BIPM resolution makes continuous UTC effective **20 May 2027** and permits a long-term maximum |UT1−UTC| of **3600 seconds**. The change does not assert a sudden divergence on that date. It removes the basis for continuing to use the old 0.9-second policy bound as proof of topocentric support. Give geocentric and Earth-rotation-dependent operations independent coverage decisions. Use a separate conservative Earth-rotation evidence cutoff, no later than the transition if relying on the earlier tolerance alone. Preserve the approved offline UT1 = UTC policy inside the range that passes. [CITED: https://hpiers.obspm.fr/iers/bul/bulc/bulletinc.72] [CITED: https://www.bipm.org/en/cgpm-2026/resolution-5]

## Architectural Responsibility Map

| Capability | Primary owner | Contract |
| --- | --- | --- |
| Date, coordinate and height input | Shared Flutter observer state | Capture place, IANA zone, requested civil date/window, and separately typed effective astronomy height once per operation |
| Accuracy and availability | Shared JPL domain/data boundary | Check operation-specific time/kernel/site coverage and return reasons and provenance |
| Position and crossing calculation | Existing offline Dart core | Keep SPK, time scales, topocentric frame and scalar residual search separate |
| Presentation | Existing Flutter Home, Forecast and Objects consumers | Project the active key, display partial and local states, preserve the shared date |
| Independent evidence | Developer tooling and checked-in fixtures | Reproducible CSPICE/IERS data and matching provenance, no runtime request |
| Published explanation | Website component and science documentation | Live shared React and Flutter examples, shared wording, synchronized excerpts |

## Project Constraints (from AGENTS.md)

- Follow `docs/next-steps.md` §11, `docs/runtime-contracts.md`, `website/AGENTS.md`, and `docs/session-handoff.md` in that order. Keep the Phase 11 scope and recorded deferrals.
- Establish documented states on the website, including working React/TypeScript. Then update shared Flutter in `website/content/flutter`, mirror byte for byte into `lib/core/design`, and use the component in screens. Use existing roles, layout and tokens.
- Separate app/reference and website commits. Stage explicit paths. Keep `.planning` and root `CLAUDE.md` out of the index.
- Run and report applicable tests, analysis, website checks and screenshot review. Report any step left unrun. [VERIFIED: AGENTS.md:1-26] [VERIFIED: website/AGENTS.md:91-151,192-219] [VERIFIED: .planning/ROADMAP.md:107-125]

<phase_requirements>

## Phase Requirements

| ID | Requirement | Planning evidence |
| --- | --- | --- |
| AST-01 | Astronomy callers receive typed event absence/failure and documented time/frame/elevation conventions through the shared engine interface, including polar and unsupported-date cases. | Typed public contract and real caller trace, separate availability for independent data, site and interval boundary cases, standard event convention tests, shared component verification |
| AST-02 | Planetary observing calculations retain the active JPL backend, independently checked accuracy/validity limits, approved barycentre semantics and truthful provenance; no Swiss code or assets return. | Bundled asset hash guard, full declared target fixtures, timed event topology and positional limits, pinned reference provenance, no Swiss dependencies/assets |

</phase_requirements>

## Standard stack

- Retain the Dart/Flutter runtime, the in-process JPL SPK reader and existing time-zone dependency. `BundledKernel` declares `asset = 'assets/ephemeris/de442s.bsp'`, `bytes = 32701440`, and SHA-256 `54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c`. Preserve this artifact and use the existing inspection test. [VERIFIED: lib/core/engine/ephemeris/bundled_kernel.dart:1-33] [VERIFIED: test/core/engine/ephemeris/bundled_kernel_test.dart:1-35]
- Use the existing Python/CSPICE verification chain outside app runtime. The committed checkpoint pins SpiceyPy 8.2.0 / CSPICE N0067, the exact SPK, leap-second kernel, Earth shape model, reconstructed Earth orientation and IERS series. If expanding fixture coverage with refreshed reference data, treat that as an explicitly pinned reference input and keep the approved application kernel fixed. [VERIFIED: docs/data/topocentric-checkpoint.json:1-33] [VERIFIED: scripts/ephemeris/generate_topocentric_reference.py:16-28,92-106]
- Use existing Next.js/React components and testing scripts for affected website surfaces. No production package addition is proposed. [VERIFIED: website/package.json:5-31]

## Architecture patterns and implementation seams

### One input and coverage policy across both JPL adapters

- The current public type is `Future<Map<String, DateTime?>> calculateRiseSetTransit` with latitude, longitude and date. The adapter returns `'rise'`, `'set'` and `'transit'`, preserving only the first event of either kind. Its `_transit` searches maximum altitude and may return null at an edge. USNO defines transit by meridian passage, which can differ from maximum altitude at high latitudes. Audit consumers before claiming transit validity. Preserve the existing peak-altitude meaning where it is used as a peak, and explicitly name that meaning or qualify meridian transit as a separate operation if needed by an existing public caller. [VERIFIED: lib/features/astronomy/domain/services/i_observing_ephemeris.dart:10-19] [VERIFIED: lib/features/astronomy/data/jpl_observing_ephemeris.dart:164-224] [CITED: https://aa.usno.navy.mil/faq/RST_defs]
- Carry the time-scale contract explicitly. Civil dates belong to the observer's IANA zone. Keep UTC instants as instants. Convert UTC+verified TAI−UTC to TT and then TDB for SPK. UT1 is a separate Earth-rotation input. Record the existing inertial SPK and local topocentric frame and implemented corrections. Current altitude is geometric relative to the local ellipsoid horizon and uses reception light time and aberration. A displayed geometric curve can cross the standard event threshold below 0°. [VERIFIED: lib/core/engine/ephemeris/ephemeris_time.dart:1-63] [VERIFIED: lib/core/engine/ephemeris/topocentric.dart:1-130] [VERIFIED: docs/runtime-contracts.md:175-185,321-329]
- Current leap offset range starts at `DateTime.utc(1972, 1)` and `verifiedUntil = DateTime.utc(2027, 7)`. `LeapSeconds.at` returns `verified: false` after that cutoff while both adapters read `LeapSeconds.at(utc).offset`. Centralize eligibility, including the secondary TT conversion in `JplAstroEngine._geometry`, before those paths can return successful results. Verify reception and retarded emission/sample needs against relevant SPK segments. Keep malformed inputs and real computation problems separate from time outside coverage. [VERIFIED: lib/core/engine/ephemeris/leap_seconds.dart:5-13,15-16,46-64] [VERIFIED: lib/features/astronomy/data/jpl_observing_ephemeris.dart:66-76,140-149] [VERIFIED: lib/features/astronomy/data/jpl_astro_engine.dart:27-35,121-145]
- Define actual operation windows before coverage checks. Daily events use observer-local midnight to next local midnight and night logic uses local noon to local noon. Make event membership half-open and ensure a root at midnight belongs to one civil date. Evaluate full closed limits where the algorithm needs boundary values. At an exclusive source cutoff, do not evaluate unsupported boundary points or infer a complete-day outcome from a clipped search. Test DST 23/25-hour dates, antimeridian, exact boundaries and invalid fixed-duration substitutes. `observingNightAt` currently computes tonight before conditionally evaluating last night. Test the supported prior night before failing based on an unnecessary future lookup, retaining the existing before-noon selection semantics. [VERIFIED: lib/features/astronomy/data/jpl_observing_ephemeris.dart:164-184] [VERIFIED: lib/features/astronomy/domain/logic/observing_night_logic.dart:6-56]
- Snapshot one approved effective site. The existing `ObserverElevation` means MSL, with `ElevationSource { ... weatherGrid, }`; the existing aggregate `observerSelectionProvider` awaits `nightWindowProvider.future`. Resolve the pre-calculation site upstream of both night paths to avoid a dependency cycle. Update keyed topocentric results if qualified height or its relevant provenance changes. Geocentric Moon illumination should remain place- and height-independent, and still needs verified time and relevant segments. A qualified 0 m WGS84 model value is an assumption carried in provenance. Do not persist it or advertise it as a measured elevation. [VERIFIED: lib/features/context/domain/entities/observer_elevation.dart:5-22] [VERIFIED: lib/core/providers/observer_selection_provider.dart:12-28] [VERIFIED: lib/features/dashboard/presentation/providers/home_facts_provider.dart:198-221] [CITED: https://ssd.jpl.nasa.gov/horizons/manual.html]
- For fallback qualification, evaluate both measured-height and 0 m app cases against the same nonzero-height reference. Include the Moon, low and high sites, ordinary and near-grazing slopes and any combined UT1-plus-height error. Passing an angular tolerance alone cannot certify crossing topology or event timing. Freeze an evidence-backed rule applicable when true height is unknown. If that rule cannot certify a result, deliver the local missing-height outcome and preserve unrelated facts. Treat terrain, dip and refraction variability separately from topocentric parallax. [VERIFIED: docs/data/topocentric-checkpoint.json:3-32] [CITED: https://aa.usno.navy.mil/faq/RST_defs]

### Establish a search contract before reporting absence

- Keep the current standard altitude functions. The implementation declares `enum HorizonEventKind { rise, set }` and internal `EventsFound`, `AlwaysAbove` and `AlwaysBelow`. It signs `altitudeAt(t) - eventAltitude(t)` at ten-minute steps and bisects sign changes to 100 ms. Identical endpoint signs do not demonstrate absence. A sampled exact zero can also make a touch look like a pair. Reject non-finite samples as a calculation problem. [VERIFIED: lib/core/engine/ephemeris/horizon_events.dart:7-30,42-118]
- Find or certify bounds on extrema of the continuous residual, including the varying lunar threshold. Bracket monotonic spans and refine crossings with strict before/after signs. Retain ordered crossings even if a display shows just one. Exercise both narrow opposite-sign excursions between coarse samples and same-side touches above and below. Use a bounded refinement/work budget and return an indeterminate or failed outcome if the method cannot establish topology. NAIF Geometry Finder distinguishes the steps needed to catch extrema from convergence tolerance after a bracket exists. [CITED: https://naif.jpl.nasa.gov/pub/naif/toolkit_docs/C/req/gf.html]
- Keep ordinary screen markers tied to resolved timestamps. Use per-event absence when the other event exists and whole-day above/below text only when that condition is certified. In polar day, a supported calculation can establish the night does not occur. Coverage failure and graph failure remain distinct from that state. Qualify the production approximation independently against the standard mathematical convention. The five-second existing model comparison is not a guarantee of an actual observed event time. [VERIFIED: docs/data/event-checkpoint.json:13-33] [CITED: https://aa.usno.navy.mil/faq/RST_defs]

### Consumers to cover

| Surface | Existing integration and required handoff |
| --- | --- |
| Home cards and sheets | `dayEventsResultProvider` computes Sun then Moon inside one try/catch. Keep results independently renderable. The night Moon marker currently loops the start and end civil dates inside the same try/catch as the geometric curve. An unavailable marker must not discard its valid curve. |
| Night and sky state | Reconcile `nightWindowProvider` and `observingNightResultProvider` with one site and one validated operation. Check `sky_verdict_provider.dart`, `darkness_provider.dart`, `tonight_highlights_provider.dart` and `astronomy_provider.dart` for missing inputs, error erasure, raw coordinates and zero-valued fallbacks. |
| Objects | `rise_set_provider.dart` routes body events to daily search but synthesizes fixed-object events by interpolating a 0° trajectory around the night. Migrate current supported fixed directions to the approved standard point-source convention and keep a confirmed daily outcome distinct from any night-window selection. `visibility_graph_notifier.dart` distinguishes no night; `visibility_service_impl.dart` currently bundles curves and Sun/Moon markers into one failure path and only requests the start civil date. Make independently valid curves survive unrelated marker coverage/failure. Check graph and object detail UI and all mocks. |
| Forecast | `ForecastRepository._moonAt` settles each Moon fact independently but maps every engine error to unavailable. Carry the date reason without moving the selected date, weather window, or Phase 19 rating model. |
| Docs and component parity | Start with conditions card (`AstrTimeCell`, `AppTimeCell`), object graph and status pages. Audit actual callers and source manifest. Extend documented shared component states only as needed. No graphic redesign was agreed. |

[VERIFIED: lib/features/dashboard/presentation/providers/home_facts_provider.dart:57-113,249-281] [VERIFIED: lib/features/catalog/presentation/providers/rise_set_provider.dart:100-240] [VERIFIED: lib/features/catalog/presentation/providers/visibility_graph_notifier.dart:35-89] [VERIFIED: lib/features/catalog/data/services/visibility_service_impl.dart:22-132] [VERIFIED: lib/features/forecast/data/repositories/forecast_repository.dart:63-98] [VERIFIED: website/content/components/conditions-card.mdx:37-57]

## Reference evidence and new qualification

| Evidence | Existing claim | Further qualification |
| --- | --- | --- |
| SPK reader, time conversion and Earth-orientation port | Existing component/translation parity on pinned inputs | Retain tests and report these separately from independent external geometry or observed accuracy |
| CSPICE topocentric positions | Checkpoint records 180 cases across six sites and five epochs in 2005–2026. `maxSeparationRealUt1Arcsec` is 0.4277034790139185 and `maxSeparationUt1EqualsUtcArcsec` is 8.79401637967617. This uses the matching DE442s data through a different implementation and reconstructed Earth orientation | Extend to every current named target and active app entry points. Measure real-UT1 baseline, app UT1 = UTC, verified site and qualified fallback, and date bounds separately. Compare angular separation across wrap/zenith and declare units for distance and light time |
| CSPICE events | Checkpoint records 72 UTC-midnight windows, 132 events and max 0.146722 seconds, with a five-second historical tolerance | Existing generator and Dart implementation both use the same ten-minute sign-change strategy. Establish independent search topology with extrema/root reference or a converged high-resolution reference plus explicit extrema and analytical synthetic crossing/touch cases. Add irregular local civil windows, polar transitions and all declared planet targets |
| Target identity | Adapter defines `sun => 10`, `moon => 301`, `mercury => 199`, `venus => 299`, `mars => 4`, `jupiter => 5`, `saturn => 6`, `uranus => 7`, `neptune => 8`, `pluto => 9` | Match system barycentre IDs exactly. Use the separate centre-offset evidence only to explain the approved approximation. Do not change IDs or use Horizons centre results as barycentre expected values |
| Broader secondary sanity | USNO defines event conventions and its polar/indeterminate table statuses. Horizons supports airless topocentric azimuth/elevation and barycentre identity | Use archival, exact-parameter requests only for supplemental comparisons with model differences documented. Horizons airless angles include gravitational deflection, so those results do not constitute strict like-for-like equality against the current model. |

[VERIFIED: docs/data/topocentric-checkpoint.json:3-32] [VERIFIED: docs/data/event-checkpoint.json:13-34] [VERIFIED: scripts/ephemeris/generate_event_reference.py:41-94] [VERIFIED: lib/features/astronomy/data/jpl_observing_ephemeris.dart:45-57] [VERIFIED: docs/data/barycentre-offset-bound.json:1-55] [CITED: https://naif.jpl.nasa.gov/pub/naif/toolkit_docs/C/cspice/azlcpo_c.html] [CITED: https://ssd.jpl.nasa.gov/horizons/manual.html] [CITED: https://aa.usno.navy.mil/data/mrst]

For each new fixture, record the source URL, file revision/date, retrieval date, byte count, SHA-256, exact reference library/toolkit version, method, kernel order, frame, correction, site and actual IERS observed/predicted status, target ID, interval, units and acceptance thresholds established before comparison. Archive stable versions where available. Current candidate observed data are the IERS C04 or clearly identified observed/final values from finals2000A and dated NAIF reconstructed binary orientation files. A dated name and measured-end metadata matter. Forecast orientation rows can support a separately named uncertainty analysis but cannot be reported as historical measured samples. Do not simply redownload a mutable URL and change a checksum to bless the difference. [VERIFIED: scripts/ephemeris/generate_topocentric_reference.py:16-53,92-106] [CITED: https://datacenter.iers.org/eop.php] [CITED: https://naif.jpl.nasa.gov/pub/naif/generic_kernels/pck/]

## Don't hand-roll

- Use the existing IANA-zone calendar helpers and shared observer key. Construct civil endpoints in the observing zone.
- Reuse the existing SPK reader, topocentric chain, and JPL asset verification. Add coverage/contract logic at its boundary and retain the existing engine technology.
- Reuse CurrentInput/DataEnvelope and existing graph and status roles. Treat independent outcomes as data, and reserve Retry for an identified recoverable condition. Audit `BundledKernel.shared` and the observing adapter's additional `_kernel` future before presenting Retry. The shared loader resets its cache on failure while the observing adapter memoizes its own future. A retry should actually re-attempt the recoverable work. [VERIFIED: lib/core/engine/ephemeris/bundled_kernel.dart:23-36] [VERIFIED: lib/features/astronomy/data/jpl_observing_ephemeris.dart:26-37,51-57]

## Runtime state inventory

| Category | Execution scope |
| --- | --- |
| Stored data | Keep existing stored observer and catalogue records readable. Resolve the 0 m astronomy fallback from input policy, outside the persisted weather elevation. Changes to existing caches or materialized results must use complete effective-input identity. |
| Live service configuration | Keep astronomy offline. Pinned reference providers serve developer evidence only. |
| OS-registered state | Keep native registrations outside this change. Platform altitude should enter the engine only if its datum/source can be verified. |
| Secrets and environment | Reference workflows use public inputs. Keep any local downloads or validation environments out of app and website bundles. |
| Build artifacts | Regenerate affected Flutter mocks and website mirrors. Keep the pinned SPK and run the existing no-Swiss guard plus package/artifact path inspection as applicable. |

## Environment availability

- Flutter 3.35.1/Dart 3.9.0, Node v25.8.2, Python 3.14.6 in the repository virtualenv, and existing website dependencies were observed by local commands. The original 32,701,440-byte app asset is present. [VERIFIED: local version and asset probes, 2026-12-02]
- Importing the fixture generator dependency from system Python and the repository virtualenv returned `ModuleNotFoundError: No module named 'spiceypy'`. The original `/tmp` inputs named in the README did not resolve in the path probe. Existing checked-in JSON fixtures can be tested offline. New regeneration needs the separately pinned developer environment and exact reference artifacts or an independently documented, newly pinned fixture set. Do not treat package or data availability as already demonstrated. [VERIFIED: local Python import and path probes, 2026-12-02] [VERIFIED: scripts/ephemeris/README.md:120-151]
- Existing fixture and validator call shapes are below. Use them to reproduce baseline inputs when possible, then update the generation/test command for any revised schema.

```sh
dart run scripts/ephemeris/validate_topocentric.dart assets/ephemeris/de442s.bsp test/fixtures/ephemeris/topocentric_reference.json
dart run scripts/ephemeris/validate_events.dart assets/ephemeris/de442s.bsp test/fixtures/ephemeris/event_reference.json
```

[VERIFIED: scripts/ephemeris/README.md:124-151] [VERIFIED: lib/core/engine/ephemeris/bundled_kernel.dart:8-12]

## Common pitfalls

- A qualified point result does not prove a whole-day or whole-night result. Compute coverage for the operation and preserve good independent data.
- Tests for a same-model date, height, target or event convention prove only that comparison. Test the app's actual time and height approximations together.
- Smooth curves still require an extremum-aware strategy near grazing. Densifying both the production and reference searches equally leaves a shared blind spot.
- Absence at a display's selected date, a polar day, typed unsupported coverage, calculation failure and unresolved observer each communicate a different state.
- Map modular time and azimuth only for presentation. Compare continuous direction or wrapped angular errors in numerical evidence.
- Keep provider keys and Retry honest across out-of-order and same-key results, including changes to the effective observer site. [VERIFIED: docs/runtime-contracts.md:181-185,212-222,254-272] [CITED: https://naif.jpl.nasa.gov/pub/naif/toolkit_docs/C/req/gf.html]

## Open qualification questions

- Determine the supported dates and acceptance limits per operation. The standalone JPL segment span, the leap table's conservative bound, the pre-transition rotation tolerance, measured/reference coverage and actual app error gates are separate.
- Establish an evidence-backed fallback policy for height unknown at runtime. Select how to represent inconclusive near-grazing geometry and the support envelope for any near-grazing events retained.
- Determine whether all uses of the existing `transit` field rely on maximum altitude or need an independently defined meridian transit. Keep the core contract and docs truthful either way.
- Treat these as implementation experiments under the locked policies. No user-facing accuracy range is locked by this artifact.

## Validation Architecture

**Research baseline run.** `flutter test --no-pub --reporter expanded test/core/engine/ephemeris test/features/astronomy test/features/catalog/presentation/providers/object_input_state_test.dart test/features/forecast/data/forecast_envelope_test.dart` passed all 207 tests. This is a regression baseline for the current implementation. The full test suite, Flutter analysis, fixture regeneration, website checks and visual review were not run during research. [VERIFIED: local Flutter test run, 2026-12-02]

### Test framework

| Property | Value |
| --- | --- |
| Flutter | Local Flutter 3.35.1, `flutter_test`, existing fixtures and simulator path |
| Quick run | `flutter test --no-pub test/core/engine/ephemeris/horizon_events_test.dart test/features/astronomy/data/jpl_observing_ephemeris_test.dart` |
| Scientific baseline | `flutter test --no-pub test/core/engine/ephemeris test/features/astronomy` |
| Full suite | `flutter test` plus scoped `flutter analyze` of changed Dart targets |
| Website | From `website/`, sync affected excerpts, run any matching Python/Dart reference checks, then `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod` |

### Phase Requirements → Test Map

| Req ID | Behavior | Test type | Automated command | File exists |
| --- | --- | --- | --- | --- |
| AST-01 | Typed event topology, tangencies, short paired events, selected civil day and independent polar night | Unit / engine contract | `flutter test test/core/engine/ephemeris/horizon_events_test.dart test/features/astronomy/data/jpl_observing_ephemeris_test.dart test/features/astronomy/domain/logic/observing_night_logic_test.dart` | Existing targets. Add new cases here or in explicit adjacent test targets |
| AST-01 | Independent Home, object, graph and Forecast payloads, local date/failure semantics and Retry | Provider, widget and service | `flutter test test/features/catalog/presentation/providers/object_input_state_test.dart test/features/catalog/presentation/screens/object_detail_screen_test.dart test/features/catalog/data/services/visibility_service_impl_test.dart test/features/dashboard/presentation/widgets/conditions_card_test.dart test/features/forecast/data/forecast_envelope_test.dart` | Existing targets. Extend with cutoff, partial data and height-key transitions |
| AST-02 | Reference agreement, fixed target identity, unmodified bundled artifact and no Swiss imports/dependency | Offline Dart fixtures and guards | `flutter test test/core/engine/ephemeris test/features/astronomy` | Existing baseline. Expand position and event fixture matrices and validate on real adapters |
| AST-01, AST-02 | Site explanations, working shared examples, current excerpts, screen state parity | Website build/static/HTTP; screenshot inspection | Website command sequence above. Inspect desktop and narrow website captures and affected app simulator states | Existing website checks and app test seams. Record screenshot results explicitly |

### Sampling rate

- Per task run the touched Flutter targets, `flutter analyze` on changed Dart files, `git diff --check`, reference or component tests as applicable, and the website gates when specified by the repository's per-step rules.
- Per wave record actual test status and reason for every unrun gate. At phase verification run full regression and inspect supported, unsupported, failure, single, absent and polar states. Apply in-scope design corrections through the existing `gsd-verify-work` requirement. Keep Phase 20 device timing deferred.

### Wave 0 gaps

- Create or extend targeted test cases for the first end-to-end production slice before expanding the contract to all consumers.
- Include complete local-day and observing-night interval coverage, leap boundaries and arrival near cutoff, cutoff independence for geocentric calls, both legacy adapter consumers and exact-once midnight ownership.
- Produce an independently searched fixture set covering all approved planetary IDs and near-grazing topology. Retain the previous fixture and parity checks. Explicitly test a truly narrow pair and exact touch with synthetic continuous residuals.
- Add regression cases proving effective height changes invalidate topocentric products, weather MSL cannot become verified height, qualified fallback has provenance, and “Date not supported” is local.

[VERIFIED: existing test target path probes, 2026-12-02] [VERIFIED: website/AGENTS.md:155-165,192-199] [VERIFIED: .planning/ROADMAP.md:107-125]

## Security Domain

The planning configuration enables the ASVS L1 threat model. Use the standard as a control reference, with the relevant protections at the offline input/asset boundaries. [VERIFIED: .planning/config.json:40-46] [CITED: https://asvs.owasp.org/]

| Threat or boundary | Proposed mitigation and acceptance |
| --- | --- |
| Tampered reference or bundled file | Validate exact digests outside runtime, retain asset integrity test and distinguish downloaded evidence from approved shipped data |
| Invalid coordinates, time, units, non-finite sample or unbounded search | Reject invalid operands and intervals, enforce finite numeric values and bounded refinement, surface one local error with no false success |
| Stale cross-observer results | Capture the effective astronomy input once and match keys before publishing. Exercise racing A→B and same-key retry |
| Broader network, account or secrets controls | Keep those surfaces outside the offline engine scope |

## Sources and confidence

Primary source links are included with the findings above. Repository checkpoints describe historical evidence, while the proposed controls and acceptance matrix are planning guidance and require execution. No fixture or production asset was downloaded in this research.
