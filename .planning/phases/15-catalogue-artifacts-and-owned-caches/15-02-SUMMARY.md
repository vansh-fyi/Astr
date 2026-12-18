---
phase: 15-catalogue-artifacts-and-owned-caches
plan: "02"
subsystem: catalogue
tags: [catalogue, recents, hive, riverpod, ownership-generation, identity-notes, redirects]

requires:
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: ObjectId, the genesis legacy ID table, permanent redirects, the five-key IdentityRecord and CatalogueLimits
  - phase: 15-catalogue-artifacts-and-owned-caches (plan 01)
    provides: catalogRepositoryProvider serving installed objects ahead of the bundled seed
provides:
  - CatalogueRecentsStore - one Hive ledger record (order, per-object generation, visit sequence, monotonic allocator), the 40-distinct cap, ownership tokens and guarded payload writes
  - applyRedirects - merge to survivor with a revoked superseded token, split and retirement leave Recents without a slot
  - CatalogueIdentityNotes - five-key notes, 1,000 by count, least recently written unprotected evicted first, counted overflow
  - CatalogueVisitRecorder and providers - one visit per real detail-route entry, Popular derived from the bundled catalogue
  - ObjectDetailScreen records its own visit (route-entry intent, settled once when the object is identified)
affects: [15-04, 15-06, phase-18-search, phase-18-recents-tab]

plan_head_before: 11d82a1420567c7ae1b9eb32d0ad221c9e5ddfc0
plan_head_after: 794eecac56c6cdf3f1546bf7cc84d73542a44a6b

actuals:
  tokens: 21000
  tasks: 2
  commits: 4

tech-stack:
  added: []
  patterns:
    - "Single-record Hive ledger written before memory, listeners or cleanup change; open() reconciles payloads against it"
    - "Serial writer that checks an ownership token (id plus generation) inside the awaited action"
    - "Route-entry intent: order claimed synchronously when the route is entered, committed once when the object resolves"
    - "Optional owned boxes: a null store provider means the app opens every object and forgets what was opened"

key-files:
  created:
    - lib/features/catalog/data/owned_cache/catalogue_recents_store.dart
    - lib/features/catalog/presentation/providers/catalogue_recents_provider.dart
    - test/features/catalog/data/owned_cache/catalogue_recents_test.dart
  modified:
    - lib/features/catalog/presentation/screens/object_detail_screen.dart
    - lib/hive/hive.dart
    - lib/features/catalog/domain/identity/catalogue_limits.dart
    - docs/catalogue-spec.md
    - test/features/catalog/presentation/screens/object_detail_screen_test.dart
    - website/content/source/lib/features/catalog/presentation/screens/object_detail_screen.dart

key-decisions:
  - "A visit takes its order from a sequence claimed when the route is entered, not when the object resolves, so out-of-order resolutions keep the order the person opened them and a late visit never demotes a recent"
  - "The ledger stores a per-object visit sequence beside the order; the order is validated against it on open, so a hand-edited ledger is refused rather than trusted"
  - "A damaged or legacy ledger opens empty and the allocator starts above every generation found in the payload box, so an old writer's token can never match a new owner"
  - "Note container cap is by count and covers protected notes too; when every note is protected the write is refused and counted, never evicting a saved reference's note"
  - "Per-object byte caps, calculation windows and search-response caps are not set here: plan 15-06 owns D-11, so no Dart limit was added"
  - "ObjectDetailScreen became a ConsumerStatefulWidget so a route entry has a lifetime; its static helpers stay on the widget class so the website excerpts still resolve"

requirements-completed: ["CAT-06"]

