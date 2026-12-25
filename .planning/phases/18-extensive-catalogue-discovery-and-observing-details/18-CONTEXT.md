# Phase 18: Extensive catalogue discovery and observing details - Context

**Gathered:** 2026-12-25
**Status:** Ready for planning

<domain>
## Phase Boundary

Replace the static-list Objects experience with complete declared catalogue search and progressive observing guidance (CAT-03, CAT-04, CAT-08). Delivers: free-text search in Objects across exact IDs/designations, names, aliases, prefixes and typo candidates over the declared online corpus; merging of bundled Popular metadata, cleared live providers and bounded on-demand index portions by stable identity, with visible scope, completeness, truncation, offline and per-provider states; and an object detail page that shows identity immediately, then observer/time-specific position, events and naked-eye guidance progressively. Adds an observer-specific visibility label to Objects rows as part of CAT-08.

Not in this phase: new position or event models (Phase 16), ISS screens and pass visibility (Phase 17, still holding open gates), device and release qualification (Phase 20), forecast and migrated-screen acceptance (Phase 19). The Sky Map keeps its own search and satellite layer; this phase only adds a hand-over to Objects. Locked earlier and not reopened: open-licence-only hosting, no catalogue server, 40-object Recents, typed lookup states, `--:--` plus one (i) pill (Phase 12 D-01..D-16, Phase 15, Phase 16, Phase 17).

</domain>

<decisions>
## Implementation Decisions

### Search home and results
- **D-01:** Free-text catalogue search lives in a **search field at the top of Objects**. Sky Map keeps its own fast, map-only `SkySearchIndex` and its own 10-entry history, and gains a footer row "Search the full catalogue" that hands the typed text to Objects. One catalogue search, one place for provider states. Sky Map's offline-first behaviour is not changed.
- **D-02:** Results are **grouped by family** (Stars, Deep sky, Solar system, Small bodies, Satellites). Local results show instantly. Each group carries its own provider status (searching, timed out with retry, offline, rate limited, unsupported, unavailable). Ambiguous names such as PANSTARRS stay separated by family.
- **D-03:** **One scope line** under the field states what was searched in plain words (for example "Popular objects and live JPL"). A group that is partial, truncated, offline or failed shows the one (i) pill with short plain copy. A complete empty answer is a confirmed miss only inside its declared scope; an outage is never a miss.
- **D-04:** Local results update on **every keystroke** and never wait for the network. Online providers fire **after a short pause (about 600 ms, a proposal) or on submit**, one request at a time per service, with superseded responses cancelled and ignored. No per-keystroke upstream calls.
- **D-05:** An **empty query shows Recents (up to 40, the Phase 15 ledger) then Popular**. The current category browse is folded into this; it is no longer the empty state.

### Live providers and family routing
- **D-06:** **Recognised designation grammar routes automatically** to its family (`C/2025 R3`, `73P-B`, `NORAD n`, `SATCAT n`, `Gaia DR3 n`, `M`/`NGC`/`PGC`), exactly as the routing table in `docs/catalogue-spec.md` s5. **Bare names and bare numbers do not route automatically:** local candidates show first, then one **"Search online" row per family** (small bodies, satellites, stars). Tapping a row sends the query only to that family's provider (JPL name search, SATCAT, Sesame). A bare number asks for a namespace and never assumes Gaia or NORAD.
- **D-07:** **Build all four live adapters**: Sesame/VizieR (stars, Gaia DR3 with ESA backup), JPL SBDB name and designation search, and CelesTrak SATCAT, each behind registered hosts and the existing provider policy record. An adapter the owner has not cleared stays **off with a visible "not available" family state**, never a silent miss and never a reduced launch scope. Candidate lists are never collapsed to one guess (PANSTARRS stays a candidate list).
- **D-08:** **Satellite name search reuses the Sky Map's active-group copy** (`skyMapActiveGpV1`, up to 8 MiB, two-hour cadence) when it is present on the device, labelled "active satellites" scope. Without it, a family row asks SATCAT live. Objects does not itself trigger the active-group download, and does not alter the map feed's cadence or ownership. Nothing from CelesTrak is published by Astr.
- **D-09:** For **non-ISS satellites the detail page shows identity only**: position and passes are `--:--` with the (i) pill "Orbit accuracy not yet verified", plus a "Show on Sky Map" action where the map's provisional position can be seen. The owner's provisional limits (ISS ±1 day in the catalogue; ±1 day per active satellite on the map only) are **not extended to Objects**. `SatelliteObserving.qualifiedElementAge` stays as Phase 17 left it.

