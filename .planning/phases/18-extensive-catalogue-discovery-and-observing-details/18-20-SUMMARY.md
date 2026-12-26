---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: 20
subsystem: catalogue-discovery
tags: [cancel-token, provider-gate, timeout, retry-guard, load-more-guard, review-fix]

requires:
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: provider gate queue and cancellation (18-04), name cadence and hold (18-19)
provides:
  - a per-call child CatalogueCancelToken in CatalogueSearchRepository._askRemote, cancelled on the repository's timeout and on error
  - generation-guarded finally blocks in CatalogueSearchController.retry and loadMore
affects: [18-21, discovery clearance]

actuals:
  tokens: 21000
  tasks: 3
  commits: 3

plan_head_before: 3d013d1d9bd92c0cf92749c7605ca34d991bfec8
plan_head_after: e9cfce2e2e5f926252896601ce614cc50d502e3f

tech-stack:
  added: []
  patterns:
    - "a child cancel token per remote call that follows the search's token, so one source's timeout never cancels its siblings"
    - "an in-progress flag cleared only by the generation that set it"

key-files:
  created: []
  modified:
    - lib/features/catalog/data/repositories/catalogue_search_repository.dart
    - lib/features/catalog/presentation/providers/catalogue_search_provider.dart
    - test/features/catalog/data/repositories/catalogue_search_repository_test.dart
    - test/features/catalog/data/repositories/sbdb_discovery_test.dart
    - test/features/catalog/presentation/providers/catalogue_search_provider_test.dart
    - docs/catalogue-spec.md
    - docs/orbit-provider-contracts.md
    - website/content/catalogue-paths.mdx

key-decisions:
  - "The child token is registered with the search's token (cancel.onCancel(own.cancel)); the repository's timeout and error handlers cancel the child only, never the shared token"
  - "catalogueSearchSnapshotProvider is removed (no reader in lib or test), so no search path remains that passes no cancel token"

requirements-completed: [CAT-03, CAT-04]

duration: ~17min
completed: 2026-12-26
status: complete
---

# Phase 18 Plan 20: Cancel a timed-out source, and guards follow their search Summary

**The repository now gives each remote call its own child cancel token and cancels it on its own timeout or error, so a source it gave up on is removed from the gate's queue or aborted on the wire and is never dispatched, counted or answered later; Retry and Load more guards are cleared only by the search that took them.**

## Performance

- **Duration:** about 17 min (start 2026-12-26T05:10:59Z)
- **Tasks:** 3
- **Files:** 8 authored, 2 regenerated website source mirrors

## Accomplishments

- WR-01. `_askRemote` creates `own = CatalogueCancelToken()`, registers it with the search's token and passes it to `source.search`. The timeout handler and the error handler both call `own.cancel()`. The adapters already build `CatalogueSearchCancellation.of(cancel)`, so the cancel reaches the registry: a queued request is removed (never sent), an active one is aborted. The search's shared token is never cancelled by one source's timeout.
- WR-03. The `finally` of `retry` removes the source from `_retrying`, and the `finally` of `loadMore` clears `_loadingMore`, only when the controller is still in the generation that set them.
- IN-01 (provider half). `catalogueSearchSnapshotProvider` and its comment are removed; `git grep catalogueSearchSnapshotProvider -- lib test` prints nothing.
- Docs (`catalogue-spec.md`, `orbit-provider-contracts.md`), `catalogue-paths.mdx` and the regenerated mirrors state the timeout cancel, the 25 second repository limit next to the gate's 10 second limit, and the guard rule. No live check is claimed.

## Task Commits

1. **Task 1 (tracer): cancel the exchange of a source the repository timed out** - `1376ffd5` (fix)
2. **Task 2: stop an old search from freeing the newer search's guards** - `779a9d96` (fix)
3. **Task 3: docs, mirrors and website** - `e9cfce2e` (docs)

## Red-then-green evidence

