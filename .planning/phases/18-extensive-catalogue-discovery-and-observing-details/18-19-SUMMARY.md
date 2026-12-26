---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: 19
subsystem: catalogue-discovery
tags: [celestrak, satcat, name-cadence, sha-256, name-hold, jpl-sbdb, sesame, review-fix]

requires:
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: shared CelesTrak record, reportNotSent and Retry-After handling (18-07, 18-18)
provides:
  - a SATCAT name search counted in the durable CelesTrak record under a SHA-256 digest key (CelestrakOrbitClient.nameRecordKey), 12 hour cadence, at most 64 name records
  - CatalogueNameHold, a 5 minute, 16 entry in-memory hold for JPL SBDB and Sesame name answers
affects: [18-20, 18-21, discovery clearance, CelesTrak record]

actuals:
  tokens: 23700
  tasks: 3
  commits: 3

plan_head_before: 82f09f801f25f271655a98fbd59460318980a0a5
plan_head_after: a4e471e36a9b74f3ce0b5991e0984321ef9d9ea1

tech-stack:
  added: []
  patterns:
    - "a durable request count keyed by a digest of the person's text, never the text; the existing 12 hour prune covers it"
    - "an adapter-local in-memory hold that keeps only a match or a clean no match, never a failure, and reports zero bytes on a repeat"

key-files:
  created:
    - lib/features/catalog/data/repositories/catalogue_name_hold.dart
  modified:
    - lib/features/catalog/data/repositories/celestrak_orbit_client.dart
    - lib/features/catalog/data/repositories/satcat_discovery.dart
    - lib/features/catalog/data/repositories/sbdb_discovery.dart
    - lib/features/catalog/data/repositories/fixed_sky_discovery.dart
    - test/features/catalog/data/repositories/satcat_discovery_test.dart
    - test/features/catalog/data/repositories/sbdb_discovery_test.dart
    - test/features/catalog/data/repositories/fixed_sky_discovery_test.dart
    - docs/orbit-provider-contracts.md
    - docs/catalogue-spec.md
    - website/content/catalogue-paths.mdx

key-decisions:
  - "A name key is satcat:name: plus the lowercase hex SHA-256 of the trimmed, whitespace-collapsed, lowercased UTF-8 name; the record stays version 1 and an older build prunes the extra keys as ordinary satcat times"
  - "One helper (_countedKey) chooses the record key for admit, reportNotSent and reportNoAnswer, so a name request is forgotten exactly where a number is"
  - "A request with neither CATNR nor NAME is now refused by the record (policyUnavailable); before it was admitted uncounted"
  - "The hold sits in the adapters (read before the exchange, keep after it) rather than in the registry, so exact designations and follow cannot reach it by construction"

requirements-completed: [CAT-03, CAT-04]

duration: ~15min
completed: 2026-12-26
status: complete
---

# Phase 18 Plan 19: Durable name cadence and short name hold Summary

**A SATCAT name search is now counted in the same durable CelesTrak record as a number, under a SHA-256 digest, so the same name is asked once in 12 hours across a restart; JPL and Sesame name answers are repeated from a 5 minute, 16 entry in-memory hold.**

## Performance

- **Duration:** about 15 min (start 2026-12-26T04:55:37Z)
- **Tasks:** 3
- **Files modified:** 15 (11 authored, 4 regenerated website source mirrors; 1 created)

## Accomplishments

- WR-06 durable half. `CelestrakOrbitClient.nameRecordKey` (public static) gives `satcat:name:<64 hex>`. `admit` counts a NAME request under it with the same interval test, count-before-send write and refusals as a number. Before a new name key is added the record is cut to 63 name keys, oldest by time first (`maxNameRecords` = 64, a proposal). `_save` already prunes any `satcat:` key at 12 hours, so no new cleanup path exists. `reportNotSent` and the never-reached branch of `reportNoAnswer` forget a name key as they forget a number key; a timeout or an interrupted answer stays counted.
- The record never holds the typed text (asserted: a distinctive name appears in the stored text in no part, and exactly one new key of the digest form is present).
- WR-06 in-memory half. `CatalogueNameHold` (`kCatalogueNameHold` 5 minutes, `kCatalogueNameHoldEntries` 16, both labelled proposals) with `keyFor`, `read` and `keep`. `SbdbDiscovery` and `SesameDiscovery` read it before a name exchange and keep the result after it. `read` returns a copy with zero bytes, only inside the hold (absolute difference, so a clock set back does not extend it) and only for the same query key and mode; `keep` stores only `match` or `noMatch` with no cursor.
- Docs, the website page and the regenerated mirrors state the digest key, the 12 hour interval, the 64 record bound, the pause after a restart, the 5 minute and 16 entry hold and what is never held. None says the record holds a name.

## Task Commits

