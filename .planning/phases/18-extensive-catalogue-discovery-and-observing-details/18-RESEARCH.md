# Phase 18 — Extensive catalogue discovery and observing details research

**Researched** 2026-12-25  
**Confidence** High for repository contracts and existing behavior. Medium for documented API behavior. Live candidate recall, clearance and physical-device budgets are open.

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions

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

### Claude's Discretion
- Debounce value, result-count and page limits within the 50-result and 100 KB budgets, match ranking within a group, group order, copy for provider states and the pill (within the standing `--:--` plus one pill rule).
- Shard scheme and file layout for index portions, byte-cap numbers (labelled proposals), cache keys per spec s5 (release, mode, namespace, normaliser version) and the 15-minute negative-cache rule.
- How the hand-over from Sky Map passes text and context, and how the Objects search component is structured for keyboard, screen-reader and narrow-layout states.
- Magnitude-versus-limit thresholds for the guidance verdict, provided they are stated on the science page and unit-tested against reference cases.

### Deferred Ideas (out of scope)

- Extending the provisional ±1 day orbit limit to Objects for non-ISS satellites — needs an explicit owner decision and qualification wording (map-only today).
- A shared search component used by both Objects and Sky Map (Sky Map results with live providers) — revisit after Objects search is proven.
- Non-ISS satellite pass lists in Objects — remains with the satellite evidence in backlog 999.2 (CAT-07 still open).
- Locking byte and latency budgets from named-device measurements — still owner-deferred (Phase 12 D-05/D-07).
- One real R2 publish and rollback rehearsal — Phase 20 release qualification, after the cost check.
</user_constraints>

## Project Constraints (from AGENTS.md)

- Use GSD for this explicit command. Read `docs/next-steps.md` §11, `docs/runtime-contracts.md`, `website/AGENTS.md`, then `docs/session-handoff.md` as the authority order. Keep the execution order and owner decisions. [VERIFIED: AGENTS.md:3-23]
- Each affected UI or science example goes through its website page and live React/TypeScript playground with source-backed React and Flutter tabs, then shared Flutter, a byte-identical app mirror, then screen composition. Use tokens, update the sync manifest and excerpts, run the website chain, exercise narrow and 200% text, keyboard, announcements and Red Mode, and inspect screenshots. App and website commits are separate. Keep `.planning` and root `CLAUDE.md` out of staging. Report actual checks and review design improvements directly during verify-work. [VERIFIED: .planning/ROADMAP.md:17-37; website/AGENTS.md; AGENTS.md:15-23]
- End the GSD workflow with the owner feedback prompt. [VERIFIED: AGENTS.md:3-9]

## Summary

Start with one routed, fixture-backed Objects result reaching an immediate identity block and one supported observation, with the website component work preceding its use. Expand the same seams to all five families, the four adapter roles, index lifecycle, localized guidance and cases at the search/observing boundary. The first slice proves integration. The coverage table is a separate acceptance artifact for actual breadth. [CITED: 18-CONTEXT.md D-01–D-14; .planning/ROADMAP.md Phase 18]

Maintain distinct evidence for rights, provider scope and scientific support. OpenNGC has a cleared stated licence. AT-HYG is a candidate with an unresolved upstream licence chain. Existing JPL/CelesTrak approvals cover their stated native operations and past one-off smoke checks. No newly added search operation, new live test, or release is inferred from those records. [VERIFIED: docs/data/catalogue-source-matrix.json:55-87,210-237; docs/observing-reference-inputs.md:621-655]

## Architectural Responsibility Map

| Capability | Primary owner | Supporting owner |
|---|---|---|
| Normalize, route, rank, merge identities, aggregate scope and cancellation | Device catalogue repository | Immutable installed and prefix indexes; explicit provider adapters |
| User text, provider status, route hand-over, detail section states | Flutter providers and documented components | Website demonstrations with fixture-driven states |
| Bounded provider results and upstream policy | Native client using the service's shared policy and queue | Provider servers supply validated source-scoped records |
| Immutable prefix portions, rights and release evidence | Phase 15 release pipeline and static delivery | Device store validates manifests, activation and separate LRU |
| Position, events, photometry and guidance | Device observing services and current input providers | Shared Zone and night synthesis, local clock, qualified model by family |

