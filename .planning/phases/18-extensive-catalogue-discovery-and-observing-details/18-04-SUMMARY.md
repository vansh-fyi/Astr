---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "04"
subsystem: catalogue-discovery-gate
tags: [flutter, riverpod, provider-gate, abortable-transport, debounce, absence-cache, retry, website-docs]

requires:
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: 18-02 scoped search repository, cursors, exact-identity gate, CatalogueCancelToken
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: 18-14 search group statuses and scope line (the states the screen will show)
provides:
  - CatalogueSearchProviderRegistry with eight registered discovery operations (fixed host, port 443, path, allowed query parameters), per-operation owner clearance that defaults off, one request open per service, and gated exchange methods
  - CatalogueSearchCancellation: a queued exchange cancelled is never sent; an active one is aborted and only its own connection closes; a status that was seen still counts for the service stop and wait
  - IDiscoveryProviderTransport and DiscoveryCancelled beside the orbit transport, implemented by the native and the web (unsupported) transports
  - CatalogueSearchController (StateNotifier) with 600 ms debounce, submit, explicit namespace and family choice, supersession, retry of one recoverable group, load more, and the catalogueSearchControllerProvider
  - CatalogueAbsenceCache (15 min, keyed by release, mode, namespace, normaliser), catalogueSourceRetryable, catalogueAccumulateSourcePage, and staged repository search (remote, resumeFrom, only)
  - Privacy page section on what catalogue lookups send, with synthetic refusal and cancellation cases; spec, orbit-contract and lookup-paths documentation
affects: [18-05, 18-06, 18-07, 18-08, 18-09, 18-13]

actuals:
  tokens: 42000
  tasks: 2
  commits: 4

plan_head_before: 7d28749944d08be7eba673c0f0c1350da3e63310
plan_head_after: 919985e663fd0071cbd193f3f397a702d529ac3f

tech-stack:
  added: []
  patterns:
    - "An adapter names a registered operation and passes parameters; it never builds an address. The registry checks clearance first, then the table, then the platform and the service state, and only then opens a connection"
    - "Staged search: a keystroke runs the local stage (remote false); the delayed stage resumes from that snapshot so local sources are not read twice"
    - "Every state write and cache write of the controller is tied to a generation; a replaced, cleared or disposed search cancels its token and its late result is dropped"
    - "A page is joined to what its source already showed (never to a projection), inside the 50-row and 100 KB bounds of the whole search"

key-files:
  created:
    - lib/features/catalog/data/repositories/catalogue_search_provider_registry.dart
    - test/features/catalog/presentation/providers/catalogue_search_provider_test.dart
    - website/content/source/lib/features/catalog/data/repositories/catalogue_search_provider_registry.dart
  modified:
    - lib/features/catalog/data/repositories/orbit_provider_transport.dart
    - lib/features/catalog/data/repositories/catalogue_search_repository.dart
    - lib/features/catalog/presentation/providers/catalogue_search_provider.dart
    - test/features/catalog/data/repositories/orbit_provider_client_test.dart
    - docs/catalogue-spec.md
    - docs/orbit-provider-contracts.md
    - website/content/privacy.mdx
    - website/content/catalogue-paths.mdx
    - website/content/source/manifest.json
    - website/content/source/lib/features/catalog/data/repositories/catalogue_search_repository.dart
    - website/content/source/lib/features/catalog/presentation/providers/catalogue_search_provider.dart

key-decisions:
  - "Discovery has its own transport interface (IDiscoveryProviderTransport) with an abort trigger and an onStatus callback, instead of changing IOrbitProviderTransport or adding a value to OrbitTransportFault: the orbit clients and every existing fake stay untouched"
  - "Each exchange gets its own HTTP client and an AbortableRequest, so an abort can only close its own connection; an orbit request in flight on the same transport is unaffected (tested)"
  - "Clearance is per operation name and is not derived from the orbit providers' approval; the app composition clears none and sets no contact string, so every operation is visibly unavailable (unavailable, reason denied) and opens no connection"
  - "A service stop or wait is recorded the moment a status is seen, before the body, so a cancel cannot hide it; CelesTrak operations stop on any non-200 for the rest of the run, other services wait 1, 2, 4 minutes to an hour (5, 10, 20 seconds up to 15 minutes with no status)"
  - "A paused or backing-off service is reported as rateLimited, because FailureReason has no pause value; this keeps Retry off for it, and 18-09 may word it as paused from the reason"
  - "The delayed work is eligible only for a query that allowsProviderRequest (an explicit valid designation, or a name with a chosen family); choosing a namespace or family is an explicit action and starts at once, without the 600 ms pause"
  - "An absence is remembered only for a validated complete miss in which every source of the search was usable; a failed optional source also blocks it (conservative)"
  - "A page that would pass 50 rows or 100 KB is not added: earlier rows stay, the answer reads truncated and no cursor remains"