coverage:
  - id: D1
    description: "A real GoRouter route using the production providers opens one resolved object, persists exactly one entry, restores it from the reopened Hive box with the same token, and Popular is read from the bundled catalogue with no storage"
    requirement: "CAT-06"
    verification:
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/presentation/screens/object_detail_screen_test.dart#route visits opening one resolved object records exactly one entry that a restart restores, and Popular stays offline"
        status: pass
    human_judgment: false
  - id: D2
    description: "A rebuild, Retry and a reload record nothing; a route dismissed before resolve records nothing; reopening in a new route is a new visit without a duplicate; slug and canonical ID routes are one entry; resolutions in the wrong order keep the opened order"
    requirement: "CAT-06"
    verification:
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/presentation/screens/object_detail_screen_test.dart#route visits"
        status: pass
    human_judgment: false
  - id: D3
    description: "41 to 40, reorder without duplicate or extra eviction, persisted restart, failed ledger writes, late payload writes after eviction, generation never reused, orphan payload reconcile and damaged-ledger recovery"
    requirement: "CAT-06"
    verification:
      - kind: unit
        ref: "flutter test --no-pub test/features/catalog/data/owned_cache#ordering, failed ledger writes, ownership, open and restore, the cap, one visit"
        status: pass
    human_judgment: false
  - id: D4
    description: "Merge to survivor revokes the superseded token; split and retirement leave Recents with no slot; a malformed chain and an empty table change nothing"
    requirement: "CAT-06"
    verification:
      - kind: unit
        ref: "flutter test --no-pub test/features/catalog/data/owned_cache#redirects"
        status: pass
    human_judgment: false
  - id: D5
    description: "Identity notes keep exactly five keys, evict the least recently written unprotected note first, protect saved references, count overflow, repair a damaged note alone and leave unrelated keys"
    requirement: "CAT-06"
    verification:
      - kind: unit
        ref: "flutter test --no-pub test/features/catalog/data/owned_cache#identity notes"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_identity_check.py --check"
        status: pass
    human_judgment: false
  - id: D6
    description: "docs/catalogue-spec.md describes the built store, ordering, ownership, redirect and note rules"
    verification: []
    human_judgment: true
    rationale: "Whether the prose is accurate and complete is a reading judgment; its claims were checked against the source by the author, not by a test."

duration: 22min
completed: 2026-12-18
status: complete
---

# Phase 15 Plan 02: Explicit detail visits and persistent ownership Summary

**One Hive ledger record now restores the newest 40 distinct opened objects with their ownership generations across restarts; the detail route records exactly one visit per real entry, in the order opened, and redirects, eviction and late writes cannot undo it.**

## Performance

- **Duration:** 22 min
- **Started:** 2026-12-18T16:46Z
- **Completed:** 2026-12-18T17:09Z
- **Tasks:** 2 (one tracer, one TDD)
- **Files:** 3 created, 6 modified (plus the website mirror)

## Accomplishments

- `CatalogueRecentsStore` keeps order, per-object generation, visit sequence and a monotonic allocator in one validated ledger value. A visit writes the ledger first and only then publishes to memory and listeners or removes evicted payloads, so a failed write leaves memory equal to disk.
- `ObjectDetailScreen` claims its place in the order when the route is entered and records once when the object is first identified. Retry, reload and rebuild never record; leaving before resolve records nothing; a new route for the same object is a new visit that promotes the existing entry.
- Ownership: reopening a recent keeps its token, eviction deletes that generation's payloads and advances the allocator, and `putPayload` refuses a revoked token inside the single writer. Opening reconciles payloads, and recovers from an absent, legacy or damaged ledger with the allocator above every stored generation.
- `applyRedirects` merges a recent into its survivor at the later visit and revokes the old token; split and retired identities leave Recents without a slot while notes stay. The provider applies it once per app session (a no-op until a redirect table ships).
- `CatalogueIdentityNotes` holds the five-key note, at most 1,000 by count; the visit writes a note so a recent keeps its name after eviction.
- Popular is `cataloguePopularProvider`, the bundled catalogue through the repository, independent of storage and visits.

## Task Commits

1. **Task 1 (tracer): record and restore one real route visit** - `7e15e49` (feat); source mirror in a separate website commit `eb5cc75` (chore)
2. **Task 2 (TDD) RED: failing tests for ownership order, redirects, orphan reconcile and notes** - `ddf335f` (test)
3. **Task 2 (TDD) GREEN: distinct ordering, redirect handling and durable ownership** - `794eeca` (feat)

No REFACTOR commit: nothing needed cleaning after GREEN.

Tracer feedback gate: `workflow.human_verify_mode` is `end-of-phase` and the tracer's verify is automated-only, so the verify was re-run end to end (28 store tests, 31 screen tests, source-copy check, all passing) and expansion continued.

## Task reporting: specification, implementation, mirrors, tests, evidence