[CITED: docs/catalogue-spec.md §§5–9; docs/runtime-contracts.md §§Observer selection, Cache ownership, Sky Map runtime; 18-CONTEXT.md D-07–D-14]

<phase_requirements>
## Phase Requirements

| ID | Description | Research support |
|---|---|---|
| CAT-03 | Exact IDs/designations, names, aliases, prefixes and typo candidates with explicit numeric choice and no outage as miss | Namespace and identity boundaries, adapter capability evidence and search-state design below |
| CAT-04 | Popular, live, and bounded on-demand index portions merge with visible scope, completeness and failure | Queue, rights, fake bucket, byte/read guards and coverage matrix below |
| CAT-08 | Immediate identity, progressive observer-specific position, events and naked-eye guidance | Qualified family dispatch, site/night keys and per-hour NELM projection below |

[CITED: .planning/REQUIREMENTS.md:52-59]
</phase_requirements>

## Standard Stack

| Existing dependency / system | Role |
|---|---|
| Flutter and `flutter_riverpod: ^2.6.1` | Current input providers and lifecycle |
| `hive_ce: ^2.11.1` | Existing owned caches, notes and durable provider state |
| `http: ^1.6.0` | Native bounded transport and test seam |
| Python standard library, Dart fixture runners, TypeScript/React already under `website/` | Restartable pipeline, portable fixtures and documented examples |

[VERIFIED: pubspec.yaml:31-71; scripts/astr_catalogue_paths.py:1-27; website/package.json:5-34]. Reuse current dependencies and ports. Package legitimacy audit has no proposed package installs.

## Architecture Patterns

```mermaid
flowchart LR
  Q[Objects text or Sky Map hand-over] --> L[Immediate local index and saved snapshot]
  Q --> R[Debounce or submit and explicit namespace or family routing]
  R --> P[Registered native provider adapter]
  R --> S[Validated prefix portion if publicly cleared]
  L --> M[Canonical merge and scoped status for current query]
  P --> M
  S --> M
  M --> D[Open exact identity and record one recent]
  D --> O[Current observer position and events]
  O --> G[Local guidance from compatible brightness and night samples]
```

### Identity, local retrieval and UI integration

