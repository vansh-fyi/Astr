# Extensive catalogue: launch specification

Prepared 2026-10-10, revised the same day around the zero-operating-cost and non-commercial decisions and the measured three-path prototype. The catalogue delivery stages and numerical budgets below remain subject to their evidence gates. Section 13 records the Sky Map already built in Astr.

Evidence: [D0 investigation](catalogue-d0-report.md) pins evaluation sources, verifies the comet example and reports the measurements. The site page [Catalogue lookup](../website/content/catalogue-paths.mdx) documents the three lookup paths. D0 remains open for source rights, deep-source reconciliation, and every phone and object-storage measurement.

## 1. Release boundary

The launch scope includes a dependable stargazing planner, extensive astronomical object discovery and the built-in [Sky Map](#13-interactive-sky-map). The map's viewport and search coverage are narrower than the launch catalogue requirements below.

The owner requires obscure and newly catalogued objects to be discoverable, including comet designations such as `C/2025 R3`. Three constraints bind the design:

- **No operating cost.** Beyond app-store fees, nothing is paid to run the catalogue. No catalogue server is operated. Storage shares the Cloudflare R2 allowance the zone data already uses.
- **Strictly non-commercial.** No advertising, purchases, tips or donation links tied to Astr. The product is free and open source.
- **Breadth is not reduced** to meet the cost constraint. Where Astr does not host a source, it asks the service that does.

Core story: search an object's designation or name, resolve its identity, inspect its data and provenance, and obtain observing information for the selected place and time where the available data supports it. If an upstream source contains the object, popularity must not determine whether Astr can find it.

“Everything” means broad, documented coverage across object families, not a scientifically impossible guarantee about every object ever observed. Publish a coverage manifest listing source releases, record counts, selection rules, excluded records and reasons. Missing data must not be presented as non-existence. Scope reductions require an explicit product decision; implementation stages below do not shrink launch scope.

## 2. Coverage contract

| Family | Launch requirement | Source and route (see section 6) |
| --- | --- | --- |
| Stars | Deep survey identifiers plus popular names; bright-star coverage, multiple systems and variable-star classifications where provided | Gaia DR3 for deep coverage, reached by live lookup (VizieR first, ESA archive as backup) and not hosted by Astr; a bundled bright subset and Hipparcos for the core. Both are ESA CC BY-NC 3.0 IGO and credited to ESA. Full selected-release identifier lookup is the target, not a small magnitude-limited list. |
| Deep-sky objects | Galaxies, nebulae, clusters and other supported extended-object classes, well beyond Messier | OpenNGC including its addendum for the core; PGC2003 and 2MASS XSC as packs or blocks once their rights are known. Assess HyperLEDA, NED and CDS catalogues separately for export, redistribution and alias rights. OpenNGC alone does not satisfy the ambition. |
| Solar system | Sun, planets, dwarf planets and natural satellites; catalogue identity even when a particular moon lacks a supported position model | JPL data; select planetary and satellite kernels and verify redistribution. A planetary kernel alone must not be assumed to cover every moon. **Phase 16:** 460 moons of other planets are listed by name and identifier from a dated JPL snapshot, with position and events declared unsupported ([natural-satellite directory](natural-satellite-directory.md)); no satellite kernel is selected. |
| Small bodies | Comets, asteroids and other minor bodies, including interstellar designations and fragments | JPL SBDB called live from the device for identity and orbital solutions. A bundled dated set needs SBDB redistribution cleared; without it small bodies are live-only. MPC is not used. No popularity filter on identity search. |
| Artificial satellites | Publicly catalogued satellites, with current available elements; historical/decayed objects labelled appropriately | CelesTrak GP and SATCAT called live from the device. Packs of elements are not published until CelesTrak confirms redistribution. No implication of coverage of non-public objects. |
| Constellations and asterisms | Searchable familiar groupings, distinct from physical objects | Select attributed identity/geometry sources; artwork and cultural datasets have separate rights. |

Stellarium's own product page advertises billion-scale stellar coverage and millions of deep-sky objects, with reduced offline datasets. This is a breadth benchmark, not evidence that we may redistribute its catalogues or code. Match coverage through suitable upstream sources, not by scraping a competitor. [Stellarium product description](https://www.stellarium-labs.com/stellarium-mobile-plus/).

D0 must produce a coverage matrix against that benchmark, including long-tail identifier lookup and representative catalogue families. It must name the exact stellar release and deep-sky sources. Until those are selected and measured, do not claim catalogue parity or mark D0 complete.

Search-mode evidence: [names, prefixes and typo feasibility](catalogue-search-feasibility.md) records bounded live probes and an OpenNGC alias-index experiment. Quaero is a new candidate for small-body discovery, not yet an adopted provider. Global fuzzy coverage, index rights and production read budgets remain open; the Recents rule is unchanged apart from the cap, raised from 20 to 40 on 2026-12-06.

## 3. Current code and migration boundary

- `lib/features/catalog/presentation/providers/catalog_repository_provider.dart` selects `CatalogRepositoryImpl`, which currently serves a hard-coded list.
- `lib/core/engine/database/` is a separate SQLite path. Growing its seed alone does not change the catalogue screen.
- The mobile database initialiser copies an asset only when the file does not exist and opens version 1. Existing installations need an explicit upgrade path.
- Two `IAstroEngine` interfaces exist, under `core/engine/interfaces` and `features/astronomy/domain/repositories`. Inventory callers and unify behind an adapter before replacing implementations.
- Existing visibility code depends directly on `sweph`. The repository's `NOTICE` makes removal from distributed builds a release gate.

**Inventory (Phase 12, searched 2026-12-07).** The counts come from searches over `lib/` and `test/` at that date and say nothing about later code.

- First `IAstroEngine`, `lib/core/engine/interfaces/i_astro_engine.dart`: `grep -rln "interfaces/i_astro_engine.dart" lib` finds 1 file, `lib/core/engine/astro_engine.dart`, which holds its only implementer (`AstroEngine`). No other file in `lib/` or `test/` imports it, and nothing outside that file refers to the `AstroEngine` class.
- Second `IAstroEngine`, `lib/features/astronomy/domain/repositories/i_astro_engine.dart`: `grep -rln "repositories/i_astro_engine.dart" lib` finds 12 files, one implementer (`JplAstroEngine`) and 11 callers (astronomy, dashboard and forecast providers, the catalogue visibility service, the rise and set provider and the visibility graph widget, and the forecast repository). `grep -rl "repositories/i_astro_engine.dart" test` finds 9 test files, and 7 test files define a fake that implements it.
- SQLite path, `lib/core/engine/database/` (`DatabaseService`, `DsoRepository`, `StarRepository`, opening `assets/db/astr.db`): `grep -rln "engine/database/\|DatabaseService\|DsoRepository\|StarRepository" lib | grep -v "^lib/core/engine/database/"` finds 2 files, and both mention `DatabaseService` only in a comment contrasting it with the separate location database. There is no production consumer. The 5 test files under `test/core/engine/database/` are its only users. The catalogue screen is served by the hard-coded seed list in `CatalogRepositoryImpl`, so the two catalogue data paths are the seed list (used) and this SQLite path (unused).

Unification stays with the engine work (D2) and the catalogue repository (D1, Phases 15 and 18); Phase 12 changes neither interface nor path. `assets/db/astr.db` must not be relied on or changed: the legacy ID table binds its SQLite star and deep-sky keys only so references to them can be migrated.

Preserve usable UI/domain code behind adapters. Introduce one catalogue contract for screens, local packs, static blocks and live lookups. Saved references use stable Astr IDs; migrate legacy IDs via a permanent redirect table. Migrations must preserve saved locations and preferences, and any persisted object references found during the inventory.

## 4. Identity and data model

Use separate, versioned records rather than one object structure with an untyped bag of optional numbers:

| Record | Required information |
| --- | --- |
| Object | Stable opaque `object_id`, family, subtype, display name, source identifiers, record version, merged/retired status |
| Alias | Original text, source namespace, normalised lookup key, language where relevant, ambiguity and target ID(s) |
| Astrometry | Frame, reference epoch and time scale, RA/Dec with units; proper motion convention and units, parallax, radial velocity and uncertainty when present |
| Photometry | Value, passband, uncertainty, source epoch and variability; unknown is null, never zero |
| Extended-object data | Angular axes, position angle and wavelength context, surface brightness where available; parent/component relationships |
| Orbit solution | Source solution ID, epoch/time scale, centre/frame, representation and units, applicable interval, retrieval timestamp, uncertainty/quality fields and propagator |
| Derived result | Observer/time interval, model version, input versions, frame, quality state and validity interval |
| Provenance | Source release/URL, upstream ID, retrieval time, file hash, licence/attribution reference, field-level precedence where sources disagree |

Keep large upstream identifiers as strings across JSON and JavaScript, and as 64-bit integers in binary files. Never coerce Gaia IDs or H3 indexes through a floating-point number. An Astr ID must survive source upgrades, renames and merged records. Store redirects for merges; explicitly model split records and ambiguous matches.

Normalisation recognises designation grammar. Support case, spacing and leading-zero variations such as `C/2025 R3`, `c/2025 r3`, `c2025r3` and `c2025 r03`, which share one key, without collapsing distinct comet fragments (`C/2025 R3-A` and `-B`) or unrelated namespaces. The normaliser has shared test vectors in `docs/data/catalogue-paths-vectors.json`, passed by the Python and Dart prototypes. Common names such as PAN-STARRS may refer to many objects: show disambiguated results, not a single guessed match. Positional proximity alone is insufficient evidence to merge sources.

**Delivered in Phase 12 (contracts and fixtures; no catalogue is built).** The owner approved the identity decisions on 2026-12-07 (`docs/data/catalogue-id-decisions.json`):
- **ID format.** An Astr ID is 13 Crockford Base32 characters, 62 random bits plus one scope bit, opaque and never derived from a source key. The scope model is two-scope: first character 0 to 3 is hosted (minted only by the ledger tool), 4 to 7 is device (minted on the phone for a live-only object the hosted catalogue does not know, and redirected to the hosted ID when it later enters a pack). There is no integer form, because a 63-bit value does not survive a JavaScript number.
- **Ledger.** `docs/data/catalogue-id-ledger.jsonl` is append-only. Each line is canonical JSON with the SHA-256 of the previous line, so an edited history or a re-assigned ID is detected. The kinds are mint, bind, merge, split and retire. The committed ledger holds the 49 genesis lines (34 mint, 15 bind) for the bundled seed and the SQLite file's keys. The permanent redirect table is a projection of the ledger.
- **Redirects.** A merge points at one survivor, a split offers its targets and picks none, and a retirement is a stated fact from the source, not a miss. A chain of at most 8 merges is followed; a cycle or a longer chain is a malformed answer, never a miss. An old identity keeps its redirect permanently.
- **Identity record.** The per-device note of section 7: five keys, a 64-byte name, at most 8 aliases of 48 bytes, 512 bytes in all.

The full contract, with class names, fixtures and bounds, is in [runtime contracts, Catalogue identity and lookup contract](runtime-contracts.md#catalogue-identity-and-lookup-contract-phase-12). The code is `lib/features/catalog/domain/identity/` and `lib/features/catalog/data/legacy/`, and the shared fixtures are `docs/data/catalogue-identity-vectors.json`.

## 5. Lookup contract

There is no catalogue API server. The app contains one repository that answers a query from three paths and merges the results by stable ID.

**Owner decision: all search modes are launch requirements across the declared online corpus.** Exact designations, common names/aliases, and exploratory prefix/typo searches must not be restricted to bundled or installed data. The runtime flow is fetch missing or stale source data, validate it, calculate supported observing information, cache reusable inputs/results, and remove disposable cache entries. Check reusable cached data first; opening the same object must not force another fetch or calculation. This is the required behaviour, not evidence that the current providers or prototypes implement it.

The earlier local-only fuzzy-search restriction is superseded. **Owner-approved delivery approach:** bundle a compact popular-object name/alias index for immediate offline search; use online providers for wider discovery; fill search gaps with small on-demand portions of permitted static name indexes. Downloaded portions have a separate bounded storage budget and least-recently-used eviction. Replace index versions safely, retaining the previous usable version if an update fails. Opening an object fetches missing details and calculates supported visibility under the unchanged 40-object Recents policy. Provider selection, index format, numerical byte/read budgets, update frequency and full-corpus feasibility remain D0 gates within the zero-cost constraint. Catalogue-source coverage and search-mode coverage must both be demonstrated; exact-ID access alone does not satisfy this decision.

| Path | Used for | Contract |
| --- | --- | --- |
| 1. Local index | bundled core and installed packs | SQLite alias table. Exact key first, then prefix, at most 50 results, deduplicated. Bounded queries, no full scans. Never waits for the network. |
| 2. Static blocks | identifier tables Astr may publish and that fit the storage allowance | Sorted fixed-size blocks behind a two-level index of first identifiers, read by HTTP range requests of plain files. With a cached root, a lookup uses at most two reads: one index page and one data block; a cold root adds a request. Only validated absence returns null. Corruption is an error, never a miss. |
| 3. Live lookups | the long tail others already serve | One request at a time per service, an identifying User-Agent, results cached with fetch time, back-off on errors, and a stop on any non-200 from CelesTrak. Bounded identifier or supported candidate-search requests only; no full-table scans or unbounded per-keystroke calls. |

**Owner-approved typo behaviour:** names may produce spelling suggestions. For catalogue designations, try the exact identity first, including the permitted grammar normalisation above. If no exact match exists, present available possible matches as clearly labelled suggestions and require the user to choose. Never silently alter digits, change identity or open a suggested object automatically. An existing exact ID must not be treated as a typo merely because another object is more popular. A timeout or unavailable source is not a confirmed exact miss. Candidate retrieval and numeric-ID typo coverage still need D0 validation; this interaction decision does not establish that every source supports them.

Routing uses explicit namespaces and recognised designation grammar, never number length:

| Input | Route / behaviour |
| --- | --- |
| `Gaia DR3 <id>` | VizieR DR3, ESA DR3 backup; retain the release in identity |
| `NORAD <id>` or `SATCAT <id>` | SATCAT identity first, then GP if current elements exist; no GP result does not mean no satellite |
| `C/2025 R3`, `73P-B`, `2024 YR4`, `MPC 1` | JPL small-body adapter; preserve fragments and translate the internal key to the provider's supported designation syntax |
| `M31`, `NGC 224`, `PGC <id>` | Local aliases, then a declared fixed-catalogue resolver or published identifier index |
| Bare number, including a long number | Show local candidates and request a namespace choice; never silently assume Gaia or NORAD |
| `Halley`, `ISS`, `PANSTARRS` or another name | Local candidates first. Let the person select stars/deep sky, small bodies or satellites; the selected family routes to Sesame, JPL name search or SATCAT respectively. Do not send every name to every service. |

Name search is not equivalent to exact identifier resolution. Each adapter declares exact, alias, prefix and disambiguation capabilities, pagination and known exclusions. JPL ambiguous matches must remain candidates; a survey/discoverer name such as PANSTARRS must not collapse to one comet. If a provider cannot supply that candidate search, return an unsupported-query reason and offer a designation or family refinement. The required PANSTARRS candidate experience remains a launch gate until an adapter or permitted local alias index demonstrates it. Exploratory and typo matching must cover the declared online corpus; cached/local suggestions may appear first, with their scope labelled until broader retrieval completes. These routing rules are shared Python/Dart fixtures; provider adapters themselves are not implemented.

Return these independent fields with results: query mode and family, connectivity (`online`, `offline`, `unknown`), completeness, source/release coverage, truncation/next cursor, and per-source status/reason. Source status distinguishes pending, valid match, confirmed miss, timeout, rate limit, unavailable service, invalid response and unsupported query. Never use HTTP success as a completeness flag.

| Evidence | Completeness |
| --- | --- |
| Required work is still outstanding | `pending` (local results may already be shown) |
| Every source required for the declared query scope validated its answer, without truncation | `complete` |
| Scope is incomplete, failed, unsupported or truncated, but there are usable results | `partial` |
| Scope cannot be answered and there are no usable results | `unavailable` |

Completeness is scoped: an exact identifier can be resolved without proving every alias is searchable. An empty `complete` search is a confirmed miss only in the declared source release/query scope. A successful fallback may complete an exact query only if it covers the same release and semantics. A fully installed offline pack can completely answer a search explicitly scoped to that pack; it cannot complete global search. Show offline separately from an upstream failure on an online phone.

Only validated, complete misses may enter the proposed 15-minute negative cache. Never cache outages, malformed responses, unsupported searches or truncated answers as absence. Include source release, query mode, namespace and normaliser version in cache keys. Invalidate misses when relevant packs/releases change. Keep search keys separate from display labels and provider request syntax. Local results appear immediately; merge only through established identity/crossmatch mappings, never name or position alone. Cancel or ignore old responses after a new query. Changing location or date must not let old visibility results overwrite the new context.

Acceptance fixtures include ambiguous bare numbers, explicit Gaia IDs, periodic and fragmented comets, PANSTARRS candidate search, satellite identity without GP, valid empty answers, HTTP-200 error payloads, pagination, rate limits, primary failure with valid fallback, and mixed local/remote results. Each adapter needs representative real permitted fixtures before its family is launch-ready.

Static files published for the app:

- `coverage` manifest: source versions, record counts, known gaps and supported query modes.
- `packs` manifest: versioned packs, sizes, dependencies, hashes and client compatibility.
- The block files and their index pages, each immutable and named by release.

Search does not need device coordinates, and location-dependent calculations run locally. A live lookup sends the search text and the device's network address to the service, so the privacy policy must say so, and the app must keep queries free of location.

Acceptance for the owner's example: a dated upstream lookup must first establish whether `C/2025 R3` exists and what identity and aliases it has. If present, capture a permitted source fixture and require exact and normalised searches to resolve the same identity. If absent, preserve the example as a pending discovery case and use another verified comet fixture for the positive path. Do not fabricate its name or orbit to make the test pass.

**Lookup states as built (Phase 12).** The contract every path implements answers an identity or an alias in its namespace with one of four states: resolved (exactly one object, with provenance and a freshness of current, stale or partial), ambiguous (candidates, at most 50, never an identity), not found (with the scope that was searched) and unavailable (an outage, timeout, rate limit, denial or malformed payload, with its reason). Ambiguity and outage are distinct states: an outage is never a miss, and a miss is a confirmed absence only when the searched scope was complete and not truncated, which a typo-mode scope can never be. There is no pending state; waiting is a screen state. A bare number answers ambiguous with the namespaces to choose between. The existing repository's availability values map onto these states as described in the runtime contract, and the bundled seed's silence is an incomplete scope, never absence. The free-text query grammar and result contract are built in Phase 18 (next paragraphs); the live adapters are not.

**Search grammar and result contract as built (Phase 18).** Free-text search sits beside the four-state exact lookup; it does not replace it. The grammar is one Dart implementation, `lib/features/catalog/domain/identity/catalogue_search.dart`, which the app and `scripts/astr_catalogue_paths.dart` both run, with a paired Python port in `scripts/astr_catalogue_paths.py`. Both pass the same vectors in `docs/data/catalogue-paths-vectors.json` (the `normalise`, `queries` and `search` suites, plus the legacy keys the ledger binds), so a drift in either fails both.

A typed query is classified once into three separate things: the text the person typed (never rewritten), the search key and namespace alias key a lookup compares, and the validated provider designation. Only a non-empty designation may be sent to a provider.

| Route | Recognised input | Provider request |
| --- | --- | --- |
| `canonical_id` | A canonical Astr ID (13 Crockford Base32 characters, at least one letter) | none, answered locally |
| `legacy_route` | A seed key the ledger binds, exactly as the detail route accepts it (`andromeda-galaxy`) | none, answered locally |
| `gaia_dr3` | `Gaia DR3 <digits>`, kept as text so every digit survives; 10 to 19 digits and at most 2^63 - 1 | VizieR, ESA backup |
| `satcat` | `NORAD <digits>` or `SATCAT <digits>`, 1 to 9 digits | SATCAT |
| `small_body` | Comet (`C/2025 R3`, `c2025r3`, fragments `-A` and `-B` kept distinct, `73P-B`, `1P/Halley`), interstellar (`3I/ATLAS`, `3I ATLAS`, `1I/ʻOumuamua`), provisional (`2024 YR4`), numbered (`MPC 1`, `ASTEROID 433`, `(433) Eros`) | JPL, in the provider's designation syntax (`C/2025 R3`, `2024 YR4`, a number); the translation is a proposal and has not been tried against JPL |
| `fixed_catalogue` | `M`, `NGC`, `IC`, `PGC` or `HIP` with a number inside the catalogue's published extent | local aliases, then the declared fixed-catalogue resolver |
| `choose_namespace` | A bare number | none until the person chooses a namespace |
| `name_candidates` | Anything else | none until the person chooses a family |

Folding is ASCII only, as in the `alias-1` normaliser; no Unicode folding is claimed. `433 Eros` and `61 Cygni` are names (a number before a word is also a Flamsteed or cluster name), and only the parenthesised `(433) Eros` is a numbered asteroid. A bare number lists only the namespaces it can belong to (25544 offers PGC, HIP, NORAD and SATCAT, not NGC or Gaia); the extents are provisional: Messier 1 to 110, NGC 1 to 7840, IC 1 to 5386, HIP 1 to 120404, PGC, NORAD and SATCAT up to nine digits, Gaia ten to nineteen digits. They hide an impossible choice and never decide that an object exists. An explicit number outside its extent is invalid and sends nothing.

Each search returns one snapshot with independent fields: the merged rows, the "Did you mean" rows, every source's own status, connectivity, completeness (`pending`, `complete`, `partial`, `unavailable`, as the table above), the source releases searched, truncation with the next cursor, and the exact-identity state. Rows merge only by stable identity (a canonical Astr ID, or a `namespace:key` source identity until one is bound, then through permanent redirects); the same name on two identities stays two rows. Rows rank exact identity or alias, then prefix, then fuzzy, ties by Popular position and then a stable key. A search shows at most 50 rows and transfers at most 100 KB over the network in total across sources; a source that would pass the byte ceiling is dropped whole and the answer reads as truncated. Both numbers are provisional ceilings, not measurements.

An exact identity is `resolved` when any source finds it, `confirmed_miss` only when every required source gave a validated, complete, untruncated, non-typo answer for exactly the same namespace and normalised key with a named release, and `unresolved` in every other case: a pending, timed-out, offline, rate-limited, unsupported, not cleared or truncated source leaves it unresolved. A required source may be a group whose members stand in for each other (a validated ESA answer for a failed VizieR one), and a complete local scope never overrides a required unresolved remote source. "Did you mean" rows appear only when no exact identity is known, below the rows, and a person must tap one; nothing opens by itself and the typed text stays in the field. A digit-changed designation is offered only after a confirmed scoped exact miss, so a pending, failed or truncated answer never suggests one; spelling candidates for a name are separate and need no such gate.

A cursor is bound to the query key, release, mode, namespace and normaliser version, and is refused anywhere else (`wrong_release`, `wrong_normaliser`, `wrong_mode`, `wrong_namespace`, `wrong_query`, or `malformed`).

**Search repository as built (Phase 18).** `lib/features/catalog/data/repositories/catalogue_search_repository.dart` answers one typed query from independent sources and merges them with the snapshot rules above. Nothing in it calls the network by itself; the live adapters ask only through the provider gate described below.

| Source | Role | Needed for completeness | Decides the exact identity |
| --- | --- | --- | --- |
| `popular` | The bundled Popular metadata, through the Objects search already on screen. Synchronous. Its scope is a subset, so it is never complete | no | no, but any exact hit it finds counts |
| `exact_lookup` | The existing installed-first lookup with its legacy fallback, unchanged. A canonical ID, a legacy key or an explicit designation is resolved here and nowhere else | for an explicit designation or a route entry | yes |
| `installed` | One bounded prefix range of the installed alias index per query (`findAliasPrefix`): the exact key first, then longer keys, at most 50 rows and one response of block bytes | for a name or an explicit designation | no |
| `catalogue_portions` | The name portions and the exact identifier route of a published prefix release (plan 18-08, below). It is read from the device and, only when an origin is enrolled, from at most three small reads | no | no on its own; for Messier, NGC and IC it joins the `exact_lookup` group, so either one proving a complete miss for the same release is enough |
| declared remote groups | Gaia DR3 (VizieR, ESA backup), NORAD and SATCAT (SATCAT), small bodies (JPL), PGC and HIP (Sesame). Messier, NGC and IC are answered by the installed release alone | per group, by one validated member | yes |

An edit never reads disk: the keystroke projection answers from rows already read and says `pending` and incomplete for what is not, and the disk read that follows is run for the same query generation only. A release change drops every cached range. A source that is declared but has no adapter reports `unsupported`, which keeps the exact identity unresolved, so no digit change is suggested for that namespace until an adapter answers; every declared group now has one, and an adapter the owner has not cleared reads as not available. A source that fails, times out, is rate limited, is offline or returns an unreadable payload keeps that status and reason; none of them is a miss. A release that declares itself incomplete (a fixture, a partial install) can never confirm one.

The digit probes run only after the snapshot says `confirmed_miss`, at most 24 variants, nearest first, and every hit is a labelled suggestion the person taps. Spelling candidates for a name come from the bundled names: four letters or more, one change (two from eight letters). A name typo is distinct from the numeric gate. Names inside the installed index are not spell-checked; one-edit candidates for the names of a published prefix release come from its portions (plan 18-08, below), only when no name starts with the text.

**Provider gate and search controller as built (Phase 18, plan 04).** The live services are reached only through `lib/features/catalog/data/repositories/catalogue_search_provider_registry.dart`. An adapter names one of eight registered operations (Sesame name and designation, VizieR and ESA Gaia DR3, JPL exact and name, SATCAT exact and name); the registry holds each operation's fixed host, port 443, path and allowed query parameters, so no adapter builds an address. The owner clears operations one at a time and the app clears none: an uncleared operation is visibly unavailable (`unavailable`, reason `denied`), opens no connection, and is never a miss. One request is open per service. A superseded search removes its queued exchanges, which are never sent, and aborts its active one, which closes only its own connection. A status that was seen counts for the service's stop and wait even if the exchange is then cancelled, and any status but 200 stops every CelesTrak discovery request. The operations, limits and wait numbers are in [Live orbit providers](orbit-provider-contracts.md#catalogue-discovery-operations-phase-18-plan-04).

`CatalogueSearchController` (`lib/features/catalog/presentation/providers/catalogue_search_provider.dart`) drives one search for the text in the field:

| Rule | Behaviour |
| --- | --- |
| Local first | Every edit shows a synchronous projection, then the local sources answer for the same generation. Nothing waits for the network. |
| Pause | A query that may reach a service or a portion waits 600 ms (proposal) after the last edit. A submit skips the wait. A submit and the timer that arrive together start one run. Choosing a namespace for a bare number, or a family for a name, is an explicit action and also starts at once. A bare number or a name with neither choice reaches no service. |
| Supersession | A newer text, a clear and a disposal cancel the older search. Queued work never starts, active work is aborted, and a late state or a late cache write is dropped. |
| Retry | One group that timed out or was offline can be asked again; every other answer stands. A rate limit, a pause, an uncleared or unsupported source and a malformed answer are never retried. |
| Bounds | At most 50 rows and 100 KB of network transfer across sources, a fallback and every continuation. A page that would pass either is not added: the earlier rows stay, the answer reads as truncated and no cursor remains, so the person refines the search. A cursor resumes only the source that issued it. |
| Absence | A validated complete untruncated miss is remembered for 15 minutes (proposal), keyed by the normalised query, namespace, mode, chosen family, grammar and normaliser versions and the open local release, so a release change invalidates it. Outages, timeouts, rate limits, unsupported, malformed or truncated answers, a source still pending, a failed source and a spelling guess are never stored. |
| Digit changes | A digit-changed designation is probed and shown only after every required local source and every declared exact remote source gave a validated complete scoped miss for the same namespace and key. A local hit, a late remote hit, a pending, timed-out, offline or unsupported source and a truncated answer leave the exact identity unresolved and show none; a complete local scope never covers for an unresolved required remote source. The suggestion is labelled and tap-only. A name typo is a separate path. |

These rules are exercised with a fake clock, fake sources and a fake discovery transport only. Not measured: the 600 ms pause, the 15-minute memory, the wait lengths and the 50-row and 100 KB ceilings on a phone, and any live service answer. No Sesame, VizieR, ESA Gaia, JPL or CelesTrak request was made.

**Sesame discovery as built (Phase 18, plan 05).** `lib/features/catalog/data/repositories/fixed_sky_discovery.dart` adds the first live adapter, `SesameDiscovery`, behind the gate above. It has two registered operations, cleared by the owner one at a time (the app clears neither): `sesame_name` and `sesame_designation`.

| Input | What is sent | What the answer is |
| --- | --- | --- |
| A name, after the person chose Stars or Deep sky | the typed text, as the whole query of `sesame_name` | the objects the resolvers name for it. A resolver, not a candidate search: it is never a complete scope, and an empty answer is not a miss |
| `M 31`, `NGC 224`, `IC 1805`, `PGC 2557`, `HIP 32349`, valid and in range | the designation, as the whole query of `sesame_designation` | an exact record only when one of its identifiers is the typed designation; otherwise a labelled possible match |
| A wildcard (`*`, `%`, `?`, `~`), a one-letter name, a page cursor | nothing | `unsupported` (reason `unsupportedRequest`) |
| A bare number, a name with no family, any other family | nothing | the adapter is not asked |

The answer is the plain-text form (`-oI`, resolvers Simbad, NED and VizieR). It is trusted only when it ends with the `#====Done` line and every object carries a position inside the sky. A resolver that says "Nothing found" proves nothing for a resolver that failed; HTTP 200 carrying a resolver error is `unavailable`, never an empty answer; a cut, unreadable or oversized answer is `invalidResponse`. Two resolvers naming one object (a shared identifier and a position within 0.1 degrees) give one row that remembers both; two different objects stay two rows, each with its own provenance (`Sesame (Simbad)`), so the ambiguity is kept. A row is labelled possible, never an identity, when none of its identifiers is the typed text.

An empty designation answer is a scoped miss only when a release with proof is declared for the designation operation (`designationRelease`); the app declares none, so a Sesame miss never confirms absence and a digit change is never suggested from it. A local or approved published exact answer has priority over the network: when a local source already found the exact designation, the designation operation is not asked, and a declared group made only of such sources is not needed for completeness. A name search the person chose to run online is never skipped.

These rules are exercised with synthetic answers written from the documented format, a fake transport and the real gate. No answer is a recorded Sesame capture, and no Sesame request was made.

**Gaia DR3 discovery as built (Phase 18, plan 05).** `GaiaDr3Discovery` answers `Gaia DR3 <id>` through the registered `vizier_gaia_dr3` operation (VizieR `I/355/gaiadr3`) and, only after a recoverable failure, through `esa_gaia_dr3` (the ESA archive `gaiadr3.gaia_source`). The two are cleared separately: an uncleared primary is not a failure, so it never opens the backup, and an uncleared backup is simply not asked.

| Step | Rule |
| --- | --- |
| Identifier | Ten to nineteen digits, no leading zero, at most 2^63 - 1, sent and compared as text so no digit is lost. Anything else is not handled and sends nothing; a bare number never picks Gaia |
| Primary answer | One CSV header exactly as selected (`Source,RA_ICRS,DE_ICRS,Gmag`) and no row (a validated empty answer: a complete scoped miss in `gaia-dr3-2022-06-13`) or one row whose identifier equals the requested text, a right ascension in [0, 360), a declination in [-90, 90] and a G magnitude that is finite or empty |
| HTTP 200 carrying markup | A service error, `unavailable`; unreadable, short, long, reordered, padded or lossy answers are `invalidResponse` |
| Recoverable | A timeout, a rate limit or pause, a 5xx or 408, an interrupted answer, a malformed answer, or an error document. Not recoverable: an uncleared or unsupported operation, offline, a cancelled search, a 4xx other than 408 or 429 |
| Backup runs only if | the failure is one of the configured conditions (`fallbackOn`), the search is not cancelled, and at least 256 bytes of the 100 KB transfer budget remain (the backup's own limit is what remains) |
| Backup completes the query only if | it passes the same checks against the backup's own columns (`source_id,ra,dec,phot_g_mean_mag`) for the same identifier. The row names `esa_gaia_dr3` as its source and the same canonical identity `gaia_dr3:<id>` |
| Anything else | The backup answer is dropped and the primary's own failure stands, so the query stays unresolved, no digit change is suggested, and nothing is a miss |

The response carries no release marker. The release is pinned by the query text (the table name) and the schema, identifier and photometry checks, so the claim that the two services answer the same release is a fixture-level claim: it is not measured against live answers, and the launch evidence for it stays open.

**JPL small-body discovery as built (Phase 18, plan 06).** `lib/features/catalog/data/repositories/sbdb_discovery.dart` adds `SbdbDiscovery` behind the same gate. It has two registered operations, cleared by the owner one at a time (the app clears neither): `jpl_sbdb_exact` and `jpl_sbdb_name`. Both belong to the `jpl_sbdb` service queue, which the orbit client joins (see "JPL small-body discovery" in [the provider contracts](orbit-provider-contracts.md)).

| Input | What is sent | What the answer is |
| --- | --- | --- |
| A recognised designation: `C/2025 R3`, `73P`, `73P-B`, `P/2010 A2`, `2004 MN4`, `MPC433` | one `jpl_sbdb_exact` request with `des=<designation>` in JPL's own syntax and nothing else (no physical parameters) | one object: an exact row only if its primary designation is the one sent, otherwise a labelled possible match that needs a selection |
| `3I/ATLAS` | `des=3I`; the name after the slash is not part of JPL's designation | the object whose designation is `3I` |
| A name, after the person chose Small bodies | one `jpl_sbdb_name` request with `sstr=<name>` and nothing else | one object is JPL's own resolution of the text (exact row); several are a list of candidates |
| A comet's parent and fragments (`73P`, `73P-B`) | each its own designation | different rows, never merged; a list names each with JPL's own designation and full name |
| A wildcard, a name under two or over 64 characters, a page cursor, `A/` designations, a bare name or number | nothing | `unsupported` (reason `unsupportedRequest`), or the adapter is not asked |
| One tapped candidate | `SbdbDiscovery.follow`: one exact request for its own designation | the validated identity JPL states for it; a list never starts a request per row |

A list is the answer to a search that matched several objects: HTTP 300, or 200 in the NEO form, with `list` entries of `pdes` and `name`. Every entry stays a candidate, never exact and never collapsed to a guess, which is what keeps PANSTARRS a list. The list has no continuation, so nothing pages: a list over 50 rows is cut and marked truncated, an entry whose designation the app cannot send back is withheld and marks the answer truncated, and an answer over the 100 KB bound reads `unsupported` and truncated (refine the search) rather than a part. "Specified object was not found" is `noMatch` with no release and no scope, so it can never confirm that an object does not exist; HTTP 200 carrying any other message is `unavailable`; an unreadable answer, another API version or source, an empty list or two entries for one designation is `invalidResponse`. HTTP 400 and 405 read `unsupported`. The discovery reader is separate from the orbit reader: it keeps the list the orbit reader refuses, reads none of the orbit, and sends no `phys-par`, so H and M1 (absolute magnitudes, never an apparent visual magnitude) are neither requested nor shown. A local or approved published exact answer has priority over the network for a designation; a name the person chose to search online is always sent.

These rules are exercised with synthetic answers written from the documented JSON of SBDB API 1.3, a fake transport and the real gate. **Not established:** that `C/2025 R3` exists at JPL, what a real PANSTARRS search returns (the representative production proof), and the exact text of a live list. Each needs the owner's clearance of the operation first, and none was attempted; no JPL request was made.

**SATCAT discovery as built (Phase 18, plan 07).** `lib/features/catalog/data/repositories/satcat_discovery.dart` adds `SatcatDiscovery` behind the same gate, with two registered operations the owner clears one at a time (the app clears neither): `celestrak_satcat_exact` and `celestrak_satcat_name`. Both belong to the `celestrak_satcat` service, which is the orbit client's own durable CelesTrak record (see "CelesTrak SATCAT discovery" in [the provider contracts](orbit-provider-contracts.md)).

| Input | What is sent | What the answer is |
| --- | --- | --- |
| `NORAD 25544`, `SATCAT 100001` (1 to 9 digits) | one `celestrak_satcat_exact` request with `CATNR` and `FORMAT=CSV`; a number the device already holds is not sent | one record for the number sent is an exact row, whether or not the object has elements; a decayed object is labelled decayed |
| A name, after the person chose Satellites | one `celestrak_satcat_name` request with `NAME`, `FORMAT=CSV` and `MAX=50` | separate candidates, never exact, cut at 50 whatever the provider returned and truncated at the cut; nothing pages |
| A bare number, a name nobody chose a family for, a name under two or over 64 characters, a cursor | nothing | `unsupported`, or the adapter is not asked |
| The empty text, or any unreadable answer | one request | an empty answer with no release (so never a confirmed miss), or `invalidResponse` |
| Any status but 200 | nothing more, for every CelesTrak request of the app, also after a restart | a pause (`rateLimited`), shown with no Retry |

A SATCAT record is an identity; it says nothing about whether current elements exist, so no GP request is made for a candidate, a list or a selection. The stop, the wait after a failure, the 12-hour interval per catalogue number and the one-request-at-a-time rule are the orbit client's, shared with the Sky Map's active group and the element refresh; a status a request got counts even when the exchange is then cancelled. The station keeps its own Astr ID, so its SATCAT record merges with the identity the installed release and the legacy table already give it.

These rules are exercised with synthetic answers written from the documented SATCAT columns, a fake transport, an in-memory policy record and the real gate. **Not established:** that a live answer has these columns, the text CelesTrak answers for an empty query, and what `NAME` matches beyond a substring. Each needs the owner's clearance of the operation first, and none was attempted; no CelesTrak request was made.

**Active satellites from the map's saved copy (Phase 18, plan 07, D-08).** `lib/features/catalog/data/repositories/catalogue_active_satellites.dart` adds `ActiveSatellitesLocalSource`, a local source (`active_satellites`) that searches the one copy of CelesTrak's active group the Sky Map has saved on the device. It reads it through the orbit client's read-only accessor, so it never starts a download, never calls the refreshing accessor and leaves the map's cadence, history and copy alone. The copy is eligible only inside the two hours of its request, non-empty and at most 8 MiB; otherwise the source says `unsupported` (no scope, never a miss) and only the explicit SATCAT search remains. The index is built off the UI isolate; a keystroke filters it.

| Input | What the copy gives | What it claims |
| --- | --- | --- |
| A name of two or more characters | the entries whose name is the text (exact), starts with it or has a word that does (prefix), best first, at most 50, truncated at the cut; case, `-`, `/` and brackets fold | no release and not complete, so a miss is never a confirmed miss |
| `NORAD n` or `SATCAT n` the copy holds | an exact row; a SATCAT request then yields to it | the same; a number it does not hold is still asked of SATCAT |
| The station (25544) | its own Astr ID, so the row merges with the installed and legacy identity | one row, however many sources name it |
| No eligible copy | nothing | `unsupported` |

The source is optional: no search waits for it and it decides no exact identity. Which scope a screen names (`active satellites`) and the `Search SATCAT for more satellites` row belong to plan 18-09; this plan gives them the source results to read.

Not built here: the screen wiring (18-09). The repository, its sources, the controller and the cursor binding are exercised by fake bounded readers and scripted services only.

**Name portions and the exact identifier route as built (Phase 18, plan 08).** `scripts/catalogue_prefix_build.py` turns one verified core release (Phase 15) into an immutable, release-keyed prefix release, and `lib/features/catalog/data/artifacts/catalogue_prefix_store.dart` reads it on demand. D-11 allows this only for cleared open-licence sources: the builder reads the source matrix itself, refuses anything it does not clear (AT-HYG is a candidate that is not adopted, so a release naming it is refused and only synthetic rows exercise the format), and needs the pipeline's acknowledged reconciliation for a source-built release. Nothing was published; every check ran on synthetic rows through a local fake bucket.

| Part | What it is | What it means |
| --- | --- | --- |
| `name/` shards | `name` aliases sharded by the first 2 to 4 characters of the alias-1 key (the smallest width whose largest shard fits one 24 KiB page, otherwise 4 with pages found by their first key) | a prefix search reads one page; a name or prefix answer is never complete |
| `typo/` shards | each name sits in the shard of every prefix its one-deletion neighbourhood reaches; width at most 2, so a query reads at most 3 shards | a one-edit candidate is a labelled suggestion, read only when no name starts with the text; never an identity, never a reason to say an object is absent |
| `identifiers/<ns>` | sorted, fenced designation keys: one index read (cached once read) and one block read, after the cached manifest and directory | `covered` namespaces (Messier, NGC, IC from OpenNGC v20260501) answer a complete miss for that upstream release; `alias_only` (PGC, only the cross-identifiers the source lists) can confirm a hit and never an absence; a namespace the manifest does not list is unsupported |
| `directory.json`, `manifest.json` | every page with its length and SHA-256; versions, bounds, per-namespace coverage, declared query modes, exclusions that reconcile with the source rows, source stamps and obligations | the pointer names the manifest by hash, the manifest names the directory and identifier files, the directory names every page, a fence names every block: a wrong release, schema, path, length, hash, page or row is a typed refusal, never a miss |

The store keeps what it fetched under a storage ceiling of its own (8 MiB proposal, counting staged work and the retained previous release), evicts pages least-recently-used, stages and verifies a new release before the pointer moves, falls back to the retained previous release when the active one no longer verifies, and never touches the installed pack, the saved metadata or Recents. A search spends at most 3 reads and 100 KB less what the rest of the search already transferred, and ends truncated with a cursor (release, normaliser, namespace and key bound) when a limit stops it. With no origin enrolled, as in production until the cost and rights gates are cleared, the store reads only what is on the device and a device with no release sends nothing and claims nothing. Every number is a provisional implementation limit, none measured on a phone.

**Objects screen as built (Phase 18, plan 09, CAT-03 and CAT-04).** `lib/features/catalog/presentation/screens/catalog_screen.dart` draws the typed search; `catalogue_search_provider.dart` derives everything it shows (`buildCatalogueSearchView`) from the controller's one snapshot and invents nothing. An empty field is Recents (at most 40) then Popular under its families. With text, the screen draws a pinned field and one scope line, then the groups Stars, Deep sky, Solar system, Small bodies and Satellites in that fixed order (a group renders only with a row or a status), then the whole-screen answer if no row is shown, then `Choose what N is`, `Search online` and `Did you mean`. A visit is still written only by entering a detail route; typing, clearing, ranking and a suggestion tap write none.

| What the screen shows | When | What it never does |
| --- | --- | --- |
| a group's one status pill (`Searching JPL`, `JPL took too long`, `Couldn't reach JPL`, `Offline`, `JPL is busy · Try again shortly`, `Satellite search paused`, `JPL can't search this way · Try a designation`, `Satellite search not available`, `Showing the first 50 · Refine your search`, `No match in JPL`) | from the service's own answer for that family; the standing answer of a family is a usable one, else a pending one, else the first listed, so a valid VizieR or ESA answer stands in for the other | word an outage, timeout, offline, pause, unsupported or uncleared state as a miss. `No match` appears only for a validated complete scoped answer |
| the small replay Retry beside the pill | only for a timeout or an outage the controller says may recover (`catalogueSourceRetryable`); while it runs the group reads `Searching`, the Retry is gone and cannot be pressed twice | retry a rate limit, a pause, an uncleared or an unsupported service, or ask a service that was not the one retried |
| the scope line (`Searched Popular objects and live JPL`, `Searching ...`, `... only` when offline) | names only what answered: Popular objects always; the saved active satellites, the installed catalogue and the name index only with a release on the device; a service only once it answered | name a service that was not cleared, was pending or failed, or say a search was global |
| `Search online` rows, one per family (stars, small bodies, satellites) | under a bare name; a tap sends the typed text to that one service, at once, and the row is replaced by its group | send a bare name or number on its own, ask more than the chosen service, or hide a family that is not cleared (it stays, disabled, `Not available`) |
| `Choose what N is` | under a bare number: one row per namespace whose published extent can hold it | choose a namespace, assume Gaia or NORAD, or show one that cannot hold the number |
| `Did you mean` rows (`Suggestion · NGC 2244 · Changes the number you typed`) | after every group; a spelling candidate needs no exact miss, a digit change needs the exact identity to be a `confirmed_miss`; a tap opens its route | open anything by itself, rewrite the typed text, or show a digit change while any required source is pending, timed out, truncated, not cleared or a hit |
| the whole-screen answer (`No match`, `Offline`, `Search unavailable`) | once, only with no row and nothing still being asked; every asked service failing is `Search unavailable`; offline is its own state with Popular still answering | appear beside a row, or claim anything outside the scope named in its words |

A row is one form everywhere: the family image or glyph, the name, then `{matched designation or first designation} · {kind}` wrapping in full, and a `Mag` pill only when the magnitude is known. A row from a service or portion that has no canonical Astr ID yet opens `/catalog/{its source identity}`, URI-encoded; its detail page is plan 10. The list is one scrolling `ListView`, so the keyboard and reading order are the rank order and no row is dropped. A settled online answer with rows is announced once, politely, where the platform supports announcements (`Small bodies: 2 results`); a settled status is also a live region of its own in `AstrSearchGroup`. The empty-field Popular rows (a leading image beside a magnitude pill) overflow the shared list row by 12 pixels at 320 wide and 200 percent text; that was so before this plan and is recorded as a deferred item.

Two choices keep a running search alive. The search repository reads the Popular index without Recents (`cataloguePopularIndexProvider`), so recording a visit does not rebuild the repository and wipe the results the person comes back to; and when the repository is rebuilt for a new installed release, the screen starts the search again for the text in the field, once, only after Popular has loaded, so the services are not asked by a search that is about to be replaced.

## 6. Architecture: no catalogue server

```mermaid
flowchart LR
  Sources[Upstream catalogues] --> Build[Build on the owner's machine or GitHub Actions]
  Build --> R2[Immutable files on R2: blocks, index pages, packs, manifests]
  App[Flutter catalogue repository] --> Local[Bundled core and installed packs, SQLite]
  App -->|range reads| R2
  App -->|keyed requests, cached| Live[CDS, ESA, JPL, CelesTrak]
  App --> Engine[Shared astronomy and visibility engine]
```

Range clients require HTTP 206, the exact Content-Range and total length, identity encoding, and the expected body length before decoding. Bound response bytes even if a host ignores Range. Root, pages and blocks belong to one immutable release; validate schema, sorted fences and per-block integrity against its manifest. Refresh a root atomically and retain the previous release during use. Byte/range validation is prototyped; manifest publication, schema validation and cryptographic integrity remain D3 work.

R2 holds immutable, versioned files only; it is not a query engine and runs nothing. Use a catalogue prefix or bucket separate from the zone dataset so publishing a catalogue release cannot replace zone data. Builds run off-line from the app: on the owner's machine or in GitHub Actions, which is free for public repositories (not re-verified).

Retired from the first draft of this specification: the Worker catalogue API, the D1 alias index and ingestion registry, the resolution queue and the paid-tier assumptions. The D1 limits that motivated sharding (500 MB per database on the free plan) no longer apply because D1 is not used.

For deep numeric identifiers, the block layout and the index sizes are measured arithmetic: a fixed block holds 1,820 records of 36 bytes, an index page holds 512 fences, and a table the size of all Gaia DR3 would need a 15,560-byte top level and 7,963,560 bytes of pages. Astr does not host a table of that size. The layout is for smaller tables whose licences allow publication; Gaia is reached through path 3. Neither path may scan an entire catalogue.

The active Sky Map uses its own spatially partitioned viewport data. Future catalogue packs should retain frame-aware coordinates and be partitioned by sky area, depth or object family. Terrestrial H3 remains the partition for geographic zone data. See [the map implementation](#13-interactive-sky-map) and its [runtime contract](runtime-contracts.md#sky-map-runtime).

## 7. Ingestion and publication

Each adapter owns source-specific parsing, request policy and schema detection. Preserve permitted raw inputs and a manifest with hashes, source version and retrieval time. Stages are fetch → validate → normalise → resolve identities → build blocks, indexes and packs → compare coverage → publish.

- Check duplicate IDs, coordinates and units, missing required fields, count deltas and alias collisions before publication. Quarantine invalid records with reasons; never silently drop them.
- Jobs are resumable and idempotent. Version changes or unexpected large deletions stop publication for review.
- Publish immutable files first, verify index and pack consistency, then switch a small release pointer file. Cursors and caches retain a release ID; a rollback switches the pointer back. Keep at least one previous usable release, inside the storage ceiling.
- Upstream failure during a build leaves the last good release in place with a stale status. Record last attempted and last successful build separately.
- Derived calculations are cached by object or solution, observer context, time interval and engine and model version. A new orbit invalidates dependent calculations.

There is no server to poll upstream services for new comets. Newly designated objects become discoverable when the selected upstream service has ingested them and its lookup supports the designation; do not promise immediate coverage of discoveries absent from SBDB. A bundled or pack set of moving objects is a dated convenience for offline use and carries its retrieval date.

JPL requires serial requests, caching, backoff, an identifying User-Agent and response-version checks; the device client therefore holds one queue for JPL. [JPL API policy](https://ssd-api.jpl.nasa.gov/doc/index.php). CelesTrak currently specifies GP updates every two hours and stopping automated queries on non-200 responses; the client implements a circuit breaker rather than a generic retry loop. Prefer supported GP JSON/CSV/OMM representations capable of larger catalogue numbers; do not make legacy five-digit TLE identifiers the schema limit. [Usage policy](https://celestrak.org/usage-policy.php), [GP formats](https://celestrak.org/NORAD/documentation/gp-data-formats.php). The application-traffic limits of VizieR and the ESA archive are not read from a primary source and must be established before launch.

### Cache lifecycle — Popular and 40-object Recents

Keep fetched source data and derived calculations in separate caches. A location/date change invalidates affected calculations, not the object's identity or an otherwise valid orbital solution. A source/solution/model update invalidates dependent calculations. Cache identity, search results, orbital inputs and observing results with their own freshness and validity rules.

**Owner decision:** retain the search bar and popular celestial-object catalogue, and add a **Recents** tab within the catalogue screen (not a new main-navigation destination). Recents contains at most 40 distinct objects, ordered by most recent activity.

Activity is defined here as opening an identified object's detail view. Typing a query, seeing a result, background refresh and recalculation do not count. Opening an existing recent object moves it to the top without creating a duplicate. Opening a new distinct object when 40 are present adds it at the top and evicts the oldest, leaving exactly 40. Failed identity resolution does not consume a slot; identified objects with unavailable observing data may still appear. Persist the order across restarts using stable object IDs, merging aliases of the same object.

On eviction, delete that object's disposable fetched details, orbital inputs and derived calculation cache. Remove query-cache references to the evicted object so an old result cache cannot silently restore its payload. Cancel or discard late fetch/calculation writes for an evicted entry. Opening it again retrieves missing data and recalculates as required. Update membership and object-cache ownership consistently so interrupted cleanup is recoverable.

Popular/core records, explicitly installed packs and shared engine assets are not temporary recent-object cache and are not deleted by eviction. A popular object may also appear in Recents; eviction deletes its disposable extra data only. Existing user references/settings survive, but a saved reference does not implicitly pin temporary payloads beyond the 40-object rule. Automatic permanent offline retention for saved objects is no longer assumed; that would require a separate product decision.

**Owner decision (2026-10-10):** allow a separate search index containing names, aliases and stable object-ID/source pointers. This metadata is independent of Recents: removing an object's fetched payload must not remove its discoverability. Reopening an evicted object fetches missing details again. This is not permission to retain all candidate details or download the entire sky catalogue. Bundled metadata and any downloaded index fragments need explicit size, version, update and eviction policies; transient query results remain bounded and cannot restore evicted payloads. The mechanism is accepted in principle; full-corpus size, source rights, distribution and zero-cost feasibility are still D0 gates. See [search feasibility](catalogue-search-feasibility.md).

The 40-object rule controls retention, not scientific validity. Refresh stale inputs on demand under provider rules; never use an expired orbit for a prediction merely because it remains recent. Bound stored calculation windows, per-object bytes and temporary search-response caches separately so one object or an unselected search cannot grow without limit. Those technical byte/time budgets remain to be measured; they must not turn Recents into an unlimited hidden cache. No permanent cache is retained for every displayed search candidate.

Acceptance: 41 distinct opens retain only the newest 40; reopening an existing object reorders without eviction; aliases do not duplicate slots; background refresh does not reorder; eviction removes owned payloads and blocks late writes; reopening an evicted object fetches missing data; restart restores ordering; bundled/installed/shared data survives eviction; stale recent data never becomes a valid prediction by virtue of retention.

**Identity record (per-device note, Phase 12).** Eviction deletes an object's fetched payloads, so a small per-device note of what the person opened outlives it and lets a saved or recent object keep its name. It has exactly five keys: a version, the Astr ID, the family, the display name and a short alias list. The name is at most 64 bytes, there are at most 8 aliases of at most 48 bytes each, and the serialised note is at most 512 bytes. It holds no raw search text, location, time, or physical or orbital data. It is never written into a pack and never sent in telemetry. The bundled Popular index stays authoritative for display fields whenever it contains the object; the record is the offline fallback when it does not. Every read resolves the stored ID through the permanent redirects, so a merged object is rewritten to its survivor, a split object keeps the note and asks the person to choose, and a retired object keeps its name and says it is no longer catalogued. A note for a device-scope ID must carry a provider alias, so a live-only object can be fetched again once there is a connection. The container (1,000 notes, least recently written evicted first, never one a saved reference points at) is built in Phase 15 and described under "Recents store and note container" below; its count stays an unmeasured proposal.

**Recents store and note container (Phase 15, built).** One Hive box holds a single ledger record: the schema version, the order of the newest 40 distinct canonical IDs, each ID's current ownership generation, the visit sequence each was last opened at, and a monotonically increasing allocator. It is one value, so a restart sees either the previous ledger or the next one. Fetched and orbit payloads live in their own box under `<id>@<generation>`, retained calculations in a fourth box under the same key shape, and the identity notes in a third. Popular is not stored: it is the bundled catalogue read through the repository, so it is identical after a restart, with no storage and with no connection.

A visit is one entry into the detail route. The route takes its place in the order when it is entered and records the visit when the object is first identified, so a rebuild, Retry or reload records nothing, a route left before the object resolves records nothing, and opening the same object in a new route is a new visit. Visits that resolve out of order still rank by the order the routes were opened, and a late visit never demotes a recent. The visit's identity is the canonical ID followed through the permanent redirects; a slug, an alias and the canonical ID of one object are one entry. A visit older than all 40 recents is not retained. The ledger is written before memory, listeners or cleanup change, so a failed write leaves the order the person sees equal to the order on disk.

Ownership: a new object takes the next generation; reopening a recent keeps its generation; eviction removes the entry, deletes that generation's payloads and advances the allocator, so no later owner shares a number with an old one. Every payload write checks its token inside the single writer and is refused once the object was evicted, merged away or removed. When the box opens, a payload whose owner and generation the ledger does not list is deleted, an absent, legacy or damaged ledger opens empty, and the allocator starts above every generation found in storage. Keys that are not payload keys are never touched.

Redirects: a merged recent becomes its survivor at the later of the two visits (the survivor keeps its own token if it already was a recent, otherwise it takes a new generation) and the superseded token is revoked. A split or retired identity leaves Recents and consumes no slot; its note and any saved reference stay. A malformed chain leaves the recent as it was. No redirect table ships yet, so nothing changes until a published projection of the ID ledger supplies one.

Note container: at most 1,000 notes by count. A new note evicts the least recently written note that no saved reference points at. When every note is protected the write is refused, nothing is evicted, and the overflow is counted, so a saved reference never loses its note to a new visit. A note and the order that lists it are written in one batch; a damaged note, a note outside the order and an order entry with no note are repaired when the box opens, and nothing else in the box is touched. Per-object bytes, calculation windows and search-response caps are separate bounds, set provisionally under "Owned payload and query-response budgets" below.

**Owned payload and query-response budgets (Phase 15, built; provisional).** What an owner keeps beyond its identity note is bounded by the numbers below. They are **unmeasured proposals**: no value was measured on a device, they are conservative starting points chosen so that Recents is not an unbounded hidden cache, and the owner locks or changes them after the device runs (Phase 12 D-07, Phase 20). They live in `CatalogueLimits` (`lib/features/catalog/domain/identity/catalogue_limits.dart`); `catalogue_limits_test.dart` fails if this table and the code drift. Every byte bound counts the total encoded UTF-8 bytes of keys and payloads of all fragments together, not each fragment.

| Constant | Value | Meaning |
| --- | --- | --- |
| `ownedFetchedMaxBytes` | 65536 | Fetched and orbit payloads, 64 KiB per owner in total |
| `ownedCalculationMaxBytes` | 131072 | Retained calculations, 128 KiB per owner in total |
| `calculationMaxIntervalHours` | 48 | Longest elapsed UTC interval one retained calculation covers |
| `calculationMaxEntries` | 4 | Retained calculations per owner; the least recently used is dropped first |
| `queryCacheMaxEntries` | 32 | Responses the transient query cache holds |
| `queryResponseMaxBytes` | 24576 | One cached response, 24 KiB |
| `queryResponseTtlSeconds` | 300 | A cached response is served for five minutes |
| `queryResponseMaxCandidates` | 50 | Metadata candidates in one cached response (the 50-result page rule) |

The logical bound is therefore 40 owners x (64 + 128) KiB = 7.5 MiB of owned payloads, plus 32 x 24 KiB = 768 KiB of query responses, excluding the identity notes and Hive file overhead. Hive keeps dead values until a box compacts, so the on-disk size is not claimed from these numbers; compaction behaviour is still to be observed.

Enforcement, in `CatalogueOwnedCache` and `CatalogueQueryCache` (`lib/features/catalog/data/owned_cache/catalogue_owned_cache.dart`):

- An entry is at the cap and kept at exactly the cap, and quarantined from retention one byte above it. A payload that is only over because of what the owner already holds makes room by dropping the owner's least recently written fetched fragment, or least recently used calculation. An overwritten value is counted once. Quarantine returns a typed outcome and a counter; the result the caller just computed is still the caller's, and nothing already retained, no other owner, no ledger and no identity note changes.
- A calculation is matched by exact key: model, source solution, observer latitude, longitude and elevation, observing context and UTC interval. A changed observer, solution or release is a different key and never reuses an older value. Retention decides nothing about scientific validity.
- A query response is keyed by source, release, mode, object family, alias namespace, normalised term and cursor. An incomplete, truncated or failed answer is never stored, so it cannot later read as a successful empty result; an answer for a past request generation (the source or index version changed since the request began) is refused instead of overwriting. When an object is evicted, the responses that list it are dropped; the installed index and the identity notes are not touched.

## 8. Offline and pack lifecycle

**Owner decision:** offline mode shows Popular and cached Recents, uses only valid inputs for calculations, and clearly marks unavailable online search or weather. Weather has a separate five-day cache for the selected location and up to two most recently visited distinct other locations (today ±2 local calendar days in each location’s timezone), refreshed on app open/resume and every 30 minutes in the foreground. Preserve the last successful data on failure and display its update time. The detailed refresh, rollover and coverage contract is recorded under R3/R4 in [next steps](next-steps.md); object eviction must not delete shared weather. The two extra locations stop being cached/refreshed after six elapsed days without a visit, and their weather payloads are removed on the next eligibility check. A visit means selecting/opening a location; automatic refresh does not renew it. Keep at most three distinct location caches, evict displaced extras, and preserve saved location metadata. Other saved locations are not prefetched or refreshed.


Bundle a useful core and allow optional depth, family and sky-area packs. Online coverage must not depend on downloading packs. Define actual core membership from measured size and observing usefulness in D0.

A pack manifest contains pack, release and schema IDs, supported client versions, content and coverage summary, compressed and installed bytes, hash, attribution, **licence terms** and dependencies. A pack built from non-commercial data says so and credits its source. Install to staging, check available space including temporary overhead, resume only against the same version, verify hash and schema, then atomically activate. Interrupted or corrupt installation must leave the previous pack usable. Deletion removes pack content but preserves user references.

Keep identity metadata when dynamic elements expire. Distinguish record freshness, orbit epoch, prediction validity and weather coverage. Never apply a universal TTL to all four. A stale orbit can still support identity search while being disallowed for position predictions. Recent objects can reuse valid cached live data offline until eviction. A saved reference alone does not promise retained payloads, future weather or indefinite orbital accuracy. Explicitly installed packs have a separate lifecycle; an uncached live lookup is unavailable offline.

Local indexes use bounded queries and pagination. Do not load the full downloaded catalogue into a Dart list, or propagate every object merely to display a search page.

## 9. Astronomy and visibility contract

**Owner decision — object detail experience:** use the currently selected location and date by default, consistent with Home and Forecast, with controls to change them. Show available identity/basic details immediately; fetch missing inputs and calculate position, rise/set events and the observing window progressively. Present an observing verdict such as “Visible now”, “Best at…” or “Not observable tonight” with its reason, supported by brightness, altitude and naked-eye guidance where the data permits. These example labels must adapt to the selected date/time rather than calling a future date “now”.

Keep object details visible if a calculation is unavailable, and state the missing input or unsupported capability. A failed calculation is not evidence that the object is unobservable. Context changes must trigger the relevant recalculation and discard superseded results. Owner decision: location and observing date are one shared app-wide selection. Opening/resuming the app resets that shared context to the device’s current location and current time; current-time mode advances with the clock. If permission is denied or a current fix is unavailable, offer manual location search and an explicitly labelled last-known location when available. The user chooses the fallback; never silently present an old fix as current. Show cached content immediately with its actual location/update time and allow up to 10 seconds to acquire a current fix, excluding the OS permission prompt. Manual selection is always available; denial or timeout offers the fallback. Ignore late fixes after a manual/fallback choice. Changes from object details, Home, Forecast or location controls update that same context; no screen keeps an independent override. Recalculate affected results and discard replies from superseded contexts. Changing the observing date does not shift the today-anchored weather retention window or count as visiting a different location. Offline presentation follows section 8; this decision does not establish scientific accuracy or implement the screen.


Replace distributed `sweph` dependencies behind the shared engine contract before store release. JPL-based data remains the chosen direction; kernel selection, reader and library implementation, asset terms, date range and size are explicit deliverables. Planetary ephemerides, natural satellites, small-body propagation and Earth satellite propagation are separate capabilities.

Define UTC input, internal time scales, coordinate frames, observer elevation, refraction convention and event definitions. Use the selected location's real timezone for civil dates and labels. Cover daylight saving, fractional offsets, polar day and night, circumpolar objects, never-rising objects and events spanning midnight.

Small-body support must handle elliptic, near-parabolic and hyperbolic cases. A two-body implementation is not automatically adequate for close encounters or long extrapolation. Bound supported intervals using reference comparisons and solution quality; return unavailable outside them. Satellites require a validated SGP4-compatible path and frame transforms, with element-age and decay handling. One propagator does not cover every family.

Every object declares capabilities independently: identity, position, rise and set, brightness estimate, observing window. Missing capabilities have reasons. Catalogue coverage must not be reduced just because an object lacks photometry, but broad search alone does not satisfy observing support for otherwise supported classes.

**Observing contract (Phase 16, built for identity dispatch).** `ICatalogueObserving` (`lib/features/catalog/domain/services/i_catalogue_observing.dart`) takes one canonical ID, the observer site, an instant or interval and, for an orbit family, a dated solution. It offers position, daily events, geometric passes and an estimated magnitude. Every answer is typed: computed, unsupported (with a cause), not computed (the engine's own unsupported date, required height or failure) or unidentified (the lookup's answer). No answer carries a substitute target. Passes are an operation of this contract only; the version 1 `ObjectCapabilities` set is unchanged.

**Examples (Phase 16).** The website shows the computed and refused cases of this contract in React and Flutter from [public and made-up vectors](data/observing-family-vectors.json) (`website/content/planets-sky.mdx`). They are examples, not screens: unavailable values read `--:--` with one reason, identity stays, and a fetched or saved orbit shows its fetch date. Support per family and its open gates are in [the astronomy record](astronomy-replacement.md#per-family-support-and-examples--2026-12-20).

| Family | Position and daily events | Passes | Estimated magnitude |
| --- | --- | --- | --- |
| Sun, Moon, planets, Pluto | The existing planetary operations, with their date, site and kernel limits. Mars to Pluto remain system barycentres. | Not offered | The planetary model's value |
| Moons of other planets | Unsupported: no satellite kernel or model. The parent planet is a separate object and is never used in the moon's place. | Not offered | Unsupported: none held |
| Comets, asteroids | Two-body motion from a JPL SBDB solution (`SmallBodyOrbitInput`), within 365 days of its element epoch and clear of the refusals in [the qualification](small-body-qualification.md). Outside them: no position and no rise or set. | Not offered | JPL's H, G or M1, K1 law, labelled an estimate; unknown without the parameters |
| Artificial satellites | Position by SGP4 and SDP4 from a CelesTrak element set (`SatelliteOrbitInput`), with the refusals in [the qualification](satellite-qualification.md). **No class element-age limit is measured, so every request is refused, except the station's provisional 1 day limit (owner waiver, 2026-12-25; not qualified, see [orbit qualification, section 9](iss-orbit-qualification.md#9-the-owners-provisional-iss-only-limit-2026-12-25)).** No daily rise and set. | Geometric rise, peak and set above 0 degrees, with the same refusals. Low orbits also need a verified height. | Unsupported: brightness unknown |
| Stars, deep sky, constellations | Not offered by this contract; the fixed-sky operations compute them | Not offered | Unsupported: none held |

Only an identity the ID ledger binds to a named `CelestialBody` reaches the planetary engine. No screen uses the contract yet.

### ISS tracking — explicit launch requirement, 2026-10-30

The owner explicitly requested ISS tracking within Objects. Resolve `ISS`, `International Space Station` and `NORAD 25544` to one canonical identity and one Recents slot. Use the shared observer and selected instant; advance tracking in current-time mode and respect a manually selected time. Show observer-relative altitude, azimuth/direction, range, and upcoming passes with start/end, peak time and maximum altitude, in the observer's timezone. Separate geometric passes from likely visible passes using satellite illumination, observer darkness and available weather; missing brightness is unknown, not a fabricated magnitude or visibility guarantee.

**The station in the Objects search (Phase 17 lookup, changed by Phase 18 plan 01).** The Objects screen has one search field, the shared [Text field](../website/content/components/text-field.mdx). It searches the bundled Popular objects and finds the station by its three exact names only: `ISS`, `International Space Station` and `NORAD 25544` each show the one station row, and nothing opens until that row is pressed (before Phase 18 an exact name opened the page as soon as it was typed). Pressing it opens the existing detail route with the station's canonical ID, and that route entry writes the one Recents visit; typing, clearing and editing write none, so three names are one slot. The only normalisation is the `name` key rule of `alias-1`: ASCII case is folded, ASCII spaces around the text are dropped and a run of them between words counts as one. A longer text, a part of a name, a bare number, another number, `NORAD25544` or a leading zero shows no station row. Today's scope is Popular objects and these names; the installed index, the live providers and typo suggestions are later plans of Phase 18. That this is the whole alias normalisation ISS-01 needs is an assumption, not a measured or owner-confirmed rule.

The identity is one Astr ID, `3HMYRPXSJMQGP`, minted once with the ledger tool's `mint_id` and bound to NORAD 25544. It is never derived from the number (section 4). The bundled catalogue answers it by ID under the name International Space Station, the lookup contract resolves `norad:25544` to it, and an installed release that cannot be read falls back to it, as it does for the seed. It is in no category list and not in Popular. Opening it records one visit like any other object, so the three names take one Recents slot, restored after a restart and evicted by the 40th other distinct object; a write that started before the eviction is refused, and eviction changes neither the bundled identity nor the identity note. **Open:** the ID is not yet a line of the owner-approved ledger. The detail page now carries the station's tracking section (Phase 17, plans 08 and 09), which as shipped shows only the unavailable state (ISS-02 to ISS-04 are not accepted, see the acceptance entry below).

Use validated SGP4-compatible propagation and frame transformations with dated CelesTrak GP elements; the planetary JPL kernel is not an ISS orbit model. Display element epoch and retrieval freshness separately. Establish the supported propagation interval and element-age limits from reference tests; suppress unsupported predictions and label stale/offline results. Fetch according to provider policy, calculate advancing positions locally, and apply the existing envelope, ownership and 40-object Recents rules.

**ISS viewing intervals (Phase 17, built; drawn on the station's route inside the provisional 1 day limit).** `IssPassVisibility` annotates the geometric passes of `SatelliteObserving` and leaves them unchanged. It refuses whatever the geometry refuses, so the app as shipped answers for the station inside its provisional 1 day limit (owner waiver, 2026-12-25; not qualified) and for nothing else: no class element-age limit is measured.

- A pass is **likely visible** when its geometric peak reaches 10° (inclusive) and, during it, the station is sunlit while the geometric Sun altitude is at most −6° (inclusive). The 10° rule reads the geometric peak alone, so a viewing interval may lie wholly below 10°.
- Sunlit means any part of the solar disc is clear of the Earth seen from the station; penumbra counts as sunlit. The Earth is a sphere of the WGS84 equatorial radius (6378.137 km) and the Sun has the IAU 2015 nominal radius (695,700 km). No flattening and no atmosphere. These are product choices, not measurements.
- The Sun comes from the planetary engine for the same site and instants, turned onto the station's Earth-fixed axes (UT1 = UTC, no polar motion). Changes of sunlight and darkness are found to 1 ms and judged unrounded.
- A viewing interval carries its own start, peak and end. A start or end is unknown, never guessed, when the window cuts it off. A pass that is not likely visible says why: very low, in the Earth's shadow, sky too bright, or sunlight and darkness that never overlap. If the Sun cannot be had, visibility is unknown and the geometric pass stands.
- A highest point or a Sun altitude exactly at its threshold counts. The search finds the turning points of the shadow margin and of the Sun's altitude first, so a stretch shorter than its 30 s step is not stepped over; it assumes each turns at most once a minute, which holds over a low orbit.
- Predictions reach to the earliest of ten days after the selected instant, the element-age limit (inclusive) and the end of the verified UTC and Earth-rotation data (exclusive), and the result names which one ended it (D-08). An earlier end asked for by the caller applies instead. A measured window with no pass is an answer.
- Cloud and brightness are not inputs. Brightness is unknown.

Tolerances, fixed before comparing with `scripts/ephemeris/generate_iss_visibility_reference.py`: viewing times 0.05 s on made-up inputs and 1 s against CSPICE and ERFA; altitude 0.01°, azimuth 0.1°, Sun direction 0.01°, station position 0.01 km. Measured on the reference cases: times within 0.011 s, Sun direction within 0.0001°, station within 0.00001 km. That is agreement between two calculations, not an observation of the sky.

**ISS acceptance entry (Phase 17, plan 10, 2026-12-21): OPEN. Not launch-ready.** What exists and what blocks, stated without rounding up:

| Part | State |
| --- | --- |
| Exact lookup, one identity, one Recents slot (ISS-01) | Built and tested. The ID is not yet a line of the owner-approved ledger |
| Observer height, `h = H + N` (ISS-02) | Built; 30 m largest difference at seven sites against a 100 m budget. A check at seven places, not a bound ([elevation qualification](iss-elevation-qualification.md)) |
| Viewing intervals (ISS-03) | Built; agree with CSPICE and ERFA within 0.011 s on made-up and published element sets. Not compared with a sighting |
| Provider discipline (ISS-04) | Built with test doubles. One refusal stops CelesTrak requests for good. The 24-hour recovery of D-04 runs only under a test policy and is **not enabled**: no written provider clarification or supported reading exists |
| Element-age limit (D-01, D-02) | **Not qualified.** The first comparison is blocked ([orbit qualification, section 7](iss-orbit-qualification.md)); the preregistered amended rule (section 8) is pending. A provisional 1 day limit for the station is enabled by the owner's waiver of 2026-12-25 ([section 9](iss-orbit-qualification.md#9-the-owners-provisional-iss-only-limit-2026-12-25)); it is a decision, not a measurement |
| Station's Objects route | Built (plans 08, 09). Since 2026-12-25 it computes position and passes inside the provisional 1 day limit, says Provisional orbit accuracy and Times are approximate, and sends the one CelesTrak request when opened; beyond a day it shows `--:--` and Orbit data too old. Seen only in Flutter test-engine renders and under test windows with made-up data |
| Device, VoiceOver, TalkBack, Red Mode, reduced motion on the real route | **Not run** |

ISS-01 to ISS-04 are therefore not marked complete, and the ISS does not predict anything in the shipped app. Resuming is listed in the [session handoff](session-handoff.md).

Acceptance includes pinned independent position/pass fixtures, eclipse transitions, passes crossing local midnight, no upcoming pass, stale/missing/malformed elements, offline retention and rapid observer/time changes. Document UI on the website before Flutter integration. This requirement does not add a world map, AR pointing or notifications. See [twilight and ISS requirements](twilight-and-iss.md).

Separate geometric accessibility from likely visibility. Altitude, darkness, moon separation, cloud and sky brightness are inputs, not guarantees. Stellar limiting magnitude cannot be directly applied to extended galaxies or diffuse nebulae. Store photometric passbands, account for object size and surface brightness where possible, label comet brightness estimates, and treat missing satellite brightness as unknown. Launch guidance assesses naked-eye observing only, using documented assumptions and calibrated rules; do not invent a precise confidence percentage. Binocular/telescope modes, equipment selection, aperture and magnification inputs are deferred. Full catalogue search remains available, including objects too faint for naked-eye observation; distinguish “above the horizon” from “likely visible to the naked eye”, and label unknown visibility when evidence is insufficient.

Validate positions and events against pinned independent reference outputs with recorded frame, time scale, observer, refraction settings and tolerances. JPL Horizons is a reference candidate, not a per-screen runtime dependency. [Horizons manual](https://ssd.jpl.nasa.gov/horizons/manual.html). D2 must establish per-family tolerance and validity tables before implementation is accepted; no unsupported accuracy number is asserted here.

## 10. Performance, cost and operations

Proposed budgets, to be measured on named physical phones and frozen with device and network definitions:

| Metric | Proposed initial target | Prototype evidence (laptop, not a phone) |
| --- | --- | --- |
| First local search page | p95 ≤100 ms repository query | 0.007 ms median, 0.03 ms slowest, 65,765 real aliases |
| Static identifier lookup | p95 ≤1 s at 150 ms simulated round trip; two reads with cached root, three cold | 2.0 reads and 69 KB per lookup; 17 ms per read to a Cloudflare edge, modelled 34 ms on a warm connection; 63 to 354 ms for the first request on a new connection |
| Live lookup | no latency promise; a pending state after 400 ms and a timeout after 10 s (both proposals) | 0.5 s (VizieR Gaia, Sesame) to 0.9 s (JPL) to 1.4 s (CelesTrak) to 4.2 s (ESA backup) |
| Search page | At most 50 results and 100 KB compressed | not measured |
| Name portion or identifier read | at most 3 reads and 100 KB delivered per search, shared with the rest of the search; a page at most 24 KiB; a separate 8 MiB device ceiling with least-recently-used eviction | fixture rehearsal only: 1 read and 2 KB for a prefix, 3 reads and 7 KB for a typo, 2 reads and 5 KB for a designation; on the real OpenNGC rows on a laptop a prefix read is one page of up to 24.5 KB and an NGC designation costs 27.6 KB because its fence index is 23 KB (nothing published, no phone) |
| Catalogue core | ≤50 MB compressed, excluding ephemeris and unrelated app assets; measure installed size separately | not built |
| Optional pack | ≤250 MB compressed per resumable unit; larger collections composed of units | not built |
| Request path | Bounded memory and reads; no full scans; no unbounded upstream fan-out | range body and block lengths checked; live parsing/fan-out/cancellation still unimplemented |

Measure representative cold and warm identifier, prefix, ambiguous-name and typo queries over the full planned local index, not only the bundled core, together with UI frame timings, peak memory and cancellation behaviour on Android and iOS. No custom catalogue server needs a load test, but production static-host range responses, cache misses, throttling and free-allowance consumption still require validation. Do not load-test public research APIs; use local response fixtures for failure and concurrency tests.

Budget lock: open. Not measured on named physical devices; the figures above remain proposals. The owner deferred the device runs, so `docs/data/catalogue-device-measurements.json` does not exist and `python3 scripts/catalogue_capacity_check.py --measurements docs/data/catalogue-device-measurements.json --allow-missing` reports the state `not-measured` (checked 2026-12-07). No emulator, simulator or desktop figure is substituted, so the 50 MB core, 250 MB pack and 100 ms page figures stay proposals. The rule for locking them, once physical iOS and Android runs validate, is: bytes become the measured value times 1.25 and latency the measured p95 times 1.5, each flagged as a proposal for owner adjustment, with the device models named and the Recents measured against the cap of 40. The only core built so far is a prototype of OpenNGC alone, on a desktop and outside the repository: 3,518,464 bytes as SQLite and 1,003,934 bytes gzipped, with no bright stars. That is not a phone figure and not a core size.

**Cost.** The target is no operating cost. R2 rates for reference: $0.015 per GB-month, $4.50 per million Class A and $0.36 per million Class B operations, free egress, a free allowance of 10 GB-month, 1 million Class A and 10 million Class B operations. The allowance is not a hard cap and is shared with the zone data (716 MB per the site's offline page). Catalogue files stay under a working ceiling of 5 GB (proposal). Record stored bytes, retained releases, reads per lookup and downloads in the capacity report; set usage alerts; and define the fall-back to local data. [R2 pricing](https://developers.cloudflare.com/r2/pricing/). Another bucket by itself does not solve capacity, and multiplying accounts to multiply allowances is not part of the design.

**Cost wording.** The exposure is design-bounded, with a documented kill switch; it is not a guarantee of zero spend. Files are immutable and few, reads per lookup are bounded, and the kill switch (disabling the public development URL and removing the custom domain, then serving local data) limits further exposure. Budget and usage alerts are informational and are not a cap, and the kill switch cannot refund charges already billed. The owner's steps are in [catalogue owner gates](catalogue-owner-gates.md). Recorded on 2026-12-07 (bucket gate state `partial`): the `astr-zones` bucket has the public development URL disabled and no custom domain, the 30-day dashboard cards read 750.57 MB stored (the dashboard does not state which megabyte), 4 Class A and 7 Class B operations, and budget alerts are set and informational. The production-domain range and cache test (O3) and the kill-switch rehearsal (O4) were deferred, so range and cache behaviour on the production domain and the kill switch itself are unproven. The assumed-input model in `docs/data/catalogue-budget-model.json` (assumed, not measured) gives 0.00 USD at 5,555 installs and 28.80 USD overage at 50,000 installs.

Operational signals, with no server to emit them: client diagnostics for lookup failures, timeouts, stale sources and pack failures, redacting precise location and raw search text by default, and R2 usage alerts. Published files need immutable names and cache headers. The app accepts only registered source IDs and host names, never user-supplied URLs.

## 11. Data rights and source register

Treat code licensing, dataset licensing, images and service access rules separately. Public API access is not proof of permission to redistribute a bulk dataset. Do not relabel upstream data as CC BY-SA; preserve its terms and establish compatibility for each published pack. Because Astr is non-commercial, a pack of non-commercial data is allowed, and it must say so.

The per-source rights status, route, prototype or candidate label and request status are kept in `docs/data/catalogue-source-matrix.json` and rendered as the generated rights register in [the D0 report, section 8](catalogue-d0-report.md#8-coverage-and-rights-matrix-phase-12). That register, not this table, is the authority when they differ. The table keeps the wording as verified at its evidence dates.

| Source | Verified here | Required before production use |
| --- | --- | --- |
| Gaia DR3 | ESA states CC BY-NC 3.0 IGO; archive terms require authorisation for use that directly or indirectly generates financial gain | Keep Astr free of any financial gain; credit ESA/Gaia/DPAC; live lookups and a bundled bright subset only. An ESA confirmation is optional. |
| Hipparcos and Tycho | ESA states CC BY-NC 3.0 IGO and "Credit: ESA"; a third-party list calls them public domain, which ESA's page overrides | Same conditions as Gaia; or choose a source with clearer terms |
| OpenNGC | Maintainer documents CC BY-SA 4.0, source attribution and the addendum | Pin release/hash, carry attribution, validate core completeness including non-NGC/IC Messier entries |
| JPL SBDB/Horizons/kernels | API fair-use policy reviewed; SSD FAQ, read 2026-12-19, says no permissions are needed and the data are considered public domain (an earlier reading that it asks publishers for permission is out of date) | Live calls follow the policy. SBDB stays live-only by decision: no orbit set is bundled. Cite the source, imply no endorsement. Verify kernel redistribution terms and provenance. |
| JPL SSD satellite listing | Names and identifiers only, as read 2026-12-19; SSD FAQ read the same day states public domain; owner approval E ([ledger](observing-reference-inputs.md)) | Credit NASA/JPL Solar System Dynamics in `NOTICE`, imply no endorsement; a newer reading needs new evidence |
| CelesTrak | Access policy reviewed; it says nothing on redistribution | Live device calls only until redistribution is confirmed |
| CDS (Simbad, VizieR, Sesame) | Datasets follow their own licences; cite the service | Use as a lookup service; keep each dataset's terms |
| MPC | Candidate only | Not used at launch |
| Legacy Surveys, Pan-STARRS, SDSS | Legacy images CC BY 4.0; catalogue licence not found; PS1 states none; SDSS described as public domain (secondary) | Establish each catalogue licence before any pack |
| PGC2003, 2MASS XSC | Candidates; XSC acknowledgement names no redistribution restriction | Release-specific terms before any pack |

[OpenNGC source and terms](https://github.com/mattiaverga/OpenNGC), [Gaia data access](https://www.cosmos.esa.int/web/gaia/data-access), [ESA archive terms](https://www.cosmos.esa.int/web/esdc/terms-and-conditions). Evidence date: 2026-10-10. Recheck changing service policies before implementation. Record approved assets and dependencies in `NOTICE` when actually adopted.

**ESA re-read, 2026-12-06.** The ESA Gaia licence page, the ESA Hipparcos catalogues page and the ESA archive terms were read again. They state CC BY-NC 3.0 IGO with the credit line "Credit: ESA", and the archive terms require a request before any use or application that directly or indirectly generates a financial gain. Gaia DR3 (live lookup, reference) and Hipparcos I/239 (prototype core input) are recorded as cleared under the ESA non-commercial position, not as adopted. The residual risk is that ESA may read indirect gain more broadly than no advertising, purchases or tips, for example donations elsewhere linked to Astr. The quotes were taken through a summarising fetch tool, so the owner should spot-check the three ESA pages (assumption A12). An optional written ESA confirmation is non-gating. AT-HYG stays a candidate that is not adopted: it relicenses a merge that includes Gaia DR3 and Hipparcos as CC BY-SA 4.0, and that licence chain is unresolved (assumption A8).

## 12. Delivery stages and release gates

| Stage | Deliverable | Completion evidence |
| --- | --- | --- |
| D0 — source and capacity proof | Exact coverage and source matrix, rights register, identifier, alias and block prototypes, selected core and pack membership | Defensibly extrapolated benchmark with measured samples on a named phone; unresolved rights and export blockers identified; no parity claim from OpenNGC alone. **Phase 12: narrowed, not complete.** The source and rights matrix, the OpenNGC Dup and NonEx reconciliation and a desktop prototype core exist. No phone measurement exists, gates G1, G4 and G6 are open and G2, G3 and G5 are narrowed (see the D0 report, section 8) |
| D1 — catalogue contracts | Stable schema and IDs; the repository over local, static and live paths; result and availability states; the live-lookup client contract (queueing, cache, back-off, circuit breaker); migration design | Contract fixtures and legacy-reference migration tests; duplicate interface and path inventory resolved. **Phase 12: narrowed, not complete.** The contracts, fixtures, migration boundary and inventory (section 3) are delivered. The repository over local, static and live paths is not built, and unifying the two interfaces and two paths stays with the engine work |
| D2 — engine replacement | Shared engine adapters, planetary, moon, small-body and satellite capability matrix | Independent reference tests, per-family accuracy and validity limits, no `sweph` in release dependency, assets or native binaries |
| D3 — build and lookup | Restartable build pipeline run locally or in Actions; block and index files; names and aliases; coverage manifest | Real source samples, coverage reconciliation, publication and rollback rehearsal, free-allowance headroom check |
| D4 — offline distribution | Bundled core, packs, 40-object recent cache, upgrades | Offline first launch, interrupted and corrupt download, low disk, incompatible version, upgrade and rollback tests |
| D5 — observing experience | Catalogue discovery and detail and observing windows on Astr components | Website-first UI states; real-device tests for naked-eye assessments and missing inputs |
| D6 — release qualification | Coverage report, runbook, allowance and cost check, full flow tests | All rows below pass or scope exceptions are explicitly agreed and visible |

D0/D1 precede final catalogue screen implementation. D2 and D3 proceed once interfaces are stable. D4 depends on the D1 schema and D3 file format. D5 uses D2–D4. These are dependencies within Phase D, not a decision to defer broad coverage past launch.

Release fixtures must cover: exact comet designation and aliases; ambiguous PAN-STARRS names; deep stellar IDs beyond the core; non-Messier DSOs; parent and component identity; renamed and fragmented comets; hyperbolic orbit; missing photometry; natural satellite with unsupported kernel; large satellite identifiers; stale and decayed satellite elements; **an upstream service down, slow or returning errors**; offline miss versus upstream outage; rapid query, location and date changes; failed publication; interrupted pack upgrade; preservation of user data.

Ship only with a published coverage manifest, verified pack rights, independent astronomy checks, no false empty results on service failure, recoverable updates, measured performance, and the allowance check. Unresolved accuracy for an entire required object family is a launch blocker, not something to hide behind a generic unavailable label.

## 13. Interactive Sky Map

The owner approved bringing the Sky Map into the current app on 2026-12-08. The bottom navigation's center action opens the full-screen `/sky-map` route. The map opens on Ursa Major once a site is available and supports drag, pinch and heading-aware phone pointing. An animated prompt shows how to raise the phone to start following the sky. A tap on empty sky toggles the controls. See [the map screen](../lib/features/sky_map/sky_map_screen.dart) and [controller](../lib/features/sky_map/sky_map_controller.dart).

- **Viewport.** Bundled Hipparcos stars, constellation geometry and imagery support offline rendering. Fainter star labels and hit targets appear with zoom. Deep zoom adds bounded Gaia DR3 viewport tiles. The Milky Way and Moon use bundled textures, and the horizon is calculated for the observer. Constellation lines and artwork fade in when focused or selected. Astr's blue line art adapts Johan Meuris's Western constellation illustrations for Stellarium, and a long press on the Sky Map title opens the in-app licenses. See [asset sources, artwork anchors and replacement instructions](../assets/sky_map/README.md).
- **Find and track.** The map searches bundled bright stars, constellations, supported solar-system bodies and seeded deep-sky targets with coordinates. Its compass ring surrounds the search button. Selecting a result guides the user toward it while phone pointing is active. Selecting the tracked target again clears tracking. Map search keeps ten distinct recent targets and has no dependency on the object catalogue's 40-entry retention policy. See [the search index](../lib/features/sky_map/sky_search.dart).
- **Object details.** Selecting a visible object shows its identifying facts and a collapsible Wikipedia summary, expanded by default on the map. The shared Home celestial detail sheet offers the same card collapsed by default. See [the shared trivia card](../lib/features/catalog/presentation/widgets/celestial_trivia_card.dart).

- **Preview a path.** A map selection or search result can trace one local noon-to-noon path. The Sun, Moon, planets and Pluto use the qualified JPL engine. Stars, constellation centres, galaxies, nebulae and clusters follow their map directions. The calendar chooses a night by its starting date. The satellite tile marks the ISS, Tiangong and Hubble with a diagonal stroke and other satellites with a small square above the horizon. Tapping a marker opens a short trace, including for the ISS. Objects retains its ISS pass preview. Moving the time control only changes the map. A position above the horizon does not guarantee visibility.

Map tiles and its local search index serve this view. The catalogue's broader identity lookup, packs and release gates remain in sections 2–12. Physical-device pointing and performance qualification remains part of release testing. See [the runtime contract](runtime-contracts.md#sky-map-runtime) and [focused fixtures](../test/features/sky_map/).
