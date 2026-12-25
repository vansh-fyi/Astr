---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "07"
subsystem: catalogue-discovery-satellites
tags: [flutter, celestrak, satcat, provider-gate, durable-policy, active-satellites, fixtures, website-docs]

requires:
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: 18-04 provider gate (registered operations, per-operation clearance, abortable transport, per-service queue and stop), search controller
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: 18-05 and 18-06 adapter pattern (CatalogueRemoteSource, CatalogueRemoteSourcePolicy, shared queue with an orbit client, fake-transport harness)
provides:
  - SatcatDiscovery, a CatalogueRemoteSource for one explicit NORAD or SATCAT number (celestrak_satcat_exact) and for an explicit Satellites name search (celestrak_satcat_name), each cleared separately and cleared by nothing in the app
  - ICatalogueServicePolicy, the gate's hook for a service's own durable record; CelestrakOrbitClient is that record for CelesTrak, so the search, element refreshes, the catalogue detail and the Sky Map's group share one queue, one 12-hour catalogue interval per number and one investigation-only stop that survives a restart
  - CelestrakParser.satcatRecords and activeIdentities, readers of SATCAT rows and of the saved active group's identities
  - ISavedActiveGroup (savedActiveGroup, savedActiveGroupRequestedAt), a read-only accessor to the Sky Map's saved copy that sends nothing, writes nothing and takes no turn
  - ActiveSatellitesLocalSource and ActiveSatelliteIndex (catalogue_active_satellites.dart), an optional local source that searches the saved copy in place, off the UI isolate
affects: [18-09, 18-13]

actuals:
  tokens: 31000
  tasks: 2
  commits: 3

plan_head_before: b7589de28da1e33293ef0b376e4ab20c15c66ada
plan_head_after: f29dbbf7a63f316ec243f25727a3bb88054c3f50

tech-stack:
  added: []
  patterns:
    - "A service's own durable record is consulted by the gate before every exchange (admit) and told every status and every no-answer (report), awaited before the exchange settles, so accounting survives cancellation and restart"
    - "One CelesTrak request is open at a time whoever asked: the orbit client takes its turns in the registry's queue (runExclusive) as the SBDB client does"
    - "A read-only view of another feature's saved copy is a separate interface with no way to ask the provider (ISavedActiveGroup)"
    - "An optional local scope claims no release and no completeness, so a miss in it is never a confirmed miss"

key-files:
  created:
    - lib/features/catalog/data/repositories/satcat_discovery.dart
    - lib/features/catalog/data/repositories/catalogue_active_satellites.dart
    - test/features/catalog/data/repositories/satcat_discovery_test.dart
    - website/content/source/lib/features/catalog/data/repositories/satcat_discovery.dart
    - website/content/source/lib/features/catalog/data/repositories/catalogue_active_satellites.dart
    - website/content/source/lib/features/catalog/data/repositories/celestrak_orbit_client.dart
  modified:
    - lib/features/catalog/data/repositories/celestrak_orbit_client.dart
    - lib/features/catalog/data/repositories/catalogue_search_provider_registry.dart
    - lib/features/catalog/data/repositories/catalogue_search_repository.dart
    - lib/features/catalog/data/repositories/fixed_sky_discovery.dart
    - lib/features/catalog/presentation/providers/catalogue_search_provider.dart
    - lib/features/catalog/presentation/providers/catalogue_observing_provider.dart
    - test/features/catalog/data/repositories/orbit_provider_client_test.dart
    - docs/orbit-provider-contracts.md
    - docs/catalogue-spec.md
    - website/content/catalogue-paths.mdx
    - website/content/source/manifest.json

