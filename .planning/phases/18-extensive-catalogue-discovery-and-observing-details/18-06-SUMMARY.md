---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "06"
subsystem: catalogue-discovery-small-bodies
tags: [flutter, jpl-sbdb, small-bodies, provider-gate, shared-queue, fixtures, website-docs]

requires:
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: 18-04 provider gate (registered operations, per-operation clearance, abortable transport, per-service queue and wait), search controller
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: 18-05 CatalogueRemoteSourcePolicy, candidate provenance, the adapter pattern and the fake-transport test harness
provides:
  - SbdbDiscovery, a CatalogueRemoteSource for one recognised small-body designation (jpl_sbdb_exact) and for an explicit Small bodies name search (jpl_sbdb_name), each cleared separately and cleared by nothing in the app
  - parseSbdbDiscovery, a reader of the documented SBDB API 1.3 JSON that is separate from the orbit reader (keeps the list the orbit reader refuses, reads no orbit, asks for no physical parameters)
  - SbdbDiscovery.follow, the bounded selected-designation follow-up: one exact request for one tapped candidate, never a request per row
  - one JPL queue and one wait record shared by the search adapters and the orbit client (SbdbOrbitClient.sharedWith, registry runExclusive, blockedUntilOf, recordStatus and recordTransportFailure with the caller's own time)
  - HTTP 300 as an ordinary documented answer (CatalogueSearchOperation.answerStatuses) whose body the discovery transport reads
affects: [18-07, 18-09, 18-13]

actuals:
  tokens: 24300
  tasks: 2
  commits: 3

plan_head_before: 0bd0278fc0b3d17914c175ae0efcd4cb979e5a83
plan_head_after: d98bb0e99b35c7bb128cefd181214569c3e609a6

tech-stack:
  added: []
  patterns:
    - "A client that makes its own requests (the orbit client) takes turns in a service's registry queue and reports what it sees with its own clock, so two clients of one service are one client of it"
    - "A provider's ordinary non-200 answer (JPL's HTTP 300 list) is declared on the operation, so it is read, counts as a success for the wait, and is never read as an outage"
    - "A list answer is never exact, never collapsed to a guess and never expanded by the adapter: one tapped candidate is followed by one exact request"
    - "A designation the app cannot send back is withheld and marks the answer truncated, not shown as a row that cannot be opened"

key-files:
  created:
    - lib/features/catalog/data/repositories/sbdb_discovery.dart
    - test/features/catalog/data/repositories/sbdb_discovery_test.dart
    - website/content/source/lib/features/catalog/data/repositories/sbdb_discovery.dart
    - website/content/source/lib/features/catalog/data/repositories/sbdb_orbit_client.dart
  modified:
    - lib/features/catalog/data/repositories/catalogue_search_provider_registry.dart
    - lib/features/catalog/data/repositories/orbit_provider_transport.dart
    - lib/features/catalog/data/repositories/sbdb_orbit_client.dart
    - lib/features/catalog/presentation/providers/catalogue_observing_provider.dart
    - lib/features/catalog/presentation/providers/catalogue_search_provider.dart
    - test/features/catalog/data/repositories/orbit_provider_client_test.dart
    - docs/orbit-provider-contracts.md
    - docs/catalogue-spec.md
    - website/content/catalogue-paths.mdx
    - website/content/source/manifest.json
    - website/content/source/lib/features/catalog/data/repositories/catalogue_search_provider_registry.dart
    - website/content/source/lib/features/catalog/presentation/providers/catalogue_search_provider.dart

key-decisions:
  - "An exact request is confirmed only when the object JPL returns states the designation that was sent; an object with another primary designation (an alias JPL resolved) is a labelled possible match under its own identity, so a correction needs the person's selection (D-10)"
  - "A list is never exact: every entry stays a candidate with JPL's pdes and full name, a comet's fragments stay apart from the parent, and nothing collapses PANSTARRS to one guess (D-07)"
  - "JPL's list has no continuation, so nothing pages: over 50 rows is cut, an entry whose designation cannot be sent back is withheld, an answer over 100 KB reads unsupported, and all of them are marked truncated, never complete"
  - "'Specified object was not found' is noMatch with no release, so it can never confirm that an object does not exist; HTTP 200 carrying any other message is unavailable"
  - "3I/ATLAS is sent as des=3I, because the name after the slash is not part of JPL's designation; A/ designations are not sent, because the orbit client's own grammar excludes them"
  - "A name is searchable only with two to 64 characters and no wildcard (*, ?, %, ~, backslash); the documentation allows * but asks for the Query API, whose paging and filtering of a name are not established"
  - "The registry's wait is the one record for the service: the orbit client reports into it and reads it, each with its own clock; a 400 or 405 on a discovery request starts the registry's 1 minute wait where the orbit client waits for none"

patterns-established:
  - "A mutation check on every new guard: 21 guards (shared queue, shared wait read, status and transport reports, 300 as an answer, 300 body, list never exact, exact confirmation, follow source check, wildcard, cursor, row cap, withheld entry, not-found scope, local priority, version check, interstellar form, oversize) each fail a test when removed"

requirements-completed: [CAT-03, CAT-04]

coverage:
  - id: D1
    description: "A recognised small-body designation (comet, periodic, fragment, interstellar, provisional or numbered asteroid) is sent as one exact request in JPL syntax with no physical parameters; one object is an exact row only for the designation sent, any other object is a possible match; H and M1 are never requested or shown"
    requirement: CAT-03
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/sbdb_discovery_test.dart#exact designations"
        status: pass
      - kind: unit
        ref: "test/features/catalog/data/repositories/sbdb_discovery_test.dart#the designation sent"
        status: pass
    human_judgment: false
  - id: D2
    description: "Discovery and the orbit client are one client of JPL: one request open at a time whoever asked, a wait either starts holds the other back, and the orbit client's own approval and behaviour are unchanged"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/sbdb_discovery_test.dart#one queue and one wait with the orbit client"
        status: pass
      - kind: unit
        ref: "test/features/catalog/data/repositories/orbit_provider_client_test.dart (89 cases)"
        status: pass
      - kind: unit
        ref: "test/features/catalog/data/services/catalogue_orbit_integration_test.dart (the app's own composition)"
        status: pass
    human_judgment: false
  - id: D3
    description: "A name search among Small bodies keeps ambiguity: one object, or a list of separate candidates that are never exact, bounded, truncated when cut or withheld, with no continuation, no eager follow-up and HTTP 200 service errors, not-found and unreadable answers kept apart"
    requirement: CAT-03
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/sbdb_discovery_test.dart#name search among Small bodies"
        status: pass
      - kind: unit
        ref: "test/features/catalog/data/repositories/sbdb_discovery_test.dart#the SBDB answer"
        status: pass
    human_judgment: false
  - id: D4
    description: "One tapped candidate is followed by exactly one exact request for its own designation, and a candidate from another source, another namespace or without a sendable designation sends nothing"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/sbdb_discovery_test.dart#the selected designation"
        status: pass
    human_judgment: false
  - id: D5
    description: "An uncleared operation sends nothing and is visibly unavailable (denied), a local exact answer has priority over the network for a designation, and the production repository registers the adapter behind the gate that clears nothing"
    requirement: CAT-03
    verification:
      - kind: unit
        ref: "test/features/catalog/data/repositories/sbdb_discovery_test.dart#exact designations in the repository"
        status: pass
    human_judgment: false
  - id: D6
    description: "The specification, the provider contract and the lookup paths page state what each input sends, what each answer means, the bounds and what is not established; the page has source excerpts of the adapter and the orbit client"
    requirement: CAT-03
    verification:
      - kind: other
        ref: "node website/scripts/sync-source.mjs --check; website npx tsc --noEmit, npm run lint, npm run build, npm run build:turbo, npm run check, npm run check -- --http prod"
        status: pass
    human_judgment: true
    rationale: "Accuracy and readability of the new prose and the table were not reviewed by a person and no screenshot was taken; the SBDB list and not-found shapes are from the service's documentation and have not been compared with a live capture"

duration: about 25 min
completed: 2026-12-25
status: complete
---

# Phase 18 Plan 06: JPL small-body discovery on the shared SBDB queue Summary

**Gated, default-off JPL SBDB discovery for Small bodies: one exact designation in JPL syntax or an explicit name search, where several matches stay separate candidates (PANSTARRS never collapses to one guess), one tapped candidate is followed with one request, and the orbit client and the search are one client of JPL with one queue and one wait.**

## Performance

- **Duration:** about 25 min (23:08 to 23:33 +0530; the exact start was not captured, estimated from the previous plan's last commit)
- **Completed:** 2026-12-25T18:04Z
- **Tasks:** 2
- **Files modified:** 16 (4 created, 12 modified), 2,703 lines added

## Accomplishments

- `SbdbDiscovery` sends a recognised designation as `des=<designation>` through `jpl_sbdb_exact` (a comet, a periodic comet or fragment, `3I/ATLAS` as `3I`, a provisional or numbered asteroid) and a name only after the person chose Small bodies as `sstr=<name>` through `jpl_sbdb_name`. Neither asks for physical parameters, so H and M1 are neither requested nor shown.
- An object is an exact row only when its own primary designation is the one sent. Another object (an alias JPL resolved) is a labelled possible match under its own identity. A list (HTTP 300, or 200) keeps every entry as a separate candidate with JPL's designation and full name, never exact, with a comet's fragments apart from the parent.
- The list has no continuation, so it never pages. Over 50 rows is cut, an entry whose designation cannot be sent back is withheld, an answer over 100 KB reads `unsupported`, and each is marked truncated. "Specified object was not found" is an empty answer with no release, so it never confirms that an object does not exist.
- `SbdbDiscovery.follow` sends one exact request for one tapped candidate and refuses a foreign or unsendable candidate. A list starts no request per row (tested: one request for a three-row list).
- The orbit client now takes its turns in the `jpl_sbdb` queue (`sharedWith`): one SBDB request is open at a time whoever asked, and a wait that a search starts holds an orbit refresh back and the reverse. The orbit client's own approval, held answers and 300, 400 and 405 handling are unchanged, and without the registry it keeps its own queue.
- The adapter is wired into the production search repository behind the gate that clears nothing: a small-body route reads `unavailable` (reason `denied`) instead of `unsupported`, opens no connection and leaves its identity unresolved.

## Task Commits

1. **Task 1: Resolve exact small bodies through the existing JPL queue** - `ccc0658` app (feat)
2. **Task 2: Keep JPL name results as candidates until an explicit selection** - `ca1da01` app (feat), `d98bb0e` website (docs)

**Plan metadata:** committed after this file (docs: complete plan).

## Files Created/Modified

See the frontmatter. `sbdb_discovery.dart` holds the reader, the designation mapping, the adapter, the follow-up and the factory. The registry gained the shared turn, the shared wait read and the answer-status declaration, the discovery transport reads a 300 body, and `SbdbOrbitClient` joins the registry when given one.

## Decisions Made

See `key-decisions`. The proposals added here are unmeasured: the 2 to 64 character name bound, the 50 row cut, the 1000 entry reader bound, the refusal of `*` as a name character, and the 1 minute wait after a 400 or 405 on a discovery request.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] The registry could not share a queue or a wait with the orbit client, and HTTP 300 had no body**
- **Found during:** Task 1
- **Issue:** The plan says to route discovery through "the same SBDB queue/backoff as orbit refresh", but the registry owned its own per-service queue and wait, and the orbit client owned another. The registry also treated any non-200 as a failure with no body, and both transports read a body only for 200, while JPL's list is an HTTP 300 body.
- **Fix:** `CatalogueSearchOperation.answerStatuses` (300 on both JPL operations), `runExclusive` (a turn in the service's queue for a client that sends its own request), `blockedUntilOf`, public `recordTransportFailure`, and an `at` time on the reporting and reading calls; the discovery transport reads a 300 body within the byte limit; `SbdbOrbitClient` takes `sharedWith`, and the app composes it with the search's registry.
- **Files modified:** `catalogue_search_provider_registry.dart`, `orbit_provider_transport.dart`, `sbdb_orbit_client.dart`, `catalogue_observing_provider.dart`, and a 300-body case in `orbit_provider_client_test.dart`.
- **Committed in:** `ccc0658`

**2. [Rule 1 - Bug] A shared wait compared two clocks**
- **Found during:** Task 1, by `catalogue_orbit_integration_test.dart` and `observing_family_example_test.dart` in the app's own composition
- **Issue:** The first version recorded and read the shared wait with the registry's clock (the device clock) while the orbit client runs on an injected clock, so a wait the orbit client started outlived the clock it reads (`backingOff` instead of `malformed`; a test fixture reading `OrbitSolutionUnavailable`).
- **Fix:** The reporting and reading calls take the caller's own time (`at`), so a client stays consistent with itself. In production both are the device clock.
- **Verification:** both test files pass; the whole catalogue suite passes.
- **Committed in:** `ccc0658`

**3. [Rule 3 - Blocking] Supporting files outside the plan's lists**
- `catalogue_search_provider.dart` (production wiring), `catalogue_observing_provider.dart` (the shared registry), `orbit_provider_transport.dart`, the registry, `orbit_provider_client_test.dart`, `docs/catalogue-spec.md`, and in the website `source/manifest.json` plus four mirrors (the adapter and the orbit client are new, the registry and controller are refreshed) so the page can quote them.
- **Committed in:** `ccc0658`, `ca1da01`, `d98bb0e`

**4. [Process] The code of the two tasks was developed together**
- The adapter's exact path, name path and follow-up live in one file with one test file, so Task 1's commit carries the whole adapter, its tests, the shared queue and the contract text, and Task 2's commit carries the production wiring and the specification. The website commit is separate, as the plan requires.

**5. [Process] Not applicable or not run**
- No visible component: no React and TypeScript port, no screenshot, no narrow-width, 200% text, Red Mode, keyboard or screen-reader check. The page change is prose and a table; the site checks ran (console clean in headless Chrome), and no person looked at it. Commits are on `main`, where the orchestrator ran this sequential executor. No new package was added.

---

**Total deviations:** 5 (2 blocking, 1 bug, 2 notes)
**Impact on plan:** None on behaviour requested; items 1 and 2 are interface additions the plan's wording needed.

## Issues Encountered

- A first test of an orbit transport that throws a `StateError` showed an exception outside the transport contract escapes through the orbit client's fire-and-forget bookkeeping. That is unchanged from before this plan (the old queue had the same shape), so the test now checks the registry's turn on its own: a throwing turn releases the queue and hands its error to its caller.
- A first mutation run of "orbit not queued with search" only broke compilation; the mutation was rewritten so it exercises the test.

## Verification Results (actual)

| Command | Result |
| --- | --- |
| `flutter analyze lib/features/catalog/data/repositories/` | no issues |
| `flutter analyze lib/features/catalog` | 34 infos, the same count as before this plan, none in a file this plan added |
| `flutter test --no-pub test/features/catalog/data/repositories/sbdb_discovery_test.dart test/features/catalog/data/repositories/orbit_provider_client_test.dart` | 150 passed (61 new for the adapter, 89 for the orbit and transport harness, 1 of them new) |
| `flutter test --no-pub test/features/catalog` | 1,098 passed |
| Full `flutter test --no-pub` | 3,484 passed, 12 skipped, 0 failed |
| Mutation checks (each restored) | the orbit client not queued with search, ignoring the shared wait, not reporting a status, not reporting a transport failure, 300 not an answer status (name and exact), 300 starting a wait, list rows exact, exact always confirmed, follow ignoring its source, wildcard allowed, cursor allowed, row cap off, withheld entry not truncated, not-found complete, local priority off, version unchecked, interstellar sent whole, 300 body not read, oversize read as invalid: every one fails at least one test |
| `node website/scripts/sync-source.mjs` and `--check` | 137 copies match |
| `npx tsc --noEmit`, `npm run lint` | exit 0 |
| `npm run build`, `npm run build:turbo` | exit 0 |
| `npm run check`, `npm run check -- --http prod` | exit 0 (prod: pages 200, console and server log clean) |

## Known Stubs

None. SATCAT still reports `unsupported` until 18-07; that is the previous plans' declared state, not a stub in this plan's goal. No screen calls `SbdbDiscovery.follow` yet; the screen wiring is 18-09.

## Threat Surface

T-18-06 (tampering through an eager follow-up or an ambiguous input) is mitigated: a list is bounded and keeps ambiguity, a candidate is followed only through one explicit call that sends one validated designation and refuses anything else, a name is bounded and wildcard-free, and a designation that JPL's syntax or the orbit grammar does not allow is not sent. T-18-SC: no dependency was added.

No new network surface: both operations and the host were on the discovery allow-list from 18-04, no operation is cleared, and the only transport change is reading the body of an HTTP 300 for discovery requests within the existing byte limit.

## Open Evidence

- Fixture-only. Every answer is a synthetic fixture written from the documented JSON of SBDB API 1.3, read through a fake transport and the real gate. No JPL, Sesame, VizieR, ESA Gaia or CelesTrak request was made, and no Worker, R2 or D1 call. The list, single-object and not-found shapes, and the HTTP 300 status for a list, are taken from the service's documentation (the cached page of 2026-12-19) and are not confirmed by a live capture; a real answer that differs reads as `invalidResponse`, never as a miss.
- **Pending, owner-gated, and not invented here:** that `C/2025 R3` exists at JPL, and what a real `PANSTARRS` search returns (the representative production proof). The fixtures use made-up designations and names, and no orbit was invented for any of them. `C/2025 R3` appears only as a grammar vector for the typed text.
- The owner must still clear each operation by name (`jpl_sbdb_exact`, `jpl_sbdb_name`) before either can send. The existing approval of the native orbit lookup says nothing about them.
- The 2 to 64 character name bound, the 50 row cut, the 1000 entry bound, the refusal of `*` and the wait after a 400 or 405 are unmeasured proposals. Whether a name search past 100 KB happens in practice is unknown.
- Not done: any screen, screenshot or assistive-technology check (18-09), device timing, and a person's review of the new prose.

## Next Phase Readiness

18-07 can follow the same pattern for SATCAT and should join the CelesTrak stop record the way this plan joined the SBDB wait (the contract still lists those as two records). 18-09 can show `provenance` on a JPL row, read `denied` as the "not available" family state, read a truncated JPL answer as a refine-your-search line, and call `SbdbDiscovery.follow` when a candidate row is tapped.

## Self-Check: PASSED

Created files exist (`sbdb_discovery.dart`, its test, its two website mirrors); commits `ccc0658`, `ca1da01` and `d98bb0e` are on `main`.

---
*Phase: 18-extensive-catalogue-discovery-and-observing-details*
*Completed: 2026-12-25*
