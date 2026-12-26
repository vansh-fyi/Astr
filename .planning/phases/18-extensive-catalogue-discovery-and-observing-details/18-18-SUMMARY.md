---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: 18
subsystem: catalogue-discovery
tags: [retry-after, rate-limit, celestrak, sbdb, provider-gate, review-fix]

requires:
  - phase: 18-extensive-catalogue-discovery-and-observing-details
    provides: provider registry, SBDB and SATCAT discovery, shared orbit-client queue and record (18-04, 18-06, 18-07)
provides:
  - parseRetryAfter (whole seconds or IMF-fixdate, bounded) and a discovery status callback that carries the stated wait
  - a registry that records each status once and lets the first stated wait replace the generic step
  - ICatalogueServicePolicy.reportNotSent (cancelled-before-sent is forgotten with no wait)
affects: [18-19, 18-20, 18-21, discovery clearance, CelesTrak record]

actuals:
  tokens: 10935
  tasks: 3
  commits: 3

plan_head_before: b68ce968d44ad37b42ea75971e26f21984086bdf
plan_head_after: e480d1bc1615b7a21f7a9742d09bb625d3a0c2cd

tech-stack:
  added: []
  patterns:
    - "status callback gains an optional second positional parameter (stated wait): additive, older fakes stay valid"
    - "a status is recorded once per exchange; a later report of the same status may only add a stated wait"

key-files:
  created: []
  modified:
    - lib/features/catalog/data/repositories/orbit_provider_transport.dart
    - lib/features/catalog/data/repositories/catalogue_search_provider_registry.dart
    - lib/features/catalog/data/repositories/celestrak_orbit_client.dart
    - lib/features/catalog/data/repositories/satcat_discovery.dart
    - test/features/catalog/data/repositories/orbit_provider_client_test.dart
    - test/features/catalog/data/repositories/sbdb_discovery_test.dart
    - test/features/catalog/data/repositories/satcat_discovery_test.dart
    - docs/orbit-provider-contracts.md
    - website/content/catalogue-paths.mdx

key-decisions:
  - "Digit count in a seconds Retry-After is counted after leading zeros are dropped; a longer run is clamped to 7 days without being parsed (so 999999999999 is a long wait, never a shortened one)"
  - "The first stated wait replaces the generic step for statuses that start a wait only; CelesTrak (stops on any non-200) and operation answer statuses ignore it"
  - "A stated zero or negative wait is treated as not stated at the registry too, not only in the transport"

requirements-completed: [CAT-03, CAT-04]

duration: ~60min
completed: 2026-12-26
status: complete
---

# Phase 18 Plan 18: Honour Retry-After and never-sent reports Summary

**A discovery response's own Retry-After (seconds or HTTP date, bounded) now holds the service through the real transport and registry, and a SATCAT request cancelled before it left is forgotten with no back-off.**

## Performance

- **Duration:** about 60 min (start time not recorded at dispatch; estimated from commit times)
- **Completed:** 2026-12-26
- **Tasks:** 3
- **Files modified:** 13 (9 authored, 4 regenerated website source mirrors)

## Accomplishments

- CR-02 fixed. `parseRetryAfter` reads whole seconds or an IMF-fixdate; zero, signed, fractional, listed, past-date, obsolete-form and garbage values are "no wait stated"; anything over 7 days is clamped; it never throws and never returns a zero or negative Duration. `HttpOrbitProviderTransport.get` and `.discover` both use it, `discover` reads the header with the status and hands the wait to the callback before the body is read.
- The registry's per-exchange `settle` records the status once (one notification, one ladder step, one policy write) and lets the first call that carries a stated wait set `blockedUntil` to the registry clock plus the wait, capped at 24 hours. A wait stated on a response that is then cancelled still counts.
- WR-02 fixed. `ICatalogueServicePolicy.reportNotSent` is called on a cancel after admission instead of an offline report. `CelestrakOrbitClient` forgets the count and starts no wait; `DeferredCatalogueServicePolicy` forwards it. A real offline answer still waits 5 s doubling to 15 min and un-counts; a timeout or broken answer stays counted.
- Docs, the website page and the regenerated mirrors state the changed behaviour; the full suite and all six website commands are green.

## Task Commits

