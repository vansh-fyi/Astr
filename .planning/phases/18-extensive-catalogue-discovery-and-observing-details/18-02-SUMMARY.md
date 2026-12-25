---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "02"
subsystem: catalogue-search
tags: [flutter, riverpod, catalogue-search, query-grammar, typed-results, installed-index, website-docs]

requires:
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: four-state exact lookup, QueryMode, CoverageScope, ObjectId, legacy ledger, shared path vectors
  - phase: 15-catalogue-artifacts-and-owned-caches
    provides: installed release reader, alias index, normaliser alias-1
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: 18-01 Objects search over Popular and the station (CatalogueSearch)
provides:
  - one production query grammar (catalogue_search.dart) run by the app and the Dart fixture runner, with a paired Python port, over shared vectors (route, namespace, keys, validated provider designation, namespace choices)
  - the typed scoped result contract: CatalogueSearchQuery, CatalogueSearchRoute, CatalogueSearchSourceResult, CatalogueSearchSnapshot, cursors bound to query, release, mode, namespace and normaliser
  - CatalogueSearchRepository over Popular, the unchanged installed-first exact lookup, one bounded prefix range of the installed alias index, and declared remote groups (no adapter registered)
  - CatalogueReleaseReader.findAliasPrefix and the CatalogueAliasIndex interface
  - catalogueSearchRepositoryProvider and catalogueSearchSnapshotProvider
affects: [18-03, 18-04, 18-05, 18-06, 18-07, 18-08, 18-09, 18-12, 18-13]

actuals:
  tokens: 51000
  tasks: 2
  commits: 4

plan_head_before: 882245aebca35aaf78634b262692aad89bc7be47
plan_head_after: c565392

tech-stack:
  added: []
  patterns:
    - "A typed query carries three separate things: the text as typed, the search and alias keys, and a validated provider designation; only a non-empty designation can reach a provider"
    - "Every source answers behind a small interface (local or remote) with its own scope; the snapshot merges by stable identity and decides completeness, exact identity and suggestions"
    - "A keystroke is a synchronous projection of rows already read; disk work runs for the same query generation only"

key-files:
  created:
    - lib/features/catalog/domain/identity/catalogue_search.dart
    - lib/features/catalog/data/repositories/catalogue_search_repository.dart
    - test/features/catalog/domain/identity/catalogue_search_test.dart
    - test/features/catalog/data/repositories/catalogue_search_repository_test.dart
    - website/content/source/lib/features/catalog/domain/identity/catalogue_search.dart
    - website/content/source/lib/features/catalog/data/repositories/catalogue_search_repository.dart
  modified:
    - scripts/astr_catalogue_paths.py
    - scripts/astr_catalogue_paths.dart
    - docs/data/catalogue-paths-vectors.json
    - docs/catalogue-spec.md
    - lib/features/catalog/data/artifacts/catalogue_release_reader.dart
    - lib/features/catalog/presentation/providers/catalogue_search_provider.dart
    - test/features/catalog/data/artifacts/catalogue_release_test.dart
    - website/content/catalogue-paths.mdx
    - website/content/source/manifest.json
    - website/content/source/docs/data/catalogue-paths-vectors.json
    - website/content/source/scripts/astr_catalogue_paths.py
    - website/content/source/scripts/astr_catalogue_paths.dart
    - website/content/source/lib/features/catalog/presentation/providers/catalogue_search_provider.dart

