# Phase 15 Catalogue artifacts and owned caches — Research

**Researched:** 2026-12-18  
**Domain:** Reproducible builds, immutable releases, owned local caches  
**Confidence:** High for repository contracts, medium for proposed implementation.

<user_constraints>
## User Constraints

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


## Deferred Ideas

- One real R2 publish/rollback rehearsal: deferred to release qualification (Phase 20) and must pass the cost-check and `r2.dev` vs custom-domain gate first
- Per-partition (finer) checkpoints: revisit only if a real build proves too slow to redo per stage
- Locking byte budgets from named-device measurements: still owner-deferred (Phase 12 D-05/D-07)

</user_constraints>

## Project Constraints (from AGENTS.md)

Follow next-steps §11, runtime contracts, website design rules and handoff in that order. Keep app and website implementation commits separate and never stage root CLAUDE.md or .planning. Report actual checks and list checks not run. For app UI, document first with working source-backed React/TypeScript and Flutter examples, mirror Flutter byte for byte, then use the component in the app. [VERIFIED: AGENTS.md:1-23; .planning/ROADMAP.md:14-32]

## Summary

Trace a synthetic release through Python, a fake bucket, a Dart installer and a production-provider-backed bounded read. Independently trace an explicit detail open through the current route, canonical identity, Hive ledger and restart. Then expand both flows through injected failure cases and supply real pinned samples where available. Separate artifact activation, temporary object payloads and user metadata. [Recommendation grounded in docs/catalogue-spec.md:159-209]

## Architectural Responsibility Map

| Capability | Primary tier | Responsibility |
| --- | --- | --- |
| Parsing, coverage and build | Local Python tooling | Materializes one verifiable immutable release |
| Publish and rollback | Local fake bucket | Verifies inventory and replaces one release pointer |
| Install and read | Flutter data layer and app-support files | Resolves installed or bundled release and performs bounded reads |
| Object ownership | Flutter data layer and Hive CE | Serializes explicit opens, ownership commits and cleanup |
| Identity/references | Independent device metadata | Retains identity and user data independent of release and Recents |
| Offline and catalogue states | Website docs and shared components | Documents and exercises shipped states |

<phase_requirements>
## Phase Requirements

| ID | Description | Research support |
| --- | --- | --- |
| CAT-05 | Restartable builds and versioned manifests produce permitted core/index/pack artifacts with integrity checks and coverage reconciliation; interrupted publication and upgrades preserve the last usable version. | Rights, checkpoints, manifest parity, local publication, install and crash recovery |
| CAT-06 | Popular and at most 40 distinct opened Recents work across aliases and restart; opening the 41st evicts owned temporary details/orbits/calculations without deleting installed packs, saved metadata or discoverability. | Route entry, redirects, bounded ledger, generation writes and restart |

[VERIFIED: .planning/REQUIREMENTS.md:56-57]
</phase_requirements>

## Standard Stack and Don't Hand-Roll

Use Python standard-library csv, sqlite3, json, hashlib, tempfile and unittest. Use Dart's existing data envelopes, Riverpod, Hive CE and platform storage. Previously locked dependencies are `crypto 3.0.7`, `hive_ce 2.19.3` and `path_provider 2.1.5`. No new package is needed. Reuse probes, identity types, ID ledger and fixture conventions. Share canonical vectors across Python/Dart and verify Unicode and namespace behavior rather than assuming the routing probe's normaliser and domain alias normaliser are interchangeable. [VERIFIED: pubspec.lock:236-242,690-696,991-997; scripts/astr_catalogue_paths.py:43-57,301-318]

## Architecture Patterns

### Rights and real evidence

