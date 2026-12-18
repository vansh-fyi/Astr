---
phase: 15-catalogue-artifacts-and-owned-caches
plan: "06"
subsystem: catalogue
tags: [catalogue, owned-cache, ownership-generation, eviction, hive, budgets, query-cache, provisional-limits]

requires:
  - phase: 15-catalogue-artifacts-and-owned-caches (plan 02)
    provides: CatalogueRecentsStore ledger, ownership tokens, the single writer and a token-guarded putPayload; D-11 deferred to this plan
  - phase: 15-catalogue-artifacts-and-owned-caches (plan 05)
    provides: installed release lifecycle and reader that owned payloads must stay independent of
provides:
  - CatalogueOwnedCache - retained fetched/orbit and calculation payloads in two disposable Hive boxes keyed by canonical ID and ownership generation, committed through the Recents writer with a ticket captured at work start
  - CatalogueRecentsStore.runOwned, evictions stream and two-box reconcile and delete
  - OwnershipGuard, captureOwnership and invalidateWhenEvicted - detail, events and visibility providers drop their memory copy on eviction and ignore an answer whose ticket was revoked
  - Provisional, unmeasured D-11 budgets in CatalogueLimits with typed quarantine outcomes
  - CatalogueQueryCache - bounded, TTL'd, generation-guarded transient search-response cache, stripped on eviction
affects: [15-07, phase-16-position-models, phase-18-search, phase-20-device-qualification]

plan_head_before: acf72f1e8df4efe485ee8fd03737bc2c043895ac
plan_head_after: 9ea05f45234b511c6f33e9c0edea0c630e1e362a

actuals:
  tokens: 22000
  tasks: 2
  commits: 4

tech-stack:
  added: []
  patterns:
    - "One JSON record per owner per payload box, so an owner's payloads are all present or all absent and deleting an owner is one key"
    - "Commit boundary: CatalogueRecentsStore.runOwned runs the write in the same single writer that revokes ownership, only while the ticket is current; calculation inputs are re-checked inside that turn"
    - "Revoke first, delete second, announce third: the ledger drops the token, then both boxes lose the generation, then evictions fires; a leftover is hidden by the token check and removed on the next open"
    - "Quarantine, not failure: an over-budget payload returns a typed outcome and a counter and never alters the caller's result"
    - "In-memory per-object providers invalidate themselves on eviction and capture an OwnershipGuard before their first await"

key-files:
  created:
    - lib/features/catalog/data/owned_cache/catalogue_owned_cache.dart
  modified:
    - lib/features/catalog/data/owned_cache/catalogue_recents_store.dart
    - lib/features/catalog/presentation/providers/catalogue_recents_provider.dart
    - lib/features/catalog/presentation/providers/object_detail_notifier.dart
    - lib/features/catalog/presentation/providers/rise_set_provider.dart
    - lib/features/catalog/presentation/providers/visibility_graph_notifier.dart
    - lib/features/catalog/presentation/widgets/celestial_trivia_card.dart
    - lib/features/catalog/domain/identity/catalogue_limits.dart
    - lib/hive/hive.dart
    - test/features/catalog/data/owned_cache/catalogue_recents_test.dart
    - test/features/catalog/domain/identity/catalogue_limits_test.dart
    - docs/runtime-contracts.md
    - docs/catalogue-spec.md
    - website/content/source/lib/features/catalog/presentation/providers/object_detail_notifier.dart
    - website/content/source/lib/features/catalog/presentation/providers/rise_set_provider.dart
    - website/content/source/lib/features/catalog/presentation/providers/visibility_graph_notifier.dart

key-decisions:
  - "Trivia is current-screen work: the static title-keyed Wikipedia cache became a per-card map, so no evicted object's text survives outside the catalogue's ownership. The cost is one more request when the sheet is opened again"
  - "The D-11 numbers live in Dart only and are checked against docs/catalogue-spec.md by catalogue_limits_test.dart. They are not in the shared identity vectors, because the vectors, the Python checker and its tests are outside this plan's files and have no use for them"
  - "Eviction drops the whole query response that lists the evicted object instead of editing its candidate list, so no response is ever served as complete with a silent hole"
  - "Fetched fragments are pruned least recently written first, calculations least recently used first (a read promotes through the same writer); an entry over a budget on its own is quarantined and nothing else is pruned for it"
  - "The detail notifier takes the guard as a constructor callback (default untracked) so existing tests that build it with a fake Ref keep working"
  - "The calculation box is opened last in openCatalogueOwnedBoxes and is optional in the store, so a box that cannot open never keeps the Recents ledger, payload or notes boxes closed"

