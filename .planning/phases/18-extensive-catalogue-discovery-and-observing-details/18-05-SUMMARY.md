---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "05"
subsystem: catalogue-discovery-fixed-sky
tags: [flutter, sesame, gaia-dr3, vizier, esa-archive, fallback, provider-gate, fixtures, website-docs]

requires:
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: 18-04 provider gate (eight registered operations, per-operation clearance, abortable transport), search controller, absence cache, retry and bounds
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: 18-02 scoped search repository, exact-identity gate, declared exact remote groups
provides:
  - SesameDiscovery, a CatalogueRemoteSource for explicit Stars or Deep sky name resolution (sesame_name) and for exact M, NGC, IC, PGC and HIP designations (sesame_designation), each cleared separately and cleared by nothing in the app
  - parseSesameResponse, a reader of the documented plain-text answer that requires the Done line, checks positions, keeps two different objects as two records and never reads a resolver error as a miss
  - GaiaDr3Discovery, VizieR I/355/gaiadr3 first and ESA gaiadr3.gaia_source only after a configured recoverable failure, with a full-decimal identifier kept as text and a same-schema, same-identity rule for the backup to complete the query
  - fixedSkyDiscoverySources, the factory wired into catalogueSearchRepositoryProvider; CatalogueRemoteSourcePolicy (memberIds, yieldsToLocalExact) so an adapter can answer under two ids and a local exact answer has priority over the network
  - CatalogueSearchCandidate.provenance, so each row names the resolver or service that gave it
affects: [18-06, 18-07, 18-08, 18-09, 18-13]

actuals:
  tokens: 41700
  tasks: 2
  commits: 4

plan_head_before: d19ac99bcaff2e4ce1b748e0a762bf5b37bb519e
plan_head_after: dd0d0a699917a5193bba04191957ca15a1365704

tech-stack:
  added: []
  patterns:
    - "An adapter that holds a primary and a backup is one CatalogueRemoteSource keyed by the primary id; it answers under either id, and the repository matches a retry and clears placeholders by the adapter's own ids"
    - "A fallback completes a query only through the same checks against its own schema; an unusable backup answer is dropped and the primary's failure stands, so nothing becomes a miss"
    - "A resolver answer is trusted only with its terminating line, valid positions and a named resolver for each object; resolver error text and HTTP 200 service errors are separate from 'Nothing found'"
    - "A local exact answer makes a yielding remote unnecessary: it is not asked and its declared group is not needed for completeness"

key-files:
  created:
    - lib/features/catalog/data/repositories/fixed_sky_discovery.dart
    - test/features/catalog/data/repositories/fixed_sky_discovery_test.dart
    - website/content/source/lib/features/catalog/data/repositories/fixed_sky_discovery.dart
  modified:
    - lib/features/catalog/data/repositories/catalogue_search_repository.dart
    - lib/features/catalog/domain/identity/catalogue_search.dart
    - lib/features/catalog/presentation/providers/catalogue_search_provider.dart
    - docs/catalogue-spec.md
    - docs/orbit-provider-contracts.md
    - website/content/catalogue-paths.mdx
    - website/content/source/manifest.json
    - website/content/source/lib/features/catalog/data/repositories/catalogue_search_repository.dart
    - website/content/source/lib/features/catalog/domain/identity/catalogue_search.dart
    - website/content/source/lib/features/catalog/presentation/providers/catalogue_search_provider.dart

key-decisions:
  - "Sesame is a resolver, not a candidate search: a name answer is never a complete scope, a wildcard, a one-letter name or a cursor is unsupported and sends nothing, and an empty designation answer is a scoped miss only when a release with proof is declared; the app declares none"
  - "A Sesame row confirms the typed text only when one of its identifiers is that text; any other row is a labelled possible match (kind typo), and two different objects stay two rows with their resolver as provenance"
  - "The Gaia backup is asked only after timeout, rate limit or pause, 5xx or 408, interruption, a malformed answer or an error document; not after an uncleared primary, offline, a cancel or another 4xx; and only while at least 256 bytes of the 100 KB budget remain"
  - "A mismatched or unusable backup answer is dropped and the primary's own failure is returned, so the identity stays unresolved and no digit change is suggested"
  - "The release of a validated Gaia answer is named gaia-dr3-2022-06-13 and is pinned by the table in the query and the schema, identifier and photometry checks; the response itself carries no release marker, so the equivalence is a fixture-level claim"
  - "The production repository waits 25 seconds for a remote (was the default 8) so the gate's 10 second request, and a backup behind it, are not cut by the backstop"