- Keep the four-state exact lookup interface and add a typed free-text search contract beside it. Reuse the literal `enum QueryMode { exact, name, alias, prefix, typo }`; the exact lookup classes are `CatalogResolved`, `CatalogAmbiguous`, `CatalogNotFound`, and `CatalogUnavailable`. Pending, connectivity and per-source status belong to search scope/UI. A complete miss needs a named release, untruncated coverage and a non-typo mode. Scope cache keys by source/release, mode, namespace and normaliser version, additionally normalized query and provider where relevant. Use the specified 15-minute proposal only for validated complete misses. [VERIFIED: lib/features/catalog/domain/identity/catalog_lookup.dart:9-56,98-195; docs/catalogue-spec.md:112-125]
- Local installed lookup is currently equality-based and asynchronous. `findAliases(String namespace, String key, ...)` finds rows whose key equals the request. `InstalledFirstCatalogLookup` resolves ID/alias and can await repository payload before projecting a result. Add bounded, indexed prefix and typo retrieval with fixture-proven I/O. Warm a compact local view outside the keystroke handler and publish immediately available results on every edit; installed disk reads can enrich the current generation without blocking it. Preserve the source/scope distinction when no local snapshot is loaded yet. Honor the aggregate row and transfer ceiling; the component's individual group ceiling never multiplies a search-page budget. Check cursor release, normaliser and query scope. A single row from a truncated alias page cannot prove uniqueness. [VERIFIED: lib/features/catalog/data/artifacts/catalogue_release_reader.dart:105-161,318-369,1041-1119; docs/catalogue-spec.md:91-95,112-125; 18-UI-SPEC.md search layout]
- A query maps materialized candidate metadata to canonical IDs through established redirects or proven source identity. Compare namespaced keys, keep display labels and upstream syntax separate, and preserve comet fragments, duplicate designations, parent/component IDs and multiple named matches. Mint only from validated provider identity, using existing durable device-scope notes and collision/migration behavior; a JPL candidate bearing only a designation can remain a candidate until selected exact resolution binds it. Never force N+1 exact provider calls to populate a page. Show row metadata immediately via a validated identity snapshot, retain typed identity by ID, and keep canonical/legacy deep links and a single route-open Recents owner. Take ownership and selection guards before awaits. [VERIFIED: lib/features/catalog/domain/identity/namespaced_alias.dart:16-42,58-99; lib/features/catalog/data/repositories/orbit_solution_repository.dart:275-345; lib/features/catalog/presentation/providers/object_detail_notifier.dart:61-125; docs/runtime-contracts.md §§Catalogue identity, Cache ownership]
- Keep `3I/ATLAS` as an explicit grammar regression alongside `C/2025 R3`, `73P-B`, provisional asteroids, high-precision Gaia decimal IDs, M/NGC/IC/PGC, NORAD/SATCAT and opaque canonical IDs. The documented prototype routes `3I/ATLAS` to name candidates. Translate grammar to the provider-specific validated form and keep the original input in the Objects field. For a bare number offer namespace choices before any call. Local exact ISS aliases should produce a single result that opens the existing route on tap in the approved UI. [VERIFIED: docs/session-handoff.md:325-335; lib/features/catalog/data/repositories/sbdb_orbit_client.dart:19-54; docs/catalogue-spec.md:99-110; 18-UI-SPEC.md:130-131]
- The current group/pinned field, route and one-pill rules come from the approved UI contract and shared components. The empty-state example at line 221 uses “No match” before the online step despite the later copy rule reserving confirmed absence for complete scope. Resolve the precedence in tasks by using scope-qualified/incomplete empty copy while online or known index work is outstanding. Similarly offline copy should name installed/saved sources actually searched, including the active snapshot when present. Test 0/1/many, focus retention, keyboard submit, accessible Retry labels and hand-over without history contamination. [CITED: 18-UI-SPEC.md §§Layout and Interaction, Copywriting Contract; docs/catalogue-spec.md:112-125]

### Adapters, source registration and background work

