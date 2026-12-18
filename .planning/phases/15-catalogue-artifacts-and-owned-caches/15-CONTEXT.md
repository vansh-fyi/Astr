# Phase 15: Catalogue artifacts and owned caches - Context

**Gathered:** 2026-12-18
**Status:** Ready for planning

<domain>
## Phase Boundary

Build recoverable catalogue/index/pack artifacts and the agreed Popular/Recents lifecycle (CAT-05, CAT-06; roadmap D3/D4). Delivers: a restartable build pipeline with versioned manifests and coverage reconciliation; a safe on-device install/upgrade path that always preserves the last usable version and user metadata; the persisted Popular + 40-distinct-Recents store with owned-cache eviction that cannot be undone by in-flight writes; and matching docs (catalogue-spec, runtime-contracts, pack format and reproduction docs, website offline/catalogue states).

Not in this phase: search UI and alias search behaviour (Phase 18), per-family position/event models (Phase 16), ISS (Phase 17), device/release qualification timing (Phase 20). Locked earlier and not reopened: 40-object Recents cap, five-key identity record, open-licence-only hosting, no catalogue server, staging then atomic activate, ownership-generation checks on every write (Phase 12 D-01..D-16, `docs/catalogue-spec.md` s7/s8, `docs/runtime-contracts.md` Cache ownership).

</domain>

<decisions>
## Implementation Decisions

### Build scope and source rights

- **D-01:** The pipeline runs end to end on **cleared sources** (OpenNGC, bright-star data from AT-HYG/Hipparcos/Gaia) plus synthetic fixtures. Uncleared families (PGC2003, 2MASS XSC, JPL SBDB, CelesTrak, Quaero-derived indexes) get a declared adapter interface only; nothing derived from them is published (Phase 12 D-01 still holds).
- **D-02:** The owner also wants **local-only dry runs of uncleared sources** to prove scale (sizes, counts, timings). Guard: dry-run output goes to a **gitignored scratch directory**, manifests are stamped `dry_run`/`uncleared`, and the **publish step hard-fails** on any artifact whose source is not marked cleared in `docs/data/catalogue-source-matrix.json`. A test must prove publish refuses an uncleared or dry-run artifact. Dry-run results enter docs only as metrics, never as artifacts.

### Build pipeline

- **D-03:** Builder is **Python in `scripts/`**, consistent with the existing catalogue scripts (`catalogue_*.py`, `build_zone_release.py`). Dart stays on-device (reader/installer). A shared test-vector file keeps Python and Dart agreeing on the manifest schema and normaliser, as `docs/data/catalogue-paths-vectors.json` already does for paths.
- **D-04:** Restart model is **per-stage checkpoints keyed by input hashes**: each stage (fetch, validate, normalise, resolve identities, build blocks/index/packs, compare coverage) writes output keyed by its inputs' hashes; a rerun skips stages whose inputs are unchanged. The final stage reconciles record counts, quarantined rows and exclusions against the declared coverage manifest. Quarantine is never silent (spec s7). Jobs stay idempotent.
- **D-05:** The publication/rollback rehearsal is an **automated test against a local fake bucket**: publish release A, publish B, switch the pointer back, interrupt a publish part-way; assert the last good release stays live with a stale status and last-attempted/last-successful recorded separately. No real R2 writes in this phase (production-cost rule: check cost before any production call; see memory note on Worker `/health` scans).

### On-device install and upgrade

- **D-06:** Installed core/index/pack files live as **versioned directories under app-support storage** (`path_provider`), installed via a staging directory and atomic rename, with a **small active/previous release pointer file** mirroring the server's release-pointer model. Hive holds ledgers only, not bulk data.
- **D-07:** Install/upgrade tests inject **all five spec failures** (interrupted download, corrupt hash, schema mismatch/incompatible client version, low disk, rollback) **plus a process kill at every staging/activate step**, each asserting the prior version, identity records and saved references remain usable.
- **D-08:** The previous installed release is **kept until the new release has passed hash/schema checks and one successful open of the core, then deleted**. Disk need during upgrade is bounded to about 2x core transiently; the low-disk check must account for this overhead.

### Recents store, caches and races

- **D-09:** The Popular/Recents **ordering and ownership ledger is one Hive CE box with a single-record ledger** (ordered stable Astr IDs plus a per-object ownership generation), written atomically, following the weather/air-quality ledger pattern. Payloads live in their own boxes keyed by ID and generation. Eviction and interrupted-eviction recovery reconcile ledger and payloads on open.
- **D-10:** Late writes after eviction are blocked by the **ownership generation checked at commit** (already specified in runtime-contracts); eviction bumps the generation. Aliases dedupe through the identity redirects so they never take a second slot. Background refresh never reorders.
- **D-11:** Per-object bytes, calculation window and temporary search-response caps get **provisional conservative numbers now**, enforced in code (`catalogue_limits.dart`) and written into the spec labelled **unmeasured proposals**, like the other budgets. They are locked after the owner's device runs (Phase 12 D-07). Numbers are the planner's to propose; they must not make Recents an unbounded hidden cache.