Task 1 (run against the unfixed `_askRemote`, 4 red):
- `catalogue_search_repository_test` "a timed-out source gets its token cancelled and its sibling keeps a live one" (expected cancelled true, actual false)
- `catalogue_search_repository_test` "a source that throws is read as an invalid response and its token is cancelled"
- `sbdb_discovery_test` "a name search queued behind another JPL request is removed when the repository times out, and is never dispatched" (transport asked once with `sstr=panstarrs` after the timeout was shown)
- `sbdb_discovery_test` "an exchange already on the wire is aborted by the timeout, and the service is free for the next search" (aborted counter 0, expected 1)

With the child-token hunk reverted again (the call given the shared token): the same 4 tests go red; the other new tests (a source that answers in time is not cancelled; cancelling the search's token cancels every call's token) pass either way, as expected, because they pin behaviour that must not change.

Task 2 (guards unfixed): "an old search finishing late never frees the newer search Load more guard (WR-03)" goes red (gate list has 3, expected 2: a third search started). With the two guarded statements reverted again, the same test goes red. See the deviation below for the Retry test.

## Test results

- Targeted files: analyze (no-fatal-infos) clean for the provider files; the repository file reports one pre-existing info (`one_member_abstracts`, line 75, not touched).
- Full `flutter test --no-pub`: 3966 passed, 30 skipped, 0 failed.
- Website chain, run serially: `sync-source.mjs` and `--check` ok (150 copies), `npx tsc --noEmit` 0, `npm run lint` 0, `npm run build` 0, `npm run build:turbo` 0, `npm run check` 0, `npm run check -- --http prod` 0 (a local `next start` on 127.0.0.1; no remote call).
- Nothing contacted a provider; the production registry still clears nothing.

## Deviations from Plan

### Plan assumption that does not hold

**1. [Rule 1 - Test cannot go red] The Retry half of WR-03 cannot be shown red through the controller's public surface**
- **Found during:** Task 2
- **Issue:** The plan expects the old Retry finish to let a second Retry start. In the app the guard `_retrying` is also backed by a visible-state gate: while a Retry is in flight the retried group reads `pending`, which `state.retryable` excludes, so `retry()` returns at its first check before `_retrying` is consulted. The Retry regression test (`an old search finishing late never frees the newer search Retry guard (WR-03)`) therefore passes both with and without the fix, and the guarded Load more test is the one that goes red.
- **Fix:** The `_retrying` guard is made generation-guarded as the plan and the review specify (defence in depth, same rule as `_loadingMore`). The Retry test is kept as a regression test and the ordinary same-generation test (`a Retry that finishes in its own generation still clears its guard`) is kept. The red claim is limited to Load more.
- **Files modified:** lib/features/catalog/presentation/providers/catalogue_search_provider.dart, test/features/catalog/presentation/providers/catalogue_search_provider_test.dart
- **Commit:** 779a9d96

### Order of the revert check

The plan says commit, then revert the hunk to confirm red. The revert-and-confirm was done before each commit (the fixed file was saved, the hunk reverted, tests run red, the fixed file restored byte for byte), so each commit holds only the fixed state. Same evidence, safer order.

**Total deviations:** 1 (a plan expectation that is not reachable) plus 1 ordering note. **Impact:** none on behaviour; WR-03's Retry guard is fixed but is not independently observable.

## Known Stubs

None.

## Threat Flags

None. T-18-25 and T-18-26 are mitigated as planned; no new endpoint or provider.

## Open evidence

- Fixture level only, as before: nothing here is a live capture. Clearance and live captures of the 8 discovery operations stay owner-gated, as do the other deferred items the plan names (IN-03, IN-04, device, TalkBack, VoiceOver checks).
- Planning files (this SUMMARY, STATE.md, ROADMAP.md) are left uncommitted for the orchestrator.

## Next

Ready for 18-21 (WR-04, WR-05, IN-01 pill and comment, IN-02).

## Self-Check: PASSED

Commits 1376ffd5, 779a9d96 and e9cfce2e are ancestors of HEAD; the modified files exist; `git grep catalogueSearchSnapshotProvider -- lib test` is empty.