requirements-completed: []

coverage:
  - id: D1
    description: "A fetched payload and a calculation, each paused across eviction, same-ID reopen and restart, write nothing for either token and nothing returns; the refetch under the new token is kept and restored"
    requirement: "CAT-06"
    verification:
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/data/owned_cache#a late write after eviction"
        status: pass
    human_judgment: false
  - id: D2
    description: "A commit queued before an eviction lands and goes with its owner; one queued after is refused; calculation inputs that changed before the commit turn, or whose check throws, are refused"
    requirement: "CAT-06"
    verification:
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/data/owned_cache#a late write after eviction"
        status: pass
    human_judgment: false
  - id: D3
    description: "A payload whose deletion never happened is hidden by the token check, never offered to the new owner and removed on the next open; neighbouring stores are byte for byte unchanged across eviction, reacquisition and restart"
    requirement: "CAT-06"
    verification:
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/data/owned_cache#a payload whose deletion never happened is hidden, then removed; eviction, reacquisition and restart leave every neighbouring store byte for byte"
        status: pass
    human_judgment: false
  - id: D4
    description: "The detail notifier is dropped on eviction, a late answer begun under the old token is not applied and the reopen fetches again; a non-recent object does current-screen work only; a second trivia card asks again"
    requirement: "CAT-06"
    verification:
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/data/owned_cache#memory copies follow ownership; catalogue trivia keeps nothing outside its card"
        status: pass
      - kind: integration
        ref: "flutter test --no-pub test/features/catalog/presentation/screens/object_detail_screen_test.dart"
        status: pass
    human_judgment: false
  - id: D5
    description: "Byte budgets at, below and above the cap (fetched 64 KiB, calculation 128 KiB), aggregate counting across fragments, overwrite counted once, four-entry LRU, 48-hour interval at and one minute over, exact-key matching on observer, solution, model, context and interval, quarantine leaving ledger, notes and other owners untouched, damaged record replaced"
    requirement: "CAT-06"
    verification:
      - kind: unit
        ref: "flutter test --no-pub test/features/catalog/data/owned_cache#per-owner byte budgets"
        status: pass
    human_judgment: false
  - id: D6
    description: "Query cache: 32 entries with LRU, 24 KiB and 50-candidate boundaries, five-minute TTL, incomplete/truncated/failed never cached, key parts, stale generation refused, eviction strips references without touching the notes"
    requirement: "CAT-06"
    verification:
      - kind: unit
        ref: "flutter test --no-pub test/features/catalog/data/owned_cache#transient query cache"
        status: pass
    human_judgment: false
  - id: D7
    description: "The Dart budgets equal the table in docs/catalogue-spec.md, which labels them unmeasured proposals; the identity checker still passes"
    requirement: "CAT-06"
    verification:
      - kind: unit
        ref: "flutter test --no-pub test/features/catalog/domain/identity#provisional owned-payload budgets"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_identity_check.py --check"
        status: pass
    human_judgment: false
  - id: D8
    description: "docs/runtime-contracts.md and docs/catalogue-spec.md describe the shipped ownership and budget behaviour and name what is not covered"
    verification: []
    human_judgment: true
    rationale: "Whether the prose is accurate and complete is a reading judgment; its claims were checked against the source by the author, not by a test (the numbers are tested)."
  - id: D9
    description: "The budget numbers are sensible on a real phone, and the on-disk size after Hive compaction stays near the logical bound"
    verification: []
    human_judgment: true
    rationale: "Owner-deferred device measurement (Phase 20); the numbers are provisional proposals, recorded as an unrun verification in WINDOWS.md."

duration: 34min
completed: 2026-12-18
status: complete
---

# Phase 15 Plan 06: Owned data, eviction and provisional budgets Summary

**Retained catalogue payloads now live only under the Recents ledger: a fetch or calculation that started under an old token writes nothing after the object is evicted or reopened, eviction revokes before it deletes and survives an interrupted deletion, memory copies drop with the object, and every owner and the query cache are bounded by provisional, unmeasured budgets that quarantine instead of growing.**

## Performance

- **Duration:** about 34 min (clock from the first edit to the last task commit)
- **Completed:** 2026-12-18
- **Tasks:** 2 (one tracer, one TDD)
- **Files:** 1 created, 14 modified (3 of them website source copies)

