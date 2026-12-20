# Phase 17: ISS tracking in Objects - Research

**Researched:** 2026-12-20  
**Domain:** ISS trajectory qualification, observer height, pass visibility, and Objects integration  
**Confidence:** High for source format and existing contracts. Conditional for physical orbit accuracy, height eligibility and live retry permission.

<user_constraints>
## User Constraints (from CONTEXT.md)

### Trusting the orbit
- **D-01:** Set the element-age limit by measurement: dated CelesTrak captures compared against NASA's public ISS trajectory (OEM) files. Research those files first (accuracy, terms, update cadence, manoeuvre handling). Captures need several dates (Phase 16 rule: at least three, three days apart), so start early. The Phase 16 threshold rules stand; predeclare before comparing.
- **D-02:** If the NASA files cannot support the measurement, **stop and ask the owner**. No assumed limit and no unproven predictions ship without that decision.
- **D-03:** Manoeuvres: a short note that station manoeuvres can shift pass times, with the orbit date shown; newer data replaces predictions. No jump detection.
- **D-04:** CelesTrak refusal: after a server error (500/503) the app retries by itself after about 24 hours; other non-200 answers stay stopped until an app update. No Retry button for this stop. Saved orbit keeps working inside its limit meanwhile. This changes the Phase 16 behaviour (stop never lifts by itself) and `docs/orbit-provider-contracts.md` must record it, including that no person investigates before the retry.

### Observer height
- **D-05:** Height comes from the ground elevation in the Open-Meteo response the app already fetches, for GPS and map-picked places alike, usable offline once saved. Research must confirm it is accurate enough to count as verified (datum, error budget).
- **D-06:** No elevation held: position and passes are `--:--` with the (i) pill and a short reason. Never assume sea level.

### ISS page and pass list
- **D-07:** The detail page leads with the **next likely visible pass** (start time, maximum altitude, direction), then live position, then the pass list.
- **D-08:** The list reaches as far as predictions are trusted (age limit, at most 10 days) and says where it ends.
- **D-09:** Likely visible passes show first. A "Show all passes" control reveals the others, each with why it cannot be seen.
- **D-10:** Pass row: day, start time, maximum altitude, start-to-end direction (such as SW to NE); expands to peak time, end time and directions.

### Likely visible
- **D-11:** ISS sunlit and the sun at least **6 degrees** below the observer's horizon (twilight counts).
- **D-12:** The pass must reach at least **10 degrees** altitude. Lower passes sit under "Show all passes" with "very low" as the reason.
- **D-13:** Cloud never removes a pass: the row shows forecast cloud cover, or says weather is unknown.

### Claude's Discretion
- Earth-shadow model, how a partly shadowed pass is timed and labelled, live-position update rate, loading and no-pass states and copy (within the standing `--:--` plus one pill rule).
- Whether supplying weather elevation as verified height would change other calculations; if it would, scope it or surface it to the owner.

## Deferred Ideas

None — discussion stayed within phase scope.

</user_constraints>

## Summary

NASA/JSC TOPO publishes an independent, downloadable ISS trajectory with UTC states in Earth-centred EME2000 and documented manoeuvres. It can support a matched-source comparison. Its projected arc cannot, by itself, establish the error of Astr's ISS position relative to the physical station. Three matched element captures and defensible reference uncertainty are still needed. Gate numerical qualification before enabling live output and invoke D-02 if the OEM evidence cannot support the existing thresholds. [NASA trajectory product](https://www.nasa.gov/spot-the-station/), [TOPO accuracy briefing](https://ntrs.nasa.gov/api/citations/20240004296/downloads/2024_April_POIWG_TOPO_revB_final.pdf), [qualification rules](../../../docs/satellite-qualification.md#3-predeclared-limit-rules).

Open-Meteo already supplies a retained weather elevation. Its DEM basis requires horizontal and vertical provenance, an EGM2008-to-WGS84 conversion, and a site error budget. CelesTrak's policy requires reporting non-200 responses for human investigation, so D-04 needs explicit policy resolution before its live automatic retry ships. [Open-Meteo forecast documentation](https://open-meteo.com/en/docs), [Copernicus DEM](https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM), [CelesTrak usage policy](https://celestrak.org/usage-policy.php).