- OpenNGC and Hipparcos I/239 have matrix values `cleared-stated-licence` and `cleared-under-ESA-NC-position`, both with `prototype`. OpenNGC file SHA-256 pins exist. Hipparcos I/239 is selected for measurement, with G3 still requiring owner confirmation of the bright-star choice. AT-HYG and the Gaia DR3 bright subset are `candidate-not-adopted`, and full Gaia is `live-only` even under the ESA NC position. Keep release, attribution, redistribution terms and adoption distinct. [VERIFIED: docs/data/catalogue-source-matrix.json:72-119,169-237,1004-1008]
- The handoff records that the owner did not supply the bright-star CSV. The default staged input location is absent locally as observed via `ls: /tmp/astr-d0: No such file or directory`. Execute synthetic stars and pin-verified OpenNGC if supplied. Keep real runs pending if inputs are absent, with no substitution. Distinguish present samples and measurements from final source adoption. [VERIFIED: docs/session-handoff.md:42-52; observed shell output on 2026-12-18]
- Publisher reads the typed matrix independently and checks the entire transitive manifest/inventory/coverage source set, release evidence, routing eligibility and terms before any write. Reject either dry-run or uncleared, unknown sources, mismatched pins, live-only routing, lost terms and mixed-source packs without compatible documented terms. Keep fixtures fake-only. Phase 15 adds no production writer. For D-01/D-02, give uncleared families only the adapter interface and a generic local, scale-only runner fed by a lawfully supplied row sample or synthetic fixture. Its resolved path is restricted to one gitignored root, outputs are stamped and only aggregate metrics enter documentation. Test both cleared-dry-run and uncleared-without-dry-run refusals. [Recommendation grounded in 15-CONTEXT.md D-01, D-02, D-05]
- Reconcile input rows as canonical accepted, explicit redirects/retirements/exclusions or quarantined with reasons. Compare membership as well as totals and separate aliases from object counts. Preserve deterministic stable IDs via the existing ledger. The OpenNGC record gives 14,033 rows, 13,371 objects, 652 Dup and 10 NonEx. [VERIFIED: docs/session-handoff.md:66-67; docs/catalogue-spec.md:159-173]

### Build checkpoints and fake publication