patterns-established:
  - "A fake clock and a fake discovery transport prove timing and cancellation without real timers or sockets"
  - "Mutation checks on the new gates: removing the clearance check, the queued-cancel removal, the submit dedupe, the probe gate, the cursor-source rule, the retry filter and the absence validity each fail a test"

requirements-completed: [CAT-03, CAT-04]

coverage:
  - id: D1
    description: "Eight registered discovery operations with fixed host, port 443, path and allowed parameters; nothing is cleared by default; an uncleared, unregistered, malformed or unsupported-platform exchange opens no connection and is visibly unavailable, never a miss"
    requirement: CAT-03
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/orbit_provider_client_test.dart#catalogue discovery operations"
        status: pass
      - kind: unit
        ref: "test/features/catalog/presentation/providers/catalogue_search_provider_test.dart#registry-backed adapters"
        status: pass
    human_judgment: false
  - id: D2
    description: "A queued cancelled exchange is never sent; an active abort closes only its own connection; a status seen before a cancel still stops or delays the service; native transport keeps timeout, byte caps, no redirects and private failures"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/orbit_provider_client_test.dart#discovery transport"
        status: pass
    human_judgment: false
  - id: D3
    description: "Debounce 600 ms, submit acceleration, one run for a timer plus a submit, cancellation on supersession, clear and disposal, rejection of late state and cache writes, reverse completion"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "test/features/catalog/presentation/providers/catalogue_search_provider_test.dart#debounce and submit"
        status: pass
      - kind: unit
        ref: "test/features/catalog/presentation/providers/catalogue_search_provider_test.dart#supersession"
        status: pass
    human_judgment: false
  - id: D4
    description: "Retry of one recoverable group only; 50-row and 100 KB bounds across sources, fallback and continuation; honest partial and offline states; absence cache that never stores outages, truncation or failed sources and is invalidated by a release change"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "test/features/catalog/presentation/providers/catalogue_search_provider_test.dart#retry"
        status: pass
      - kind: unit
        ref: "test/features/catalog/presentation/providers/catalogue_search_provider_test.dart#bounds across pages"
        status: pass
      - kind: unit
        ref: "test/features/catalog/presentation/providers/catalogue_search_provider_test.dart#the absence cache"
        status: pass
    human_judgment: false
  - id: D5
    description: "A digit-changed designation is suggested only after a validated complete scoped exact miss; local hit, late remote hit, pending, timeout, offline, unsupported and truncated answers show none and run no probe"
    requirement: CAT-03
    verification:
      - kind: unit
        ref: "test/features/catalog/presentation/providers/catalogue_search_provider_test.dart#digit-changed suggestions"
        status: pass
    human_judgment: false
  - id: D6
    description: "The privacy page, the lookup paths page, the catalogue specification and the orbit provider contract state what a lookup sends, the gate, the controller rules and the case table"
    requirement: CAT-03
    verification:
      - kind: other
        ref: "node website/scripts/sync-source.mjs --check; website npm run check; npm run check -- --http prod"
        status: pass
    human_judgment: true
    rationale: "Accuracy and readability of the new prose and tables were not reviewed by a person and no screenshot was taken; the privacy wording about the services is for the owner to confirm before any operation is cleared"

duration: about 29 min
completed: 2026-12-25
status: complete
---

# Phase 18 Plan 04: Provider gate and the current-search controller Summary

**Eight registered, owner-cleared-by-name discovery operations behind one gate that opens no connection until cleared and aborts only its own request, plus a search controller with a 600 ms pause, submit, supersession, one-group retry, 50-row and 100 KB bounds across pages, and a 15-minute memory of validated complete misses.**

## Performance