## Architectural Responsibility Map

| Capability | Primary tier | Secondary tier | Rationale |
|---|---|---|---|
| ISS aliases, navigation and Recents | Client catalogue | Owned storage | One canonical ID through the existing Objects lookup/open route |
| TOPO comparison and height qualification | Offline validation tools | Source ledger and evidence | No NASA OEM dependency in the app |
| GP requests and refusal/recovery | Native provider client | Persistent policy store and owned orbit cache | Single flight and provider-global stop remain separate from scientific age |
| Observer position and pass visibility | Client observing service | Existing astronomy and satellite engines | Evaluate the same place, height, instant, timezone, and accepted solution |
| Cloud context | Existing weather forecast | Screen presentation | Forecast eligibility annotates rows without driving classification |
| ISS detail content | Shared React and Flutter components | Objects detail screen | Reuse website design roles, then mirror and integrate |

<phase_requirements>
## Phase Requirements

| ID | Requirement | Research support |
|---|---|---|
| ISS-01 | One ISS identity and Recents slot | Normalise aliases onto native NORAD identity and existing ownership entry point |
| ISS-02 | Local tracking at shared observer and instant | Reuse SGP4, explicit frames, validated height and clock keys |
| ISS-03 | Local pass times and visibility context | Extend existing pass search with a separately verifiable visibility interval |
| ISS-04 | Separate orbit epoch and fetch freshness, explicit failure states, independent validity | Matched NASA/CelesTrak qualification and policy/cache boundaries |
| CAT-06 | Preserve bounded canonical Recents and owned eviction | Test search, open, restart and in-flight eviction across aliases |
</phase_requirements>

## Project Constraints (from AGENTS.md)

- Respect the phase order in `docs/next-steps.md`, runtime contracts, website design system and handoff.
- Use website-first tokenised components and byte-identical Flutter mirrors. Follow the website verification sequence and review desktop and narrow screenshots. Exercise app UI and science with Flutter analysis and tests. Report any step left unrun.
- Keep website and app changes in separate commits. Keep `.planning` and the owner's `CLAUDE.md` out of staging.
- Keep the feature in the existing Objects route. Broader catalogue discovery belongs to Phase 18.

## Standard Stack

