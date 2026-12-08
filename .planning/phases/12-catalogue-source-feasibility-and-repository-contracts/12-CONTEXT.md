# Phase 12: Catalogue source feasibility and repository contracts - Context

**Gathered:** 2026-12-06
**Status:** Ready for planning

**Scope update, 2026-12-08:** The owner subsequently approved bringing Sky Map into the current app, and it is implemented. This supersedes the map deferral recorded below. Phase 12's catalogue boundary still applies. [Current Sky Map scope](../../../docs/catalogue-spec.md#13-interactive-sky-map)

<domain>
## Phase Boundary

Close the D0 source, coverage, rights and cost gates and define one stable catalogue repository contract (D1) before any production catalogue adoption or publication (CAT-01, CAT-02). Deliver a per-family coverage/search/source-rights matrix, measured phone/storage/read budgets with an enforceable zero-operating-cost delivery design, and real domain contracts for stable identities, namespaced aliases, provenance, ambiguity, capabilities and legacy-ID migration. Search UI, index building, packs, Recents lifecycle, position models and object-detail progressive loading belong to Phases 15-18.

Locked outside this discussion by `docs/catalogue-spec.md`: no catalogue server, strictly non-commercial, all search modes (exact, name/alias, prefix, typo) are launch requirements across the declared online corpus, Gaia/Hipparcos used under CC BY-NC 3.0 IGO with credit and no authorisation request. The Recents cap was 20 in the spec; the owner raised it to 40 in this discussion (D-16).

</domain>

<decisions>
## Implementation Decisions

### Source rights policy

- **D-01:** **Host only sources with a stated open licence; everything else is live-only.** A source that states no licence, or whose redistribution rights are unanswered or refused, is **not cleared**: its family stays discoverable through live lookup or an alias path that needs no redistribution, Astr publishes nothing derived from it, and launch scope is not reduced. Applies to PGC2003, 2MASS XSC, Legacy Surveys, Pan-STARRS, JPL SBDB packs, CelesTrak packs and Quaero-derived indexes. "Live-only" means the device queries the provider's own service and keeps only a per-device cache; Astr holds no copy.
- **D-02:** A source counts as cleared for hosting only when it states a licence that permits redistribution (candidates: OpenNGC CC BY-SA 4.0, AT-HYG CC BY-SA 4.0, Hipparcos and Gaia under the CC BY-NC 3.0 IGO position already taken, with credit and non-commercial labelling). Each cleared source still needs release-specific evidence, attribution and its share-alike or non-commercial obligations recorded in the matrix, and derived packs carry the same licence (never relabelled). Licences that cover only images (for example Legacy Surveys images CC BY) or acknowledgement-only pages do not clear a catalogue. Re-read ESA's current Gaia terms before relying on the CC BY-NC reading, since a commercial product (Stellarium Web) credits Gaia. Residual risk stays visible.
- **D-02a:** Two sources seen in comparable apps join the source matrix as candidates, not adopted: AT-HYG (David Nash, CC BY-SA 4.0, stars to magnitude 11) and COBS comet observations (CC BY-NC-SA 4.0, share-alike). Comparable apps (Asteria, Stellarium Web) credit sources but show no clearance for uncleared ones, so they are not evidence for hosting them.
- **D-03:** The owner reviews and sends the request drafts in `docs/catalogue-source-questions.md` from their own identity. Phase 12 closes with every request recorded as sent/unsent and its gate shown as open; it does not wait for replies. Replies later update the source register. Nothing is sent by Claude.
- **D-04:** Every declared object family and every search mode (exact, name, alias, prefix, typo) gets a named coverage status and rights status in the matrix. Unresolved permissions stay explicit gates, never implied coverage.

### Measurement and cost protocol

- **D-05:** Named-phone measurements run on the owner's real iOS and Android devices, plus a recorded low-end reference class. No emulator-only figures. Phase 20 later adds release-qualification timing and is not a substitute.
- **D-06:** Zero operating cost is enforced by **design-bound ceilings**: fixed total published bytes (the 5 GB working ceiling including retained releases), a worst-case request/read model per install, and a documented operator kill switch as backstop. Alerts are not treated as a cap. The `r2.dev` versus production custom-domain gate and actual bucket usage must be verified.
- **D-07:** Budgets are **measured first, then locked**. Build the real core from cleared OpenNGC plus bright-star data, measure storage, download and read on the named devices, then lock core/index/pack numbers with headroom in the spec. The 50 MB core is a proposal, not a fixed target.