## Accomplishments

- **A ticket-guarded commit boundary.** `CatalogueRecentsStore.runOwned` runs a write inside the same single writer that revokes ownership, and only while the caller's ticket is still the object's token. `CatalogueOwnedCache` writes fetched/orbit and calculation payloads through it; a calculation also passes an `inputsCurrent` check that is asked inside that turn. A commit queued before an eviction lands and is deleted with its owner; one queued after, or one holding the token of an object that was evicted and reopened, writes nothing and is invisible to both tokens.
- **Eviction is revoke, delete, announce.** The ledger drops the token first, then the generation's record is deleted from both payload boxes, then `evictions` fires. A deletion that never happened is hidden by the token check and removed (with the allocator moved above its generation) when the store next opens, and both boxes are reconciled at open.
- **Memory copies follow the Recents slot.** `objectDetailNotifierProvider`, `objectEventsResultProvider` and `visibilityGraphResultProvider` invalidate themselves when their object is evicted and capture an `OwnershipGuard` before their first await, so an answer that began under a revoked token is dropped and a reopened object fetches again. An object that is not a recent has no ticket and does current-screen work only.
- **Budgets.** Per owner, fetched/orbit payloads are capped at 64 KiB and calculations at 128 KiB of encoded keys and payloads together, four calculation entries (LRU, a read promotes), and 48 elapsed hours per interval. An entry over a budget is quarantined (`tooLarge`, `intervalTooLong`, counted) and never changes the caller's result or anything already retained.
- **Transient query cache.** 32 responses, 24 KiB and 50 candidates each, five-minute TTL, generation-guarded puts, incomplete/truncated/failed answers never stored, references to an evicted object dropped.
- **Trivia.** The Wikipedia card's static cache became per-card, so it can no longer outlive the catalogue's ownership.

## Task Commits

1. **Task 1 (tracer): evict a real delayed write and reopen without payload resurrection** - `0ac8fd5` (feat); website source copies in a separate commit `47b2046` (chore)
2. **Task 2 (TDD) RED: failing tests for owned-payload byte, interval and query-cache budgets** - `379018d` (test)
3. **Task 2 (TDD) GREEN: bound owned payloads and the transient query cache** - `9ea05f4` (feat)

No REFACTOR commit: nothing needed cleaning after GREEN.

Tracer feedback gate: `workflow.human_verify_mode` is `end-of-phase` and the tracer's `<verify>` is automated-only, so it was re-run end to end after the commit (owned-cache suite, the detail-screen suite and `sync-source.mjs --check`, all passing) before Task 2 began.

## Task reporting: specification, implementation, mirrors, tests, evidence

| Category | Task 1 | Task 2 |
| --- | --- | --- |
| Specification / API | `docs/runtime-contracts.md` "Cache ownership" rows and the new "Retained payload ownership (Phase 15, plan 06)" section | `docs/catalogue-spec.md` "Owned payload and query-response budgets"; `docs/runtime-contracts.md` search-response row and item 6 of the ownership section |
| Implementation | `catalogue_owned_cache.dart`, `catalogue_recents_store.dart` (`runOwned`, `evictions`, two-box reconcile and delete), `catalogue_recents_provider.dart`, `object_detail_notifier.dart`, `rise_set_provider.dart`, `visibility_graph_notifier.dart`, `celestial_trivia_card.dart`, `lib/hive/hive.dart` | `catalogue_owned_cache.dart` (budgets, `CatalogueQueryCache`), `catalogue_limits.dart`, `catalogue_recents_provider.dart` (`catalogueQueryCacheProvider`) |
| Reference | `cached_air_quality_repository.dart` pattern (serial writer with the ownership check inside it) via plan 15-02's store | 15-RESEARCH.md D-11 numbers (64 KiB, 128 KiB, 48 h, four entries, 32 x 24 KiB, five minutes, 50 candidates) |
| Source mirrors | `website/content/source/lib/features/catalog/presentation/providers/{object_detail_notifier,rise_set_provider,visibility_graph_notifier}.dart` synced by `node website/scripts/sync-source.mjs`, verified byte for byte with `cmp` and then `--check` (118 copies match), committed alone as `47b2046` | None: no mirrored file changed |
| Tests | `catalogue_recents_test.dart` groups "a late write after eviction", "memory copies follow ownership", "catalogue trivia keeps nothing outside its card"; existing `object_detail_screen_test.dart` | `catalogue_recents_test.dart` groups "per-owner byte budgets" and "transient query cache"; `catalogue_limits_test.dart` group "provisional owned-payload budgets" |
| Handoff evidence | Commands and results under Verification | same |