Reuse Flutter, Riverpod, the native HTTP clients and Hive cache, the current catalogue identity/open flow, SGP4/SDP4 and verified solar ephemeris. Use Phase 16's CSPICE/ERFA Python comparison suite and existing independent fixtures. Flutter tests were not run in research. Node v25.8.2 and Python 3.14.6 were available. The sandboxed Flutter version probe could not write the SDK engine stamp. Use the repository's pinned validation environment for the ephemeris tools and run the test commands at execution. No package installation is proposed. [Existing reference tool dependencies](../../../scripts/ephemeris/requirements.txt), [runtime contracts](../../../docs/runtime-contracts.md#orbit-solutions-phase-16-plan-06).

## D-01 and D-02: qualify the NASA reference before measuring the age limit

- NASA identifies this as its TOPO operational estimated trajectory, updated about three times weekly, with 15-day span, 4-minute coasting spacing, 2-second spacing in reboosts and manoeuvre comments. A bounded inspection of the [public OEM text endpoint](https://nasa-public-data.s3.amazonaws.com/iss-coords/current/ISS_OEM/ISS.OEM_J2K_EPH.txt) returned `ORIGINATOR     = NASA/JSC/FOD/TOPO`, `OBJECT_ID            = 1998-067-A`, `CENTER_NAME          = Earth`, `REF_FRAME            = EME2000`, and `TIME_SYSTEM          = UTC`, generated 2026-12-18 16:54 UTC with usable coverage 2026-12-18 12:00 to 2027-01-02 12:00 UTC. It did not establish a state uncertainty from the inspected header. Analyses should check each complete input and retain its declared time, frame, covariance/accuracy information if provided, usable bounds and manoeuvre metadata. [NASA product](https://www.nasa.gov/spot-the-station/), [CCSDS OEM standard](https://www.nasa.gov/wp-content/uploads/2017/12/orbit_data_messages.pdf).
- Published archive example is labelled `us-pd`, and NASA states the current trajectory is for public use. Record terms for each matched source and keep raw OEMs in the local input ledger for the comparison. CelesTrak raw or derived restricted fixtures stay local per the repository's policy and owner decision. No runtime TOPO requests. [NASA dated archive](https://data.nasa.gov/dataset/iss-coords-2022-02-13), [input ledger](../../../docs/observing-reference-inputs.md).
- NASA's TOPO briefing distinguishes a 15-day console product from its separate eight-week planning product. The briefing's ±6-minute figure is for the latter at three weeks and is not a numeric accuracy bound for the public OEM. Drag and changed or unplanned burns can separate OEM releases and the actual trajectory. Capture release revisions and measure overlapping near-release arcs against earlier projections as an uncertainty diagnostic. Overlap estimates disagreement between releases, so use lead/lag provenance and obtain an adequately bounded near-epoch/reconstructed reference or equivalent flight-dynamics evidence before interpreting the residual as physical accuracy. If that cannot be established, D-02 requires an owner decision. [TOPO briefing](https://ntrs.nasa.gov/api/citations/20240004296/downloads/2024_April_POIWG_TOPO_revB_final.pdf).
- Predeclare epoch selection, coverage of both signs of age, test cadence, stable interval and manoeuvre cases, rejected comparisons, and uncertainty treatment before computing scores. Capture at least three actual CelesTrak element sets on dates at least three days apart, with independently usable matching OEM timestamps. A publication date or repeated identical elements does not provide distinct propagations. Reuse local captures if they meet these checks. Keep timestamp, URL, SHA-256, element epoch, object ID and measured spans in the ledger. Require adequate overlap for every tested candidate rather than treating an unsampled bin as passing.
- Propagate CelesTrak mean elements with the existing Dart SGP4, independently transform EME2000 and TEME into a common frame for the same UTC instant, and compare at native OEM samples first. Preserve position in km, velocity in km/s. Use independent transformation and verification on the Phase 16 frame fixtures. For pass-time comparison, validate interpolation from OEM positions/velocities by withheld samples and never interpolate across manoeuvre/discontinuity or outside a usable section. Report geometry implementation error separately from physical/orbit predictive error.
- Preserve the Phase 16 candidate windows (1, 2, 3, 5, 7, 10 and 14 days), strict worst-sample criterion `atan(position error / perigee altitude) ≤ 0.25°`, inclusive symmetric age, and Phase 16 implementation tolerances. Reserve reference uncertainty explicitly in the error comparison. The published class rule also requires two independent reference objects per class. A single ISS study can establish an identity-specific result and cannot populate the general near-Earth class limit. Propose an explicitly documented ISS-only age entry keyed to NORAD 25544 with the same metric/dates, with the owner resolving the scope if the existing two-object rule is intended to bind even product-specific limits. Keep unrelated near-Earth and deep-space refusals. If no eligible candidate window passes or the NASA source cannot support the comparison, stop at D-02. [Existing acceptance rules](../../../docs/satellite-qualification.md#3-predeclared-limit-rules).

## D-04: provider rule and cache boundary

The official policy requires requests to stop on any non-200 and to report the error to a human for investigation. It also names a minimum of 15 minutes of stopped requests for 500/503. About 24 hours meets that minimum, while silent automatic recovery without human investigation does not fulfil the stated investigation rule. Document the discrepancy in the provider contract and gate enabling live D-04 recovery on written provider clarification or an owner-approved compliant interpretation supported by the provider's policy. Design and exercise recovery using a fake server and clock pending that decision. [CelesTrak policy](https://celestrak.org/usage-policy.php), [existing provider contract](../../../docs/orbit-provider-contracts.md#request-discipline-1).

A recovery decision belongs in the existing durable provider-global stop record. On permitted foreground demand after the deadline, allow one single-flight attempt, including across concurrent routes. Repeated 500/503 restarts the wait. Other non-200 stays stopped until the specified app update boundary. Preserve unknown/legacy record behaviour conservatively and test restart, lost writes and queue clearing. No retry UI or background timer is needed. Keep saved elements eligible within scientific age even during a stop, and keep fetch time and epoch distinct. [Orbit repository](../../../lib/features/catalog/data/repositories/orbit_solution_repository.dart), [runtime contracts](../../../docs/runtime-contracts.md#orbit-solutions-phase-16-plan-06).

## D-05 and D-06: verified observer height

Open-Meteo's response elevation is the downscaling elevation from a 90 m DEM by default and can be overridden. It reports weather grid coordinates as a separate output. Verify that the exact current unoverridden request uses the requested site's DEM elevation before promoting it. The Copernicus GLO-90 surface model uses EGM2008 heights and publishes <4 m absolute vertical error at 90% linear confidence. This is a population statistic. At a given site, cliffs, canopy/buildings, coastline, a mismatched coordinate and actual height above the terrain can produce additional error. [Open-Meteo forecast](https://open-meteo.com/en/docs), [Open-Meteo elevation source](https://open-meteo.com/en/docs/elevation-api), [Copernicus vertical accuracy](https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM), [Copernicus surface model description](https://registry.opendata.aws/copernicus-dem/).

Apply `h = H + N`, where `H` is EGM2008 orthometric surface height and `N` the geoid undulation to WGS84. Use a documented, licensed, offline-capable model with checked fixtures if bundling a grid. Predeclare direction, range and pass-timing allocations versus the Phase 16 evidence. Using only its angle allocation of 0.1° as an outer example at 400 km yields roughly 0.7 km tolerated height error near closest approach, but that is not an eligibility criterion and tighter range/timing allocations must also be demonstrated. Validate end-to-end against independent WGS84 sites in flat, urban, steep, coastal, negative-height and high-altitude scenarios. Specify refusal at uncertain terrain and absent source/provenance. [GeographicLib geoid conversion](https://geographiclib.sourceforge.io/html/GeoidEval.1.html), [Phase 16 site-height rules](../../../docs/satellite-qualification.md#3-predeclared-limit-rules).

The current weather path preserves the elevation under `grid.elevationM`, and `observerElevationProvider` exposes it from the retained forecast. `ObserverElevation` explicitly models mean-sea-level height and `verifiedAstronomyHeightProvider` currently ends in `=> null`. Reuse a correctly keyed source with stable terrain retention for GPS and map-picked places. Keep unrelated astronomy height and existing extinction behaviour scoped, track source/version/site through cache keys, and reject superseded async results. Old records missing datum/site provenance can remain weather-only. Use existing retained data when eligible; if the forecast envelope drops expired weather, give verified site height its own existing-location-owned retention rule with explicit lifetime instead of claiming every cached forecast lasts indefinitely. Missing, ambiguous or unsupported height flows to D-06's `--:--` and one reason pill. [Weather observer elevation provider](../../../lib/features/dashboard/presentation/providers/weather_provider.dart#L235), [observer elevation entity](../../../lib/features/context/domain/entities/observer_elevation.dart), [site provider](../../../lib/core/providers/astronomy_observer_site_provider.dart#L9).

## Architecture Patterns and Failure Cases

1. Trace alias lookup to one canonical identity and the actual Objects detail route, with Recents ownership recorded before orbit retention. Avoid a parallel tracker route or broad dataset refresh. Review [catalogue lookup routing](../../../docs/catalogue-spec.md#5-lookup-contract) and [canonical identity](../../../lib/features/catalog/domain/identity/object_id.dart).
2. Reuse the typed observing outcome and `SatelliteObserving` geometry. Current-time UI ticks should advance position locally only, with the manual instant pinned. Pass computation should key to eligible orbit, site, window and observing context, not the time label's refresh tick. Clip to the minimum of 10 days, both absolute epoch bounds, and verified UTC/Earth rotation bounds. Empty success and typed failure stay distinct. Label clipping at either end, and format each real event using the selected site's timezone at that event's instant. [Satellite service](../../../lib/features/catalog/data/services/satellite_observing.dart), [runtime contracts](../../../docs/runtime-contracts.md).
3. Classify over intervals, not just at geometric peak. Keep one geometric pass with clipped start/end, maximum altitude and directions. Determine a non-empty overlap where solar-disc illumination qualifies, observer geometric Sun altitude is at most −6°, and usable altitude reaches at least 10°. Record the chosen interpretation of the 10° gate, and exercise a case where the geometric peak and lit segment are separated. Test deterministic reasons for eclipsed, too-bright, low, mixed constraints and unsupported Sun calculation. Use a documented finite solar-disc umbra/penumbra policy and one common Earth-centred frame for ISS and Sun. Root/refine transitions and test short lit intervals and exact boundaries. Forecast cloud contextualises the visible or peak period under normal eligibility and never removes a pass. Keep unknown brightness/weather explicit. [ISS acceptance](../../../docs/twilight-and-iss.md#2-iss-tracking-within-objects), [catalogue observing contract](../../../docs/catalogue-spec.md#9-astronomy-and-visibility-contract).
4. Lead with the next likely visible pass, then position, then the pass list. Show coverage end, element epoch, retrieval freshness and manoeuvre note. Collapsed rows give day, start, max altitude and direction; expanded rows give peak, end and directions. Show remaining passes via the existing shared control pattern with a textual cause, including in red mode. Extend documented components before screen code, with source-backed React/TypeScript and Flutter examples for qualified, mixed and refused states. [Design rules](../../../website/AGENTS.md), [science page](../../../website/content/planets-sky.mdx).

## Validation Architecture

| Requirement | Fast execution feedback | Additional acceptance evidence |
|---|---|---|
| ISS-01, CAT-06 | `flutter test --no-pub test/features/catalog/domain/identity test/features/catalog/data/owned_cache/catalogue_recents_test.dart test/features/catalog/presentation/screens/object_detail_screen_test.dart` | Alias search through actual route, one slot after restart, one eviction and no late writes |
| ISS-02 | `flutter test --no-pub test/features/catalog/data/services/satellite_observing_test.dart test/features/dashboard/presentation/providers/observer_elevation_provider_test.dart test/core/engine/ephemeris/observer_layer_test.dart` | New independent height fixtures, frame/position vectors, shared clock and site races, unsupported/outside dates |
| ISS-03 | `flutter test --no-pub test/features/catalog/data/services/satellite_observing_test.dart test/features/catalog/presentation/screens/object_detail_screen_test.dart` | New illumination/transition fixtures, local midnight/DST, qualified empty versus refusal, accessibility and narrow/desktop review |
| ISS-04 | `flutter test --no-pub test/features/catalog/data/repositories/orbit_provider_client_test.dart test/features/catalog/data/services/catalogue_orbit_integration_test.dart` | Locked matched-window replay, durable fake-clock 500/503/other refusal tests, offline old data, update after newer epoch, provider compliance gate |

Add tests in the existing files for changed contracts and a separate reference comparator when existing fixtures cannot express this comparison. Run short focused tests per implementation task and the whole affected Flutter suites and analysis before UAT. Keep the full plan's physical qualification and licensed capture acquisition distinct from fast offline tests. Website sequence is typecheck, lint, webpack build, Turbopack build, static check and prod HTTP check, with `node website/scripts/sync-source.mjs --check` and real screenshots for changed visuals. Build/test commands here are execution candidates, not results.

## Security Domain

ASVS input validation and service communication apply at the GP CSV, OEM source ingestion, site elevation and persistent cache boundaries. Retain exact provider/format/identity allowlists, finite numeric limits, bounded reads and verified UTC; reuse authenticated HTTPS and existing digest integrity checks. Validate requested NORAD against fetched records, reject unsupported identities and stale ownership generations, limit request and pass ranges, and keep precise observer location out of GP requests and diagnostics. The feature adds no authentication or session layer. [Provider contract](../../../docs/orbit-provider-contracts.md), [runtime cache ownership](../../../docs/runtime-contracts.md).

## Open Gates

- **Orbit reference**: public source format and availability confirmed. Qualified uncertainty, full matched samples, and a real measured age window remain open. D-02 controls a failed qualification.
- **Scope of qualification**: preserve the two-object class-wide gate and obtain an explicit place in the contract for an ISS-only result before enabling it.
- **Observer height**: datum mismatch is demonstrated. Source-to-site correspondence, conversion evidence and acceptance budget must pass before treating weather elevation as verified.
- **Provider retry**: maintain fail-closed live requests until the policy conflict is resolved. Forecast and fake-clock work can proceed independently.