### Stable identity and migration

- **D-08:** Astr `object_id` is an **opaque random ID** minted once, never derived from a source identifier, surviving renames, source upgrades and merges via a permanent redirect table; splits and ambiguous matches are modelled explicitly. Large upstream IDs stay strings in JSON/JS and 64-bit integers in binary. — **Reversibility:** one-way — saved references and published packs/index files embed the IDs; changing the scheme needs a redirect migration across installed data.
- **D-09:** Phase 12 must inventory and preserve through the migration boundary: the hard-coded seed IDs (`sun`, `moon`, `mercury`...), the separate SQLite DSO/star IDs in `assets/db/astr.db`, any persisted user metadata referencing objects, and GoRouter object paths that embed an ID. Inventory first, then migrate what exists; saved locations and preferences stay intact.
- **D-10:** The minting rule must keep offline builds and packs deterministic enough to reproduce and verify (planner to define the registry or seeded-mint approach).

### Repository contract shape

- **D-11:** Lookup returns a distinct sealed result: resolved(object) | ambiguous(candidates, reason) | notFound(coverage scope) | unavailable(failure). Ambiguity is never an identity, numeric suggestions require explicit selection, and an outage or incomplete-coverage miss is never a confirmed miss.
- **D-12:** Each object carries a **typed capability set** (position, events, orbit, photometry, and so on) with validity limits and an explicit reason when absent, so unsupported objects remain discoverable (CAT-07).
- **D-13:** Phase 12 ships **contracts and migration only** as real code: domain entities, repository/provider interfaces, identity resolver and redirect boundary, with fixtures from cleared OpenNGC plus synthetic cases. Source and capacity probes remain labelled prototypes/candidates. The existing `ICatalogRepository` stays behind an adapter. No SQLite alias index or search wiring in this phase.
- **D-14:** Provenance records (source release/URL, upstream ID, retrieval time, hash, licence/attribution reference, field-level precedence) are part of the contract, and cleared fixture examples must agree with the repository/provider documentation while labelling prototypes and candidates.

### Recents and evicted objects

- **D-15:** Define a minimal **identity record** that survives Recents eviction, kept on the device separately from the provider's cached details: Astr ID, display name, seen aliases and family only (no orbit or physical data). It keeps an evicted or saved object discoverable and displayable offline (the app can show the name and say details need a connection) and backs saved-reference migration (CAT-02). It is a per-device note of what the user opened, not a published dataset, so it is not redistribution. The planner defines the exact fields, size bound and how it interacts with the Popular index and redirects.
- **D-16:** Raise the Recents cap from **20 to 40** distinct opened objects. Opening the 41st evicts the oldest object's owned temporary details, orbits and calculations; installed packs, saved metadata and discoverability (D-15) are untouched. Retention is not validity: expired orbits and elements are refreshed under provider rules before any prediction. Temporary search responses, per-object bytes and calculation windows keep their own separate bounds. The device-storage and cache budgets set in D-07 must be measured against 40, not 20. — **Reversibility:** costly — the number appears in the spec, REQUIREMENTS (CAT-06), ROADMAP, runtime-contracts and later phases' tests; reverting touches all of them.

### Claude's Discretion

- ID minting mechanism details (D-10), sealed-type and interface naming within existing conventions (`I` prefix, `Either<Failure, T>`/`DataEnvelope` patterns), fixture selection from cleared OpenNGC, the exact set of low-end reference device class, and the structure of the coverage/rights matrix tables.

</decisions>

<canonical_refs>
## Canonical References

**Downstream agents MUST read these before planning or implementing.**