Inapplicable categories: website documentation pages and screenshots (no website page or UI component changed; the only website files are source copies, checked byte for byte and by `check-docs`, and plan 15-07 owns `catalogue-paths.mdx`); `docs/session-handoff.md` (the dispatch excludes `.planning`-adjacent handoff wording, which the orchestrator owns at phase close); the shared identity vectors and Python checker (the D-11 numbers are Dart-only and spec-checked).

## TDD gate (Task 2)

- **RED:** `379018d`. 234 Dart tests in the two suites, 17 failing on their planned assertions: every enforcement case (`Expected: RetainOutcome.tooLarge / Actual: retained`, `intervalTooLong` expected and `retained` returned, a fifth calculation not evicting the first), every query-cache case (`stored` expected, the stub returned `notCacheable`; `stripObject` returned 0 where 2 were expected), the eviction-strips-references case and both spec-table cases (`Expected: contains 'unmeasured proposals'`). Semantic assessment: the target suites loaded and ran, and the failures are the intended missing behaviour, not syntax, import or fixture faults. The tests that passed in RED pin behaviour Task 1 already delivered (the documented constants, exact-key mismatch, a damaged record being replaced). The RED commit carries the budget constants and signature stubs (an enum, two data classes and a no-op `CatalogueQueryCache`) so the tests compile and fail by assertion. `gsd_run check tdd-red-evidence` has no adapter for the Flutter reporter, so the record is the captured failure output above, as in plans 15-01, 15-02 and 15-05.
- **GREEN:** `9ea05f4`. All 234 tests in the two suites pass.
- **REFACTOR:** none.
- One RED expectation was wrong and was corrected in the GREEN commit: the "prunes the least recently written" test added a fragment that needed two older fragments dropped, not one. The fragment size was changed so the rule it names (drop the oldest, no more) is the one asserted.

## Verification

| Command | Result |
| --- | --- |
| `flutter test --no-pub test/features/catalog/data/owned_cache` | 56 tests, all passed (28 from plan 15-02, 10 for ownership and memory copies, 18 for budgets and the query cache) |
| `flutter test --no-pub test/features/catalog/presentation/screens/object_detail_screen_test.dart` | 31 tests, all passed |
| `node website/scripts/sync-source.mjs --check` | ok, 118 source copies match |
| `flutter test --no-pub test/features/catalog/domain/identity` | all passed (234 with the owned-cache directory) |
| `python3 scripts/catalogue_identity_check.py --check` | ok, identity vectors |
| `flutter test --no-pub test/features/catalog test/app test/core/engine/database test/features/dashboard/.../celestial_detail_sheet_test.dart test/features/sky_map` | 641 tests, all passed |
| `node website/scripts/check-docs.mjs` | all checks ok |
| `flutter analyze --no-pub lib/features/catalog lib/hive` and the two test paths | 0 errors; two pre-existing warnings (`_ref` unused field in `object_detail_notifier.dart`, `openBox` inference at `hive.dart:22`); style infos only otherwise |
| Mutation check | with the eviction invalidation and the ownership guard removed from the detail notifier, the memory-copy test fails; restored |

Not run, with reasons: the website type check, lint, build and screenshot sequence (no website page or component changed, only source copies); any device or phone measurement of the budgets or of on-disk size after Hive compaction (Phase 20, owner-deferred); any call to the production Worker, R2 or D1 (forbidden for this phase); the full app suite outside the paths above.

## Decisions Made

See `key-decisions` above. Two worth restating: the trivia card is current-screen work rather than an owned payload, because it caches nothing a calculation or detail needs and an owned copy would be a second store for text Wikipedia serves cheaply; and the budgets are Dart-and-spec only, so there is no Python twin to drift.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Detail notifier broke tests built with a fake Ref**
- **Found during:** Task 1 (running the presentation suite before the first commit)
- **Issue:** the first version read the ownership guard through the notifier's `Ref`; `object_detail_notifier_test.dart` constructs the notifier with a fake `Ref` whose `read` throws, so 12 tests failed.
- **Fix:** the notifier takes the guard as an optional `ownership` callback (default untracked) and the provider supplies `() => captureOwnership(ref, objectId)`.
- **Files modified:** `object_detail_notifier.dart`, `catalogue_recents_provider.dart` (`OwnershipGuard.untracked`)
- **Commit:** `0ac8fd5` (never committed in the broken form)

