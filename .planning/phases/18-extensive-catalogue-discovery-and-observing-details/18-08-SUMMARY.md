---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "08"
subsystem: catalogue-name-portions
tags: [flutter, python, prefix-shards, identifier-fences, fake-bucket, lru, rollback, openngc, rights-guard]

requires:
  - phase: 15-catalogue-artifacts-and-owned-caches
    provides: core release format, rights guard, fake bucket and pointer, staged install and recovery pattern, owned-cache separation
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: 18-02 grammar and snapshot merge, 18-04 search controller and transfer cap, 18-05 Sesame designation resolver (the PGC fallback that stays gated)
provides:
  - scripts/catalogue_prefix_build.py, a deterministic builder of release-keyed name shards, one-edit neighbour shards and fenced M/NGC/IC/PGC identifier files from one verified core release, with its own verify, reference reader, fake-bucket publish, rollback and width experiment
  - CataloguePrefixStore, a bounded reader and device store (validated pointer, manifest, directory, pages and fences; separate 8 MiB ceiling with LRU; staged activation; retained previous release; recovery)
  - CataloguePrefixLocalSource (source id catalogue_portions), the repository source that answers prefix rows, labelled one-edit candidates and the exact identifier route, and joins the exact_lookup group for Messier, NGC and IC
  - CatalogueTransferAware and exactAlternativeTo, two small seams in the repository so a source that spends the network on its own reads sees what the search already used and a published complete miss can settle a partial installed index
affects: [18-09, 18-13, phase-20-publication]

actuals:
  tokens: 64600
  tasks: 2
  commits: 3

plan_head_before: aad17fed6fda623b74b4e1bbc7f79c3cc366c159
plan_head_after: 6092e042df91bacbb4de73179f9a5c5c7edf59a0

tech-stack:
  added: []
  patterns:
    - "A chain of hashes from the pointer to every block: pointer names the manifest, manifest names the directory and identifier files, directory names every page, a fence names every block"
    - "A source that spends the network on its own reads implements CatalogueTransferAware and runs in a second wave, so it is told what the rest of the search already used"
    - "A local source may declare itself an alternative to another local source's exact answer (exactAlternativeTo); either complete scoped miss settles the group"
    - "Two readers of one format (Python reference reader and Dart store) checked against each other: the Dart tests ask the Python reader for the expected rows"

key-files:
  created:
    - scripts/catalogue_prefix_build.py
    - scripts/test_catalogue_prefix_build.py
    - lib/features/catalog/data/artifacts/catalogue_prefix_store.dart
    - test/features/catalog/data/artifacts/catalogue_prefix_store_test.dart
    - website/content/source/lib/features/catalog/data/artifacts/catalogue_prefix_store.dart
    - website/content/source/scripts/catalogue_prefix_build.py
  modified:
    - lib/features/catalog/data/repositories/catalogue_search_repository.dart
    - lib/features/catalog/presentation/providers/catalogue_search_provider.dart
    - docs/catalogue-search-feasibility.md
    - docs/catalogue-spec.md
    - docs/data/catalogue-source-matrix.json
    - website/content/catalogue-paths.mdx
    - website/content/source/docs/data/catalogue-source-matrix.json
    - website/content/source/manifest.json
    - website/content/source/lib/features/catalog/data/repositories/catalogue_search_repository.dart
    - website/content/source/lib/features/catalog/presentation/providers/catalogue_search_provider.dart

key-decisions:
  - "Name and one-edit portions are never complete: coverage.complete is false in every manifest and a name or typo answer carries no completeness, so a miss there proves nothing (D-10). Only the identifier route can answer a complete miss, and only for a namespace the manifest declares covered for a named upstream release"
  - "PGC holds exactly the cross-identifiers the cleared source lists and is declared alias_only: a hit is real, a miss is never a confirmed absence. A namespace the manifest does not list is unsupported and reads nothing. PGC2003 is never read"
  - "Typo shards store each name once per prefix its one-deletion neighbourhood reaches (at most three shards at width 2) and the reader recomputes the edit check; the first design (one row per deletion key) measured 1 MB for 240 objects and was dropped"
  - "A designation-only name (ngc 224) is left out of the name and typo shards when the identifier route carries its namespace, and the manifest counts it as excluded so source rows equal indexed plus excluded"
  - "The production store enrols no origin: it reads only what is on the device, a device with no release sends nothing and claims nothing, and refuses a fixture release unless a test allows it"
  - "A published covered complete miss joins the exact_lookup group for Messier, NGC and IC (either member proving it is enough), because a partial installed index can never prove an absence on its own"
  - "Width rule: the smallest shard width from 2 to 4 whose largest shard fits one 24 KiB page, otherwise 4 with pages found by first key; typo width capped at 2 because a character deleted among the first w moves a name to another shard and w + 1 shards would pass the 3-read limit"