1. **Task 1: Honour a stated Retry-After (CR-02), tracer** - `3aa3f7c8` (fix)
2. **Task 2: Report a cancelled never-sent request, not offline (WR-02)** - `4bb774a8` (fix)
3. **Task 3: Docs, mirrors, website** - `e480d1bc` (docs)

Plan metadata (this SUMMARY, STATE.md, ROADMAP.md): left uncommitted on purpose, because the plan's commit rules say never to stage `.planning` and to leave the SUMMARY unstaged.

## TDD evidence (failing first, then fix, then fix reverted)

The plan's tests use new symbols, so the red run needed compiling stubs first: a `parseRetryAfter` stub returning null, the `now` clock and two-argument callback signature on the transport, and a registry callback that still dropped the wait. The tests below were run in that state.

**Task 1, red before the fix (13 tests, all failing on the planned assertion, for example expected blockedUntil 13:00 but actual 12:01):**
- orbit_provider_client_test.dart: `a stated Retry-After (CR-02) a wait carried by the status callback holds the service, also when the exchange is then cancelled`, `... a wait stated only on the response replaces the generic step, with one notification and one increment`, `... a stated wait is capped at 24 hours`
- orbit_provider_client_test.dart: `discovery transport passes the stated wait to the status callback ...`, `the callback runs before the body is read, with the wait of a 300 that carries a header`, `a stated zero, a signed value and garbage reach the callback as no wait`, `an orbit request reads the same two forms with the same parser`
- orbit_provider_client_test.dart: `parseRetryAfter reads whole seconds ...`, `reads the HTTP date form ...`, `a huge value is clamped to 7 days ...`
- sbdb_discovery_test.dart: `HTTP 429 reads as rate limited, then nothing is sent while JPL asks for a wait` (edited to advance 61 s), `a Retry-After of an hour, read by the real transport, holds JPL for the hour (CR-02)` (the tracer), `a Retry-After given as an HTTP date is honoured through the real transport`

**Task 1, green after the fix:** 374 tests across the six files named in the plan's verify command, all passing.

**Task 1, fix reverted once more (registry hunk only, signatures kept):**
- Refinement branch of `settle` removed: red = `a wait stated only on the response replaces the generic step ...` and `HTTP 429 reads as rate limited, then nothing is sent while JPL asks for a wait`.
- Callback forwarding reverted to `settle(status, null)`: red = `a wait carried by the status callback holds the service, also when the exchange is then cancelled`.
- Both hunks restored afterwards (the committed file is the fixed one).

**Task 2, red before any lib change (satcat tests only need the test store hook):** `a search cancelled while its request is being counted is forgotten, with no wait (WR-02)` (the second search read a pause instead of a match), `three quick supersessions in a row start no wait at all (WR-02)`, `a supersession does not hold the element client back (WR-02)`.

**Task 2, green after the fix:** 518 tests (the whole `repositories` directory plus the integration, ISS route, prefix store and search provider tests), all passing.

**Task 2, call site reverted to `reportNoAnswer(offline)`:** red = the three satcat tests above plus `a service policy record forgets a request that was counted and then cancelled before it left`. The assertion in that last test was edited from "expects an offline report" to "expects exactly one `reportNotSent` with the exchange's own parameters and nothing in noAnswer or statuses"; the old assertion encoded the defect. Call site restored.

