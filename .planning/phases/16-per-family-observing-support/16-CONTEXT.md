# Phase 16: Per-family observing support - Context

**Gathered:** 2026-12-19
**Status:** Ready for planning

<domain>
## Phase Boundary

Complete launch-family computation with independent validity and accuracy evidence (CAT-07; roadmap D2 remaining families). Families: stars and deep-sky, planets and natural satellites, comets and asteroids (including near-parabolic and hyperbolic cases), public artificial satellites. The completed JPL planetary backend is preserved.

Includes the live orbit-data fetching needed by the orbit-based families (D-09). Not in this phase: ISS screens, pass visibility (sunlit, observer darkness, weather) and ISS identity/Recents behaviour (Phase 17); catalogue search, object-detail rebuild and new-family screens (Phase 18); device qualification (Phase 20).

</domain>

<decisions>
## Implementation Decisions

### Natural satellites
- **D-01:** Moons of other planets are listed and searchable with **position declared unsupported** and a reason. They may link to the parent planet as a separate, clearly named object; the parent's position is never shown as the moon's. No new satellite kernels and no live Horizons positions. Earth's Moon is unaffected.

### Comets and asteroids
- **D-02:** Accuracy bar is **about half a degree** (naked-eye finding), not the planets' 1 arcminute. State the limit on the science page. Supported date spans follow from reference comparisons against this bar.
- **D-03:** Outside the proven limit (orbit too old, or date too far from it) show **no position and no rise/set**: `--:--` with the (i) pill giving a short reason. Object details stay visible. No "approximate" positions.
- **D-04:** A fetched orbit solution **works offline** while it stays inside the limit; show when it was fetched. Saved orbits are temporary object data under the existing 40-object Recents and ownership-generation rules.
- **D-05:** Provide an **estimated magnitude, labelled as an estimate**, where JPL supplies the parameters; otherwise unknown. Never invent one.

### Artificial satellites
- **D-06:** **All orbit types** are supported: near-Earth SGP4 and deep-space SDP4, for any satellite with current CelesTrak data, each checked against published reference cases.
- **D-07:** Compute **position and passes** (rise, peak, set) as one general pass calculation that Phase 17 reuses for the ISS. Visibility classification stays in Phase 17.
- **D-08:** Stale data follows the comet rule (D-03, D-04): past the element-age limit, or decayed, show `--:--` with the reason; saved elements work offline until then.
- **D-10:** The satellite tolerance is **not** the half-degree comet bar: it is **tighter and set by the reference tests**, with the element-age limit shortened to match. Publish the measured tolerance.

### Phase reach
- **D-09:** **Build the live fetching in this phase** (JPL SBDB for comets and asteroids, CelesTrak for satellites) with caching, back-off and error handling. Live-only: Astr hosts and publishes none of it.
- **D-11:** Current screens show new results **only for objects already listed** (stars and deep-sky get the improved astrometry). New families ship as engine, science pages and source-backed examples; their screens come in Phases 17 and 18.

### Claude's Discretion
- Fixed-sky astrometry (proper motion, parallax, epochs, frames) for stars and deep-sky.
- Propagator choice for comets and asteroids (two-body is not automatically adequate, spec s9), reference sources and fixtures, the satellite tolerance and age-limit numbers (D-10), adapter shapes and how the two `IAstroEngine` contracts converge, web-build strategy.

</decisions>

<canonical_refs>
## Canonical References

**Downstream agents MUST read these before planning or implementing.**

### Scope and contracts
- `.planning/ROADMAP.md` Phase 16 and the mandatory completion gate; Phase 17 for the ISS boundary
- `.planning/REQUIREMENTS.md` CAT-07 (ISS-01..04 and CAT-08 consume this phase)
- `docs/catalogue-spec.md` s2 (coverage per family), s9 (astronomy, small bodies, ISS, validation), s11 (rights), s12 (release fixtures: hyperbolic orbit, unsupported moon kernel, stale/decayed elements, upstream failure)
- `docs/astronomy-replacement.md` — JPL chain, frames, time, Earth orientation, typed events, remaining fixed-object gaps
- `docs/runtime-contracts.md` "Common data envelope", "Cache ownership"
- `docs/twilight-and-iss.md` (ISS section)

### Prior decisions
- `.planning/phases/11-astronomy-contract-completion/11-CONTEXT.md` — event outcomes, horizon, height, time and date support
- `.planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-CONTEXT.md` — D-01 live-only rule, D-12 capability sets
- `.planning/phases/15-catalogue-artifacts-and-owned-caches/15-CONTEXT.md` — Recents ledger and owned caches
- `docs/data/catalogue-source-matrix.json`, `docs/catalogue-source-questions.md` — JPL SBDB and CelesTrak are live-only, uncleared

### Docs pipeline
- `website/AGENTS.md` — website-first components and science pages
- `website/content/planets-sky.mdx` — existing science page for positions

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- `lib/core/engine/ephemeris/` — time scales, Earth orientation, geodetic site, light time, aberration, topocentric, horizon events
- `lib/features/astronomy/domain/services/i_observing_ephemeris.dart` and `lib/features/astronomy/data/jpl_observing_ephemeris.dart` — typed, site-qualified observing boundary; `fixedDailyEvents` / `fixedTrajectory` serve stored J2000 directions
- `lib/features/astronomy/domain/entities/astronomy_outcome.dart` — typed absence, unsupported and failure outcomes
- `lib/features/catalog/domain/identity/capability.dart` — `ObjectCapabilities` with `ValidityLimit` and `CapabilityAbsenceReason`
- `lib/features/catalog/data/owned_cache/` — Recents ledger and owned-cache eviction
- `lib/features/dashboard/data/` weather and air-quality repositories — bounded fetch, back-off, stale-recovery patterns

### Established Patterns
- `I`-prefixed interfaces, `_impl` implementations, `Either<Failure, T>`, Riverpod wiring
- Missing capability is declared with a reason, never an implicit false; a miss is never confirmed absence
- Heavy calculation goes to isolates

### Integration Points
- `lib/features/catalog/data/repositories/catalog_repository_impl.dart` — the hard-coded list behind current screens (D-11)
- `CelestialBody` covers Sun, Moon and planets only; do not map small bodies or satellites into it, or substitute a barycentre or parent silently

</code_context>

<specifics>
## Specific Ideas

- Unavailable values: `--:--` plus one (i) pill with short plain copy (owner's standing rule).
- Live probes of JPL or CelesTrak must follow each provider's access policy; any contact address sent to a provider needs the owner's say-so.

</specifics>

<deferred>
## Deferred Ideas

- Computed positions for major moons of other planets (needs satellite kernels or a validated model). Not planned in any phase.

</deferred>

---

*Phase: 16-per-family-observing-support*
*Context gathered: 2026-12-19*