patterns-established:
  - "Mutation checks on the new guards: 10 guards (byte budget, read budget, cached-page verification, manifest hash against pointer, fixture refusal, fallback to the retained release, staging ceiling, free-space check, exact-group peer, superseded-write guard) each fail a test when removed; the last survived at first because its test never reached the write, and was rewritten"

requirements-completed: [CAT-03, CAT-04]

coverage:
  - id: D1
    description: "Deterministic release-keyed portions (name shards, one-edit neighbour shards, fenced M/NGC/IC/PGC identifier files) are built from a verified core release and reconciled with the declared coverage; uncleared, AT-HYG, unknown, incompatible, oversized, dry-run and unreconciled inputs are refused; a fake-bucket publication moves the pointer last, keeps the previous release, rolls back and survives a kill at each seam"
    requirement: CAT-03
    verification:
      - kind: unit
        ref: "scripts/test_catalogue_prefix_build.py (46 cases: Build, Queries, Rights, Tamper, FakeBucket)"
        status: pass
      - kind: integration
        ref: "python3 -m unittest discover -s scripts -p test_catalogue_release.py; python3 scripts/catalogue_matrix_check.py --check"
        status: pass
    human_judgment: false
  - id: D2
    description: "Prefix and one-edit answers equal the reference reader and an independent edit-distance scan, within 3 reads and 100 KB, never complete, with deterministic cursors bound to release, normaliser, namespace and key; a search that cannot pay for a read ends truncated"
    requirement: CAT-03
    verification:
      - kind: unit
        ref: "test/features/catalog/data/artifacts/catalogue_prefix_store_test.dart#prefix and typo reads"
        status: pass
      - kind: unit
        ref: "scripts/test_catalogue_prefix_build.py#Queries"
        status: pass
    human_judgment: false
  - id: D3
    description: "A designation absent from Popular resolves from the published identifier route (one index read, then one block read, then none) with its canonical ID; a covered namespace gives a complete scoped miss that settles a partial installed index; PGC is alias-only, an unlisted namespace is unsupported, and a failed, damaged or truncated read is never a confirmed miss; the gate sends nothing"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "test/features/catalog/data/artifacts/catalogue_prefix_store_test.dart#the identifier route"
        status: pass
      - kind: integration
        ref: "test/features/catalog/data/artifacts/catalogue_prefix_store_test.dart#the repository"
        status: pass
    human_judgment: false
  - id: D4
    description: "The device store keeps pages under a separate ceiling with LRU eviction, stages and verifies a release before the pointer moves, keeps the last usable release after a failed or interrupted update (a kill at each of seven stages) or a damaged manifest, drops a damaged cached page, writes nothing for superseded work, and leaves the installed pack, saved metadata and Recents untouched"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "test/features/catalog/data/artifacts/catalogue_prefix_store_test.dart#an interrupted update"
        status: pass
      - kind: unit
        ref: "test/features/catalog/data/artifacts/catalogue_prefix_store_test.dart#storage"
        status: pass
      - kind: unit
        ref: "test/features/catalog/data/artifacts/catalogue_prefix_store_test.dart#the update"
        status: pass
    human_judgment: false
  - id: D5
    description: "The feasibility note, the specification (sections 5 and 10), the matrix evidence and the lookup paths page state what the portions are, what an answer means, the limits, the fixture rehearsal and the aggregate laptop figures on the real OpenNGC rows, and what is not established"
    requirement: CAT-03
    verification:
      - kind: other
        ref: "node website/scripts/sync-source.mjs --check; website npx tsc --noEmit, npm run lint, npm run build, npm run build:turbo, npm run check, npm run check -- --http prod"
        status: pass
    human_judgment: true
    rationale: "Accuracy and readability of the new prose and tables were not reviewed by a person and no screenshot was taken. The real-row figures come from a one-off conversion of the local OpenNGC reference copy (git-ignored) that is not committed, so a reader cannot rerun them from the repository alone"

duration: about 38 min
completed: 2026-12-25
status: complete
---

