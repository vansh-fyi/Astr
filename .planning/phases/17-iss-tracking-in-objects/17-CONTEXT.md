# Phase 17: ISS tracking in Objects - Context

**Gathered:** 2026-12-20
**Status:** Ready for planning

<domain>
## Phase Boundary

One canonical ISS object inside the existing Objects flow (ISS, International Space Station, NORAD 25544; one Recents slot): observer-relative altitude, azimuth/direction and range at the shared instant, and upcoming passes, separating geometric from likely visible ones. No map, AR, notifications, background service or tracker tab (ISS-01..04).

Phase 16 already built SGP4/SDP4, the pass search, the CelesTrak client and the orbit cache. Every ISS request is refused today because no element-age limit is measured and no verified observer height exists. Closing both is part of this phase.

</domain>

<decisions>
## Implementation Decisions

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

</decisions>

<canonical_refs>
## Canonical References

**Downstream agents MUST read these before planning or implementing.**

### Scope and requirements
- `.planning/ROADMAP.md` Phase 17 and the mandatory completion gate
- `.planning/REQUIREMENTS.md` ISS-01..04, CAT-06
- `docs/twilight-and-iss.md` section 2 only
- `docs/catalogue-spec.md` s9 (observing contract, ISS tracking), s5 (lookup routing)

### Orbit, limits, providers
- `docs/satellite-qualification.md` — predeclared thresholds, element-age rules, open gates
- `docs/orbit-provider-contracts.md` — CelesTrak policy, stop and cadence behaviour
- `docs/observing-reference-inputs.md` — capture method, the unmet matched window
- `docs/runtime-contracts.md` — data envelope, orbit solutions, cache ownership
- `.planning/phases/16-per-family-observing-support/16-CONTEXT.md` D-06..D-11

### Design and documentation
- `website/AGENTS.md` — website-first components and design rules
- `website/content/planets-sky.mdx` — science page

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- `lib/core/engine/ephemeris/sgp4_propagator.dart` — SGP4/SDP4
- `lib/features/catalog/data/services/satellite_observing.dart` — position and geometric passes; `qualifiedElementAge` is empty
- `lib/features/catalog/data/repositories/celestrak_orbit_client.dart`, `orbit_solution_repository.dart`
- `lib/features/catalog/presentation/providers/catalogue_observing_provider.dart`
- `lib/core/providers/astronomy_observer_site_provider.dart` — `verifiedAstronomyHeightProvider` returns null
- `lib/features/dashboard/data/datasources/open_meteo_weather_service.dart` — already parses `elevation`
- `lib/features/catalog/presentation/screens/object_detail_screen.dart` — identity, rise/set cells, one-pill pattern

### Established Patterns
- Typed refusals carry a cause; a refused request is never an empty pass list
- No illumination or visibility classification exists yet; Phase 17 adds it
- Satellite brightness stays unknown

### Integration Points
- No screen uses the observing contract yet; the detail screen and catalogue repository are where the ISS surfaces
- Current screens read a hard-coded catalogue list, so ISS identity and aliases must be added to the lookup path

</code_context>

<specifics>
## Specific Ideas

No further references; the choices above are the direction.

</specifics>

<deferred>
## Deferred Ideas

None — discussion stayed within phase scope.

</deferred>

---

*Phase: 17-iss-tracking-in-objects*
*Context gathered: 2026-12-20*