key-decisions:
  - "The gate asks the service's own durable record (ICatalogueServicePolicy) at each exchange's turn and the orbit client is that record for CelesTrak: a stop, the post-failure wait and the 12-hour interval per number are one record for every CelesTrak request, not a second in-memory copy"
  - "Discovery never takes the recovery attempt of the test-only automatic policy: a stop is a stop to it, and any non-200 reads as a pause (rateLimited, no Retry), never as a failure to retry"
  - "A SATCAT record is an identity with or without elements; no GP request is ever made for a candidate, a list or a selection; the empty text is an empty answer with no release and never confirms absence"
  - "A name search is cut at 50 whatever MAX returned and a list that reaches 50 is truncated; names are not counted in a durable per-name record (the record holds no name), only repeated for 12 hours from memory"
  - "The saved active group is read through an interface that cannot ask the provider, ignores a stop (a saved copy is not a request), and is no scope when absent, expired, empty, over 8 MiB or unreadable; it claims no release and no completeness"
  - "The station keeps its own Astr ID in both the SATCAT and the saved-copy rows so the identities merge without claiming a global scope"

patterns-established:
  - "A mutation check on every new guard: 33 guards (queue sharing, stop admission, stop write, cadence stamp and enforcement, accounting awaited, stop marking the gate, wait and stop mirrored to the gate, finding lifting the gate, pause mapping, row cut and truncation, identity mismatch, row kind, station id, memo, copy expiry, size bound, byte/time pairing, rebuild only on a new time, reader failure, repeat exclusion, word match, name folding, yield to a local exact) each fail a test when removed"

requirements-completed: [CAT-03, CAT-04]

coverage:
  - id: D1
    description: "An explicit NORAD or SATCAT number is sent as one CATNR request and the one record for that number is an exact identity whether or not the object has elements (decayed, current or without GP); another number, several rows, an unreadable answer or the empty text is never a candidate or a confirmed miss; the station keeps its own Astr ID"
    requirement: CAT-03
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/satcat_discovery_test.dart#exact numbers"
        status: pass
      - kind: unit
        ref: "test/features/catalog/data/repositories/satcat_discovery_test.dart#the SATCAT answer"
        status: pass
    human_judgment: false
  - id: D2
    description: "A name chosen among Satellites is one NAME request with a local cap of 50 whatever MAX returns; rows are separate candidates, never exact, truncated at the cut, with no GP request per row and no page"
    requirement: CAT-03
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/satcat_discovery_test.dart#name search among satellites"
        status: pass
    human_judgment: false
  - id: D3
    description: "A received non-200 stops every CelesTrak request of the app (search, element refresh, catalogue detail, map group), queued work included, also after a restart, is shown as a pause with no Retry, and still counts when the exchange is cancelled; one request is open at a time, the 12-hour interval and the wait after a failure are shared"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/satcat_discovery_test.dart#one stop, one queue and one cadence with the orbit client"
        status: pass
      - kind: unit
        ref: "test/features/catalog/data/repositories/orbit_provider_client_test.dart#a service policy record"
        status: pass
    human_judgment: false
  - id: D4
    description: "Eligible saved active satellites (two hours, 8 MiB) are searched in place off the UI isolate and merged by established identity; an absent, expired, empty, oversize or unreadable copy is no scope; no Objects path sends a request, writes the record or alters the map's cadence, history or copy"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/satcat_discovery_test.dart#the saved active group, read by the client without a request"
        status: pass
      - kind: unit
        ref: "test/features/catalog/data/repositories/satcat_discovery_test.dart#the active satellites of the saved group"
        status: pass
      - kind: integration
        ref: "test/features/catalog/data/repositories/satcat_discovery_test.dart#Objects search with the saved group and the explicit SATCAT path together"
        status: pass
    human_judgment: false
  - id: D5
    description: "The specification, the provider contract and the lookup paths page state what each input sends, what each answer means, the shared record, the bounds and what is not established; the page has source excerpts of the adapter, the gate's policy interface, the active-satellite source and the read-only accessor"
    requirement: CAT-03
    verification:
      - kind: other
        ref: "node website/scripts/sync-source.mjs --check; website npx tsc --noEmit, npm run lint, npm run build, npm run build:turbo, npm run check, npm run check -- --http prod"
        status: pass
    human_judgment: true
    rationale: "Accuracy and readability of the new prose and the two tables were not reviewed by a person and no screenshot was taken; the SATCAT columns and the empty-answer text are from the service's documentation and have not been compared with a live capture"