patterns-established:
  - "A mutation check on every new guard: ignoring fallbackOn, the read budget, the identifier equality, the header, the declared release, the wildcard rule, local priority, the backup usability check, the adapter's own ids in the retry filter and in the placeholders, and the group exemption each fail a test"

requirements-completed: [CAT-03, CAT-04]

coverage:
  - id: D1
    description: "Sesame name resolution for an explicit Stars or Deep sky choice keeps ambiguity and resolver provenance, is never a complete scope, and reaches nothing for wildcard, prefix, one-letter or paged requests"
    requirement: CAT-03
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/fixed_sky_discovery_test.dart#Sesame name resolution"
        status: pass
      - kind: unit
        ref: "test/features/catalog/data/repositories/fixed_sky_discovery_test.dart#the Sesame answer"
        status: pass
    human_judgment: false
  - id: D2
    description: "An unbundled permitted PGC designation sends one bounded exact operation; an uncleared or unsupported source sends zero and shows its typed limit; an empty answer is a scoped miss only for a declared release; a local exact answer has priority over the network"
    requirement: CAT-03
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/fixed_sky_discovery_test.dart#Sesame fixed-catalogue designation"
        status: pass
    human_judgment: false
  - id: D3
    description: "Full decimal Gaia DR3 identifiers are kept as text and validated with status, schema, identifier, position and G magnitude; VizieR answers first and the ESA backup completes the query only for the same schema and identity after a configured recoverable failure within the cancellation and read budget"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/fixed_sky_discovery_test.dart#the Gaia answer"
        status: pass
      - kind: unit
        ref: "test/features/catalog/data/repositories/fixed_sky_discovery_test.dart#Gaia DR3 through VizieR with an ESA backup"
        status: pass
    human_judgment: false
  - id: D4
    description: "An incomplete or mismatched backup stays unresolved with no digit change; a backup answer under its own id leaves no stale pending source and a retry named for it reaches the adapter"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/fixed_sky_discovery_test.dart#Gaia DR3 in the repository"
        status: pass
    human_judgment: false
  - id: D5
    description: "The lookup paths page, the catalogue specification and the provider contract state what each adapter sends, what its answer means and what is not established"
    requirement: CAT-03
    verification:
      - kind: other
        ref: "node website/scripts/sync-source.mjs --check; website npm run check; npm run check -- --http prod"
        status: pass
    human_judgment: true
    rationale: "Accuracy and readability of the new prose and tables were not reviewed by a person and no screenshot was taken; the Sesame text format is from the service's documented form and has not been compared with a live capture"

duration: about 33 min
completed: 2026-12-25
status: complete
---

# Phase 18 Plan 05: Sesame and Gaia DR3 discovery with scoped fallback Summary

**Sesame name and exact-designation resolution and exact Gaia DR3 identifiers (VizieR first, a same-schema ESA backup after a recoverable failure) as gated, default-off remote sources: ambiguity and provenance kept, full 19-digit identifiers kept as text, and nothing an uncleared, mismatched or incomplete answer can turn into a miss.**

## Performance