- **Duration:** about 29 min (the start time was not captured; estimated from the previous plan's last commit at 22:04 +0530)
- **Completed:** 2026-12-25T17:03Z
- **Tasks:** 2
- **Files modified:** 11 outside the website mirrors, plus 3 mirror files

## Accomplishments

- `CatalogueSearchProviderRegistry` registers Sesame name and designation, VizieR and ESA Gaia DR3, JPL exact and name, and SATCAT exact and name. Each has an exact host, port 443, path and allowed query parameters; an unlisted parameter, a missing required one, an empty, over-long or control-character value, or a forged operation dispatches nothing. Clearance is per operation name and the app clears none, so the group reads `unavailable` with reason `denied` and no connection is opened.
- Exchanges queue one per service. A cancel while queued removes the job (never sent); a cancel on the wire aborts the request through the transport and closes only that exchange's client. A status the service sent counts for its stop (CelesTrak: any non-200 stops all) or wait whether the exchange finishes, fails or is cancelled.
- `HttpOrbitProviderTransport.discover` keeps the timeout, declared and streamed byte caps, no redirect and error kinds only (no address or header), with an `AbortableRequest` per exchange; `UnsupportedOrbitProviderTransport` refuses on the web.
- `CatalogueSearchController` answers each edit from local rows at once, asks services after 600 ms or on submit (a timer and a submit together are one run), starts at once on an explicit namespace or family choice, and drops the late state and late cache write of any replaced, cleared or disposed text. It retries one timed-out or offline group, never a rate-limited, paused, uncleared, unsupported or malformed one, and continues pages inside 50 rows and 100 KB.
- `CatalogueAbsenceCache` remembers only a validated complete, untruncated, scoped miss for 15 minutes under a key with release, mode, namespace, family, grammar and normaliser; a release change invalidates it. A digit-changed suggestion appears only after that same validated miss.

## Task Commits

1. **Task 1: Register and bound native discovery operations** - `d34d8f8` app (feat), `1248d70` website (docs)
2. **Task 2: Debounce, coalesce, cancel and retry only the current search** - `8a7d2bc` app (feat), `919985e` website (docs)

**Plan metadata:** committed after this file (docs: complete plan).

## Files Created/Modified

See the frontmatter. Sources: `catalogue_search_provider_registry.dart` (gate), `orbit_provider_transport.dart` (abortable transport), `catalogue_search_repository.dart` (staged search, retry, bounds, absence cache), `catalogue_search_provider.dart` (controller and providers).

## Decisions Made

See `key-decisions`. The proposals added here are unmeasured: the 600 ms pause, the 15-minute memory, the wait lengths after a status or a failure, the operations' host, path and parameter table (each adapter plan confirms its own row against the service's documentation), and the 10 second timeout.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] A separate discovery transport interface instead of changing the orbit one**
- **Found during:** Task 1
- **Issue:** The plan asks the native transport to abort a discovery connection, but `IOrbitProviderTransport.get` has no abort, and a new `OrbitTransportFault` value would force edits in the SBDB and CelesTrak clients (exhaustive switches).
- **Fix:** Added `IDiscoveryProviderTransport`, `DiscoveryCancelled` and an optional `observedStatus` on `OrbitTransportException`; the native and web transports implement both interfaces.
- **Files modified:** `orbit_provider_transport.dart`. **Committed in:** `d34d8f8`

**2. [Rule 1 - Bug] A cursor re-asked every remote source**
- **Found during:** Task 2
- **Issue:** With a cursor token the repository asked every handled remote with it, though a cursor belongs to one source.
- **Fix:** A cursor resumes only the source that issued it (test: the remote is not re-asked on Load more).
- **Files modified:** `catalogue_search_repository.dart`. **Committed in:** `8a7d2bc`

**3. [Rule 3 - Blocking] Supporting files outside the plan's lists**
- `docs/orbit-provider-contracts.md` (operation table, queue, accounting; the contract these operations extend), `website/content/source/manifest.json` plus three mirrors (so the pages can quote the registry, the repository helpers and the controller), the existing `orbit_provider_client_test.dart` for Task 1 tests as the plan lists.
- **Committed in:** `d34d8f8`, `919985e`

**4. [Plan gap] "Eligible bounded prefix portions remain separate"**
- Portions (18-08) do not exist yet. The controller takes an `eligibleForDelayedWork` function that defaults to "may reach a provider"; 18-08 supplies its own rule and its own source. Nothing is faked here.

**5. [Process] Not applicable or not run**
- No visible component: no React and TypeScript port, no screenshot, no narrow-width, 200% text, Red Mode, keyboard or screen-reader check. The privacy and lookup pages are prose and tables; only the site checks ran (console clean in headless Chrome), no person looked at them. Commits are on `main`, where the orchestrator ran this sequential executor. The plan's own `<action>` wording "show synthetic refusal and cancellation variants" is met with a table on the privacy page, not a playground.

