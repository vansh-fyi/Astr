# B6/D2: replace Swiss Ephemeris

Status, 2026-12-04: **the app runs on the JPL chain and Swiss Ephemeris is removed** from code, dependencies and the 2026-10-12 release artifacts (see [App wiring and Swiss removal](#app-wiring-and-swiss-removal--2026-10-12)). The owner approved bundling unmodified DE442s with barycentres for Mars to Pluto. Phase 11 adopted the event altitudes (D-05), the qualified 0 m WGS84 fallback (D-09) and UT1 = UTC (D-11) within the domains below, and every observing caller now reads one typed, site-qualified interface. The [Phase 11 acceptance record](#phase-11-acceptance-record--2026-12-04) gives the reproduced evidence and the limits that remain. The history below records how each layer was validated.

## Current code inventory

| Surface | Boundary / backend | Remaining requirement |
| --- | --- | --- |
| Home sky verdict, observing night, highlight times | `observingEphemerisProvider`, the same provider object as `qualifiedObservingEphemerisProvider`, returns `JplObservingEphemeris` as `IQualifiedObservingEphemeris` (11-07) | None for the typed outcomes and site height (11-01 to 11-07). No source of verified ellipsoidal height exists yet, so ground sites use the recorded 0 m assumption |
| Catalogue rise/set, visibility graph | Same interface; the ten listed stars use `fixedSkyDailyEvents` and `fixedSkyTrajectory` on [Hipparcos records](fixed-sky-qualification.md), other fixed objects use `fixedDailyEvents` and `fixedTrajectory` on stored J2000 directions | Parallax and radial velocity for stars; a recorded source for stored centres |
| Astronomy state and forecasts | `astroEngineProvider` returns `JplAstroEngine` as `IAstroEngine`; `qualifiedAstroEngineProvider` exposes its site-aware `getPositionForSite` and the geocentric `getMoonPhaseInfo` | Converge `IAstroEngine` with the observing interface |
| Observing-night selection | `observingNightFrom` / `observingNightAt` in `domain/logic/observing_night_logic.dart` | None; scripted edge cases run against it |
| Swiss backend, platform shims, `AstroEngineImpl`, `legacy_swiss_body.dart` | Deleted | — |
| Packaging | `sweph` removed from `pubspec.yaml`, lockfiles, Pods and plugin registrants; DE442s bundled as an asset | Inspect release artifacts (below) |

The import guard now rejects any `sweph` import or dependency. `CelestialBody` covers the current Sun/Moon/planet callers only; it is not the complete catalogue identity model. Do not map small bodies or satellites into this enum or silently substitute a planet-system barycentre for its centre.

Existing defects remain evidence to investigate, not accepted science: absent events and calculation failures can collapse to null, several calls omit observer elevation, fixed-object calculations need explicit epochs/frames, and moon helpers can return zero when results are missing. Do not copy these semantics into the replacement merely to preserve outputs. `IObservingEphemeris` isolates existing operations but still needs typed event outcomes and scientific metadata; `IAstroEngine` is a second boundary that must converge with it.

## Source investigation and implementation choice

Reviewed primary documentation on 2026-10-11. This is an investigation starting point, not library adoption.

- The [NAIF planetary directory](https://naif.jpl.nasa.gov/pub/naif/generic_kernels/spk/planets/) lists DE440, DE440s, DE442 and DE442s. Short variants are listed at approximately 31 MB, full variants at approximately 114 MB. Compare actual body coverage and dates before selection; directory sizes do not establish the total shipped asset budget. The initial boundary step downloaded no kernels; the subsequent bounded prototype below uses a pinned DE442s download.
- The [SPK format documentation](https://naif.jpl.nasa.gov/pub/naif/toolkit_docs/C/req/spk.html) specifies segment types, state computation, centres, coverage and auxiliary kernels. A planetary file alone is not a complete observer/event engine. A reader must reject unsupported segments, missing target chains and out-of-range dates.
- [NAIF use rules](https://naif.jpl.nasa.gov/naif/rules.html) permit redistribution of unmodified NAIF kernels and inclusion of toolkit modules within a customer-built tool, with stated conditions. Do not equate this to a blanket licence for third-party wrappers or modified kernels. Review exact artifacts and preserve required notices before adoption.
- [Horizons documentation](https://ssd.jpl.nasa.gov/horizons/manual.html) is the reference for independently generated comparison outputs and their observer, frame and time conventions. Horizons is not a per-screen runtime dependency. Operational API probes still need the project's real contact under the existing plan.

**Proposed investigation:** compare a limited, validated Dart SPK reader with a CSPICE adapter for mobile and an explicit web strategy. Measure binary/assets, platform builds, threading/isolate behaviour and read performance. Do not choose either solely to avoid native build work or because a reader can return a vector. Exact kernels, supplementary data, supported dates, library licences and per-family numerical tolerances remain open deliverables.

## Bounded prototype: evidence and decision

The experimental `SpkType2` reader is implemented in `lib/core/engine/ephemeris/spk_type2.dart` and **has no application callers**. Its contract is geometric J2000 state vectors (km, km/s) at explicit TDB seconds from J2000. It supports only IEEE little/big-endian DAF, J2000 type-2 segments, exact target/centre chains and later-segment precedence. It rejects unsupported frames/types, malformed directories, out-of-coverage requests and missing centres. It does not silently substitute identities.

Selected **for the investigation only**: original `de442s.bsp`, 32,701,440 bytes, SHA-256 `54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c`. Its 14 descriptors cover TDB -4734072000 through 4735368000 seconds from J2000 (1849-12-26 through 2150-01-22 on the ephemeris calendar). This is file coverage, not an accepted application date range. The actual file was inspected, not inferred from the filename. It includes system barycentres 1–9, Sun 10, Mercury 199, Venus 299, Moon 301 and Earth 399. Mars/outer-planet centres 499/599/699/799/899/999 are unavailable in this file; supplemental data or an explicitly justified model is required for those centres.

Independent implementation comparison: **600 vectors against SpiceyPy 8.2.0 / CSPICE N0067**, using the same pinned kernel. Includes coverage endpoints, record boundaries, seeded interior epochs, all segment targets and relative centre chains. Predeclared maximum component tolerances: 1e-5 km and 1e-10 km/s. Largest observed differences: **5.960464477539063e-8 km** and **7.105427357601002e-15 km/s**. Dart VM and compiled JavaScript on V8 both pass. These numbers test the reader, not independent accuracy of the source ephemeris or apparent sky outputs.

| Option | Evidence now | Remaining decision gates |
| --- | --- | --- |
| Dart type-2 reader | Numerical parity on Dart VM and dart2js/V8; no FFI dependency; nine synthetic unit tests | Additional segment types if required, scientific transforms/events, device memory and performance, browser/WASM qualification |
| CSPICE adapter | Independent desktop reference computation works via temporary Python wrapper | Direct Dart FFI/platform integration, Android/iOS builds, native size/threading and separate web strategy have not been prototyped |

**Engineering decision:** retain the Dart reader as the leading candidate for the next experiment, with DE442s as the pinned comparison kernel. Do not select it as the production engine yet. This inference rests on measured numerical portability; there is no measured mobile advantage over CSPICE. Both options still need the same exact identity, source and scientific contracts.

The reader copies the full kernel. Its reported desktop process RSS includes the VM, fixtures and two kernel buffers and is not an app/phone budget. No kernel or Python dependency has been added to app assets or dependencies. Reproduction commands, source attribution and fixture rules are in [the validation README](../scripts/ephemeris/README.md); raw results and source hashes are in [the checkpoint](data/ephemeris-reader-checkpoint.json).

Verification at this prototype checkpoint: **625 Flutter tests passed, 31 skipped, zero failed**; the reader/tooling/tests have **zero analysis findings**. The existing full-app analysis debt is not declared cleared. Reference regeneration is byte-identical on the same host. No UI changed and no device/release qualification was performed.

Next: establish the time-scale, observer/frame and correction contract; investigate supplementary planet-centre data and freeze per-family accuracy limits/reference requests before extending the calculations. Also reconcile the older `lib/core/engine/interfaces/i_astro_engine.dart` contract with the feature-level `IAstroEngine`; identical interface names do not imply interchangeable semantics. Preserve unavailable outcomes until those capabilities are validated.

## Time, observer and reception layer — latest experiment

Implemented and tested, still disconnected from application callers:

- `EphemerisTime` converts explicit TT seconds to TDB using the pinned NAIF DELTET model and converts representable UTC instants only with a caller-supplied, sourced, bounded `UtcTaiOffset`. No implicit future extension of the last leap-second offset. Pre-1972 UTC and leap-second `:60` instants require a separate representation/policy and are not supported here. The [LSK model](https://naif.jpl.nasa.gov/pub/naif/generic_kernels/lsk/naif0012.tls) is approximate; matching CSPICE does not make it an arbitrarily precise relativistic model.
- `geodeticToBodyFixed` takes an explicit reference ellipsoid and **ellipsoidal height**, returning its body-fixed rectangular coordinates in kilometres. This is not a J2000 conversion. The app's weather-grid height is mean-sea-level height and cannot be passed through as ellipsoidal height without a verified datum/geoid conversion. [CSPICE georec reference](https://naif.jpl.nasa.gov/pub/naif/toolkit_docs/C/cspice/georec_c.html).
- `lightTimeCorrectedPosition` holds the observer at reception and iterates the target emission time. It returns converged Newtonian reception geometry; no stellar aberration, gravitational deflection or atmospheric refraction is included. It rejects requests whose emission instant falls outside kernel coverage. Compared with CSPICE `CN`, not `CN+S`. [CSPICE correction semantics](https://naif.jpl.nasa.gov/pub/naif/toolkit_docs/C/cspice/spkezr_c.html).

The original `naif0012.tls` was downloaded to `/tmp` and pinned at SHA-256 `678e32bdb5a744117a467cd9601cd6b373f0e9bc9bbde1371d5eee39600a039b`. The app has not adopted that table as a current/future UTC policy. Fixtures contain nine historical UTC instants, eight TT epochs and ten explicit ellipsoid sites (poles, antimeridian, negative height and high altitude). The 40 reception vectors cover Sun/Moon/Mercury/Venus and explicitly identified system barycentres, never mislabeled outer-planet centres.

Verification: **654 full-suite tests passed, 31 skipped; 38 focused ephemeris tests passed; prototype code/tooling/tests have zero analysis findings**. All 40 reception vectors pass the predeclared 1e-5 km position-component and 1e-9 second light-time limits; maxima are 3.4570693969726562e-6 km and 3.637978807091713e-12 seconds. Reference regeneration is byte-identical. See [observer layer evidence](data/observer-layer-checkpoint.json). This is model parity, not final apparent-sky accuracy.

### Stellar aberration — 2026-10-12

`stellarAberration` implements the CSPICE `stelab` reception model for an observer's barycentric velocity. The 40 reception vectors now also carry the observer velocity and the CSPICE `CN+S` position. All pass the predeclared 1e-5 km component limit; the maximum is 3.337860107421875e-6 km, both in the unit test and end to end through the Dart reader and light-time layer with the pinned kernel. Regeneration from the pinned DE442s and `naif0012.tls` is byte-identical. This is still geocentric model parity: no topocentric observer velocity, gravitational deflection, refraction, Earth orientation or physical sky accuracy is established. **696 full-suite tests pass, 31 skip; 80 focused ephemeris tests pass.** See [observer layer evidence](data/observer-layer-checkpoint.json).

### Missing planet-centre candidates

The [NAIF satellite summary](https://naif.jpl.nasa.gov/pub/naif/generic_kernels/spk/satellites/aa_summaries.txt) reports the required centre-to-system-barycentre links in these investigation candidates:

| Centre | Candidate | Summary interval (ET) |
| --- | --- | --- |
| Mars 499 → 4 | mar099s.bsp | 1995-01-01 to 2050-01-01 |
| Jupiter 599 → 5 | jup365.bsp | 1600-01-10 to 2200-01-10 |
| Saturn 699 → 6 | sat441.bsp | 1749-12-30 to 2250-01-06 |
| Uranus 799 → 7 | ura184_part-2.bsp | 1900-01-01 to 2100-01-24 |
| Neptune 899 → 8 | nep097.bsp | 1600-01-10 to 2399-12-31 |
| Pluto 999 → 9 | plu060.bsp | 1800-01-02 to 2199-12-30 |

This is a shortlist extracted from the summary, **not an adopted kernel set**. Only the 43 KB summary was downloaded; no satellite binaries were downloaded. Exact segment types, solution consistency, payload sizes and source rights for any derived packaging still need verification. [Machine-readable inventory](data/ephemeris-centre-candidates.json) includes the summary hash and other reported targets. Several candidates also contain Sun/Earth/barycentre segments: explicit source ownership and priority are required to avoid overriding the planetary solution merely by load order. Do not promise DE442s's full date range when supplementary data covers less.

**Next implementation gate:** choose the Earth-orientation/time-source and height-datum policy, then validate the terrestrial-to-inertial and apparent corrections independently. In parallel qualify the minimal centre supplement set and its storage/delivery budget. A body-fixed position plus a barycentric vector is not yet a topocentric sky position. Existing Meeus/GMST helpers are not authority for substituting UTC for UT1 or omitting precession/nutation. Preserve the requirement to remove Swiss completely before release.

## Earth-orientation policy and port — 2026-10-12

**Policy (proposal, recorded for owner review).** The target for displayed positions is one arcminute, the bar the planets page already sets; refraction is handled separately. Against that bar:

- Precession IAU 2006 (Fukushima-Williams angles) with nutation IAU 2000B; GAST = GMST (IAU 2006) + Δψ cos εA, omitting the complementary terms (at most 2.6 mas). Ported from ERFA 2.0.1, as the planets page plans; BSD-3 notice in `NOTICE`.
- Polar motion omitted (under 0.5″). UT1 is a caller input; taking UT1 = UTC is bounded by |UT1 − UTC| ≤ 0.9 s, at most 13.5″ of hour angle, so no Earth-orientation data has to be downloaded or kept current. A later EOP feed can replace the input without changing the model.
- Height: the weather grid's mean-sea-level height is not ellipsoidal height. Until a geoid model is adopted, the offset (up to about 100 m) is an error budget for topocentric parallax, never silently relabelled.

**Evidence.** `earth_orientation.dart` matches ERFA (pyerfa 2.0.1.5) on ten dates from 1900 to 2100 to 4.3e-14 rad for every ported function; against the full IAU 2006/2000A functions the model costs at most 2.2 mas in sidereal time and 6.4e-9 in the matrix, inside the predeclared 1e-7 rad. Regeneration is byte-identical. This is implementation parity, not independent accuracy. See [earth-orientation evidence](data/earth-orientation-checkpoint.json).

**Next gate.** Compose the topocentric chain (site position and velocity in GCRS, topocentric light time, stellar plus diurnal aberration, rotation to the local horizon) and validate altitude and azimuth independently against CSPICE using ITRF93 with real Earth-orientation data, whose models differ (IAU 1976/1980). Agreement should sit within the UT1 and model budgets above. In parallel qualify the centre supplements.

## Topocentric chain — independent check, 2026-10-12

`topocentric.dart` composes the layers into a topocentric altitude and azimuth (geometric, no refraction): the site on an explicit ellipsoid to GCRS without polar motion, observer position plus rotational velocity, topocentric light time, stellar plus diurnal aberration, and the local ellipsoid horizon. It is checked against an **independent** reference: CSPICE `azlcpo` with ITRF93 from NAIF's reconstructed Earth-orientation kernel (IAU 1976/1980 plus measured orientation), UT1 − UTC from the IERS. 180 cases: six sites (including Mauna Kea at 4,205 m, Quito, Tromsø and the antimeridian), five epochs from 2005 to 2026 (one an hour before a leap second) and the Sun, Moon, Mercury, Venus and the Jupiter and Saturn system barycentres.

Results against predeclared limits: **0.43″** maximum separation with IERS UT1 (limit 1″; consistent with the omitted polar motion), **8.8″** with the UT1 = UTC policy (limit 20″; matches the largest |UT1 − UTC| in the set, 0.587 s), distance within 12 m. Regeneration is byte-identical. This establishes the position chain for these bodies within the one-arcminute display target. Not yet established: refraction and rise/set event definitions, Mars and outer-planet centres (DE442s has barycentres only), the geoid for weather-grid heights, dates outside the tested span, and app wiring. See [topocentric evidence](data/topocentric-checkpoint.json).

**Next gate.** Define refraction and the rise/set event (standard altitude, upper limb, polar and circumpolar outcomes as typed results) and validate events against an independent reference; qualify the centre supplements; then implement `IObservingEphemeris` on this chain and migrate callers.

### Phase 11 active position tracer

On 2026-07-15 at 12:00 UTC the bundled `JplAstroEngine` uses TAI − UTC of 37 s, UT1 = UTC and a WGS84 site at latitude −16.5°, longitude 180° and ellipsoidal height 0 m. Its Moon direction differs by **0.3103″** from the CSPICE `azlcpo` reference for the same Moon and site, inside the 20″ limit. CSPICE independently calculates reception light time and stellar aberration using reconstructed ITRF93 orientation. At the chain level the topocentric distance differs by 0.00285 km. The adapter exposes geocentric distance in AU. Both calculations use the identical DE442s input. This measures the agreement of the topocentric models against independently implemented geometry. [Reproduction](../scripts/ephemeris/README.md#phase-11-position-reference)

The expanded matrix covers all ten active NAIF IDs, nine sites and eight epochs. With measured Earth orientation, the 630 point comparisons have a maximum great-circle difference of 0.4281″ using IERS UT1 and the reference site's WGS84 height, 8.8390″ using UTC and the same height, and 9.9868″ using UTC and assumed height 0 m. The 90 comparisons against predicted orientation near 2027-02-27 have corresponding differences of 0.4350″, 2.6206″ and 4.0015″. The IERS prediction's maximum bracketing formal uncertainty was 0.00875 s, about 0.13″ of rotation. That estimate applies to IERS's forecast, while the separate NAIF orientation prediction has its own uncertainty. [Qualification ledger](data/astronomy-phase-11-qualification.json)

The candidate point-direction policy spans 2000-01-01 UTC through 2027-02-26 UTC, with the exclusive upper end set by dated NAIF coverage. UTC–TAI has a separate verified domain from 1972-01-01 UTC to 2027-07-01 UTC exclusive. Reception and retarded emission also require DE442s coverage. For ordinary ground sites, the 0 m assumption is qualified against a conservative WGS84 height interval of −600 to 10,000 m. A 10 km displacement changes a ray at a conservative 340,000 km distance by at most about 6.07″. The combined fallback comparison allows 25″ within the existing 60″ display budget. The typed boundary must apply this coverage before callers can rely on it. The evidence concerns point directions. Events and whole intervals require their own qualification.

## Events and refraction — 2026-10-12

**Definitions (proposal for owner review, common almanac practice).** Geometric topocentric centre altitude crosses −0.8333° for the Sun (34′ refraction plus 16′ semidiameter), −34′ minus the topocentric semidiameter for the Moon (upper limb on the refracted horizon, radius 1,737.4 km) and −34′ for planets and stars. A window returns events in time order, or *always above* or *always below*; never a null. Displayed altitude may add Sæmundsson refraction (1010 hPa, 10 °C), which is not used for event altitudes.

**Evidence.** `horizon_events.dart` searched on the Dart chain matches the same definitions searched on CSPICE `azlcpo` altitudes: 72 windows (six sites, three dates, Sun, Moon, Venus, Jupiter), all outcomes and kinds identical, including polar night, midnight sun and circumpolar bodies at Tromsø, and all 132 event times within **0.15 s** (limit 5 s). Regeneration byte-identical. See [event evidence](data/event-checkpoint.json). The refraction convention itself is not validated against observations; twilight thresholds (−6°, −12°, −18°) use the same search but have no reference comparison yet.

**Next gate.** Implement `IObservingEphemeris` on this chain (positions, trajectories, rise/set/transit with typed outcomes, observing night with −18° darkness), qualify the Mars and outer-planet centre supplements, measure mobile performance with the kernel, then migrate callers and remove Swiss.

### Phase 11 rise and set qualification

The active search bounds each time span with a residual rate limit and, near the horizon, a curvature limit. It refines strict crossings to 0.1 seconds. Confirmed crossings and unresolved spans coexist in the report. Neither a touch nor an unresolved span supplies a crossing, and the whole-window side is available only after a complete search. The legacy projection throws on an incomplete report. Daily event membership is start-inclusive and end-exclusive. Source coverage and the uncertainty of the chosen site and Earth rotation inputs are separate from numerical search completeness.

The new reference uses CSPICE `azlcpo` in ITRF93 for body targets and CSPICE aberration and Earth orientation for a fixed GCRS direction. The independent extrema search recovers a 185.4755 s solar crossing pair inside one of the former 600 s sample spans. Across 52 windows and 93 crossings there were zero topology mismatches. The largest differences were 0.119 s in measured ordinary cases, 4.251 s in measured grazing cases and 0.046 s in the separately reported predicted cases. In the UTC and assumed 0 m comparison, two grazing windows stayed indeterminate under the candidate uncertainty screen. The remaining 50 windows matched, with a largest difference of 0.517 s. These comparisons use the adopted mathematical horizon convention. See the [qualification ledger](data/astronomy-phase-11-event-qualification.json) and [offline reproduction commands](../scripts/ephemeris/README.md#phase-11-event-reference).

### Typed daily observing boundary

The active JPL daily-event adapter uses the qualified time and ground-site limits above. It checks the full observer and target chains in the kernel before searching. For the pinned target set it conservatively reserves a light-day of target emission coverage. Verified WGS84 height and the qualified 0 m assumption are identified separately in each computed result.

The event adapter searches the nominal residual and both edges of the 25″ uncertainty envelope. It accepts a crossing when the envelope brackets the same direction within 30 seconds, the bracket stays inside eligible coverage, and the derivative remains clear of the residual-rate allowance of 0.00002°/s. Each certified crossing can survive a disjoint unresolved span. A whole-day horizon state or certified absence requires full coverage and matching topology. The ordinary Greenwich case, a disjoint geometry fault, and a cutoff after sunrise are tested through the existing JPL provider. [Runtime contract](runtime-contracts.md#phase-11-daily-events).

### Qualified observing-night boundary

The site-aware JPL observing service qualifies a complete observer-local noon-to-noon frame before reporting a night or polar day. It applies the daily crossing uncertainty screen to the Sun's −0.8333° altitude and preserves a separately qualified preceding night before sunrise if the coming frame cannot be calculated. The London autumn transition matches both independent solar crossings in a 25-hour frame. A clipped frame remains unsupported and an unresolved search cannot establish polar day.

The same daily certification handles a stored fixed J2000 direction at −34′. The Greenwich and Quito comparisons use the reference's adopted mathematical horizon convention and the shared WGS84 height and UTC-as-UT1 policy. The fixed direction requires Earth reception coverage and uses its catalogue coordinates without proper-motion or parallax correction. See the [event qualification ledger](data/astronomy-phase-11-event-qualification.json) for inputs, comparisons and bounds.

### Qualified trajectory boundary

Sampled altitude curves for bodies and stored fixed directions use the same site, height, time and kernel checks as the qualified events. A curve covers its whole requested interval with a final sample exactly at the end. A curve that crosses a time-scale, Earth-rotation or target-segment limit is unsupported, and one failed or non-finite sample fails the curve. The curves add no new reference comparison. Body samples come from the position chain covered by the [position qualification ledger](data/astronomy-phase-11-qualification.json) for the ten solar-system targets. Fixed-direction samples use the direction path whose −34′ crossings the event ledger checks. That ledger does not compare the directions themselves. A recoverable kernel load failure clears only that attempt, and concurrent successful callers share one load. [Runtime contract](runtime-contracts.md#phase-11-trajectories-and-kernel-retry).

## Phase 11 acceptance record — 2026-12-04

**Reproduction.** Both Phase 11 references were regenerated on 2026-12-04 from verified inputs and match the committed fixtures byte for byte. The inputs were the bundled DE442s (32,701,440 bytes, SHA-256 `54d97562…323c`), `naif0012.tls`, `pck00011.tpc`, the dated NAIF Earth-orientation kernel `earth_000101_270227_261201.bpc` (5,172,224 bytes, SHA-256 `28a5b236…f882`) and the USNO `finals2000A.all` revision of 2026-11-26 (SHA-256 `341b5234…cfe4`). Each matched the hash recorded in the fixture. The environment was Python 3.14.6 with SpiceyPy 8.2.0 (CSPICE N0067), NumPy 2.5.4 and PyERFA 2.0.1.5, installed offline from wheels whose SHA-256 matched both the [README](../scripts/ephemeris/README.md#phase-11-position-reference) pins and the official PyPI digests. Both generators ran with `--verify-finals`. Fixture digests: position `ace473dc…fca1`, events `c00279b0…5a77`. The Dart validators then reproduced every number in the [position ledger](data/astronomy-phase-11-qualification.json) and the [event ledger](data/astronomy-phase-11-event-qualification.json) exactly.

**Source limitation found during reproduction.** NAIF published `earth_000101_270301_261203.bpc` on 2026-12-03 and withdrew the pinned `earth_000101_270227_261201.bpc`. Its URL and its comment file now return HTTP 404, and the Internet Archive holds no copy. The reproduction used a locally preserved copy whose bytes match the pinned hash. The fixture keeps the original URL, byte count and SHA-256, so a substituted file is rejected rather than silently used. A later regeneration needs that preserved copy. A newer kernel changes the reference and must be qualified as a new comparison.

**Typed routes against the references.** The comparisons above exercise the engine chain. The app's public typed calls are checked against the same fixtures in the Flutter suite:

- `getPositionForSite` on `JplAstroEngine`, for all 720 position cases at the reference's verified height, within the 20″ measured and 25″ predicted limits. The coordinate route with the assumed 0 m height stays within 25″ (`jpl_astro_engine_test.dart`).
- `dailyEvents` through `qualifiedObservingEphemerisProvider`, for every named-target civil and grazing day covering all ten NAIF targets. The test checks kinds, the 30-second timing allowance, absence, whole-day states and the indeterminate Arctic grazing day.
- `observingNightForSite` for the 25-hour London frame and `fixedDailyEvents` for the Quito fixed direction (5 seconds). Polar topology, a missing height, cutoffs inside the day and the across-DST civil day are covered separately (`jpl_observing_ephemeris_test.dart`).

**What the agreement supports.** Every comparison uses the same unmodified DE442s for both sides. It shows that the Dart site geometry, Earth rotation, light time, aberration and horizon search agree with independently implemented CSPICE geometry within the stated limits. It is model comparison, not observational validation. It says nothing about the accuracy of DE442s itself, the refraction convention, terrain, or what an observer sees at the horizon.

| Operation | Supported UTC range (end excluded) | Height | Measured against limit |
| --- | --- | --- | --- |
| Topocentric direction (`getPositionForSite`) | 2000-01-01 to 2027-05-20 (compared to 2027-02-27, bounded after; see the Phase 19 extension), plus DE442s reception and emission | Verified WGS84 from −600 to 10,000 m, or the recorded 0 m ground-site assumption | 8.84″ of 20″ (verified height), 9.99″ of 25″ (0 m), 0.43″ of 1″ with IERS UT1 |
| Daily rise and set (`dailyEvents`, `fixedDailyEvents`) | as above, over the observer's half-open civil day | as above | 0.40 s at the reference height and 0.52 s at 0 m, both of 30 s; 0.12 s of 5 s ordinary; 4.25 s of 25 s near grazing |
| Observing night, trajectories | as above, for the whole frame or interval | as above | No new comparison; built on the two rows above |
| Geocentric Moon phase (`getMoonPhaseInfo`) | 1972-01-01 to 2027-07-01, plus DE442s | Not used | Illumination within 1e-6 of CSPICE `phaseq` (earlier checkpoint) |

**Unsupported or unresolved, as the app reports it.** Dates outside the rows above are a typed unsupported date. The Earth-rotation end was 27 February 2027 when this record was written, 85 days after it; Phase 19 moved it to 20 May 2027 by a stated bound (see the extension below), so from 20 May 2027 every topocentric position, event, night and curve reads Date not supported until a newer Earth-orientation qualification ships. Heights outside the fallback domain need a verified height, and no source of verified ellipsoidal height exists yet. In the UTC and fallback-height comparisons two Arctic grazing windows stayed indeterminate, and the app keeps such slots indeterminate instead of inventing a time. Mars to Pluto use their system barycentres (offset at most 0.11″). Fixed directions use stored J2000 coordinates without proper motion or parallax.

**Not run in this record.** No simulator, physical-device or release-artifact run was made. Release timing and memory on a phone remain Phase 20 evidence. The 2026-10-12 release-artifact inspection is the latest evidence that no Swiss code ships. Since then the boundary test and a search of the tracked platform and dependency files found no Swiss import, dependency or symbol.

**Phase 19 extension — 2026-12-28.** The owner chose a bounded UTC-as-UT1 policy (decision EPH-MECHANISM) to extend the Earth-rotation end. The mechanism is a stated bound, not a new comparison against a kernel. Until continuous UTC takes effect on 20 May 2027 (BIPM CGPM 2026, Resolution 5), the UTC rule keeps |UT1 − UTC| below 0.9 s. That limits the hour-angle error to 13.54″, or 19.6″ with the 6.07″ height budget, inside the 20″, 25″ and 60″ limits declared in the Phase 11 ledger before this work. `scripts/ephemeris/check_ut1_utc_bound.py` checked 19,861 USNO `finals2000A.all` rows (revision of 2026-12-24) and found the largest value in the extension window to be 0.288 s on 2027-05-19. The Earth-rotation end is now 2027-05-20 UTC, end excluded. No position, event time or rise or set is claimed to be measured against a kernel after 2027-02-27; from that date to 2027-05-20 the claim is the bound. The UTC–TAI end, `LeapSeconds.verifiedUntil`, did not move and stays 2027-07-01: no IERS Bulletin C newer than number 72 existed on 2026-12-28. The mechanism cannot carry a later end, so the limit reopens on 2027-05-20. A later extension needs a measured comparison against a dated NAIF kernel or a UT1 data source. The Phase 11 ledgers and fixtures are not edited. Sources, hashes and maintenance are in the [extension ledger](data/astronomy-phase-19-extension.json).

## Fixed-sky records — 2026-12-19

Phase 16 adds time-dependent catalogue records beside the Phase 11 stored directions. The Phase 11 contracts are unchanged: the same site and height policy, UTC-as-UT1 Earth rotation, the −34′ event altitude, typed outcomes, and the exclusive Earth-rotation end, 2027-02-27 when this record was written (2027-05-20 since the Phase 19 extension above).

**Evaluated fields** (`FixedSkyInput` in `fixed_sky_astrometry.dart`): source and source identifier; ICRS right ascension and declination in degrees at a Julian epoch in TT; proper motion as mu alpha star (cos δ already included) and mu delta in mas per year; parallax in mas; radial velocity in km/s. Motion, parallax and radial velocity are nullable. A null, zero or negative parallax means the distance is unknown: no annual parallax is applied and radial velocity has no effect. Non-finite or out-of-bounds values are invalid input.

**Evaluation.** `fixedSkyDirectionAt` moves a position and velocity in ICRS built from the local east and north unit vectors, so cos δ is never divided out and the poles are not singular, then subtracts the observer's barycentric position when a distance is known. `TopocentricFrame.fixedSky` adds the same aberration and horizon steps as a stored direction. A record with no motion and no parallax is returned exactly as stored.

**Entry points.** `IFixedSkyObservingEphemeris` (an opt-in companion of the typed observing interface) gives a position, the civil day's events and an altitude curve on `JplObservingEphemeris`; `JplAstroEngine.getFixedSkyPositionForSite` gives the same position through the engine. Every sample evaluates the direction at its own instant. The Object detail events and graph find a listed star's record by its seed id; an ephemeris without the companion serves the stored direction.

**Reference.** IAU SOFA `iauPmsafe` and `iauAtco13` with refraction off agree within 0.029″ over 304 positions and within 0.033 s over 44 rise and set crossings (limits fixed beforehand: 0.1″ and 1 s). This is model agreement under the app's UT1 = UTC policy, not accuracy of a catalogue record. Since 2026-12-20 the M31, M42 and M45 centres are OpenNGC v20260501 positions (CC BY-SA 4.0). Records, sources, tolerances and limits: [fixed-sky qualification](fixed-sky-qualification.md).

Events (Moon phases, equinoxes and solstices so far) are found on this same chain; their types, coverage, conventions and the USNO reference they are checked against are in [celestial events](celestial-events.md).

## Per-family support and examples — 2026-12-20

What each family computes today, and its open gates. No new family has an app screen.

| Family | Operations | Validity | Evidence | Open |
| --- | --- | --- | --- | --- |
| Listed stars, deep-sky centres, constellations | Position, civil-day events, altitude curve | 2000-01-01 to 2027-05-20, end excluded (2027-02-27 when written; see the Phase 19 extension) | IAU SOFA, 0.029″ and 0.033 s ([record](fixed-sky-qualification.md)) | Parallax, radial velocity, binary motion, source of the constellation directions |
| Sun, Moon, planets, Pluto | Unchanged Phase 11 operations | As the acceptance record | CSPICE | As the acceptance record |
| Moons of other planets | Identity only; position and events unsupported | None | Listing only ([directory](natural-satellite-directory.md)) | No kernel or model |
| Comets and asteroids | Position, civil-day events, estimated magnitude from one SBDB orbit | 365 days either side of the element epoch, with the refusal rules | CSPICE (algorithm) and JPL Horizons, at most 0.094° ([record](small-body-qualification.md)); bar 0.5° | Orbits with old epochs read unsupported, many comets among them |
| Artificial satellites | SGP4/SDP4 position and geometric passes, refused in the product | No element-age limit for any class | Published cases and a CSPICE/ERFA chain: implementation only ([record](satellite-qualification.md)) | Element age, a tolerance tighter than 0.5°, verified height for low orbits |

Agreement with these references is agreement between models. No row was checked against an observation of the sky.

The website's Planets and the sky page shows one example case per situation in React and Flutter, from [the shared vectors](data/observing-family-vectors.json). They hold public and made-up inputs only. The Flutter example reads the app's typed outcomes; the TypeScript port computes catalogue motion, two-body motion, magnitudes, aberration and the horizon steps from inputs the app exports, and agrees within 1e-7 degrees. It ports neither the close-approach rule nor SGP4. No satellite pass is shown as computed.

## Required acceptance sequence

1. Freeze input/output conventions: canonical target/centre, UTC input and explicit internal time scales, frame and epoch, observer elevation provenance, geometric/apparent coordinates, refraction policy, event horizon definition and typed unavailable/no-event outcomes. Resolve the catalogue identity and observer contracts rather than introducing parallel ones.
2. Pin chosen data/library versions, original URLs, SHA-256, byte counts, coverage, required notices and rollback. Establish per-family validity/accuracy tables before comparing implementations.
3. Store independent reference outputs with full request/response provenance. Cover Sun/Moon/planets, fixed objects and each additional declared family separately; include date boundaries, longitude wrap, DST, polar cases, high elevation and missing inputs. Scripted Sun tests verify interval logic only; Swiss parity is not independent accuracy evidence.
4. Implement behind the neutral boundaries; propagate unavailable/unsupported outcomes. Verify position, illumination and event calculations separately, then Home/Forecast/catalogue flows and offline behaviour.
5. Remove Swiss adapters, imports, initialization, package/assets and native linkage. Regenerate platform dependencies and inspect clean release artifacts. Only then mark B6/D2 removal complete.

Historical checks for the first boundary step: 616 Flutter tests passed, 31 skipped; application analysis 869 findings with zero errors; website consistency check passed (53 mirrors). These are refactor checks, not JPL accuracy or release acceptance.

## App wiring and Swiss removal — 2026-10-12

**Engines.** `JplObservingEphemeris` and `JplAstroEngine` implement the two app interfaces on the bundled kernel (`BundledKernel.shared`, one reader per process, a failed load retried by the next caller). Rise, set and transit fall on the place's local civil day; transit is a golden-section refinement of the highest 10-minute sample. Mars to Pluto use system barycentres: offset from Earth measured or estimated at most 0.11″ ([bound](data/barycentre-offset-bound.json)). Height is 0 m on WGS84 because the interfaces carry no ellipsoidal height; for the Moon from a 3 km site that is under 2″.

**Magnitudes and Moon.** `visual_magnitude.dart` ports the Astronomy Engine 2.1.19 formulas (MIT; notice in `NOTICE`): within 0.05 mag of Astronomy Engine on the reference set, Moon phase angle within 0.05°. Ranking grade, not photometry. Moon illumination is (1 + cos i)/2 from the light-time-corrected phase angle, within 1e-6 of CSPICE `phaseq`.

**Night logic.** The noon-to-noon observing-night selection moved out of the Swiss class into pure functions that take a Sun-altitude curve. The twelve scripted edge cases (DST, a sunset after midnight, frame edges, polar transitions, events beyond the frame) run against them; event instants agree within the 0.1 s bisection precision.

**Removal.** Deleted: the Swiss service and its mobile/web shims, `AstroEngineImpl`, `legacy_swiss_body.dart`, and seven Swiss-only tests (always skipped for want of the native library, or checking Swiss identifiers). `sweph` is gone from `pubspec.yaml`, the resolved lockfile, both Pod lockfiles and the Linux/Windows plugin registrants. Fakes and generated mocks implement `IObservingEphemeris`. `main.dart` had the Swiss initialisation commented out, so the old position engine always failed; this is the likely cause of the empty highlights.

**Checks.** Full suite **757 passed, 12 skipped, 0 failed** (the skip count fell from 31 with the removed native-only tests). No analyser errors in `lib`, `test` or `scripts`.

**Simulator (iPhone 16 Pro, iOS 18.6, debug build).** Kernel load 205 ms. Process resident memory 584 MB with Home open; a debug-build figure with no Swiss baseline, so not a measured cost of the kernel. Home showed London on 2026-10-12 with sunrise 07:18, sunset 18:13 and a 3% waxing crescent, consistent with the almanac. Highlights were below the fold and not inspected. Release-mode timing on a physical device is still to measure.

**Release artifacts, 2026-10-12.** `flutter build apk --release` and `flutter build ios --release --no-codesign` both succeed. Neither contains a Swiss file, framework or native library, and `strings` finds no `swe_calc`, `sweph` or `swisseph` in any Android `.so` (arm64) or in the iOS `App` and `Runner` binaries. DE442s is present once, 32,701,440 bytes. **B6/D2 removal is complete in code, dependencies and release artifacts.**

**Separate release blocker, found and fixed the same day.** The first release builds were 827.8 MB (APK) and 2.39 GB (iOS app), not because of the kernel: `pubspec.yaml` bundled the whole `assets/db/` directory, where the zone pipeline wrote its outputs (`zones.db`, 750 MB, and 148 `zones_part*.sql` files for D1), 2.1 GB of git-ignored local data. The app never reads them: zones come from the Cloudflare Worker (D1 lookups, R2 download), cached in Hive. `assets/maps/` (three images, 15.7 MB) was also bundled and is read only by scripts and dev tests through file paths. The fix bundles only `assets/db/astr.db` (the 32 KB catalogue), drops `assets/maps/`, and moves the pipeline output to the git-ignored `data/zones/`. Rebuilt: **APK 129.5 MB** (three ABIs in one file; per-device Play splits are smaller), **iOS app 78.0 MB**. Neither contains zone data or map images.