### Typos, prefixes and index portions
- **D-10:** Typo handling follows the spec: **exact identity first**. Only when no exact match exists do labelled **"Did you mean" rows** appear, below any results. A digit-changed designation is a suggestion the person must tap; nothing opens automatically, the typed text stays in the field, and an existing exact ID is never treated as a typo.
- **D-11:** **Bounded on-demand name-index portions come from cleared open-licence sources only** (OpenNGC, AT-HYG). They are published as prefix-sharded immutable files, fetched for the typed prefix, kept under a **separate bounded storage budget with least-recently-used eviction**, and the previous usable version is retained if an update fails. Byte and read budgets stay **unmeasured proposals** (spec s10). Uncleared sources stay live-only. Any real R2 publication follows the production-cost rule: check cost first, and use the fake bucket in tests (Phase 15 D-05).

### Detail page and naked-eye guidance
- **D-12:** The detail page fills in **identity first, then position, then events, then guidance**. Identity (name, aliases, family, source, magnitude if known) shows at once from the identity record. Each later section has its own loading, unavailable and stale state; one failing never hides another. A change of location or date discards superseded results.
- **D-13:** Naked-eye guidance is a **short verdict with one reason line** ("Visible now", "Best at 23:40", "Not observable tonight"), built from the object's known magnitude, the Astr Zone limiting magnitude and tonight's sky state, and altitude. **Unknown magnitude gives no naked-eye verdict**: position and timing only, with the pill saying brightness is unknown. Geometric altitude is never worded as a visibility guarantee. Labels adapt to the selected date and time, not "now" for a future date.

### Coverage tracking
- **D-14:** The phase closes against a **per-family coverage table** in `docs/catalogue-spec.md` and the source/search-mode matrix: every family and every search mode (exact, name, alias, prefix, typo) is marked built, gated on owner clearance, or open. Plans may build one family at a time, but a first vertical slice never stands in for launch coverage (success criterion 4).

### Visibility labels in Objects (2026-12-25 owner addition)
- **D-15:** Build a compact visibility label and local viewing window into supported Objects rows in Popular, Recents and search results. Resolve identity and show the row immediately. Evaluate visibility progressively for displayed rows using the same typed guidance and observing windows as object detail. Keep work bounded, reuse same-key results and discard superseded place, night or scientific-input results.
- **D-16:** Match Asteria's useful behaviour with Astr's own qualified ephemeris, target photometry, sky brightness, altitude and cloud inputs. Evaluate the observing interval under both usable forecast conditions and a clear-sky baseline. Use **Not visible** when the computed geometry and sky brightness yield no relevant clear-sky window. Use **Too cloudy** when there is a relevant clear-sky window and usable cloud data rules all of it out. If a live window has ended and no later window remains, give that reason in detail. Missing magnitude, missing weather, an unsupported orbit and failed calculations retain their explicit states. A clear-sky estimate with missing weather must say clouds are not included. Phase 17 satellite gates still govern.
- **D-17:** Use the Asteria-style **Excellent**, **Good**, **Fair**, **Poor**, and **Very poor** ladder with window timing as separate text. The reference ranks total time across suitable intervals and distinguishes the strongest intervals. For planets Asteria uses strict thresholds in this order: more than 60 strong minutes, more than 30 strong minutes, more than 60 usable minutes, more than 30 usable minutes, then any positive usable duration. Treat these as reference thresholds. The plan must document and test Astr's mapping from its existing observing model to suitable and strongest intervals, including bright targets in twilight and evidence limits for other families. Show the recommended window in the observer's local time, using **from** before it starts and **until** while it is active. Detail may retain its fuller verdict and reason. Use text state labels with Astr components and tokens.
- **Execution coverage:** Include a CAT-08 implementation task and runnable verification for the row and detail together. Cover the tier boundaries, future and in-progress windows, confirmed no window, cloud-blocked window, unknown brightness, incomplete weather, unsupported positions, and a late response after changing the observer. Verify accessible labels, narrow layout and Red Mode. Phase 19 consumes the same visibility states and window semantics for events.