| Adapter role | Evidence and implementation boundary |
|---|---|
| Sesame / fixed-object names | CDS describes a name resolver aggregating SIMBAD, NED and VizieR, with result behavior affected by selected resolver options. Treat it as bounded resolution for the explicitly selected fixed-sky family. Unproved candidate/fuzzy modes stay unsupported or open. The separately measured SIMBAD prefix/TAP probe is evidence of a candidate path, with distinct rights and query policy. [CITED: https://vizier.cds.unistra.fr/vizier/doc/sesame.htx; docs/catalogue-search-feasibility.md:15-44] |
| Gaia DR3 VizieR with ESA backup | The prototype demonstrates one deep ID using VizieR `I/355/gaiadr3` and ESA DR3 fallback. ESA documents the same release's main source catalogue, with distinct complementary tables. Validate exact release and full decimal ID at both ends. Match the same semantics before a fallback completes scope, and keep numeric prefix and digit-typo coverage open until supported and evidenced. [CITED: docs/catalogue-d0-report.md §3.2; https://gea.esac.esa.int/archive/documentation/GDR3/Gaia_archive/chap_datamodel/sec_dm_main_source_catalogue/ssec_dm_gaia_source.html] |
| JPL SBDB discovery | The official API documents distinct single/multiple/no-match forms. Multi-match `list` entries carry `pdes` and name; a chosen designation can be resolved individually afterwards. The Query API's `limit` and `limit-from` do not prove that an arbitrary name is filterable or data stable across pages. Leverage site-documented `sstr` within explicit capability and size bounds. Existing `SbdbTarget` only makes exact `'spk'` or `'des'` calls and `SbdbOrbitParser` deliberately refuses `'list'` as ambiguous. Parse discovery separately but serialize it through the same SBDB queue and fair-use/backoff as exact orbit calls. Leave PANSTARRS launch candidate coverage open until a permitted representative probe demonstrates the adapter or authorized path. Quaero was evaluated as a candidate only. [CITED: https://ssd-api.jpl.nasa.gov/doc/sbdb.html; https://ssd-api.jpl.nasa.gov/doc/sbdb_query.html; https://ssd-api.jpl.nasa.gov/; docs/catalogue-search-feasibility.md:15-44] [VERIFIED: lib/features/catalog/data/repositories/sbdb_orbit_client.dart:19-51,139-173,321-374] |
| CelesTrak SATCAT discovery | `CATNR` supports decimal identifiers up to nine digits, and `NAME` is substring search. Treat `MAX` as an upstream hint; prior probe returned seven rows when asked for six. Contrast the existing orbit-refresh flow (GP first, SATCAT only as fallback) with the required SATCAT identity-first search path. A valid SATCAT record can be current, decayed or lack GP. Do no GP lookup per candidate. Reuse the same durable provider cadence, serial queue and stop across Objects, ISS detail and the map. Phase 17's test-only automatic recovery stays test-only. [CITED: https://celestrak.org/satcat/satcat-format.php; https://celestrak.org/usage-policy.php; docs/catalogue-search-feasibility.md:35-44; docs/orbit-provider-contracts.md:78-187] [VERIFIED: lib/features/catalog/data/repositories/celestrak_orbit_client.dart:65-91,489-544,692-751] |

Register exact HTTPS host/path pairs and approved operations before opening a connection. Existing native transport accepts only `{'ssd-api.jpl.nasa.gov', 'celestrak.org'}`, checks HTTPS with port `443`, rejects user info and sets `followRedirects = false`; the browser stub has no native access. Keep separate enablement for new approved operation and source rights, with visible “not available” otherwise. Consume existing native timeout and byte mechanisms and use bounded ordinary URI query parameters. Carry cancellation from superseded query through queued work and per-request abort, ignoring stale results in every callback. Transport `get` currently has no cancellation argument; adding a wrapper generation alone leaves dispatched work running. Preserve settlement ordering and provider stop/backoff accounting when a request has actually seen a status. A new query cannot cancel an unrelated shared orbit refresh, and a CelesTrak stop persists across all calls and app restarts. Never log raw queries, precise location or payloads. On websites show deterministic fixtures instead of calling providers. [VERIFIED: lib/features/catalog/data/repositories/orbit_provider_transport.dart:79-169; lib/features/catalog/presentation/providers/catalogue_observing_provider.dart:34-86; lib/features/catalog/data/repositories/celestrak_orbit_client.dart:748-815; docs/catalogue-spec.md:123-133; docs/orbit-provider-contracts.md §§Source gates, Request discipline]

The owner approved `"runtime_input": {"disposition": "eligible"` for listed native orbit inputs, and the records state “any further live check needs a new approval.” Both providers have `"identity_distribution": {"disposition": "declined"` and `"public_fixture": {"disposition": "declined"` in those rows. Existing broad provider booleans must not silently enable a new operation. Plan synthetic responses and mocked stop/cancellation evidence, a per-operation clearance checkpoint before live enablement/fixtures, and a coverage row for each unresolved mode. [VERIFIED: docs/observing-reference-inputs.md:621-655; 18-CONTEXT.md D-07]

The existing `Hive.openLazyBox<Uint8List>('skyMapActiveGpV1')` is keyed by actual recorded request time. `activeGroup()` may call `_send` after the cadence expires. Add a cache-only read/index projection for Objects, preferably reusing validated parsed data and its actual fetch time. Never call the refreshing accessor from Objects. The app's map uses `static const int _groupBytes = 8 * 1024 * 1024` and `CelestrakDataset.gp.cadence` (`Duration(hours: 2)`). Use a bounded off-UI-isolate warmup of the name and ID index, keep its scope visible, and share nothing back to the map's history or provider cadence. Non-ISS “Show on Sky Map” uses the existing selection route and a clear unavailable outcome if no provisional map position exists. [VERIFIED: lib/features/catalog/data/repositories/celestrak_orbit_client.dart:65-79,155-180,540-577; lib/features/sky_map/sky_satellites.dart:30-118; docs/runtime-contracts.md §Sky Map runtime; 18-CONTEXT.md D-08–D-09]

### Bounded OpenNGC portions and release evidence

Use pinned `"id": "openngc"`, `"release": "v20260501"`, `"rights_status": "cleared-stated-licence"` with the recorded share-alike and credit. The AT-HYG row has `"route": "not-used"`, `"rights_status": "candidate-not-adopted"`, and `"licence_chain_unresolved": true`. Support the format with a synthetic AT-HYG-labelled test fixture, and list the real star portions as gated until a separately reviewed source/release/operation is cleared. Do not add real source rows, shards or upstream payloads based on the name alone. PGC and other deep catalogues keep independently stated live-only rights checks and open modes where no route has evidence. [VERIFIED: docs/data/catalogue-source-matrix.json:55-87,210-237; docs/catalogue-source-questions.md §§Deep-source rights, Discovery-provider questions]

Build immutable release-keyed prefix portions with a validated, bounded manifest, known scope, UTF-8 data, byte/hash/row/read limits and deterministic ordering. Reuse Phase 15 staging/activation/recovery semantics with separate bounded LRU storage for query portions; keep last usable version after failed refresh or interrupted write. Rehearse fake publication, rollback, interruption, oversize, unsafe path, wrong release/schema/hash, low storage, install-pack preservation and query/cache generation boundaries. Use synthetic shard experiments to choose prefix depth, continuation and edit recovery, and retain partial status on budget exhaustion. The test prototype required 15 shards and 598,848 compressed bytes for its Andromeda typo, so it cannot justify the Phase 18 100 KB budget. Freeze measurement claims only with named-device data. [VERIFIED: docs/catalogue-search-feasibility.md:46-68; lib/features/catalog/data/artifacts/catalogue_manifest.dart:10-41; docs/catalogue-spec.md:310-332; .planning/phases/15-catalogue-artifacts-and-owned-caches/15-CONTEXT.md D-05/D-07]

### Progressive detail and guidance

- Snapshot identity first, test direct deep-link/restart and seed IDs through route migration. Resolve position and rise/set in independent current-input projections, preserving loading/failure/freshness per region while showing identity. Keep context, timezone, time mode and object/solution/ownership out of each other's identity domains. Key result inputs with actual observer site and its height provenance, local selected date/night, selected instant for position/current time, object, model and orbit solution where applicable. Complete superseded updates in a fake-clock test in reverse order and verify they cannot flash stale text for the new site or day. [CITED: docs/runtime-contracts.md §§Observer selection and asynchronous work, Common data envelope, ISS tracking; docs/catalogue-spec.md:240-243; 18-CONTEXT.md D-12]
- Dispatch fixed stars/deep-sky to the Phase 11/16 stored direction and qualified observing boundary, since `CatalogueObservingImpl` explicitly returns “Fixed-sky objects are computed from their stored direction, not by this service.” Use typed qualified planets, distinct natural-satellite unsupported-kernel, and selected exact/model-bound small-body results. Retain the existing graph and ISS section. For non-ISS rows render identity plus `--:--` and the one info pill; `qualifiedElementAge = <SatelliteOrbitClass, Duration>{}` stays empty. No remote position computation or scope extension is needed. [VERIFIED: lib/features/catalog/data/services/catalogue_observing_impl.dart:33-90,150-219; lib/features/catalog/data/services/satellite_observing.dart:79-144; docs/astronomy-replacement.md §§Fixed-sky records, Per-family support; docs/iss-orbit-qualification.md §9]
- Use Zone and current nightly conditions actually available. The existing pure calculator creates hourly `SkyHour.nelm` samples, which already incorporate the documented calibration, moon and aerosol effects. `SkyVerdict` currently exports night state and a window/now classification but omits the numeric per-hour samples. Project a timestamped current-input slice from the same computation and use compatible visual apparent magnitude and qualified altitude over the same selected site and observing interval. Use the released model's degree and brightness limits, treating legacy unknowns, incompatible bands, and missing forecasts explicitly. Do not substitute asteroid absolute H, comet M1 or an invented per-state magnitude limit for apparent magnitude. Use cold, same-site fresh/estimated, outdated, missing, future-date and polar/no-astronomical-night fixtures. Compare magnitude and the available limit only with eligible sky and altitude. For extended DSOs an integrated magnitude cannot by itself justify an unqualified visibility claim. State the threshold, band assumptions and examples on the science page. [VERIFIED: lib/core/utils/astr_sky_model.dart:25-47,334-367; lib/features/dashboard/domain/logic/sky_verdict.dart:38-105,147-227; lib/features/dashboard/presentation/providers/night_window_provider.dart:59-76,123-145; docs/astr_sky_synthesis.md §§3,6–9,13; docs/catalogue-spec.md §9]
- Privacy and provenance stay intact at all boundaries. An unavailable orbit/height/specific operation remains distinguishable from brightness unknown and from a known object below the horizon. Use selected time in the observer's zone. `now` belongs to live time mode in the current site frame. Test valid estimates against visibility evidence, never the geometric horizon or a successful API response alone. [CITED: 18-UI-SPEC.md §§Detail screen, Guidance card; docs/runtime-contracts.md §§Guidance eligibility, Orbit solutions; docs/catalogue-spec.md §9]

## Don't Hand-Roll

| Concern | Reuse |
|---|---|
| Canonical IDs, exact-state behavior and saved references | `ObjectId`, `NamespacedAlias`, legacy resolver, permanent redirects, scope and identity notes |
| Queues and refusal handling | Same singleton orbit clients and durable CelesTrak policy, extended with dedicated discovery parsers |
| Artifact activation and rollback | Phase 15 manifest constraints, release installer and fake-bucket harness |
| Location, calendar and calculation qualification | Shared observer selection, night/hour projection and qualified observing paths |
| App design and status | Existing Astr roles and documented components; add the 3 approved documented components and field submit support |

[VERIFIED: lib/features/catalog/presentation/providers/catalogue_observing_provider.dart:34-120; lib/features/catalog/data/artifacts/catalogue_release_reader.dart:213-229; scripts/test_catalogue_release.py:1352-1395; 18-UI-SPEC.md component inventory]

## Runtime State Inventory

| Category | Current item | Handling |
|---|---|---|
| Stored data | Active catalogue pointer, previous release, owned payloads and Recents tokens, identity notes, durable CelesTrak policy/state, saved-position references and separate Sky Map active group | Preserve existing keys and migrations. Add separate versioned shard storage. Record a reversible rollout for any required state-machine change. |
| Live service config | Existing Phase 12 bucket owner gates O3/O4 open | Fake bucket. No production update scheduled in this phase. |
| OS-registered state | No route or app identity rename specified | Retain shell, deep links and app location permissions. |
| Secrets and env vars | Existing provider contact comes from the package version and public project address | Reuse the registered approach. No secrets in UI/docs/test fixtures. |
| Build artifacts | Installed Phase 15 release and shipped seed/map inputs | Validate schema compatibility and documented cursor versions. Preserve source mirror generation. |

[CITED: docs/runtime-contracts.md §§Catalogue identity, Cache ownership, Sky Map runtime; docs/catalogue-spec.md:326-332; lib/features/catalog/presentation/providers/catalogue_observing_provider.dart:43-74; docs/session-handoff.md §§Phase 15, Sky Map]

## Common Pitfalls and Open Questions

1. **Candidate support and clearance.** Names/prefixes/typos are independent of exact coverage. Track each of five UI families and each of five modes, deep released sources/components and source/operation clearances. Show built, owner-gated or open states with evidence. The catalogue spec adds constellations/asterisms as a distinct family with source selection outstanding; retain that row and distinguish the existing map catalogue from Objects coverage. Do not shrink launch scope. [CITED: docs/catalogue-spec.md:21-36,87-125; docs/catalogue-source-questions.md; 18-CONTEXT.md D-14]
2. **Shared service correctness.** Test switch-query races, debounce submit coalescing, provider reply order and physical cancellation, bounded results, malformed data versus valid empty, policy rejection and same-device ISS/Map concurrent access. A successful capped page or permissive fallback is still insufficient proof of a complete miss. [CITED: docs/catalogue-spec.md:110-125; docs/orbit-provider-contracts.md §§Source gates, Request discipline]
3. **Licensed examples and production cost.** Use approved examples where redistribution is explicitly permitted. For live-only rows, synthetic responses in committed tests and real data only after authorized capture in the appropriate local-only store. Preserve Phase 20 as the publication/cost and device gate. [VERIFIED: docs/observing-reference-inputs.md:621-655; docs/catalogue-spec.md:324-332; 18-CONTEXT.md D-11]
4. **Design and capability separation.** Results need names/designations/families immediately; preserve row performance by keeping calculations out of the list. Certify accessibility with actual focus/announcement checks, narrow screens, text scale, Red Mode and screenshots. “No match” needs complete scope. Never let content from old input satisfy a new site's guidance. [CITED: 18-UI-SPEC.md §§Layout and Interaction, Accessibility; docs/runtime-contracts.md §§Observer selection, Guidance eligibility]

## Environment Availability

| Check | Observed |
|---|---|
| Node and npm | `v25.8.2`, `11.11.1` from their version commands |
| Python | `3.14.6` from version command |
| Flutter | Binary located at `/opt/homebrew/bin/flutter` but `flutter --version` hit “engine.stamp: Operation not permitted” in the read-only SDK cache. Use the normal project Flutter commands with a writable SDK or authorized SDK access at execution. |
| Dart vectors | Existing cached SDK binary ran the Dart shared-vector script successfully. |
| Dependencies | `website/node_modules` and `.dart_tool` present at planning time. |

No live provider calls were made. Local checks run in research: Python path vectors and corruption checks passed, Dart path vectors passed (27 reads), source-matrix consistency passed, website source-copy check passed (130 originals). Flutter analyzer/test suites, website builds/lint and visual acceptance were not run. [VERIFIED: local command outputs, 2026-12-25]

## Validation Architecture

Use repo Flutter unit/widget integration, Python standard-library tests and the established website check chain. Run the narrowest targeted suite after each task, affected phase suites after a wave, then full applicable analysis, checks and visual review for phase acceptance. Every new behavior gets a named fixture and a command in its owning plan.

| Requirement / case | Existing runnable evidence or extension seam |
|---|---|
| CAT-03 grammar, exact ID, aliases, typo, numeric choice | `python3 scripts/astr_catalogue_paths.py --check` and `dart run scripts/astr_catalogue_paths.dart`. Extend `docs/data/catalogue-paths-vectors.json` for interstellar and real production routing parity. Run `flutter test --no-pub test/features/catalog/domain/identity` for identity invariants. Add fixture traces for unknown, scope, deep exact, ambiguous name and no silent digit correction. |
| CAT-03/04 fake providers, policy, supersession and bytes | `flutter test --no-pub test/features/catalog/data/repositories/orbit_provider_client_test.dart`. Add fake discovery cases for each adapter including policy fail-closed, protocol/malformed, offline/timeout/429, CelesTrak restart stop shared with Map, Gaia fallback and composite cancellation. |
| CAT-04 release, cache and rights | `python3 scripts/catalogue_matrix_check.py --check`, `python3 -m unittest discover -s scripts -p test_catalogue_release.py`, `flutter test --no-pub test/features/catalog/data/artifacts/catalogue_release_test.dart test/features/catalog/data/owned_cache/catalogue_recents_test.dart`. Add fake bucket and separate cache/reader assertions; scope maps reconcile manifest count and excluded modes. |
| CAT-04 UI and hand-over | `flutter test --no-pub test/features/sky_map/sky_search_test.dart test/features/catalog/presentation/screens/iss_objects_route_test.dart`. Extend Objects widget coverage for route, ISS aliases, Recents, group statuses, keyboard and async behavior. Review accessibility/Red Mode and screenshots on the app and website. |
| CAT-08 position, events, stale, unknown and resolved guidance | `flutter test --no-pub test/features/catalog/data/services/catalogue_orbit_integration_test.dart test/features/catalog/presentation/providers/object_input_state_test.dart test/features/catalog/presentation/screens/object_detail_screen_test.dart`. Extend fixtures for fixed sky, Solar system, fragment/hyperbolic, unsupported moon, stale/decayed satellite, qualified ISS and guidance threshold/sky eligibility. Keep `docs/data/observing-family-vectors.json` and the science page aligned. |
| Website and mirror | `node website/scripts/sync-source.mjs --check`; byte-compare touched Flutter pairs; `cd website && npx tsc --noEmit && npm run lint && npm run build && npm run build:turbo && npm run check && npm run check -- --http prod`. Visual review remains manual with recorded views and states. |

Wave 0 gaps belong in the first affected tasks: deterministic fake search transport and clock; candidate, pagination and copyright-safe synthetic fixtures; shard interruption and bounded query fixtures; shared Zone/night and observation fixture; screen-reader and keyboard walkthrough. Dev workflow evidence is independent of approvals needed for named physical devices, provider live captures or R2. [CITED: .planning/ROADMAP.md mandatory completion gate; docs/catalogue-spec.md §§10,12; 18-UI-SPEC.md verification]

## Security Domain

Apply the project ASVS L1 review to validation and encoding, bounded API/files, secure connections, logging/privacy and data protection. This feature adds no account/session flow. Restrict registered scheme/host/path and redirect handling, avoid interpolated ADQL or filesystem paths, constrain release names and reject unsafe shard paths, cap untrusted compressed/unpacked responses and validate schema/release and integrity using existing libraries, redact query/location data, and prove cancellation and provider stop behavior under fake transports. A cache failure or invalid source cannot turn into a miss. Name unique threat IDs in executable plans and verify fail-closed behavior. [CITED: https://asvs.owasp.org/; .planning/config.json workflow security settings; docs/catalogue-spec.md:112-133,324-332]

## Assumptions Log

No proposed live search capability is counted as demonstrated without supporting project evidence. Mobile-operation clearance for newly built routes, coverage gaps, per-device budgets, and the remaining gates above are explicit acceptance conditions.

## Sources

- [JPL SBDB API](https://ssd-api.jpl.nasa.gov/doc/sbdb.html), [SBDB Query API](https://ssd-api.jpl.nasa.gov/doc/sbdb_query.html), and [fair-use policy](https://ssd-api.jpl.nasa.gov/).
- [CelesTrak SATCAT documentation](https://celestrak.org/satcat/satcat-format.php) and [usage policy](https://celestrak.org/usage-policy.php).
- [CDS Sesame resolver](https://vizier.cds.unistra.fr/vizier/doc/sesame.htx) and [ESA Gaia DR3 main source data model](https://gea.esac.esa.int/archive/documentation/GDR3/Gaia_archive/chap_datamodel/sec_dm_main_source_catalogue/ssec_dm_gaia_source.html).
- [OpenNGC upstream](https://github.com/mattiaverga/OpenNGC) and the in-repo `docs/data/catalogue-source-matrix.json` for release-specific decisions. Direct AT-HYG and VizieR catalogue documentation URLs were unavailable to the browser tool. Existing in-repo evidence supplies the recorded routes and rights state.