# Phase 18 Plan 08: Bounded immutable name portions with rollback Summary

**A deterministic builder of release-keyed name, one-edit and fenced M/NGC/IC/PGC identifier portions from a verified core release, and a device store that reads them a few pages at a time under its own 8 MiB LRU ceiling, activates a new release only after it verifies, keeps the previous one, and never claims an absence from a name or a PGC miss. Fixture and fake bucket only; nothing was published and no production origin is enrolled.**

## Performance

- **Duration:** about 38 min (start recorded from the first command, 18:34Z; the plan's start-time step was not run)
- **Completed:** 2026-12-25T19:12Z
- **Tasks:** 2
- **Files modified:** 16 in the three task commits (6 created, 10 modified, 6 of them website source mirrors or the page); 7,917 lines added, 30 removed, about 64,600 tokens of non-mirror diff by chars/4

## Accomplishments

- `scripts/catalogue_prefix_build.py` builds a prefix release: `name/` and `typo/` shards (24 KiB pages, the smallest width of 2 to 4 that fits a shard in one page), fenced `identifiers/<ns>` files for Messier, NGC, IC and the PGC cross-identifiers the source lists, a `directory.json` of every page with length and SHA-256, and a manifest with versions, bounds, per-namespace coverage, declared query modes, exclusions that reconcile with the source rows, source stamps and obligations. It reads the source matrix itself, needs an acknowledged reconciliation for a source-built release, refuses AT-HYG (candidate, not adopted), unknown or uncleared sources, dry-run output, an incompatible core, oversized inputs and releases, and a complete scope the source may not declare. It has its own verify, reference reader, fake-bucket publish (staged, verified, placed, pointer last, previous kept), rollback and width experiment.
- `CataloguePrefixStore` reads a release on demand. Every file is checked against the hash that names it (pointer, manifest, directory, page, fence, block). A search spends at most 3 reads and 100 KB less what the rest of the search used, 50 rows and 12 pages, a page already on the device costs no read, and running out ends the answer truncated with a cursor. Fetched pages are kept under a separate 8 MiB ceiling (staged work and the retained release counted) and evicted least-recently-used; a damaged cached page is dropped and read again; superseded work writes nothing; a low disk keeps nothing and still answers. A new release is staged and verified before the pointer moves; a kill at any of seven stages, or a manifest that stops verifying, leaves the previous release serving and recovery settles the folder. The installed pack, saved metadata and Recents are never touched.
- `CataloguePrefixLocalSource` answers a typed name with prefix rows, and with labelled one-edit candidates only when no name starts with the text; an explicit M, NGC, IC or PGC designation is looked up on the identifier route and keeps its canonical immutable ID. A covered namespace answers a complete scoped miss that joins the `exact_lookup` group, so it can settle a partial installed index; PGC is alias-only; an unlisted namespace is unsupported; a failed, damaged or truncated read is a visible state and never a miss. With no origin enrolled (production) nothing is read and nothing is claimed.
- Rehearsal evidence (fixture, fake bucket, laptop): prefix 1 read 2,206 B; typo 3 reads 6,618 B; `NGC1005` 2 reads 5,457 B; `NGC7000` complete miss; `PGC50000` hit and `PGC99999` miss that proves nothing; `HIP1` unsupported with 0 reads. On the real OpenNGC v20260501 rows (local reference copy, aggregate only, never published): 54,692 name aliases, 12,819 designation-only names left out, 18.4 MB in 1,119 pages (name width 4, typo width 2), 172 KB directory, 4 KB manifest; `andromeda galxy` finds `andromeda galaxy` in 3 reads and 1.1 KB, `NGC224` costs 2 reads and 27.6 KB, and a name beginning `2m`, `sdss` or `mcg ` truncates a typo search.

## Task Commits

1. **Task 1: Build permitted immutable portions and exercise fake publication** - `b3fb9191` app (feat)
2. **Task 2: Read and evict independent validated portions without losing the last usable version** - `940a144c` app (feat), `6092e042` website (docs)

**Plan metadata:** committed after this file (docs: complete plan).

## Files Created/Modified

See the frontmatter. The builder and its 46 tests, the store and its 44 tests, the repository seams, the production provider wiring, the feasibility note, the spec (sections 5 and 10), the matrix evidence text, the lookup paths page and the refreshed source mirrors.

## Decisions Made

See `key-decisions`. The numbers added here are provisional implementation limits and unmeasured: 3 reads, 100 KB, 50 rows, 12 pages, 24 KiB pages, 8 KiB identifier blocks, the 8 MiB ceiling, the 4 MiB free-space margin, the 4 to 40 character typo bounds and the 32-answer memory.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] The repository needed two seams the plan did not name**
- **Found during:** Task 2
- **Issue:** The plan says portions share the read and transfer budget with the current search snapshot and that a valid covered empty must stand for a miss, but local sources all ran together and a partial installed index could never confirm one.
- **Fix:** `CatalogueTransferAware` (a source that spends the network on its own reads runs in a second wave and is told what the rest already used) and `CatalogueLocalSource.exactAlternativeTo` (a source joins another's exact group). Both are no-ops for every existing source.
- **Files modified:** `catalogue_search_repository.dart`
- **Verification:** the repository group of `catalogue_prefix_store_test.dart`; the full catalogue suite
- **Committed in:** `940a144c`

**2. [Rule 3 - Blocking] Supporting files outside the plan's lists**
- `lib/features/catalog/presentation/providers/catalogue_search_provider.dart` (the production composition: a store with no origin and the source), `docs/catalogue-spec.md` (sections 5 and 10 said the portions were not built), `website/content/source/manifest.json` plus four mirrors, the scripts mirror and the store mirror so the page can quote them.
- **Committed in:** `940a144c`, `6092e042`

**3. [Rule 1 - Bug] The first typo layout was far too large**
- **Found during:** Task 1, on the first fixture build
- **Issue:** One row per deletion key measured 1.0 MB for 240 synthetic objects and would have been well over the release cap at the real alias count.
- **Fix:** Each name is stored once per prefix its one-deletion neighbourhood reaches and the reader recomputes the edit check; real rows then build to 18.4 MB. The per-key posting cap that layout needed was removed.
- **Files modified:** `catalogue_prefix_build.py`, `catalogue_prefix_store.dart`
- **Committed in:** `b3fb9191`

**4. [Rule 1 - Bug] A test that could never fail**
- **Found during:** Task 2, by the mutation check (removing the superseded-write guard changed no result)
- **Issue:** The test passed a search that was never current, so the reader stopped before any page was fetched.
- **Fix:** the search is current while the page is fetched and superseded before it would be written; with both guards removed the test now fails.
- **Committed in:** `940a144c`

**5. [Process] Plan-text points that were read, not changed**
- "Compressed aggregate": bytes are counted as delivered (encoding `identity`); no HTTP compression is assumed or measured, and the experiment reports gzip sizes only for information.
- The matrix change is evidence text on three `deep-sky-core` cells (exact, prefix, typo); no coverage status or rights field moved, and the rendered docs did not change.
- A name typed in the field is not sent to a provider by this source; it never reaches Sesame, VizieR, ESA, JPL or CelesTrak.

**6. [Process] Not applicable or not run**
- No visible component: no React and TypeScript port, no screenshot, no narrow-width, 200% text, Red Mode, keyboard or screen-reader check. No person looked at the new page prose; the site checks ran (console clean in headless Chrome).
- `flutter analyze lib/features/catalog/data/artifacts` exits 1 as written in the plan's `<verify>`: it reports 15 infos, all in files this plan did not touch (`catalogue_installer.dart`, `catalogue_manifest.dart`, `catalogue_release_reader.dart`, `catalogue_disk_space.dart`; for example `curly_braces_in_flow_control_structures` at `catalogue_manifest.dart:337`). With `--no-fatal-infos` it exits 0 and none of the 15 is in `catalogue_prefix_store.dart`. The new `one_member_abstracts` info on `CatalogueTransferAware` is the only one added (`flutter analyze lib/features/catalog` 34 infos before, 35 after).
- Commits are on `main`, where the orchestrator ran this sequential executor. No package was added. `docs/next-steps.md` and `.planning/phases/19-*` were not touched.

---

**Total deviations:** 4 auto-fixed (2 blocking, 2 bugs) and 2 recorded notes
**Impact on plan:** No change to what was asked; items 1 and 2 are the seams and wiring the plan's integration sentence needs.

## Issues Encountered

- A `dart format` run at the default 80 columns reflowed the new store file and raised 30 control-flow infos; it was reformatted at 140 columns (the width the existing files use) and the two remaining infos were fixed by hand.
- Two test expectations used matchers inside Dart records, which compare by equality; they were split into separate `expect` calls.
- A first fake of Sesame in the repository tests counted a request that production gating would never send; the repository tests now use the real Sesame, VizieR, ESA, JPL and CelesTrak adapters behind the real registry with no operation cleared, and assert that the transport stayed empty.

## Verification Results (actual)

| Command | Result |
| --- | --- |
| `python3 -m unittest discover -s scripts -p test_catalogue_prefix_build.py` | 46 passed |
| `python3 -m unittest discover -s scripts -p test_catalogue_release.py` | 140 passed, 1 skipped |
| `python3 scripts/catalogue_matrix_check.py --check` (and `--check-mdx`) | ok |
| `python3 -m unittest discover -s scripts -p test_catalogue_matrix_check.py` and `test_zone_docs_consistency.py` | 14 and 25 passed |
| `flutter analyze lib/features/catalog/data/artifacts` | exit 1: 15 infos, none in this plan's files (see deviation 6); `--no-fatal-infos` exit 0 |
| `flutter test --no-pub` catalogue_prefix_store_test, catalogue_release_test, catalogue_recents_test | 182 passed |
| `flutter test --no-pub test/features/catalog` | 1,217 passed |
| Full `flutter test --no-pub` | 3,603 passed, 12 skipped, 0 failed |
| Mutation checks (each restored) | 10 guards, each fails at least one test when removed |
| `node website/scripts/sync-source.mjs` and `--check` | 142 copies match |
| `npx tsc --noEmit`, `npm run lint` | exit 0 |
| `npm run build`, `npm run build:turbo` | exit 0 |
| `npm run check`, `npm run check -- --http prod` | exit 0 (prod: pages 200, console and server log clean) |

## Known Stubs

None. No screen calls `CataloguePrefixLocalSource.warm()` or shows the name-index scope (plan 18-09), and in production no origin is enrolled and no release exists, so the source answers `noMatch` with no claim. Both are declared in the plan's scope and the owner's gates, not stubs in this plan's goal.

## Threat Surface

T-18-08 (denial of service through malformed or uncleared artifacts) is mitigated in the build and in the read: pinned rights read from the matrix, schema, path, size and integrity validated at every step of the hash chain, and a scoped, transacted LRU that is independent of the installed pack and of Recents. T-18-SC: no dependency was added.

New local surface: the store writes under a `catalogue_portions` folder of the application support directory (pointer, two releases, fetched pages, a usage record, all temporary files removed by recovery). No new network surface: no origin is enrolled and the store opens no connection by itself.

## Open Evidence

- Fixture and fake bucket only. No Sesame, VizieR, ESA, JPL, CelesTrak or Cloudflare request was made and no Worker, R2 or D1 call; no real bucket was written.
- **Not established:** reads, bytes or latency on a named device; real bucket behaviour and cost of 18 MB of release traffic; an HTTP compression ratio; recall on names people actually type; a typo search for names in a crowded shard (they truncate by design); a PGC route beyond the cross-identifiers OpenNGC lists; any real AT-HYG or Hipparcos portion (AT-HYG remains candidate, not adopted).
- The real-row figures come from converting the local, git-ignored OpenNGC reference copy through the pipeline adapter into a throwaway core release; that conversion script was a scratch file and is not committed.
- Enrolling a production origin needs the owner's cost check and rights clearance first; nothing in this plan does it.
- Not done: any screen, screenshot or assistive-technology check (18-09) and a person's review of the new prose.

## Next Phase Readiness

18-09 can call `CataloguePrefixLocalSource.warm()` when Objects opens, add `name index` to the scope line when a usable `catalogue_portions` answer carries a release, show labelled spelling candidates from `CatalogueMatchKind.typo` rows below the results, and read `unsupported`, `noMatch` without a release, `invalidResponse` and truncated answers as states, never as a miss. Phase 20 owns real publication, the cost and rights gates, and the named-device measurements that would lock any of these limits.

## Self-Check: PASSED

Created files exist (`scripts/catalogue_prefix_build.py`, `scripts/test_catalogue_prefix_build.py`, `lib/features/catalog/data/artifacts/catalogue_prefix_store.dart`, `test/features/catalog/data/artifacts/catalogue_prefix_store_test.dart` and the two website mirrors); commits `b3fb9191`, `940a144c` and `6092e042` are on `main`.

---
*Phase: 18-extensive-catalogue-discovery-and-observing-details*
*Completed: 2026-12-25*