key-decisions:
  - "A bare number never picks a namespace and never reaches a provider; it lists only the namespaces it can belong to (25544 offers PGC, HIP, NORAD, SATCAT), using provisional catalogue extents that hide an impossible choice and never decide that an object exists"
  - "Gaia DR3 ids, NORAD numbers and all other large numbers stay decimal text end to end; the designation is validated (Gaia ten to nineteen digits within 63 bits, NORAD and SATCAT one to nine digits) and an out-of-range number sends nothing"
  - "A canonical Astr ID needs at least one letter (a pure-digit run is a bare number), and a legacy key routes only when the ledger binds it, so lowercase names are never misread as route entries"
  - "Only the parenthesised (433) Eros is a numbered asteroid; 433 Eros and 61 Cygni stay names, because a number before a word is also a Flamsteed or cluster name"
  - "Folding is ASCII only in the Python port as well, matching the alias-1 normaliser, so the two implementations cannot differ on a non-ASCII character"
  - "An exact identity is resolved by any source, confirmed_miss only when every required source (a remote group is satisfied by any one validated member) gave a complete, untruncated, non-typo answer for the same namespace and key with a named release, and unresolved otherwise; a complete local scope never overrides a required unresolved remote source"
  - "Digit-changed variants are probed only after the snapshot says confirmed_miss, at most 24, so a pending or failed answer costs no index reads and shows no suggestion"
  - "A declared remote with no registered adapter reports unsupported, which keeps its exact identity unresolved; until adapters exist no digit change is suggested for Gaia, NORAD, SATCAT, small-body, PGC or HIP queries"
  - "PopularLocalSource lives in the presentation provider file, beside CatalogueSearch, so the data-layer repository never imports presentation code"
  - "Local disk bytes do not count toward the 100 KB ceiling; it bounds network transfer across sources, and a source that would pass it is dropped whole and the answer reads as truncated"

patterns-established:
  - "The Dart fixture runner imports the production grammar instead of keeping a copy, so the shared vectors test the app's own code"
  - "A fake alias index that counts reads proves an edit did none"

requirements-completed: [CAT-03, CAT-04]

coverage:
  - id: D1
    description: "The query grammar routes canonical and legacy entries, comets with distinct fragments, 3I/ATLAS, provisional and numbered asteroids, full-precision Gaia DR3, NORAD and SATCAT, and M/NGC/IC/PGC/HIP identically in Python and in the production Dart; a bare number never becomes a provider query"
    requirement: CAT-03
    verification:
      - kind: unit
        ref: "test/features/catalog/domain/identity/catalogue_search_test.dart#the shared vectors, run by the production grammar"
        status: pass
      - kind: other
        ref: "python3 scripts/astr_catalogue_paths.py --check && dart run scripts/astr_catalogue_paths.dart"
        status: pass
    human_judgment: false
  - id: D2
    description: "The scoped result contract: merge by stable identity, exact then prefix then typo ranking, 50-row and 100 KB ceilings, completeness, exact-identity states, a digit change only after a confirmed scoped exact miss, cursors bound to query, release, mode, namespace and normaliser"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "test/features/catalog/domain/identity/catalogue_search_test.dart#scoped result contract"
        status: pass
      - kind: unit
        ref: "test/features/catalog/domain/identity/catalogue_search_test.dart#cursors"
        status: pass
    human_judgment: false
  - id: D3
    description: "The search repository answers an edit synchronously with no disk read, enriches for the same generation only, delegates exact identity to the existing lookup, drops superseded answers, never routes a bare number or a name to a provider, and keeps an unsupported, timed-out, offline, truncated or unreadable source from becoming a miss"
    requirement: CAT-03
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/catalogue_search_repository_test.dart"
        status: pass
    human_judgment: false
  - id: D4
    description: "The installed alias index reads one bounded prefix range, exact key first, at most 50 rows and one response of block bytes, and refuses a cursor from another release or scope"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "test/features/catalog/data/artifacts/catalogue_release_test.dart#bounded reads a prefix range reads only the blocks that can hold it, exact key first, and refuses a foreign cursor"
        status: pass
    human_judgment: false
  - id: D5
    description: "The lookup paths page and the catalogue specification state the grammar, the result contract and the repository's source rules, with source excerpts quoted from the real files"
    requirement: CAT-03
    verification:
      - kind: other
        ref: "node website/scripts/sync-source.mjs --check && website npm run check"
        status: pass
    human_judgment: true
    rationale: "Prose accuracy and the readability of the new page section were not reviewed by a person; there is no visible component, so no screenshot exists"

duration: 32 min
completed: 2026-12-25
status: complete
---

# Phase 18 Plan 02: Search grammar, scoped results and indexed local candidates Summary