Hash stage identity, dependency output digests, source pins, relevant versions/settings and matrix/identity inputs. Verify output digests before reuse. Stage below a single root, atomically promote outputs and write a completion marker last; corrupt or incomplete checkpoints rebuild. Record input/canonical/exclusion/quarantine reconciliation explicitly and separate build timestamps from deterministic payload. Verify immutable files, lengths, dependencies and digests before replacing a same-filesystem pointer with `os.replace`. Bound one publication transaction at a time, retain previous good release, and tie attempted/successful status to attempt/release identity so pointer-switch interrupts recover coherently. Test A→B→A, interrupted C, unchanged active pointer on rights failure and distinguish last attempted and successful. [CITED: https://docs.python.org/3/library/os.html#os.replace] [Recommendation grounded in 15-CONTEXT.md D-03 to D-05]

### Device installation and rollback

- Shared Python/Dart vectors must cover release/index/pack descriptors, file lengths and hashes, supported client versions, identity and normaliser versions, coverage, provenance/attribution/licence and dependency states. Cap streaming downloads and expanded bytes, validate relative paths and duplicate entries, check hashes before decoding, and reject bad paths or symlinks. Hashes validate integrity against trusted metadata and do not establish the metadata's origin. [Recommendation grounded in docs/catalogue-spec.md:199-209]
- Give the installer a production provider owning one transaction at a time and a conditional file implementation. Keep staging, immutable release dirs and pointer temp file in the same application-support volume. Leave installed data out of Hive and preserve the bundled fallback. The mobile engine DB previously uses its own documents-directory asset setup and is independently owned. [CITED: https://pub.dev/documentation/path_provider/2.1.6/path_provider/getApplicationSupportDirectory.html] [VERIFIED: lib/core/engine/database/database_service_mobile.dart:17-57]
- Flush a temporary pointer, then rename it in the same directory without prior explicit deletion. A durable pointer tracks candidate and previous known-good until the new core actually opens and yields a bounded read; confirm before pruning. Restart must recover if killed after files, verify, version-dir rename, pointer temp write, pointer replacement, core open, confirmation and prune. Verify both deterministic seams and real host subprocess termination with temp filesystem state. Measure process-crash behavior separately from device power loss. [CITED: https://api.dart.dev/dart-io/File/rename.html] [Recommendation grounded in 15-CONTEXT.md D-06 to D-08]
- Before confirmation, rollback switches back to the previous version. After D-08 cleanup, rolling back to an older release means reinstalling it transactionally or falling back to bundled data. Never leave dangling pointers. Keep readers pinned while in use, close those readers before deleting their release, and validate pack compatibility/dependencies through activation. Bound transient use to old and new core plus small streaming workspace; budget incremental free bytes for new files, compressed workspace, pointer and reserve, and fail safely on preflight or mid-write disk exhaustion. Inject space readings in tests, use native app-volume readings on supported devices, and use bundled fallback where unsupported. [Recommendation grounded in 15-CONTEXT.md D-06 to D-08]

### Recents ownership and production entry points

- Today `catalogLookupProvider` wraps `LegacyCatalogLookupAdapter` and no screen consumes it. `ObjectDetailNotifier` uses `_repository.getObjectData(objectId)`; `loadObject()` also serves Retry. Count one user-initiated identified detail visit per route opening after canonical resolution. Do not make build, observer recalculation, Retry, background refresh or query result display a visit. Preserve actual open order if lookups settle out of order. Test reopen of the same route with an existing notifier and leaving before a delayed resolution. Preserve legacy routes and existing reference metadata, and route new artifact/ledger behavior through app providers while keeping Phase 18 search migration separate. [VERIFIED: lib/features/catalog/presentation/providers/catalog_lookup_provider.dart:8-18; lib/features/catalog/presentation/providers/object_detail_notifier.dart:69-109; lib/features/catalog/data/legacy/legacy_reference_migrator.dart:19-29,36-61]
- Keep Popular independent as versioned static metadata. One ledger record holds order, retained ID→generation and monotonic high-water mark. On eviction advance allocator and remove old mapping. On new or reacquired ownership allocate a never-reused token. Same-owner explicit reopen reorders without revoking valid writes. Resolve redirects at acquisition, reject stale tickets across merges and same-ID reopen, and discard unresolved split/retirement as activity. Serialise ledger mutations and awaited payload commits through one owner. At commit, compare membership, generation and relevant release/input/observer context using the ticket captured before work started. Durable ledger state precedes publication of in-memory order and cleanup. Avoid unbounded generation tombstones. [Recommendation grounded in docs/runtime-contracts.md:427-434 and lib/features/dashboard/data/repositories/cached_air_quality_repository.dart:134-156,324-325]
- Reconcile payload keys against ledger on open. Do not offer orphan data on failure. Remove disposable query references without erasing index, packs, identity or reference metadata. Preserve exact identity keys `v`, `id`, `family`, `name`, `aliases` and independent container bounds, including protected saved references. Runtime weather and Sky Map storage remain independently owned. [VERIFIED: lib/features/catalog/domain/identity/identity_record.dart:28-39,48-63; docs/runtime-contracts.md:425-440]
- Provisional caps: 64 KiB total details/orbits and 128 KiB calculation bytes per owner, max 48 elapsed hours per cached calculation interval with four-entry per-object LRU; transient query responses 32 entries, 24 KiB each, five-minute TTL and 50 metadata candidates max per entry. Align Dart, vectors and spec. Make caps apply to total encoded bytes, not each fragment. Test boundaries and prune or decline caches when exceeded, without changing scientific validity or the uncached result. The proposed logical bounds are 7.5 MiB of owned payloads plus 768 KiB for query responses, excluding identity and Hive file overhead. Reconcile dead values and observe compaction behavior before claiming on-disk bounds. [Recommendation under D-11; `recentsCap = 40` and `lookupCandidateCap = 50` verified in lib/features/catalog/domain/identity/catalogue_limits.dart:4-32]

## Common Pitfalls

- A valid hash alone cannot trust declared coverage or make a partial answer a confirmed absence. Verify inventory, coverage and dependency graph together. [Recommendation grounded in docs/catalogue-spec.md:159-175 and docs/runtime-contracts.md:427-430]
- Fake publication does not prove production reachability or financial headroom. The recorded bucket gate is `"state": "partial"` and device measurement is separate. [VERIFIED: docs/data/catalogue-bucket-gate.json:1-33; docs/session-handoff.md:40-52]
- Update the existing catalogue path page's shipped vs planned description and source-backed offline variants. Reuse shared status examples and mirror any changed Flutter component. Search UI work remains Phase 18. [VERIFIED: website/content/catalogue-paths.mdx:64-89; .planning/ROADMAP.md:405-423]

## Runtime State Inventory

| Category | Observation and disposition |
| --- | --- |
| Stored data | Legacy IDs and references behind `IReferenceStore`, seed and existing cache boxes. Keep them independently owned. Use existing compare-and-replace reference migration as needed. |
| Live service config | Local rehearsal only; owner separately recorded a partial bucket gate. |
| OS-registered state | New application-support dirs. Keep existing app identity and engine DB registration. |
| Secrets/env vars | Local staged inputs only; no credentials. Existing optional `ASTR_D0_INPUTS` and default `/tmp/astr-d0` are documented by the prototype helper. |
| Build artifacts | Retain bundled seed/database fallback. New artifact files are versioned and validated separately. Never copy uncleared scratch bytes into source mirrors. |

[VERIFIED: lib/features/catalog/data/legacy/legacy_reference_migrator.dart:9-12,32-61; lib/hive/hive.dart:12-28; scripts/catalogue_core_probe.py:1-21; lib/core/engine/database/database_service_mobile.dart:17-57]

## Environment Availability

Observed Python 3.14.6, Node 25.8.2, npm 11.11.1, Dart CLI 3.9.0, an installed Flutter executable and website node_modules. No production/provider endpoint was contacted. Real owner source input is pending as detailed above.

## Validation Architecture

Use Python unittest, Flutter tests and local temp directories. The suggested new test paths below become executable as their task adds them. Run targeted checks per task, related suites per wave and phase-wide Flutter and applicable website checks at completion. Consume a real Python-written fixture in the Dart tests.

| Req | Edges | Proposed automated command |
| --- | --- | --- |
| CAT-05 | Vertical tracer, six stage crash/reuse points, changed dependency hashes, missing/corrupt checkpoint, wrong declared coverage and duplicate/quarantine reconciliation | `python3 -m unittest discover -s scripts -p 'test_catalogue_release*.py'` |
| CAT-05 | Disallowed/dry-run/mixed provenance, wrong pins, A→B→A, interrupted C, invalid manifest entries, mixed release dependencies | Same Python suite with real fake bucket dirs and shared version vectors |
| CAT-05 | Interrupted download, corrupt hash, incompatible schema/client, low disk, rollback, all process exits, same vs changed resume, offline first launch and metadata survival | `flutter test --no-pub test/features/catalog/data/artifacts`; Dart subprocess fixture kills writer at each persisted transition |
| CAT-06 | 41 distinct opened IDs, alias reopen, redirects and split/retirement, app route entry, refresh ordering, restart | `flutter test --no-pub test/features/catalog/data/owned_cache test/features/catalog/presentation` |
| CAT-06 | Fetch/calculation paused across eviction and same-ID reopen, failed/interrupted cleanup, disjoint caches, stale queries and size/window/candidate boundaries | `flutter test --no-pub test/features/catalog/data/owned_cache` with real Hive reopen and race fixtures |
| Both | Source parity, mirrored examples, offline/stale copy, website and changed visual evidence | `python3 scripts/catalogue_identity_check.py --check`, `node website/scripts/sync-source.mjs --check`, website TypeScript, lint, both builds, consistency/HTTP, and screenshot inspection where applicable |

New tests, hostile vectors, local bucket and subprocess harness are initial gaps. Do not assume fixture tests cover available-space accuracy on phones, real latency, provider terms or production publication.

## Security Domain

GSD ASVS L1 focuses on source/manifest, storage and ownership boundaries. Validate path/file/range/size metadata and dependency graphs before activation, use existing hash library, require allowlisted pinned source inputs, and preserve cached metadata isolation. Verify generation authority at every delayed commit, keep local user metadata out of published artifacts, and use only the fake bucket. No new accounts, credential flows or public services are needed. [Recommendation grounded in .agents/gsd-core/references/security-asvs-levels.md:1-13 and docs/runtime-contracts.md:420-434]

## Sources and Open Evidence

Primary repository refs are cited inline. Storage API checks used the official [Python filesystem reference](https://docs.python.org/3/library/os.html#os.replace), [Dart rename reference](https://api.dart.dev/dart-io/File/rename.html) and [Flutter path_provider reference](https://pub.dev/documentation/path_provider/2.1.6/path_provider/getApplicationSupportDirectory.html). The numerical caps, exact layouts and disk adapter mechanics are proposals. Do not claim power-loss durability, a real bright-star build, uncleared measured scale, real publication or phone qualification before those checks run.