duration: about 29 min
completed: 2026-12-25
status: complete
---

# Phase 18 Plan 07: SATCAT discovery on the shared CelesTrak policy and the saved active satellites Summary

**Gated, default-off CelesTrak SATCAT discovery (explicit NORAD or SATCAT number, explicit Satellites name search) that is one client of CelesTrak with the orbit client, the catalogue detail and the Sky Map: one queue, one 12-hour interval per number and one durable investigation-only stop that survives a restart, plus a read-only in-place search of the active group the map has already saved, with no download from any Objects path.**

## Performance

- **Duration:** about 29 min (the exact start was not captured, estimated from the previous plan's last commit at 18:05Z; commits at 18:20Z, 18:27Z and the website commit)
- **Completed:** 2026-12-25
- **Tasks:** 2
- **Files modified:** 17 (6 created, 11 modified); 2,745 lines changed in code, tests, documents and the page

## Accomplishments

- `SatcatDiscovery` sends `celestrak_satcat_exact` (`CATNR`, `FORMAT=CSV`) for an explicit number and `celestrak_satcat_name` (`NAME`, `FORMAT=CSV`, `MAX=50`) only after the person chose Satellites. One record for the number sent is an exact row with its name, designator and decay date; the identity is independent of GP, so a decayed object, a current one and one without a GP set all keep it, and no GP request is ever made for a candidate.
- Another number, several rows, a repeated number, an over-bound name or designator, a changed header or other text is `invalidResponse`; the empty text is an empty answer with no release, so it never confirms that an object does not exist. A name answer is cut at 50 whatever `MAX` did and a list that fills the bound is truncated.
- The gate gained `ICatalogueServicePolicy`. At each exchange's turn it asks the service's own durable record (admit), and tells it every status and every no-answer (report), awaited before the exchange settles so a status seen before a cancel still counts. `CelestrakOrbitClient` is that record for CelesTrak and takes its own turns in the registry's queue: one CelesTrak request is open at a time whoever asked, the stop and the 12-hour catalogue interval hold across a restart for the search, element refreshes and the map, and any non-200 reads as a pause with no Retry.
- `ActiveSatellitesLocalSource` searches the Sky Map's saved `skyMapActiveGpV1` copy in place: names (exact, start, word) and explicit numbers, at most 50 rows, merged by the identity SATCAT uses (the station keeps its Astr ID). The copy is read through `ISavedActiveGroup`, which cannot ask the provider: no request, no write, no queue turn, and the map's cadence, history and in-memory copy are unchanged. An absent, expired, empty, oversize or unreadable copy is no scope (`unsupported`).
- A number the copy holds is not sent to SATCAT (a local exact answer has priority), and one it does not hold still is, so the explicit live path remains.

## Task Commits

1. **Task 1: Search exact and named SATCAT records through the durable policy** - `2383846` app (feat)
2. **Task 2: Expose a read-only active satellite snapshot to Objects** - `194a088` app (feat), `f29dbbf` website (docs)

**Plan metadata:** committed after this file (docs: complete plan).

## Files Created/Modified

See the frontmatter. `satcat_discovery.dart` holds the adapter, the deferred policy and the factory. The gate gained the policy hook, two exchange outcomes (`cadenceWait`, `policyUnavailable`) and `liftStop`. `celestrak_orbit_client.dart` gained `sharedWith`, the policy methods, the SATCAT and active-identity readers and the read-only accessor. `catalogue_active_satellites.dart` holds the index and the local source.

## Decisions Made

See `key-decisions`. The proposals added here are unmeasured: the 2 to 64 character name bound, the 50 row cut and `MAX=50`, the 12-hour in-memory repeat of the last 32 answers (the durable 12-hour interval per number is the existing policy), and the two-character minimum for the saved copy.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] The gate could not consult a durable record or share a queue with the orbit client**
- **Found during:** Task 1
- **Issue:** The plan says to share the cadence, queue and investigation-only stop with the existing GP calls, but the registry kept an in-memory stop and the orbit client's record was only reachable from the client. A second in-memory stop would have been exactly the two-record state the plan forbids, and a stop would not survive a restart for the search.
- **Fix:** `ICatalogueServicePolicy` (admit, reportStatus, reportNoAnswer), `CatalogueServiceAdmission`, two exchange outcomes (`cadenceWait`, `policyUnavailable`), `liftStop`, `CelestrakOrbitClient.sharedWith` and the client as the record. The registry awaits the policy writes before an exchange settles and forgets a request that was counted and then cancelled before it left.
- **Files modified:** `catalogue_search_provider_registry.dart`, `celestrak_orbit_client.dart`, `fixed_sky_discovery.dart` (exhaustive switch over the new outcomes), `catalogue_search_provider.dart`, `catalogue_observing_provider.dart` (composition)
- **Verification:** 43 new cases in `satcat_discovery_test.dart` plus 7 in `orbit_provider_client_test.dart`; the existing 132 cases of the orbit tests and the app composition test still pass
- **Committed in:** `2383846`