| Category | Task 1 | Task 2 |
| --- | --- | --- |
| Specification / API | `docs/catalogue-spec.md` "Cache lifecycle - Popular and 40-object Recents"; `docs/runtime-contracts.md` "Cache ownership" | same, plus the new "Recents store and note container" section in `docs/catalogue-spec.md` |
| Implementation | `catalogue_recents_store.dart`, `catalogue_recents_provider.dart`, `lib/hive/hive.dart`, `object_detail_screen.dart` | `catalogue_recents_store.dart` (reconcile, `applyRedirects`, `CatalogueIdentityNotes`), `catalogue_recents_provider.dart`, `lib/hive/hive.dart`, `catalogue_limits.dart` (comment) |
| Reference | `cached_air_quality_repository.dart` (serial writer, ownership check inside it), `legacy_route_id.dart`, `legacy_id_table.dart`, `identity_redirects.dart` | `identity_record.dart`, `identity_redirects.dart` |
| Source mirrors | `website/content/source/lib/features/catalog/presentation/screens/object_detail_screen.dart` synced by `node website/scripts/sync-source.mjs` and verified byte for byte (`cmp`, then `--check`: 118 copies match), committed alone as `eb5cc75` | None: no website component, Flutter design-system file or mirrored screen changed |
| Tests | `catalogue_recents_test.dart` (restart, promote, cap), `object_detail_screen_test.dart` group "route visits" (6 real-route tests) | `catalogue_recents_test.dart` (28 tests total: ordering, failed writes, ownership, open and restore, redirects, notes) |
| Handoff evidence | Commands and results under Verification | same |

Inapplicable categories: website documentation pages and screenshots (no website page or UI component changed, only the source copy of a screen whose rendered output did not change); `docs/session-handoff.md` is not edited because the dispatch excludes `.planning` and handoff wording is owned by the orchestrator at phase close.

## TDD gate (Task 2)

- **RED:** `ddf335f`. 28 tests, 17 pass, 11 fail on their planned assertions: orphan payloads were kept and a generation could be reused (`Expected: empty / Actual: ['…@7', '…@3']`), `applyRedirects` reported `{}` where `{old: survivor}` was expected, and every `CatalogueIdentityNotes` case returned the stub's `failed` or `null`. Semantic assessment: the target tests loaded and executed, the failures are the intended missing behaviour, not syntax, import or fixture faults, and the 17 passing tests are pins of behaviour Task 1 already delivered (ordering, failed writes, token revocation, generation uniqueness). The RED commit also carries signature stubs (`applyRedirects` returning an empty report, `CatalogueIdentityNotes` returning `failed`) so the tests compile and fail by assertion instead of by compile error. `gsd_run check tdd-red-evidence` has no adapter for the Flutter reporter, so there is no machine classification; the evidence is the captured failure output above.
- **GREEN:** `794eeca`. All 28 owned-cache tests pass; the full catalogue, app, engine-database and dependent dashboard suites pass.
- **REFACTOR:** none.

## Verification

| Command | Result |
| --- | --- |
| `flutter test --no-pub test/features/catalog/data/owned_cache` | 28 tests, all passed |
| `flutter test --no-pub test/features/catalog/presentation/screens/object_detail_screen_test.dart` | 31 tests, all passed (25 existing, 6 new) |
| `node website/scripts/sync-source.mjs --check` | ok, 118 source copies match |
| `python3 scripts/catalogue_identity_check.py --check` | ok, identity vectors |
| `flutter test --no-pub test/features/catalog test/app test/core/engine/database` | 537 tests, all passed |
| dashboard and graph widget suites that build the screen or `initHive` (`celestial_detail_sheet_test`, `highlights_feed_test`, `visibility_graph_widget_test`, `bootstrap_test`) | 66 tests, all passed |
| `node website/scripts/check-docs.mjs` | all checks ok |
| `flutter analyze --no-pub` on the changed lib and test paths | no errors; only the pre-existing `unused_field` warning in `object_detail_notifier.dart` and `inference_failure` warning at `hive.dart:21` (`Hive.openBox('settings')`); infos only otherwise |