- **Duration:** about 33 min (22:34 to 23:07 +0530; the exact start was not captured, estimated from the previous plan's last commit)
- **Completed:** 2026-12-25T17:37Z
- **Tasks:** 2
- **Files modified:** 13 (3 created, 10 modified), 2,803 lines added

## Accomplishments

- `SesameDiscovery` sends a name only after the person chose Stars or Deep sky, and an explicit M, NGC, IC, PGC or HIP designation through its own operation. The answer reader needs the `#====Done` line and a position for every object, reads resolver errors and HTTP 200 service errors as `unavailable`, reads a cut or unreadable answer as `invalidResponse`, and keeps two different objects as two rows with their resolver as provenance. A row confirms the typed text only if one of its identifiers is that text; otherwise it is a labelled possible match.
- Wildcards, one-letter names and cursors reach nothing and read `unsupported`. A name answer is never a complete scope. An empty designation answer completes a scope only when a release with proof is declared for that operation, and the app declares none.
- A local exact answer has priority over the network: the designation operation is not asked and its declared group (PGC, HIP) stops being required, while a name search the person chose to run online is never skipped.
- `GaiaDr3Discovery` asks VizieR for one exact identifier and asks the ESA archive only after a configured recoverable failure, while the search is live and at least 256 bytes of the 100 KB budget remain. The identifier stays text from the typed query to the row (a 19-digit id is tested). The backup completes the query only if its own header, identifier, position and G magnitude pass; anything else is dropped and the primary's failure stands.
- `fixedSkyDiscoverySources` is wired into the production repository behind the gate, which clears nothing: every fixed-sky group now reads `unavailable` with reason `denied` instead of `unsupported`, and no connection opens.

## Task Commits

1. **Task 1: Resolve named fixed-sky candidates via Sesame** - `59bf42c` app (feat), `699f3af` website (docs)
2. **Task 2: Resolve full Gaia DR3 IDs through VizieR and a compatible ESA backup** - `0e771c9` app (feat), `dd0d0a6` website (docs)

**Plan metadata:** committed after this file (docs: complete plan).

## Files Created/Modified

See the frontmatter. `fixed_sky_discovery.dart` holds both adapters, both readers and the factory; the repository gained `CatalogueRemoteSourcePolicy`, the local-priority rule and the adapter-id handling; the candidate gained `provenance`.

## Decisions Made

See `key-decisions`. The proposals added here are unmeasured: the resolver type-code table that picks star or deep sky, the 0.1 degree merge radius, the 256-byte backup floor, the 25 second remote timeout, and the recoverable conditions.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] The plan's "fixed-sky factory" and `fixed_sky_discovery.dart` did not exist**
- **Found during:** Task 1
- **Issue:** The plan says to connect the existing factory to the production dispatcher, but no factory or file existed (`fixed_sky_seed_inputs.dart` is unrelated seed data).
- **Fix:** Created `fixed_sky_discovery.dart` with `SesameDiscovery`, `GaiaDr3Discovery` and `fixedSkyDiscoverySources`, and wired the factory into `catalogueSearchRepositoryProvider`.
- **Committed in:** `59bf42c`, `0e771c9`

**2. [Rule 3 - Blocking] Repository support for an adapter that answers under two ids and for local priority**
- **Found during:** Task 1 and 2
- **Issue:** The repository keys an adapter by one id, asks every handling remote in parallel, and shows a pending placeholder for any registered group member that has not answered. A backup answering under its own id, a retry named for that id, and "local exact has priority" could not be expressed.
- **Fix:** An optional `CatalogueRemoteSourcePolicy` (`memberIds`, `yieldsToLocalExact`) so the existing fakes in `catalogue_search_provider_test.dart` are untouched; the retry filter and the placeholders use the adapter's ids; a yielding group is skipped when a local source already found the exact identity.
- **Files modified:** `catalogue_search_repository.dart`. **Committed in:** `59bf42c`

**3. [Rule 2 - Missing critical] Source provenance on a candidate**
- **Found during:** Task 1
- **Issue:** The plan requires the resolver to preserve source provenance, and a row had no field to carry it.
- **Fix:** Added an optional `CatalogueSearchCandidate.provenance` (null for local rows; equality and `copyWith` include it).
- **Files modified:** `catalogue_search.dart`. **Committed in:** `59bf42c`

**4. [Rule 1 - Bug] The repository's 8 second backstop would cut a 10 second request and its backup**
- **Found during:** Task 2
- **Issue:** The gate's request timeout is 10 seconds and a Gaia backup follows a failed primary, so the default 8 second repository timeout always won first and reported a timeout without ever reaching the backup.
- **Fix:** `kFixedSkyRemoteTimeout` (25 s) passed by the production repository provider.
- **Committed in:** `0e771c9`

**5. [Rule 3 - Blocking] Supporting files outside the plan's lists**
- `docs/catalogue-spec.md` and `docs/orbit-provider-contracts.md` (what each adapter sends and means), `website/content/source/manifest.json` plus four mirrors (so the page can quote the adapter), and the provider file for the factory wiring. HIP is included beside M, NGC, IC and PGC because the repository already declares it as a Sesame group.
- **Committed in:** `59bf42c`, `699f3af`, `0e771c9`, `dd0d0a6`

**6. [Process] Not applicable or not run**
- No visible component: no React and TypeScript port, no screenshot, no narrow-width, 200% text, Red Mode, keyboard or screen-reader check. The page change is prose and tables; the site checks ran (console clean in headless Chrome), and no person looked at it. Commits are on `main`, where the orchestrator ran this sequential executor. No new package was added.

---

**Total deviations:** 6 (2 blocking, 1 missing critical, 1 bug, 1 supporting-file note, 1 process note)
**Impact on plan:** None on behaviour requested; items 2 and 3 are interface additions the plan's wording needed.