### Claude's Discretion

- Exact checkpoint file format and stage names, manifest field names beyond spec s8, provisional byte-cap values (D-11), directory layout under app-support, and fake-bucket implementation for D-05.

</decisions>

<canonical_refs>
## Canonical References

**Downstream agents MUST read these before planning or implementing.**

### Catalogue scope and lifecycle
- `docs/catalogue-spec.md` s7 (ingestion/publication, cache lifecycle), s8 (offline and pack lifecycle), s10 (budgets), s12 (D3/D4 gates) — authoritative lifecycle and acceptance
- `docs/runtime-contracts.md` "Cache ownership" and "Catalogue object detail" — ownership generation, dataset table, identity record section
- `docs/catalogue-d0-report.md` — measurements, remaining gates, bucket gate
- `docs/catalogue-search-feasibility.md` — index overhead evidence
- `docs/catalogue-source-questions.md`, `docs/data/catalogue-source-matrix.json` — which sources are cleared (D-01/D-02 guard reads this)
- `docs/data/catalogue-bucket-gate.json`, `docs/data/catalogue-budget-model.json`, `docs/data/catalogue-core-probe.json` — existing budget and core evidence
- `docs/next-steps.md`, `docs/execution-readiness.md` — execution order and gate wording

### Planning
- `.planning/ROADMAP.md` Phase 15 and the "Mandatory completion gate for every step and phase" — documentation/code/mirror/evidence gate, source-backed React/TypeScript and Flutter examples
- `.planning/REQUIREMENTS.md` CAT-05, CAT-06
- `.planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-CONTEXT.md` — D-01..D-16 locked decisions
- `.planning/phases/10-current-baseline-and-runtime-consistency/10-CONTEXT.md` — runtime ownership decisions
- `website/AGENTS.md` — website-first component/docs pipeline (offline/catalogue states)

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- `lib/features/catalog/domain/identity/` (`object_id`, `identity_record`, `identity_redirects`, `saved_object_reference`, `catalogue_limits`, `source_record`, `capability`, `catalog_lookup`): identity, redirect and limit types the Recents store and manifests build on
- `lib/features/catalog/data/legacy/` (`legacy_id_table`, `legacy_reference_migrator`, `legacy_route_id`): legacy-ID migration that upgrades must preserve
- `scripts/catalogue_*.py`, `scripts/build_zone_release.py`, `scripts/build_sky_map_catalogue.py`: existing build/probe conventions and release-pointer precedent
- `lib/features/dashboard/data/` weather and air-quality repositories: Hive ledger and eligibility/epoch pattern to copy for the Recents ledger
- `docs/data/catalogue-paths-vectors.json`: shared-vector pattern for Python/Dart agreement

### Established Patterns
- Interfaces `I`-prefixed, impls `_impl`; fallible async returns `Either<Failure, T>`; Riverpod wiring; Hive CE for ledgers; `DataEnvelope`/availability states (missingCoverage never means confirmed absence)
- Immutable releases plus a switched pointer; previous release retained inside the storage ceiling

### Integration Points
- `lib/features/catalog/data/repositories/catalog_repository_impl.dart` and `catalog_lookup_provider` (repository over local/static/live is built in Phases 15 and 18)
- `lib/core/engine/database/` and `assets/db/astr.db` (bundled core and legacy DSO/star IDs)
- Sky Map has its own caches (`sky_map_recent_targets`, 128 Gaia tiles): out of this phase's ownership
- Weather/air-quality caches must not be touched by object eviction

</code_context>

<specifics>
## Specific Ideas

- Acceptance scenario from the spec: 41 distinct opens keep the newest 40; alias reopen reorders without a new slot; eviction while a fetch is in flight, then restart, leaves exactly the agreed retention and no resurrected payload.
- Dry runs should answer "how big is PGC2003 as a pack" without leaving anything publishable.

</specifics>

<deferred>
## Deferred Ideas

- One real R2 publish/rollback rehearsal: deferred to release qualification (Phase 20) and must pass the cost-check and `r2.dev` vs custom-domain gate first
- Per-partition (finer) checkpoints: revisit only if a real build proves too slow to redo per stage
- Locking byte budgets from named-device measurements: still owner-deferred (Phase 12 D-05/D-07)

</deferred>

---

*Phase: 15-catalogue-artifacts-and-owned-caches*
*Context gathered: 2026-12-18*