Not run, with reasons: the website type check, lint, build and screenshot sequence (no website page or component changed; only a source copy, checked byte for byte and by `check-docs`); any measurement on a named phone (owner-deferred); any call to the production Worker, R2 or D1 (forbidden for this phase).

## Decisions Made

See `key-decisions` above. Two worth restating: the order position is claimed when the route is entered (a synchronous sequence), which is what lets a late resolution keep its place; and a failed ledger write returns a typed outcome instead of throwing, leaving both memory and disk on the previous ledger.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] `ref` read inside `dispose`**
- **Found during:** Task 1 (first run of the route tests, before commit)
- **Issue:** the screen cancelled its visit intent with `ref.read` in `dispose`, which Riverpod forbids ("Cannot use ref after the widget was disposed").
- **Fix:** the recorder the route began with is kept on the state and used to cancel.
- **Files modified:** `lib/features/catalog/presentation/screens/object_detail_screen.dart`
- **Commit:** `7e15e49` (never committed in the broken form)

**2. [Rule 3 - Blocking] Widget tests deadlocked on Hive and file IO**
- **Found during:** Task 1
- **Issue:** the store's writer queue continues in the fake-async zone, so awaiting `store.flush()` or `Hive.close()` inside `tester.runAsync` never finished.
- **Fix:** the route tests poll with `runAsync` delays plus `pump` (`drive` and `settleIo` helpers) instead of awaiting inside `runAsync`.
- **Commit:** `7e15e49`

### Plan scope notes (not code deviations)

- **Payload byte cap not added.** Task 2's file list names `catalogue_limits.dart`, but D-11 per-object bytes, calculation intervals and search-response caps are owned by plan 15-06 (its must-haves and Task 2). Adding a number here would have pre-empted that plan. Only the note-container comment changed, recording the Phase 15 confirmation and overflow rule.
- **Provider and hive files in Task 2.** `catalogue_recents_provider.dart` and `lib/hive/hive.dart` are in the plan's `files_modified` but not Task 2's own list; Task 2 changed them to wire notes, the third box and `applyRedirects`.
- **Plan-vs-instruction conflict.** The plan's `<output>` says to keep the SUMMARY unstaged and `AGENTS.md` says never to stage `.planning`; the dispatch requires the SUMMARY to be committed. Only the SUMMARY was committed. `STATE.md`, `ROADMAP.md` and `WINDOWS.md` carry unrelated uncommitted owner edits, so they were updated in the working tree through the SDK and not staged.

**Total deviations:** 2 auto-fixed (1 bug, 1 blocking). **Impact:** none on scope; no committed code was wrong.

## Known Stubs

| File | Reason |
| --- | --- |
| `lib/features/catalog/presentation/providers/catalogue_recents_provider.dart` (`catalogueRedirectTableProvider`) | Empty redirect table until a published projection of the ID ledger exists; `applyRedirects` is tested but a no-op in production. Recorded in `.planning/WINDOWS.md`. |
| `lib/features/catalog/presentation/providers/catalogue_recents_provider.dart` (`catalogueProtectedIdsProvider`) | Protects no notes because no saved-object reference store exists yet; the eviction rule is tested with a supplied set. Recorded in `.planning/WINDOWS.md`. |

Neither stops this plan's goal: stored Popular and Recents data, with no Recents tab or search UI (Phase 18).

## Threat Flags

None. No network endpoint, auth path or schema at a trust boundary was added; the new storage is three local Hive boxes. T-15-03 and T-15-04 are mitigated by the route tests and the ordering, failed-write, ownership, redirect and note tests above.

## Issues Encountered

None blocking. The Flutter reporter has no RED-evidence adapter, so the RED record is not machine-classified.

## Next Phase Readiness

Ready for plan 15-04 and later plans that need the owned caches. Plan 15-06 must set the per-object byte cap, calculation interval and search-response bounds (D-11) and can use `putPayload` as the guarded write. Phase 18 can read `catalogueRecentIdsProvider`, `cataloguePopularProvider` and `CatalogueIdentityNotes.read` and must supply the redirect table and the saved-reference IDs.

## Self-Check: PASSED

The three created files exist; commits `7e15e49`, `eb5cc75`, `ddf335f` and `794eeca` are ancestors of HEAD; `check evaluation-scope --plan 15-02 --commits-only` resolved the plan's commits.