TDD gate note: the plan is `type: execute`, so the plan-level RED/GREEN/REFACTOR commit sequence does not apply; red-then-green evidence is recorded above instead (the plan's own failing-first rule), within one commit per task as the plan directs.

## Verification run

- `flutter analyze --no-fatal-infos` on the touched files: exit 0. The only remaining infos are in code this plan did not write (`prefer_const_declarations` at the existing `final CatalogueSearchOperation op` in orbit_provider_client_test.dart, and cascade and unawaited infos in older satcat tests).
- Task 1 verify tests: 374 passed. Task 2 verify tests: 518 passed. The test named `the app composition clears nothing` in catalogue_search_provider_test.dart passes.
- Full `flutter test --no-pub`: 3933 passed, 30 skipped, 0 failed.
- `node website/scripts/sync-source.mjs` then `--check`: 150 source copies match.
- Website chain, run one after another from `website/`: `npx tsc --noEmit` 0, `npm run lint` 0, `npm run build` 0, `npm run build:turbo` 0, `npm run check` 0, `npm run check -- --http prod` 0 (this starts a local `next start`; it contacts no deployed site).
- Everything above is fixture or local evidence. No live call to Sesame, VizieR, ESA Gaia, JPL SBDB, CelesTrak, the Worker, R2 or D1 was made; the production registry still clears nothing and carries no contact string.

## Decisions Made

- `parseRetryAfter` digit rule: the plan says "one to ten ASCII digits" and also that `999999999999` clamps to 7 days. These conflict if read literally, so leading zeros are dropped first, then a run longer than ten digits is clamped without parsing. A hostile long value is a long wait, never a shortened one.
- The registry also treats a non-positive stated wait as not stated, so a fake or other caller passing `Duration.zero` or a negative value cannot shorten the generic step.
- `_refineWait` only applies to statuses that start a wait: not 200, not an operation answer status (such as JPL 300), and not a service that stops on any non-200 (CelesTrak). Tests cover all three.

## Deviations from Plan

### Auto-fixed Issues

None needed as bug fixes. Notes on how the plan was carried out:

**1. [Process] Red run needed compiling stubs**
- The new tests reference `parseRetryAfter`, the `now` clock and the two-argument callback, which do not exist before the fix, so a literal red run would be a compile error. Signatures and a null-returning `parseRetryAfter` stub were added first, tests were run red, then the real implementation was written. Recorded above.

**2. [Test edit, not required] sbdb_discovery_test.dart `_Transport`**
- Its `discover` override type was widened to the two-argument callback. The plan said existing one-argument fakes need no edit, and that is true; the widening is harmless and was not needed. Fakes edited in total: `_FakeDiscovery` (handler type and `discover` callback type, as the plan expected), the forwarding `discover` helper of the discovery transport group (wraps its one-argument callback), `_FakePolicy` (gains `reportNotSent` and a `notSent` list), `_MemoryStore` (before-write hook), and the sbdb `_Transport` noted here. No other fake needed a change.

**3. [Scope note] A fourth website mirror changed**
- `sync-source` also regenerated `website/content/source/lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart`, stale since the CR-01 fix in commit 198b8d97. It is included in the docs commit; the check now passes.

**Total deviations:** 0 auto-fixed, 3 process notes. **Impact:** none on behaviour or scope.

## Issues Encountered

None. `dart format` was not run on the touched files: they are not formatted to its default width (many lines are over 80 characters), so a format pass would have rewritten unrelated lines.

## Known Stubs

None. The temporary `parseRetryAfter` stub existed only for the red run and was replaced before the first commit.

## Threat Flags

None. The new surface is parsing an untrusted header (T-18-19, mitigated by bounded parsing and vectors) and a durable-record write that only removes a key (T-18-20). T-18-18 is mitigated by the tracer test through the real transport and registry.

## Open evidence

- Owner and device gated items named in the plan stay open and unplanned here: clearing and live-capturing the 8 discovery operations, the comet and asteroid SPK ID decision, TalkBack, VoiceOver and hardware Red Mode checks, and the other items the plan lists. IN-03 and IN-04 stay deferred.
- No live service was contacted, so nothing here proves how JPL or CelesTrak really phrase Retry-After. The two forms are the documented HTTP ones.

## Next Phase Readiness

Plans 18-19, 18-20 and 18-21 remain. Nothing in this plan blocks them. The `ICatalogueServicePolicy` interface now has `reportNotSent`; any new implementer must provide it.

## Self-Check: PASSED

- Commits `3aa3f7c8`, `4bb774a8`, `e480d1bc` exist and are ancestors of HEAD.
- `parseRetryAfter` is a top-level function with two call sites (`get`, `discover`); `reportNotSent` exists on the interface, `CelestrakOrbitClient`, `DeferredCatalogueServicePolicy` and `_FakePolicy`; the cancel branch of `_run` calls it.
- No file under `.planning/phases/19-forecast-and-migrated-screen-acceptance/` or `docs/next-steps.md` was staged or committed.

---
*Phase: 18-extensive-catalogue-discovery-and-observing-details*
*Completed: 2026-12-26*