**2. [Rule 3 - Blocking] RED commit carries stubs and the constants**
- **Found during:** Task 2 RED
- **Issue:** the tests reference the new constants, outcomes and `CatalogueQueryCache`, and a load failure is not valid RED.
- **Fix:** the constants, two enum values, three data classes and a no-op cache were committed with the tests; GREEN replaced the stubs.
- **Commit:** `379018d`, `9ea05f4`

**3. [Rule 1 - Bug] A RED test expected the wrong pruning**
- **Found during:** Task 2 GREEN
- **Issue:** the test added a 24 KiB + 1 byte fragment and expected only the oldest fragment to be dropped; the rule drops until it fits, which takes two.
- **Fix:** the new fragment is 8 KiB, so exactly the oldest goes.
- **Commit:** `9ea05f4`

**Total deviations:** 3 (2 bugs, 1 blocking). **Impact:** none on scope.

### Plan scope notes (not code deviations)

- **No production producer yet.** The plan asks to guard "every reusable retained write from detail, calculations and any catalogue trivia". Today nothing in production retains a fetched or calculated payload to disk (the repository serves bundled and installed data, which are independently owned; live adapters and per-family models are Phases 16 and 18), so the guarded write path is proven with real Hive and the real writer but is not fed by a screen. What exists in production and could be reusable is the in-memory per-object provider state and the trivia map; those are guarded (drop on eviction, ignore a revoked answer) and made current-screen work. Recorded in `.planning/WINDOWS.md`.
- **Neighbouring stores are stand-ins in the test.** "Installed, saved, pinned, discoverability, weather/air and Sky Map stores" are compared as an installed-release directory, five plain Hive boxes named for them, and the real identity-notes container, byte for byte and by content, not through the real repositories (which need typed adapters and their own fixtures). Recorded in WINDOWS.md.
- **Tests in one file.** Every new test went into `catalogue_recents_test.dart` (and the limits test), the files the plan lists, rather than new test files; it is now long.
- **Vectors and checker unchanged.** The research note says "align Dart, vectors and spec"; the vectors and `catalogue_identity_check.py` are not in this plan's files and require exactly ten limits, so the new numbers are checked against the spec text instead.
- **Requirements not marked.** Plan 15-07 still declares CAT-05 and CAT-06, so no requirement was marked complete (`requirements-completed: []`).
- The plan's `<output>` says to keep this SUMMARY unstaged and `AGENTS.md` says never to stage `.planning`; the dispatch requires the SUMMARY to be committed, so only the SUMMARY was staged. `STATE.md`, `ROADMAP.md`, `WINDOWS.md` and `state.json` carry unrelated uncommitted owner edits, so they were updated through the SDK in the working tree and not staged.

## Known Stubs

| File | Reason |
| --- | --- |
| `lib/features/catalog/data/owned_cache/catalogue_owned_cache.dart` (`CatalogueOwnedCache`, `CatalogueQueryCache`) | No production code writes retained payloads or reads the query cache yet; the producers arrive with Phase 16 models and Phase 18 search. Recorded in `.planning/WINDOWS.md`. |

Neither stops this plan's goal: owned data, eviction and provisional budgets, proven and documented, ready for those producers.

## Threat Flags

None. No network endpoint, auth path or trust-boundary schema was added; the new storage is one more local Hive box (`catalogueOwnedCalculations`), disposable and owned by the Recents ledger. T-15-11 and T-15-12 are mitigated by the tests listed under D1 to D7.

## Issues Encountered

None blocking. The Flutter reporter has no RED-evidence adapter, so the RED record is not machine-classified. One intermittent failure in the full-suite run noted in the dispatch was not hit and not chased.

## Next Phase Readiness

Plan 15-07 can document the shipped release, pack and ownership behaviour. Phase 16 and 18 producers should capture a ticket with `CatalogueOwnedCache.ticketFor` (or `captureOwnership`) before their first await and commit through `putFetched` / `putCalculation`; Phase 20 owes the device measurement of the budgets and of on-disk size after compaction.

## Self-Check: PASSED

The created file `lib/features/catalog/data/owned_cache/catalogue_owned_cache.dart` exists; commits `0ac8fd5`, `47b2046`, `379018d` and `9ea05f4` are ancestors of HEAD; `git rev-list --count acf72f1..HEAD` returned 4 at SUMMARY time.