**2. [Rule 1 - Bug] A dead read of the shared wait**
- **Found during:** Task 1, by the mutation check (removing it changed no test result)
- **Issue:** The orbit client read the registry's wait before sending, but every wait a discovery request starts is already written to the client's own record through `reportNoAnswer`, so the read could never change an outcome.
- **Fix:** Removed the read; kept the writes that mirror the client's wait and status into the gate (`recordTransportFailure`, `recordStatus`), now covered by tests that fail without them.
- **Files modified:** `celestrak_orbit_client.dart`, `satcat_discovery_test.dart`
- **Committed in:** `2383846`

**3. [Rule 1 - Bug] A throwing reader would have failed the whole search**
- **Found during:** Task 2, by the test for a loader that throws
- **Issue:** A local source's `enrich` is awaited together with the others, so an exception from the saved-copy reader would have broken the search for an optional scope.
- **Fix:** The source treats any reader failure as no copy.
- **Files modified:** `catalogue_active_satellites.dart`
- **Committed in:** `194a088`

**4. [Rule 3 - Blocking] Supporting files outside the plan's lists**
- `catalogue_search_provider_registry.dart`, `fixed_sky_discovery.dart`, `catalogue_search_provider.dart`, `catalogue_observing_provider.dart`, `docs/catalogue-spec.md`, and in the website `source/manifest.json` plus six mirrors (three new, four refreshed) so the page can quote them.
- **Committed in:** `2383846`, `194a088`, `f29dbbf`

**5. [Process] Plan-text points that were read, not changed**
- "Accounting survives cancellation and restart" was implemented for statuses and the stop. A name search is **not** counted in a durable per-name record, because the record is documented to hold no name; names are limited by the queue, the stop, the wait, the explicit family choice and a 12-hour in-memory repeat. If the owner wants a durable per-name interval, it needs a decision on storing a name or a hash of one.
- The saved copy is served through a stop (it is not a request). The map's own `activeGroup()` still refuses under a stop, as before.

**6. [Process] Not applicable or not run**
- No visible component: no React and TypeScript port, no screenshot, no narrow-width, 200% text, Red Mode, keyboard or screen-reader check. The page change is prose, two tables and source excerpts; the site checks ran (console clean in headless Chrome) and no person looked at it. Commits are on `main`, where the orchestrator ran this sequential executor. No new package was added. `docs/next-steps.md` and `.planning/phases/19-*` were not touched.

---

**Total deviations:** 6 (2 blocking, 2 bugs, 2 notes)
**Impact on plan:** None on the behaviour requested; item 1 is the interface the plan's "one policy owner" needs, and item 5 records two readings the owner may want to change.

## Issues Encountered

- A first run of the mutation script marked two mutations as killed only because they stopped compiling; they were rewritten and re-run, and each now fails a test.
- One test expected a stop that could not be written to be written by the next search; the gate's in-memory stop answers before the record is asked, so the write happens at the orbit client's next call, as documented ("held in memory and written at the next call that can"). The test now says so.