### Claude's Discretion
- Debounce value, result-count and page limits within the 50-result and 100 KB budgets, match ranking within a group, group order, copy for provider states and the pill (within the standing `--:--` plus one pill rule).
- Shard scheme and file layout for index portions, byte-cap numbers (labelled proposals), cache keys per spec s5 (release, mode, namespace, normaliser version) and the 15-minute negative-cache rule.
- How the hand-over from Sky Map passes text and context, and how the Objects search component is structured for keyboard, screen-reader and narrow-layout states.
- Magnitude-versus-limit thresholds for the guidance verdict, provided they are stated on the science page and unit-tested against reference cases.

</decisions>

<canonical_refs>
## Canonical References

**Downstream agents MUST read these before planning or implementing.**

### Scope and requirements
- `.planning/ROADMAP.md` Phase 18 and the "Mandatory completion gate for every step and phase"
- `.planning/REQUIREMENTS.md` CAT-03, CAT-04, CAT-08 (CAT-07 and ISS-01..04 are context)
- `docs/catalogue-spec.md` s2 (coverage contract), s5 (lookup contract and routing table), s6 (static blocks), s9 (observing and detail experience), s10 (budgets), s11 (rights), s12 (release fixtures), s13 (Sky Map)

### Lookup, providers and sources
- `docs/catalogue-search-feasibility.md` — name, prefix and typo evidence, Quaero candidate, alias-index overhead
- `docs/catalogue-source-questions.md`, `docs/data/catalogue-source-matrix.json` — which sources are cleared; live-only providers
- `docs/orbit-provider-contracts.md` — CelesTrak and SBDB policy, stop and cadence, the active-group feed and its cache
- `docs/data/catalogue-paths-vectors.json`, `docs/data/catalogue-identity-vectors.json` — shared Python/Dart vectors
- `website/content/catalogue-paths.mdx` — lookup site page; update with any contract change