---

**Total deviations:** 5 (1 blocking interface choice, 1 bug fix, 1 supporting-file note, 1 plan gap, 1 process note)
**Impact on plan:** None on behaviour; item 2 corrects a cursor bug that would have surfaced with the first adapter.

## Issues Encountered

- The first continuation design joined a page to the source's projection, which already held page one, so a resumed page overlapped; the existing cursor test caught it. A page is now joined only to what the caller already shows (`resumeFrom`).
- Mutation checks left several guards untested at first (a cursor re-asking remotes, a failed optional source being remembered); two tests were added to cover them.

## Verification Results (actual)

| Command | Result |
| --- | --- |
| `flutter analyze lib/features/catalog/` | 34 infos, the same count as before this plan, all in files this plan did not add; the new files are clean |
| `flutter analyze` of the two edited test files | no issues |
| `flutter test --no-pub test/features/catalog/data/repositories/orbit_provider_client_test.dart` | 88 passed (23 new, in the two discovery groups) |
| `flutter test --no-pub test/features/catalog/presentation/providers/catalogue_search_provider_test.dart` | 36 passed (all new) |
| Wider: `test/features/catalog/data/repositories`, `test/features/catalog/domain/identity` and the new test | 399 passed |
| Full `flutter test --no-pub` | 3370 passed, 12 skipped, 0 failed |
| Mutation checks (each restored) | clearance gate removed: 2 tests fail; queued cancel removal: 1 fails; submit dedupe removed: 2 fail; probe gate removed: 5 fail; cursor-source rule removed: 1 fails; retry filter widened: 1 fails; absence validity removed: 1 fails. Three guards (the generation check in the state write, the generation check in the cache write, the explicit expiry check) are redundant with the repository's own cancellation or the purge and are not separately detectable |
| `node website/scripts/sync-source.mjs` and `--check` | 134 copies match |
| `npx tsc --noEmit`, `npm run lint` | exit 0 |
| `npm run build`, `npm run build:turbo` | exit 0 |
| `npm run check`, `npm run check -- --http prod` | exit 0 (prod: pages 200, console and server log clean) |

## Known Stubs

None. No adapter is registered yet (18-05 to 18-07), so a declared remote still reads `unsupported`; the registry and the controller are complete without them.

## Threat Surface

T-18-04 (denial of service through an escaped or queued provider request) is mitigated: only registered host, path and parameter sets can be sent, nothing is cleared, one request is open per service, cancellation removes or aborts owned work only, and a seen status keeps service accounting. T-18-SC: no dependency was added.

New surface to note: five hosts now sit on the transport's discovery allow-list (`cds.unistra.fr`, `tapvizier.cds.unistra.fr`, `gea.esac.esa.int` plus the two orbit hosts). No request can reach them because no operation is cleared.

## Open Evidence

- Fixture-only: every check used a fake clock, fake sources, a fake discovery transport and a recording HTTP client. No Sesame, VizieR, ESA Gaia, JPL or CelesTrak request was made, and no Worker, R2 or D1 call.
- Not done: any screen, screenshot or assistive-technology check (the screens come in 18-09); device timing of the pause and the bounds; a person's review of the privacy wording. The effective date of the privacy page was left unchanged on purpose, because no lookup is switched on; the owner should update it when the first operation is cleared.
- Carried to the adapter plans: the registry's stop and wait for CelesTrak is held in memory and is a second record beside the durable CelesTrak orbit stop (18-07 must join them, through `onStatus` and `recordStatus`); the SBDB wait likewise (18-06); each operation's parameters are proposals to confirm per service.

## Next Phase Readiness

Ready for 18-05 to 18-07: an adapter implements `CatalogueRemoteSource`, takes a registered operation from the registry, passes `CatalogueSearchCancellation.of(cancel)` and turns `exchange.statusResult(...)` or the parsed body into a `CatalogueSearchSourceResult`. 18-09 can read `catalogueSearchControllerProvider` (`phase`, `retryable`, `canLoadMore`, `fromAbsenceCache`) and call `setText`, `submit`, `clear`, `retry`, `loadMore`, `chooseNamespace` and `chooseFamily`.

## Self-Check: PASSED

Created files exist (registry, provider test, registry mirror); commits `d34d8f8`, `1248d70`, `8a7d2bc`, `919985e` are on `main`.

---
*Phase: 18-extensive-catalogue-discovery-and-observing-details*
*Completed: 2026-12-25*