## Verification Results (actual)

| Command | Result |
| --- | --- |
| `flutter analyze lib/features/catalog/data/repositories/` | no issues |
| `flutter analyze lib/features/catalog` | 34 infos, the same count as before this plan, none in a file this plan added |
| `flutter test --no-pub test/features/catalog/data/repositories/satcat_discovery_test.dart test/features/catalog/data/repositories/orbit_provider_client_test.dart` | 146 passed (68 in the SATCAT file, 78 in the orbit file, 7 of them new) |
| `flutter test --no-pub test/features/catalog` | 1,148 passed |
| Full `flutter test --no-pub` | 3,559 passed, 12 skipped, 0 failed |
| Mutation checks (each restored) | 33 guards, each fails at least one test when removed (list in `patterns-established`) |
| `node website/scripts/sync-source.mjs` and `--check` | 140 copies match |
| `npx tsc --noEmit`, `npm run lint` | exit 0 |
| `npm run build`, `npm run build:turbo` | exit 0 |
| `npm run check`, `npm run check -- --http prod` | exit 0 (prod: pages 200, console and server log clean) |

## Known Stubs

None. No screen calls `SatcatDiscovery` results or `ActiveSatellitesLocalSource.warm()` yet, and no screen names the `active satellites` scope or shows `Search SATCAT for more satellites`; that is 18-09 and was declared in the plan's own scope, not a stub in this plan's goal.

## Threat Surface

T-18-07 (denial of service through a bypassed stop or a refreshed map feed) is mitigated: one policy owner (the orbit client's record, asked by the gate before every request), zero GP fan-out (a candidate causes no request), and no network fallback on a cache-only read (`ISavedActiveGroup` has no way to ask). T-18-SC: no dependency was added.

No new network surface: both operations and the host were on the discovery allow-list from 18-04, no operation is cleared, and nothing in the app contacts CelesTrak differently. The one new write is the existing policy record (a stop or a counted number), now also written for a discovery request.

## Open Evidence

- Fixture-only. Every answer is a synthetic fixture written from the documented SATCAT columns (`OBJECT_NAME`, `OBJECT_ID`, `NORAD_CAT_ID`, `DECAY_DATE` read; the others listed) and read through a fake transport, an in-memory policy record, a temporary Hive box and the real gate. No CelesTrak, JPL, Sesame, VizieR or ESA request was made, and no Worker, R2 or D1 call.
- **Not established:** that a live `CATNR` or `NAME` answer has these columns; the text CelesTrak answers for an empty query (an unknown text reads as `invalidResponse`, never as absence); what `NAME` matches beyond a substring (case, punctuation); whether many devices behind one address stay within CelesTrak's limits. Each live check needs the owner's clearance of `celestrak_satcat_exact` or `celestrak_satcat_name` first.
- The 12-hour interval, the 50 row bound, the 2 to 64 character name and the 32-entry repeat are unmeasured proposals; nothing was timed on a phone.
- Not done: any screen, screenshot or assistive-technology check (18-09), warm-up from the Objects screen (nothing calls `warm()` yet), and a person's review of the new prose.

## Next Phase Readiness

18-09 can read `active_satellites` as the optional scope (a usable `match` or `noMatch` result means searched; `unsupported` means no scope) and add `active satellites` to the scope line, show `Search SATCAT for more satellites` when the copy is present and `Search satellites online` when it is absent, call `ActiveSatellitesLocalSource.warm()` when the screen opens, and read a SATCAT `rateLimited` result as a pause with no Retry. The policy hook (`ICatalogueServicePolicy`) is available for any later service that needs a durable record.

## Self-Check: PASSED

Created files exist (`satcat_discovery.dart`, `catalogue_active_satellites.dart`, `satcat_discovery_test.dart` and their website mirrors); commits `2383846`, `194a088` and `f29dbbf` are on `main`.

---
*Phase: 18-extensive-catalogue-discovery-and-observing-details*
*Completed: 2026-12-25*