### Runtime and observing
- `docs/next-steps.md` §6, Object visibility and the event calendar — owner-requested scope and phase split
- [Asteria shipped visibility module](https://asteria.waddensky.com/chunk-R53URWEF.js) — reference behaviour for interval ratings and clear-sky comparison
- `docs/runtime-contracts.md` — "Catalogue object detail", "Cache ownership", Sky Map runtime, active satellites cache row
- `docs/astronomy-replacement.md` — per-family support and open gates
- `docs/satellite-qualification.md`, `docs/iss-orbit-qualification.md` s9 — provisional limits; keep Objects within them
- `docs/data/observing-family-vectors.json`, `website/content/planets-sky.mdx` — family examples and science page
- `docs/astr_zone_scale.md`, `docs/astr_sky_synthesis.md` — limiting magnitude and sky state inputs for guidance

### Prior decisions
- `.planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-CONTEXT.md` — D-01 live-only, D-11 lookup states, D-12 capabilities
- `.planning/phases/15-catalogue-artifacts-and-owned-caches/15-CONTEXT.md` — Recents ledger, fake bucket, install rules
- `.planning/phases/16-per-family-observing-support/16-CONTEXT.md` — D-01..D-11 family rules
- `.planning/phases/17-iss-tracking-in-objects/17-CONTEXT.md` — D-01..D-13 ISS and provisional limit decisions

### Docs pipeline
- `website/AGENTS.md` — website-first components and design rules (search, group, state and detail components go website, then app design system, then screen)

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- `lib/features/catalog/domain/repositories/i_catalog_lookup.dart` and `domain/identity/catalog_lookup.dart` — four-state lookup contract; free-text candidate search is declared here as a Phase 18 addition
- `lib/features/catalog/data/legacy/legacy_catalog_lookup_adapter.dart`, `presentation/providers/catalog_lookup_provider.dart` — current lookup adapter and wiring
- `lib/features/catalog/data/artifacts/catalogue_release_reader.dart` — installed core, index and pack reader
- `lib/features/catalog/data/repositories/sbdb_orbit_client.dart`, `celestrak_orbit_client.dart`, `orbit_provider_transport.dart`, `orbit_solution_repository.dart` — live provider clients, queue, cadence and stop behaviour from Phases 16 and 17
- `lib/features/catalog/data/owned_cache/catalogue_recents_store.dart`, `catalogue_owned_cache.dart` — Recents ledger and eviction
- `lib/features/catalog/data/services/catalogue_observing_impl.dart`, `satellite_observing.dart`, `small_body_observing.dart` and `presentation/providers/catalogue_observing_provider.dart` — observing contract for position, events and passes
- `lib/features/sky_map/sky_search.dart` (`SkySearchIndex`), `sky_satellites.dart` (`SkySatellites`, `majorSatelliteIds`), and the Hive box `skyMapActiveGpV1` — map search and the cached active group that D-08 reads
- `lib/features/catalog/presentation/screens/catalog_screen.dart` (129 lines, category browse) and `object_detail_screen.dart` (329 lines, identity, rise/set cells, one-pill pattern)
- `lib/core/design/` (`astr_list`, `astr_feedback`, `astr_glass`, `astr_graph`) — shared design-system components to extend, not one-offs

### Established Patterns
- `I`-prefixed interfaces, `_impl` implementations, `Either<Failure, T>` except lookup (sealed four-state result)
- Missing capability is declared with a reason; a miss is never confirmed absence unless scope was complete and untruncated
- Heavy calculation on isolates; one provider request at a time with back-off and a global stop on CelesTrak non-200
- Search keys separate from display labels and provider syntax; cache keys include release, mode, namespace and normaliser version

### Integration Points
- `lib/features/catalog/data/repositories/catalog_repository_impl.dart` — still a hard-coded seed list behind current screens; the new search and detail routing replace it
- `lib/features/sky_map/sky_map_screen.dart` — gains the "Search the full catalogue" hand-over row only
- Two `IAstroEngine` contracts remain (spec s3); the observing contract is the path for detail data
- Object detail routes carry IDs through `lib/app/router/app_router.dart`; legacy IDs resolve through the Phase 12 migration

</code_context>

<specifics>
## Asteria reference logic for Objects

Static inspection of the public build on 2026-12-25. The thresholds below describe Asteria. D-13 and D-15 to D-17 govern what Astr builds from its own qualified inputs.

- **Sample and classify.** Asteria samples every five minutes. It classifies each applicable factor as strong, usable or blocked and takes the weakest factor for that sample. It estimates the transition time between samples and combines consecutive spans of the same class.
- **Default bands.** A Sun altitude below −18° is strong and below −12° is usable. Object altitude above 30° is strong and above 10° is usable. Cloud cover below 30% is strong and below 60% is usable. Each comparison is strict. The Moon leaves the band strong if it is at or below −0.833° altitude or is less than 20% illuminated. Otherwise it caps the result at usable. A target with known magnitude of 1 or brighter uses Sun altitude cutoffs of −12° and −6° and skips the Moon penalty. Mercury and Venus use a lower usable altitude cutoff of 3°. Asteria also excludes the Moon from its own Moon penalty.
- **Summarise durations.** Sum strong and usable time across the evaluated interval. For the planet/object profile, in order: **Excellent** for more than 60 strong minutes, **Good** for more than 30 strong minutes, **Fair** for more than 60 total usable minutes, **Poor** for more than 30 total usable minutes, **Very poor** for any remaining case with positive usable duration, and no rating at zero. Total usable time includes strong time. The rating summarises the evaluated interval, while the row's clock text comes from the chosen window.
- **Choose the window.** Ignore windows already ended at the selected reference time. Prefer strong windows if any remain, then a window already in progress within that class, then the longest window within the class. Show **until** with the end time when the chosen window is under way, or **from** with its start time otherwise.
- **Explain a missing window.** Asteria runs the same evaluation with clouds removed when cloud data is present. **Too cloudy** means no forecast-adjusted window remains but a clear-sky window does. **Not visible** is the fallback when neither has a remaining window. The clear-sky layer also gates admission to Asteria's planet list. Bright comets can be listed from a brightness criterion and still show **Not visible** locally. Asteria treats missing cloud samples like clear conditions in the model. Astr must disclose missing weather and keep unknown photometry, unsupported positions and calculation failures distinct from a confirmed negative.
- **Implementation evidence.** The Astr plan must state how the qualified target altitude and limiting-magnitude inputs yield strong and usable intervals. Add fixtures just below, at and above the adopted boundaries, a split interval that contributes to one rating, an ongoing window, a later stronger window, an expired window, and the clear-sky versus forecast comparison. Asteria’s absolute altitude, twilight and cloud thresholds are comparison evidence.

Sources: [Asteria visibility and ratings module](https://asteria.waddensky.com/chunk-R53URWEF.js), [public app bundle](https://asteria.waddensky.com/main-Y7XXJYGP.js). The event-list logic is recorded in `../19-forecast-and-migrated-screen-acceptance/19-CONTEXT.md`.

## Specific Ideas

- Reference queries: `C/2025 R3` (comet designation, exact and normalised forms resolve the same identity; fragments `-A`, `-B` stay distinct), `panstarrs` (candidate list, never one guess), `ISS` and `NORAD 25544`, `M31` and `NGC 224`, `andromda` (typo, "Did you mean" only after exact fails), `25544` (bare number asks for a namespace).
- Airplane-mode behaviour: Popular matches still work; online groups say "Offline", distinct from "not found". An outage (for example JPL down) shows "Couldn't reach JPL" with retry, never a miss.
- Guidance example: "Best at 23:40 · Magnitude 3.4 against tonight's limit of about 4.5 here. Peaks at 62° in the south." Unknown magnitude: position and timing only, with the brightness-unknown pill.
- Owner's standing rule: unavailable values read `--:--` with one (i) pill and short plain copy.
- Owner's Sky Map work (2026-12-25, commits `280fca9`, `c9d14d4`, `a49eeda`) is outside the original milestone scope but is the baseline: ISS pass preview, paths, observing-night calendar, active-satellite layer with markers (diagonal for ISS, Tiangong, Hubble; small squares for others). Preserve it.

</specifics>

<deferred>
## Deferred Ideas

- Extending the provisional ±1 day orbit limit to Objects for non-ISS satellites — needs an explicit owner decision and qualification wording (map-only today).
- A shared search component used by both Objects and Sky Map (Sky Map results with live providers) — revisit after Objects search is proven.
- Non-ISS satellite pass lists in Objects — remains with the satellite evidence in backlog 999.2 (CAT-07 still open).
- Locking byte and latency budgets from named-device measurements — still owner-deferred (Phase 12 D-05/D-07).
- One real R2 publish and rollback rehearsal — Phase 20 release qualification, after the cost check.

</deferred>

---

*Phase: 18-extensive-catalogue-discovery-and-observing-details*
*Context gathered: 2026-12-25*