1. **Task 1 (tracer): count a satellite name search in the durable CelesTrak record** - `131e25f6` (fix)
2. **Task 2: repeat a JPL or Sesame name answer from a short in-memory hold** - `9c277e94` (fix)
3. **Task 3: docs, mirrors and website** - `a4e471e3` (docs)

Plan metadata (this SUMMARY, STATE.md, ROADMAP.md): left uncommitted on purpose; the plan says never to stage `.planning`, and the orchestrator commits tracking files.

## TDD evidence (failing first, then fix, then fix reverted)

**Task 1, red before the fix.** `nameRecordKey` was added first (a pure function the tests need to compile); `admit`, `reportNotSent` and `reportNoAnswer` were not yet changed. Eight new tests in `satcat_discovery_test.dart` were red, all on the planned assertion (for example the restarted name was sent, or the store held no record):
- `the same name is asked once in 12 hours, across a restart, whatever its case or spacing` (the tracer)
- `the in-memory repeat is not the only guard: a name its memory evicted is still not asked again`
- `the record holds a digest and none of the typed text`
- `a name record is pruned after 12 hours by the next write, with no other cleanup`
- `at most 64 name records are kept, the oldest dropped`
- `a name cancelled before it left is forgotten and asked at once`
- `a name with no connection before any answer is forgotten and waits 5 seconds; a timeout stays counted`
- `a request with neither a number nor a name is refused by the record, never sent`

**Task 1, green after the fix:** `satcat_discovery_test.dart` 79 tests pass; with `orbit_provider_client_test.dart`, `catalogue_orbit_integration_test.dart` and `iss_objects_route_test.dart` (unedited) the verify run is 283 tests, all passing.

**Task 1, name branch of `admit` reverted once more** (a name key admitted without counting, number branch kept): seven of the eight go red again (all but the neither-key refusal, which is the null branch of `_countedKey`). Fix restored from a saved copy afterwards.

