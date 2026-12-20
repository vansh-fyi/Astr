# Phase 16: Per-family observing support — Research

**Researched** 2026-12-19  
**Domain** Astrometry, orbit propagation, per-operation validity and live catalogue clients  
**Confidence** High for repository seams and documented provider protocol. Scientific qualification, live access in Astr and data-use approvals remain evidence gates.

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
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

## Deferred Ideas

- Computed positions for major moons of other planets (needs satellite kernels or a validated model). Not planned in any phase.
</user_constraints>

## Summary

Use the existing observer-qualified astronomy engine and stable catalogue identity. Qualify a fixed-sky object end to end first, including the current consumer, one independent position and event comparison, and the source-backed examples. Extend the same operation boundary to unchanged planets, identity-only moons, small bodies and artificial satellites. Keep model agreement, physical prediction accuracy, data freshness and ownership separate. [CITED: docs/catalogue-spec.md §§4,9,12; docs/runtime-contracts.md Cache ownership and Phase 11 operation limits]

Build native clients with injected transports and independent reference validation. Small-body model/window and satellite age/tolerance are outputs of a qualification procedure. Unknown or out-of-range inputs produce reasoned, non-computed results while the object's identity remains available. Ship public examples on synthetic or rights-cleared data, with no raw or derived live-provider payloads. [CITED: Phase 16 CONTEXT.md D-01–D-11; Phase 12 CONTEXT.md D-01,D-12]

## Architectural Responsibility Map

| Capability | Owner | Recommendation |
| --- | --- | --- |
| Object identity, payload fingerprint, capability | Catalogue domain and typed observing request | Preserve opaque identity and model family separately. Key by canonical ID, never parent, barycentre, legacy body enum or provider display name. |
| Site, time, frame, position, events | On-device observing engine | Reuse qualified WGS84, UTC/time/EOP and typed observation outcomes, with orbit-specific computation and reference tests. |
| Live orbital input | Device repository and provider HTTP | Per-provider scheduler, request coalescing, bounded parser, clock, cache and circuit breaker. Keep website demos fixture-based. |
| Payload retention and invalidation | Phase 15 owned cache | Use ownership generation and solution/schema fingerprints, with no new persistence scheme. |
| Independent references | Offline reference tooling | Pin dataset, independent implementation, request/epoch/model/site, versions, frame, corrections, tolerances, coverage and observed residual. |
| Science examples and current screens | Website then Flutter shared component pipeline | Keep new-family examples in docs, and existing screen changes restricted to already-listed objects. |

## Project Constraints (from AGENTS.md)

- Phase order and requirements follow `docs/next-steps.md` §11 and the roadmap. Follow `docs/runtime-contracts.md` for observer, envelope, ownership and failure semantics, `website/AGENTS.md` for shared visual and science work, and `docs/session-handoff.md` for shipped baselines.
- Every affected task carries spec/API docs and source-backed React/TypeScript and Flutter examples as applicable. Sync actual code through the website manifest. Run the full website chain in its specified order, along with analysis, test evidence and desktop/narrow visual evidence for changed views. Keep app and website commits separate. Do not stage planning files or root `CLAUDE.md`. [CITED: AGENTS.md; .planning/ROADMAP.md Mandatory completion gate; website/AGENTS.md Workflow and Git]
- Respect live-only, device-local owned retention, and source-specific release evidence and approval. Leave Phase 17 ISS identity and visibility and Phase 18 discovery/search UX outside the Phase 16 scope. [CITED: Phase 12 CONTEXT.md and Phase 16 CONTEXT.md]

<phase_requirements>
## Phase Requirements

| ID | Description | Research support |
| --- | --- | --- |
| CAT-07 | Supported launch families provide independently validated positions/events and capability-specific validity: stars/deep-sky, planets/natural satellites, small bodies including hyperbolic cases, and public artificial satellites; unsupported data stays discoverable with explicit capability limits. | Family-by-family models and capability limits, pinned reference comparisons, source gates and independent science evidence below. |
</phase_requirements>

## Standard Stack