**One query grammar shared by the app and the Python reference, a typed scoped result contract with an exact-identity gate for digit-changed suggestions, and a search repository that answers each edit from rows already read and then reads one bounded prefix range of the installed alias index.**

## Performance

- **Duration:** about 32 min (the start time was not captured; it is estimated from the previous plan's completion)
- **Completed:** 2026-12-25T15:57Z
- **Tasks:** 2
- **Files modified:** 19 outside the website mirrors, plus 6 mirror files

## Accomplishments

- `catalogue_search.dart` classifies a typed query once into the text as typed, the search and alias keys, and a validated provider designation. The Dart runner `scripts/astr_catalogue_paths.dart` now runs this production code instead of a copy, and the Python port passes the same 47 full-classification vectors, the route vectors and the normaliser vectors. `3I/ATLAS` and `3I ATLAS` route as small bodies, comet fragments `-A` and `-B` stay distinct, a 19-digit Gaia DR3 id keeps every digit as text, and a bare number lists only the namespaces it can belong to.
- The result contract merges sources by stable identity, ranks exact then prefix then typo, caps a search at 50 rows and 100 KB of network transfer, reports completeness and the exact-identity state separately, and shows a digit-changed suggestion only after every required source validated a complete, untruncated, scoped miss.
- `CatalogueSearchRepository` answers a keystroke synchronously, enriches for the same generation only, resumes pages through cursors bound to the whole scope, and drops a superseded answer. Exact identity stays with the unchanged installed-first lookup.
- `CatalogueReleaseReader.findAliasPrefix` reads a bounded range of the sorted alias index (exact key first), and a small `CatalogueAliasIndex` interface lets tests supply a fake that counts reads.

## Task Commits

1. **Task 1: Share the route grammar and scoped result contract** - `1d8e243` app (feat), `2a901ee` website (docs)
2. **Task 2: Merge installed and bundled candidates during every edit** - `1d912d5` app (feat), `c565392` website (docs)

**Plan metadata:** committed after this file (docs: complete plan).

## Verification Results (actual)

Task 1 gate, run on the Task 1 tree: `python3 scripts/astr_catalogue_paths.py --check` ok; `dart run scripts/astr_catalogue_paths.dart` ok; `flutter analyze` of `catalogue_search.dart` (No issues); `flutter test --no-pub test/features/catalog/domain/identity` (227 passed, including 29 new); `sync-source.mjs` and `--check`; `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check` and `npm run check -- --http prod` all exit 0 (prod: all pages 200, console and server log clean).

Task 2 gate, run on the final tree: `flutter analyze lib/features/catalog/` reports the same 34 infos as before this plan (all pre-existing, none in the new files; the two new test files carry 23 style infos (dynamic calls on decoded vector JSON, const hints) and no warning or error); `flutter test --no-pub` of `catalogue_search_repository_test.dart` (28 passed) and `catalogue_release_test.dart` (the new prefix test and the 105 existing, all passed); the Python and Dart vector checks again; the website chain again, all exit 0. Also run: `python3 scripts/catalogue_identity_check.py --check`, `catalogue_matrix_check.py --check`, `test_catalogue_core_probe.py` and `test_catalogue_id_ledger.py` (the two scripts that import `normalise`), all passing. The full `flutter test --no-pub` suite passed: 3271 passed, 12 skipped, 0 failed. A whole-repo `flutter analyze` was not run (it belongs to 18-13).

## Files Created/Modified

See the frontmatter. The sources are `lib/features/catalog/data/repositories/catalogue_search_repository.dart` and `lib/features/catalog/domain/identity/catalogue_search.dart`; the providers are in `catalogue_search_provider.dart`.

## Decisions Made

See `key-decisions`. Several numbers are labelled proposals and unmeasured: the catalogue extents that hide an impossible namespace choice, the 50-row and 100 KB ceilings, the 24 digit probes, the spelling thresholds (four letters or more, one change, two from eight letters), and the translation of a designation into JPL's syntax (never tried against JPL).

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] The Popular source lives in the provider file, not the repository file**
- **Found during:** Task 2
- **Issue:** `PopularLocalSource` wraps `CatalogueSearch`, which lives in the presentation provider file. Putting it in the data-layer repository file would make data import presentation code, an anti-pattern named in CLAUDE.md.
- **Fix:** Moved it to `catalogue_search_provider.dart` (a file the plan lists); the repository file defines only the source interfaces and the other sources.
- **Files modified:** the two files above. **Committed in:** `1d912d5`