**Task 2, red before the fix** (the hold class and the optional `now` parameters existed so the tests compile; the adapters' read and keep calls were absent): JPL `the same name inside 5 minutes sends one request, repeats the answer with zero bytes, and asks again after`, `a clean no match is held too, and a different text asks`, `an exact designation is never held, and a followed candidate sends one exact request each time` (red on its closing assertion that the name is still held), `at most 16 names are held, the oldest dropped`; Sesame `the same name inside 5 minutes sends one request and repeats the answer with zero bytes; after the hold it asks again`, `the same text as another family is a different name search and sends its own request`, `a clean no match is held, and a different text asks`, `at most 16 names are held, the oldest dropped`. The same eight went red when the read and keep calls were removed again after the fix.

**Task 2, green after the fix:** 130 tests in the two adapter files; the full verify command (adapters, satcat, search provider and search screen tests) 285 passed, 6 skipped.

**Guard check on the never-held tests.** They pass without the hold, so they could not show red that way. Mutating `keep` to accept any state (the `isUsable` guard removed) turned red the JPL `an outage, a rate limit, ...` and `a search cancelled before it left is never held` tests, the Sesame `a failure is never held` test and the hold-level `only a match or a clean no match without a cursor is kept` test (plus two older tests that depend on a 429 or Retry-After being asked again). The guard was restored.

TDD gate note: the plan is `type: execute`; red-then-green evidence is recorded above instead of a RED/GREEN commit sequence, as the plan's failing-first rule directs, within one commit per task.

## Edited existing tests (a name now counts)

Both in `satcat_discovery_test.dart`, group `one stop, one queue and one cadence with the orbit client`:
- `a stop that cannot be written is held in memory and written at the next call that can`: it relied on a name search counting nothing, so the write failure was set before the first request. The store now fails only from inside the scripted discovery handler (`writeFails = true` just before the 503 is returned), so the admit write succeeds and the status write is the one that fails.
- `a written finding lifts the stop for the search too`: it asked `testsat` twice. The first name reached CelesTrak and got a status, so it stays counted; the search after the lift asks `testsat two`.

No other test asked one name twice inside 12 hours and expected a second request. `orbit_provider_client_test.dart`, `catalogue_orbit_integration_test.dart`, `iss_objects_route_test.dart` and the existing exact-designation, list, 429 and follow tests pass without edits.

## Verification run

- `flutter analyze --no-fatal-infos` on the touched lib and test files: Task 1 exit 0 (remaining infos are older cascade and unawaited lints in satcat tests this plan did not write); Task 2 files: no issues found.
- Task 1 verify tests: 283 passed. Task 2 verify tests: 285 passed, 6 skipped.
- Full `flutter test --no-pub`: 3956 passed, 30 skipped, 0 failed (18-18 recorded 3933 passed, 30 skipped).
- `node website/scripts/sync-source.mjs` then `--check`: 150 source copies match. `catalogue_name_hold.dart` is not referenced by a source excerpt, so it has no mirror.
- Website chain, run one after another from `website/`: `npx tsc --noEmit` 0, `npm run lint` 0, `npm run build` 0, `npm run build:turbo` 0, `npm run check` 0, `npm run check -- --http prod` 0 (it starts a local `next start`; it contacts no deployed site).
- Acceptance criteria: `nameRecordKey` public static and matches `satcat:name:` plus 64 lowercase hex, two spellings give one key (tested); tracer sends zero requests for the repeated name after restart and one for a different name through the real client, registry and adapter (tested); store text holds no part of the typed name and at most 64 name keys after 70 searches (tested); both adapters read the hold only on the name path (checked in the two call sites: `SbdbDiscovery.search` returns early for an exact request and `follow` never touches it; `SesameDiscovery.search` has no key for a designation); a held answer reports 0 bytes (tested).
- Everything above is fixture or local evidence. No live call to Sesame, VizieR, ESA Gaia, JPL SBDB, CelesTrak, the Worker, R2 or D1 was made; the production registry still clears nothing and carries no contact string; nothing was published.

## Decisions Made

- The record key for all three policy calls comes from one helper, `_countedKey`: `CATNR` wins when both parameters are present, an invalid `CATNR` has no key (as before), and `NAME` is blank-checked so an empty name is not counted.
- The 64 name record cut happens only when a new name key is added (`sent == null`), so asking again after the 12 hours of a name already in the record cannot drop another name.
- The hold lives in the adapters, not the registry, so the "exact and follow never held" rule is structural, not a flag.
- A Sesame repeat carries the first spelling's `matchedText` (the typed input). Candidates are otherwise identical for the same normalised text; the row text a person sees comes from `displayName`. Left as is, noted here.

## Deviations from Plan

### Auto-fixed Issues

None needed as bug fixes. Notes on how the plan was carried out:

**1. [Process] Red run needed compiling stubs**
- The new tests call `nameRecordKey`, `SbdbDiscovery(now:)`, `SesameDiscovery(now:)` and `CatalogueNameHold`, which do not exist before the fix. `nameRecordKey` (a pure function) and the hold class with the optional `now` parameters were added first, with no behaviour change in `admit` or the adapters; the red runs above are in that state.

**2. [Test fix during Task 2] One test expectation of mine was wrong**
- `the same text as another family ...` first asserted the second family changes the candidate family. Sesame decides the candidate family from the record's own object type, so the assertion was removed; the test still proves the second family is its own request and its own hold entry.

**Total deviations:** 0 auto-fixed, 2 process notes. **Impact:** none on behaviour or scope.

## Issues Encountered

None. `dart format` was not run on the touched files (they are not formatted to its default width).

## Known Stubs

None.

## Threat Flags

None. T-18-21 (repeat name traffic) is mitigated by the durable digest key and proven with a real client, record and restart. T-18-22 (typed text on disk) is mitigated by storing only the digest; a test asserts no part of a distinctive name is in the stored text, and the docs state the digest is not secret-grade for a short common name. T-18-23 is mitigated by the 64 record cap and the existing 12 hour prune. T-18-24 is mitigated by the 16 entry, 5 minute hold that keeps no failure and reports zero bytes. T-18-SC: no package was added (`crypto` was already in `pubspec.yaml`).

## Open evidence

- A name key from an older build is read as one more satcat request time and pruned at 12 hours; this is by construction of the record's reader and was not run against an older build.
- Owner and device gated items named in the plan stay open and unplanned here: clearing and live-capturing the 8 discovery operations, the comet and asteroid SPK ID decision, TalkBack, VoiceOver and hardware Red Mode checks, and the others the plan lists. IN-03 and IN-04 stay deferred.
- No live service was contacted, so nothing here proves how CelesTrak treats a repeated name or what the hold means for a real provider's answer.

## Next Phase Readiness

Plans 18-20 and 18-21 remain. Nothing in this plan blocks them. User-visible consequence now documented: after a restart, or once the in-memory repeat evicted it, the same satellite name inside 12 hours reads as a pause (`rateLimited`, no Retry), as the same NORAD number already does, and a name that timed out also reads as a pause on Retry.

## Self-Check: PASSED

- Commits `131e25f6`, `9c277e94`, `a4e471e3` exist and are ancestors of HEAD; `git rev-list --count 82f09f80..HEAD` is 3 (before this SUMMARY, which is uncommitted).
- `lib/features/catalog/data/repositories/catalogue_name_hold.dart` exists; `nameRecordKey`, `_countedKey` and the two hold call sites are present.
- No file under `.planning/phases/19-forecast-and-migrated-screen-acceptance/` or `docs/next-steps.md` was staged or committed.

---
*Phase: 18-extensive-catalogue-discovery-and-observing-details*
*Completed: 2026-12-26*