### Catalogue scope and evidence
- `docs/catalogue-spec.md` — launch specification: coverage contract (s2), current code and migration boundary (s3), identity/data model (s4), lookup contract (s5)
- `docs/catalogue-d0-report.md` — source pins, measurements, remaining gates in order (s6), production hosting gate
- `docs/catalogue-search-feasibility.md` — name/prefix/typo feasibility, Quaero candidate, alias-index overhead
- `docs/catalogue-source-questions.md` — unsent provider request drafts; owner sends (D-03)
- `docs/data/catalogue-paths-vectors.json` — shared normaliser test vectors (Python and Dart prototypes)
- `website/content/catalogue-paths.mdx` — Catalogue lookup site page; update with any contract change

### Planning and runtime
- `.planning/ROADMAP.md` Phase 12 — goal, success criteria, documentation/code scope and gates
- `.planning/REQUIREMENTS.md` CAT-01, CAT-02 (with CAT-03..CAT-08 as downstream consumers); CAT-06 still says "at most 20" and needs updating to 40 (D-16)
- Files that state the old 20 cap and must change with D-16: `docs/catalogue-spec.md` (Cache lifecycle, D4), `docs/runtime-contracts.md` line 289, `docs/next-steps.md`, `docs/catalogue-search-feasibility.md`, `docs/session-handoff.md`, `.planning/ROADMAP.md` Phase 15 criterion 3
- `.planning/PROJECT.md` — non-commercial, zero-cost, extensive-catalogue constraints
- `docs/runtime-contracts.md` — "Catalogue object detail", availability and failure semantics
- `docs/next-steps.md` — execution order for D0/D1
- `.planning/phases/11-astronomy-contract-completion/11-CONTEXT.md` and `.planning/phases/10-current-baseline-and-runtime-consistency/10-CONTEXT.md` — shared observer and local availability decisions
- `website/AGENTS.md` — website-first component/docs pipeline; `NOTICE` for attribution

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- `lib/features/catalog/domain/repositories/i_catalog_repository.dart`: current interface with `getObjectData` returning `DataEnvelope<CelestialObject>` and `Availability` states (missingCoverage vs confirmedAbsence); the adapter base for the new contract
- `lib/core/data/data_envelope.dart` and `lib/core/error/failure.dart`: availability and typed-failure patterns to reuse
- `lib/core/engine/database/dso_repository.dart`, `star_repository.dart`, `assets/db/astr.db`: separate SQLite path whose IDs must enter the migration inventory
- `website/content/source/scripts/astr_catalogue_paths.py` / `.dart`: prototype normaliser passing the shared vectors

### Established Patterns
- Interfaces prefixed `I`, implementations suffixed `_impl`; fallible async returns `Either<Failure, T>`; Riverpod providers wire implementations
- Website docs -> shared app design system -> screen pipeline; React and Flutter examples stay aligned
- Keyed availability: a miss in a non-covering source is `missingCoverage`, never proof of absence

### Integration Points
- `CatalogRepositoryImpl` (hard-coded seed list; selected by `catalog_repository_provider.dart`)
- `visibility_service_impl.dart`, `object_detail_notifier.dart`, `object_detail_screen.dart`, `celestial_detail_sheet.dart`, `highlights_feed.dart` and `lib/app/router/app_router.dart` consume object IDs
- Two `IAstroEngine` interfaces exist; unify behind an adapter before catalogue-dependent engine work (noted in spec s3)

</code_context>

<specifics>
## Specific Ideas

- Comet designation `C/2025 R3` and its normalised variants (`c2025r3`, `c2025 r03`) are the reference discoverability case; fragments (`-A`, `-B`) must stay distinct.
- "PAN-STARRS" is the reference ambiguous common name: show disambiguated results, never a guessed match.
- OpenNGC's 652 `Dup` and 10 `NonEx` rows must be resolved before row counts are reported as object counts.

</specifics>

<deferred>
## Deferred Ideas

- Local SQLite alias index, search UI and typo/prefix behaviour: Phases 15-18 (CAT-03, CAT-04)
- Restartable builds, manifests, packs, Recents lifecycle: Phase 15 (CAT-05, CAT-06)
- Family position/event models: Phase 16 (CAT-07); object-detail progressive loading: Phase 18 (CAT-08)
- Interactive star map: next major phase after launch
- Optional written ESA Gaia/Hipparcos confirmation: remains an optional, non-gating step

</deferred>

---

*Phase: 12-catalogue-source-feasibility-and-repository-contracts*
*Context gathered: 2026-12-06*