## Issues Encountered

- A first retry test sent nothing because the gate's short wait after the first failure (5 seconds) was real time; the test now moves a fake clock.
- The first read-budget test left 1 byte of budget, which still allowed a backup; the rule now needs at least 256 bytes and the test leaves less.
- A first mutation run showed the explicit "search was cancelled" check before the backup is redundant with the gate, which already refuses an exchange whose cancellation fired. It is kept as defence in depth and is not separately detectable.

## Verification Results (actual)

| Command | Result |
| --- | --- |
| `flutter analyze lib/features/catalog/data/repositories/` | no issues |
| `flutter analyze lib/features/catalog` | 34 infos, the same count as before this plan, none in a file this plan added |
| `flutter test --no-pub test/features/catalog/data/repositories/fixed_sky_discovery_test.dart` | 52 passed (29 for Sesame, 23 for Gaia) |
| `flutter test --no-pub test/features/catalog` | 984 passed after the repository change, before the new file |
| Full `flutter test --no-pub` | 3422 passed, 12 skipped, 0 failed |
| Mutation checks (each restored) | ignore `fallbackOn`: 1 test fails; ignore the read budget: 1; ignore identifier equality: 2; ignore the header: 2; scope without a release: 2; local priority removed: 1; wildcards allowed: 2; use an unusable backup: 4; retry filter by id only: 1; placeholders ignore the adapter's ids: 1; group not exempt from completeness: 1. The explicit cancel check before the backup is redundant with the gate and not separately detectable |
| `node website/scripts/sync-source.mjs` and `--check` | 135 copies match, run for each task |
| `npx tsc --noEmit`, `npm run lint` | exit 0, run for each task |
| `npm run build`, `npm run build:turbo` | exit 0, run for each task |
| `npm run check`, `npm run check -- --http prod` | exit 0, run for each task (prod: pages 200, console and server log clean) |

## Known Stubs

None. JPL and SATCAT still report `unsupported` until 18-06 and 18-07; that is the previous plan's declared state, not a stub in this plan's goal.

## Threat Surface

T-18-05 (tampering through an out-of-release or ambiguous answer) is mitigated: the identifier is validated whole and compared as text, the header must be exactly the selected columns, the position and magnitude are range-checked, a Sesame object confirms the typed text only through its own identifiers, and a backup answer completes a query only through the same checks for the same identity. T-18-SC: no dependency was added.

No new network surface: every host these adapters use was already on the discovery allow-list from 18-04, and no operation is cleared.

## Open Evidence

- Fixture-only. Every answer is a synthetic fixture written from the documented formats, read through a fake transport and the real gate. No Sesame, VizieR, ESA Gaia, JPL or CelesTrak request was made, and no Worker, R2 or D1 call. The Sesame text lines (`#=S=`, `%I.0`, `%J`, `#!S!:` "Nothing found", `#====Done`) and the VizieR and ESA CSV headers are not confirmed by a live capture; a real answer that differs reads as `invalidResponse`, never as a miss.
- Gaia release equivalence between VizieR `I/355/gaiadr3` and ESA `gaiadr3.gaia_source` is pinned by the query and the schema, not by a marker in the response; the live comparison is the launch evidence that stays open.
- The 25 second remote timeout, the 256 byte backup floor, the recoverable conditions, the type-code table and the 0.1 degree merge radius are unmeasured proposals.
- The owner must still clear each operation by name (`sesame_name`, `sesame_designation`, `vizier_gaia_dr3`, `esa_gaia_dr3`) and decide a declared release for the designation operation before any of them can send. The privacy page's effective date is unchanged because nothing is switched on.
- Not done: any screen, screenshot or assistive-technology check (18-09), device timing, and a person's review of the new prose.

## Next Phase Readiness

18-06 and 18-07 can follow the same pattern: an adapter takes a registered operation from the registry, reads its body with a strict reader, and returns a `CatalogueSearchSourceResult`; `CatalogueRemoteSourcePolicy` is available if an adapter needs a second id or should yield to a local exact answer. 18-09 can show `provenance` on a row and read `denied` as the "not available" family state.

## Self-Check: PASSED

Created files exist (`fixed_sky_discovery.dart`, its test, its website mirror); commits `59bf42c`, `699f3af`, `0e771c9` and `dd0d0a6` are on `main`.

---
*Phase: 18-extensive-catalogue-discovery-and-observing-details*
*Completed: 2026-12-25*