Keep the existing Dart/Flutter app and Riverpod dependency wiring, Python for independent reference-generating scripts, and the existing TypeScript/MDX website. Use the existing test fixtures and no production package by default. A pinned offline C SOFA build or controlled executable can generate fixed-sky references, CSPICE can provide two-body model comparisons, and published Vallado reference cases qualify SGP4 implementation. Production SGP4 should be a narrow Dart port of an attributed, license-cleared maintained reference, or an already-vetted equivalent if found during execution. Current CelesTrak publication distributes the algorithm, source and test cases, but a general statement about the model is insufficient to establish redistribution terms for the exact implementation files. Review the exact license, notice, provenance and publication rights before copying code/vectors. Keep fixture and tooling rights independent of production data access. [CITED: https://www.iausofa.org/current-software] [CITED: https://naif.jpl.nasa.gov/pub/naif/toolkit_docs/C/cspice/prop2b_c.html] [CITED: https://celestrak.org/publications/AIAA/2006-6753/]

## Architecture Patterns

```text
Canonical identity + selected site/date
  → family adapter → required inputs, model and capability
  → live client or exact owned input → validate target/schema/provenance
  → check operation window, input epoch/quality and local site/time support
  → position / horizon events / geometric passes / estimated magnitude
  → typed result and evidence, or typed reason with identity still available
```

### Shared boundary and integration

The qualified interfaces already separate `dailyEvents`, `fixedDailyEvents`, `altitudeTrajectory` and `fixedTrajectory`; their fixed inputs are stored directions. Unify fixed-sky evaluation behind a typed input used by positions, event evaluation instants and curve samples. Treat the duplicate engine interfaces as legacy consumer compatibility seams. Consolidate actual active routing without forcing orbit-specific branches into an old general-purpose or planet-only abstraction. Migrate real callers of `fixedDailyEvents` and `fixedTrajectory` together, with a regression demonstrating that the same object/instant/site gives the same underlying position in all paths. [VERIFIED: lib/features/astronomy/domain/services/i_observing_ephemeris.dart:15-62]

Reuse `ObjectCapabilities` with `position`, `riseSet`, `orbit`, `photometry` and `observingWindow` explicit. Keep estimates, available-but-stale inputs and unsupported operations separate. Decide whether the distinct pass operation is represented by an explicit capability or a subtype of existing event semantics while preserving installed readers and existing consumers. Do not label geometric passes as visibility windows. Natural satellites other than Earth's Moon have position/event unsupported with identity discoverability through existing catalogue repository contracts. Keep the parent link optional and identity-qualified. Preserve all existing planetary and lunar operations, limits and regression references. [VERIFIED: lib/features/catalog/domain/identity/capability.dart:9-49,51-81,113-141] [CITED: Phase 16 CONTEXT.md D-01,D-07; docs/runtime-contracts.md Phase 11 operation limits]

The current topocentric coverage ceiling documented for the active Phase 11 operations is 2027-02-27 exclusive. Phase 16 should qualify each family against the intersection of frame/time data, kernel reception/emission and source/model coverage. A near-term reference run must record dates inside the supported range or establish receipt and qualification of newer time/EOP inputs through the established path. Date selection, WGS84 ellipsoidal height rules and one recoverable error outcome must remain consistent. Satellite low-elevation or short-range cases need an independent check of any inherited zero-height fallback. [CITED: docs/runtime-contracts.md Phase 11 operation limits; docs/astronomy-replacement.md Phase 11 acceptance record]

### Fixed-sky inputs and references

- Treat a sourced centre direction as such. Fixed deep-sky positions are catalogue centres, not an edge, brightness or extent prediction. Keep the existing stored-direction branch when motion data are absent and record a qualification limited to that branch. Use nullable proper motion/parallax/radial velocity, with explicit handling of missing, non-positive or malformed measurements and no fabricated physical distance. Guard singular positions by operating on tangent vectors. Gaia DR3 uses catalogue reference epoch and the sky-component `pmra` with cos(dec) already included, so do not apply that factor twice. Use release-specific epoch/time-scale and conversion for Gaia and Hipparcos. [CITED: https://gea.esac.esa.int/archive/documentation/GDR3/Gaia_archive/chap_datamodel/sec_dm_main_source_catalogue/ssec_dm_gaia_source.html] [CITED: https://www.iausofa.org/current-software]
- Use a star already listed in the current product as a tracer. Select its unambiguous existing identity cross-match to an approved source, so an existing real screen actually exercises new time-dependent astrometry. Include high-motion Barnard's-star-class coverage in the independent case set, a near-pole case, a distant centre, RA wrap and missing measurements. The prior star-reference generator explicitly states “no proper motion or parallax”; keep it as an existing regression and extend independent evidence with SOFA catalogue-space-motion conversion and no-refraction topocentric outputs and roots. Record model/correction differences, EOP inputs and test both several years from epoch and event boundaries. [VERIFIED: scripts/ephemeris/generate_star_reference.py:1-6,17-30]
- Do not assume a cleared source has a ready input release. Phase 15 handoff says the OpenNGC pair was absent and bright-star selection/CSV/approved pin pending. OpenNGC upstream states CC BY-SA 4.0 and provides credit and data-field docs. Gaia and Hipparcos use the prior ESA non-commercial position in the matrix, with release-specific approval and attribution. If fresh ESA terms are unavailable in tooling, retain the prior status and check exact terms before adoption. No adopting AT-HYG merely to fill fields. A synthetic motion case can prove plumbing, but an explicitly source-qualified listed object is required for the real-app tracer. [CITED: docs/session-handoff.md Phase 15; docs/catalogue-spec.md §11; https://github.com/mattiaverga/OpenNGC]

### SBDB provider contract and small-body calculation

- Use bounded, exact SBDB JSON lookup of already-resolved SPK ID or validated designation; distinguish multiple choices, not-found, identity mismatch and transport failure. A code-only or empty schema is insufficient evidence of absence. Key on namespaced strings and validated response identity. Accept the documented API version only and request full precision. Preserve the authority, solution ID, osculation epoch (TDB), frame, units, last observation/quality, provider-validity fields, relevant model parameters and fetch time separately. Preserve fragment identities. When both source osculation epoch and covariance are used they must belong to the same solution/reference epoch. [CITED: https://ssd-api.jpl.nasa.gov/doc/sbdb.html]
- Use perihelion-safe input representation and a stable Cartesian initialization followed by bounded universal-variable conic propagation as a diagnostic baseline. Validate elliptic, both sides of parabolic, exactly parabolic synthetic and hyperbolic states against CSPICE; check negative and positive time offsets. The production criterion is at most 0.5° topocentric direction error across requested windows against separately obtained Horizons airless outputs for matching solution/epoch, including an ordinary asteroid, ordinary comet, a near-parabolic real case, a real hyperbolic case and a perturbation/close-approach stress case. Set event time and residual acceptance based on independent crossing comparisons at the corresponding standard horizon, before evaluating the production implementation. Compare unit-vector angular separation and refined event roots, not coordinate subtraction or a coarse table slot. [CITED: Phase 16 CONTEXT.md D-02; https://naif.jpl.nasa.gov/pub/naif/toolkit_docs/C/cspice/prop2b_c.html; https://ssd.jpl.nasa.gov/horizons/manual.html]
- If two-body fails the qualifying matrix, implement bounded Cartesian perturbation integration with the existing validated planetary positions as the forcing source where available, or reduce the proven windows explicitly and show out-of-range for unqualified conditions. A materially active non-gravitational term, close encounter, poor arc or absent solution metadata requires a tested model or a fail-closed bound. Require working nonempty launch capability for each promised conic class, even if aggressive cases report unsupported. The model should never use freshness alone as a proxy for osculation age, provider validity or forecast interval. [CITED: https://ssd.jpl.nasa.gov/faq.html; https://ssd-api.jpl.nasa.gov/doc/sbdb.html; Phase 16 CONTEXT.md D-02,D-03]
- Use independently checked airless H/G asteroid photometry or the source's documented comet magnitude law and parameters. Preserve model/units and activity uncertainty. Missing/invalid parameters return unknown, not a default G, assumed comet brightness, a satellite estimate or an atmosphere-adjusted magnitude. [CITED: https://ssd.jpl.nasa.gov/horizons/manual.html; https://ssd-api.jpl.nasa.gov/doc/sbdb.html]

### CelesTrak provider contract and satellite calculation

- Use canonical HTTPS GP single `CATNR` requests with explicit CSV, a bounded parser and the documented GP defaults when the corresponding redundant fields are omitted. Keep number strings throughout integration, reject duplicates and mismatched IDs, and require finite mean elements, UTC epoch and known frame/theory. Use SATCAT where needed for exact catalogue identity and decay, with explicit treatment of missing current elements. This phase includes the data adapter, not a replacement search path. [CITED: https://celestrak.org/NORAD/documentation/gp-data-formats.php; https://celestrak.org/usage-policy.php]
- Use the complete contemporary SGP4 algorithm including the deep-space branch; its orbital-period classification selects the internal branch from the elements. Write independent TEME vectors against Vallado's near-Earth and deep-space case set, including resonance modes, error/decay and non-monotonic evaluation order. Convert TEME through a reference-qualified Earth-fixed transform using stated sidereal/EOP conventions, then WGS84 site and topocentric East/North/Up, geometric elevations, azimuth and range. Never send TEME through the planetary ICRF path. [CITED: https://celestrak.org/publications/AIAA/2006-6753/; https://celestrak.org/NORAD/documentation/gp-data-formats.php]
- Separate independent same-elements position/pass comparisons from observed-orbit error. Use a separately implemented reference topocentric/frame and dense independently refined pass root/peak solution for numerical validation. Use matching historical GP inputs acquired under permission and appropriate ILRS precise/geometric or IGS final products for estimates of physical residual vs element age, across LEO and deep-space reference classes. ILRS CPF is an independent prediction where appropriate, not direct observation. Match the object, frame, time, centre/reference point, observer, site and reference orbit data, distinct predicted vs postprocessed products, and record gaps in unrepresented subfamilies. Do not infer a population guarantee from a single precise-orbit match. Require a defensible nonempty window in each branch and a tighter-than-small-body threshold justified by the qualified matrix. [CITED: https://celestrak.org/publications/AIAA/2006-6753/; https://ilrs.gsfc.nasa.gov/data_and_products/; https://www.igs.org/products]
- Define observer-geometric horizon and qualify mask, timestep/refinement and upper bound before asserting no pass. Check short and grazing passes, window-clipped events, continuous above-horizon cases, local midnight, no-pass inside full support, and worst-case wrap/zenith without discontinuity. A clipped or unsupported interval does not prove no pass. Never borrow ISS illumination, observer darkness or visibility logic from the next phase. [CITED: Phase 16 CONTEXT.md D-06–D-10; docs/twilight-and-iss.md §2]

### Provider access, fixture rights, and failure handling

| Boundary | Plan requirement |
| --- | --- |
| JPL fair use | Keep one active SSD request at a time, cache and back off errors/rate limits, check response versions and configure a valid product/version/contact User-Agent. A real JPL or Horizons automated validation call needs an approved contact; defer the call, not implementation with an injected transport. JPL expressly disallows website embedding. [CITED: https://ssd-api.jpl.nasa.gov/doc/index.php] |
| JPL rights correction | The current official FAQ §“I'd like to publish…” says its website data are public domain and explicitly says no permission is needed, contrary to the matrix and spec's older FAQ summary. Record the date and correct the outdated attribution of the rule alongside implementation. Keep project live-only/no-published-provider-data decisions, and distinguish any individual reference dataset, attribution and code license separately. [CITED: https://ssd.jpl.nasa.gov/faq.html; docs/catalogue-spec.md §11; Phase 16 CONTEXT.md D-09] |
| CelesTrak fair use | Use on-demand CSV with compression as practicable and GP fetch no more often than its two-hour update, separate from scientific age. Stop provider requests on any HTTP non-200 (including redirects), retain reason and operator evidence, no automatic retry loop; 500/503 stop for at least 15 minutes even after investigation. No bulk group scans or per-screen/frame requests. The policy warns about shared IP traffic; model/document on-demand fanout without introducing an Astr relay, and leave unsolved app-scale viability open. [CITED: https://celestrak.org/usage-policy.php] |
| Native vs web | Build native device transports only when enabled with approved policy configuration. Use explicit unsupported live capability on web and injected exact-fixture transports for browser/website examples and CI. Check web compilation without relying on browser provider calls, permissive CORS, a service worker or third-party proxy. [CITED: Phase 16 CONTEXT.md D-09,D-11; https://ssd-api.jpl.nasa.gov/doc/index.php] |
| Publication and reproducibility | Do not commit or serve raw GP/SATCAT or SBDB payloads, names indexes, element packs or derived live output, even as mock vectors. Use synthetic payloads and independently computed outputs for distributable parity, G1-approved references for any redistributed data, and use approved local-only data for reality comparisons. Record retrieval method/timestamp, source ID/solution/version, hash and audit summary, with restricted inputs outside website manifests. Source-backed examples run real model behavior on permissible examples. [CITED: docs/data/catalogue-source-matrix.json; Phase 12 CONTEXT.md D-01; Phase 16 CONTEXT.md D-09; website/AGENTS.md Sky science pages] |
| Retention and ownership | Reuse the fetched orbit cache, which already qualifies exact `kind`, `source`, `release`, `solution`, `schema` for reuse. Make the existing owner-scoped read path able to locate and verify its last eligible entry while offline when no in-memory request key remains. Keep a single owned atomic metadata/payload relationship and validate eligibility on every read; don't put a shadow index of unowned metadata on disk. Guard superseded solution, observer generation, redirects, in-flight eviction and reopening races. [VERIFIED: lib/features/catalog/data/owned_cache/catalogue_owned_cache.dart:43-103,284-307] |
| User outcomes | A cached eligible solution is usable offline with fetch provenance. Stale, decayed, malformed, provider-offline/no-data, unsupported model/date and calculation failure remain distinct. Render `--:--` with the existing info mechanism wherever an affected current surface needs it. Do not erase known identity or conflate non-200, fetch miss or partial results with confirmed absence. [CITED: Phase 16 CONTEXT.md D-03,D-04,D-08,D-11; docs/runtime-contracts.md Common data envelope and Cache ownership] |

## Don't Hand-Roll

| Problem | Reuse |
| --- | --- |
| Identity, redirects, generation and store constraints | Catalogue identity and Phase 15 cache with pinned inputs. |
| Planetary and site/time direction | Phase 11 JPL implementation and EOP qualification, with observer snapshots for asynchronous work. |
| SGP4 mathematics | License-cleared full reference implementation and published branch/state comparisons. |
| Scientific proof | Independent SOFA, CSPICE and Horizons, Vallado and independent terrestrial orbit evidence, separated from cross-language formula parity. |
| Unavailability controls | Existing website-to-Flutter shared information and feedback patterns. |

## Common Pitfalls

- A fixed-sky test that compares two paths fed the same static coordinate will pass while proper motion was never wired to the current screen. Test at multiple dates, with a real source cross-match and observable effect.
- A mathematically correct conic propagation can disagree with observed Horizons trajectories. Pin solution fingerprints and qualify the production model on independent observations/ephemerides, not the solver's own outputs.
- Comparing SGP4 to another SGP4 cannot measure element age suitability. Verify common inputs by independent propagation, then compare against precise/published orbit evidence at same dates for physical prediction.
- Position sample eligibility does not imply full day/pass eligibility. Preserve independently certified subresults where the documented operation allows partial results and show indeterminate endpoints separately.
- Rate-limit back-off, source element age and retention TTL are separate clocks. A retrieval timestamp must not reset model integrity dates.
- Website source sync can intentionally expose copied files. Route only approved/synthetic fixtures into mirrors and omit headers, raw provider payloads and private fixture paths from logs and public examples.

## Design dispositions and execution gates

| Question | Disposition and evidence |
| --- | --- |
| JPL mode and native/web boundary | RESOLVED. Use direct opt-in native access, approved User-Agent, serial SSD requests, and no provider calls from web. See Provider access and the current official policy linked there. |
| Reference and publication methods | RESOLVED. Use independent SOFA, CSPICE/Horizons, and Vallado plus independent observer and orbit data, with physical eligibility distinct from numerical parity. See the fixed-sky, small-body and satellite sections and the public fixture provenance rules. |
| CelesTrak request policy | RESOLVED. Use direct exact GP CSV, bounded local requests, provider stop on non-200, and current 2-hour cadence. Device/shared-IP observation remains execution evidence. |
| Engine convergence | RESOLVED. One shared qualified fixed-sky evaluation behind the actually used daily/trajectory/position paths. Add a typed catalogue observing adapter and pass result without changing installed v1 capability serialization. See the Phase 16 pattern map and plans 16-01/02. |

**Pending execution gates.** Plan 16-09 records use-specific source eligibility before acquisition or use, including fixed-sky records, production model rights, Vallado fixture rights, matched local orbit/GP references and the currently unselected natural-satellite identity source. It preserves offline work for named unresolved cases without assuming a supported window. Plan 16-08 handles authorized native JPL/CelesTrak smoke and revisits remaining science evidence. No live endpoint was called and no contact was sent during research.

## Environment Availability

| Dependency | Observed | Application |
| --- | --- | --- |
| Flutter | 3.35.1 stable | Run Dart/Flutter, native regression, analysis and web compilation. |
| Node / npm | v25.8.2 / 11.11.1 | Source mirror and website build/check. |
| Python | 3.14.6 | Python tooling present. Numerical toolchain compatibility with the repository's pinned reference libraries remains to be verified. |
| Live API access | Documentation only | Production calls deferred to approved configuration and policy validation. |

## Validation Architecture

| Requirement / slice | Automated evidence | Runtime/evidence notes |
| --- | --- | --- |
| CAT-07 fixed-sky tracer and unchanged planets | `flutter test --no-pub test/features/astronomy/data` and focused existing consumer widget/provider tests. New pinned SOFA/CSPICE comparison in the existing ephemeris test layout. | Position/event/trajectory agree for one existing object, actual application path exercised; run reduced focused tests first. |
| CAT-07 moon identity and capability | `flutter test --no-pub test/features/catalog/domain/identity test/features/astronomy/ephemeris_boundary_test.dart` plus repository round-trip and typed no-substitution cases. | Include unsupported terrestrial-site dates and independent Phase 11 regression references. |
| CAT-07 small-body propagation | New focused engine and integration tests by explicit file name, with independent CSPICE conics and Horizons local reference gate. | First nominal conic position/event, then expand to both parabolic sides, hyperbola, fallback boundaries and H/G plus comet cases. |
| CAT-07 satellite propagation and passes | New focused Dart branch/frames/passes tests using pinned published and independent observer reference cases, then physical age-error harness separately. | First geometric LEO pass end to end, then deep-space/resonance, valid/stale/decayed, grazing/no pass. |
| CAT-07 live fetch and owned offline | Fake transport and virtual-clock tests plus `flutter test --no-pub test/features/catalog/data/owned_cache test/features/catalog/domain/identity`. | Match IDs, version, parser bounds, 301/403/404/500/503 behavior, serial/coalesced requests, late owner eviction, offline reopen and expiry; approved native smoke separately. |
| CAT-07 public evidence | `node website/scripts/sync-source.mjs --check`, `npm --prefix website run check:catalogue` when matrix/artifact changes, targeted `flutter analyze` and tests, and from `website/` `npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod`. | Inspect desktop and narrow visual evidence for changed views. Ensure public fixtures and copies exclude provider inputs. Report numeric results, unrun/baseline gates and limits in handoff. |

**Sampling** Run a bounded focused verification test per task. Run the affected astronomy and catalogue suites per wave; run full documented consistency and HTTP checks for affected website work, with web compile if app code introduced platform-dependent paths. Use an independent, versioned reference-data setup task when tests require new compared fixture families. Pin budgets, reference files and expected checks before broadening computation. No runtime or website test suite was executed in research.

## Security Domain

Treat remote versions, lengths, compressed/uncompressed limits, strings, numeric fields and catalogue IDs as untrusted inputs. Build URIs from the provider allowlist and typed query components. Use framework TLS, disable uncontrolled redirects and verify returned provider/object against requested identity. Time/byte/candidate bounds, coalescing and circuit breakers guard unbounded request and parser work. Owned persistence commits recheck generation and current inputs within the same serialized operation. Redact contact and position information from application diagnostics. No new authentication, credentials or custom cryptography is required by this phase. [CITED: docs/runtime-contracts.md Cache ownership; https://ssd-api.jpl.nasa.gov/doc/index.php; https://celestrak.org/usage-policy.php]

## Metadata

Provider terms and reference docs were read on the research date. Hold the current legal and policy status until execution rechecks the exact acquisition and publication inputs. No packages were installed or recommended as production dependencies. Source and reference workload feasibility remain distinct from app qualification.