**2. [Rule 3 - Blocking] Supporting changes outside the plan's file lists**
- `website/content/source/manifest.json` registers `catalogue_search.dart` and `catalogue_search_repository.dart` for the source excerpts, with their mirrors; `test/.../catalogue_search_test.dart` is the new domain test the Task 1 gate runs; `test/.../catalogue_release_test.dart` gained the prefix-range test. **Committed in:** `1d8e243`, `2a901ee`, `1d912d5`, `c565392`.

**3. [Rule 1 - Bug-class] The Python normaliser changed from Unicode to ASCII folding**
- **Issue:** The prototype folded with Python's Unicode `upper()` and `\s`, which the Dart port does not do, so the two could differ on a non-ASCII character.
- **Fix:** Both fold ASCII only, as `alias-1` does. All existing vectors are ASCII and still pass; one new vector keeps `ʻOumuamua` intact. The two scripts that import `normalise` (`catalogue_core_probe.py`, `catalogue_identity_check.py`) were re-run and pass.
- **Committed in:** `1d8e243`

**4. [Plan gap] Bare-number choices and the HIP namespace**
- The plan asks to "hide impossible ranges" without naming the ranges, and the spec routes no `HIP n` form. I added the provisional extents recorded in the spec and routed `HIP n` as a fixed-catalogue designation so a chosen HIP namespace has somewhere to go. These are proposals for the owner to adjust.

**5. [Process] Not applicable or not run**
- This plan adds logic and no visible component, so no React and TypeScript port, no screenshot, no narrow-width, 200% text, Red Mode, keyboard or screen-reader check applies; the page records that. The plan carries no human check. Commits are on `main`, where the orchestrator ran this sequential executor.

---

**Total deviations:** 5 (1 architecture-driven move, 1 supporting-file note, 1 normaliser alignment, 1 plan gap, 1 process note)
**Impact on plan:** None on behaviour. Item 3 changes only non-ASCII input to the Python prototype.

## Issues Encountered

- A fake index entry with a 12-character id and an extra entry with no identity made the installed source answer `invalidResponse`; the tests now build valid ids and identities. This is also the behaviour that guards a real malformed release.

## Known Stubs

None. Remote adapters are intentionally not registered (plans 18-04 to 18-07); a declared remote reports `unsupported`, which is the specified honest state and not a stub of this plan.

## Threat Surface

T-18-02 (false merge, scope confusion or a broad synchronous scan hides a true exact result): mitigated. Rows merge only by canonical identity and redirects, a cursor is refused outside its scope, an edit reads no disk, the index read is a bounded range, and no suggestion is ever auto-selected or opened. T-18-SC: no dependency added.

## Open Evidence

Fixture-only: every check used fake indexes, a fake lookup, scripted remote sources and the Python-built fixture release; no Sesame, VizieR, ESA Gaia, JPL, CelesTrak, Worker, R2 or D1 was contacted. Not done: any screen, screenshot or assistive-technology check (the screens come in 18-09), device timing, and live provider evidence. The JPL designation form, the catalogue extents and the spelling thresholds are untried proposals.

## Next Phase Readiness

Ready for 18-03 (field submit support) and 18-04 to 18-08, which register adapters and the prefix index behind `CatalogueRemoteSource` and the cursor and gate already in place. 18-09 wires the screen to `catalogueSearchSnapshotProvider`; the screen still uses the 18-01 search and shows no scope line or provider states yet.

## Self-Check: PASSED

Created files exist; commits `1d8e243`, `2a901ee`, `1d912d5`, `c565392` are on `main`.

---
*Phase: 18-extensive-catalogue-discovery-and-observing-details*
*Completed: 2026-12-25*
