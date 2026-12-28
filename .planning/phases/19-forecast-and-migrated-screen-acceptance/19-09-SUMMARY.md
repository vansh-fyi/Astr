---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "09"
subsystem: ephemeris-coverage
tags: [jpl, earth-rotation, utc-as-ut1, coverage, ledger, d-20]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: "19-03 spike and owner row EPH-MECHANISM = bounded-utc-policy; 19-31 converted six suites to read the constants"
provides:
  - "JplOperationCoverage.rotationEndUtc 2027-05-20 (was 2027-02-27); LeapSeconds.verifiedUntil unchanged 2027-07-01"
  - "docs/data/astronomy-phase-19-extension.json, the ledger a test reads"
  - "scripts/ephemeris/check_ut1_utc_bound.py, the repeatable check of the 0.9 s bound"
affects: [19-32 narrative documents and pages, later plans that read the ends]

commits: 4
plan_head_before: 915c961e1123c25e2db30ef0882ef8ed765d23f4
plan_head_after: 2bcd5a7b78f0e04baa164fbeff3e74838fcf52bf

actuals:
  tokens: 6400
  tasks: 2
  commits: 4

tech-stack:
  added: []
  patterns:
    - "A published coverage end equals a ledger a test reads; a stated bound is recorded as a bound, not as a measurement"
    - "Unsupported-date tests derive their date from JplOperationCoverage.rotationEndUtc, two days past it so the whole local civil day lies beyond the end"

key-files:
  created:
    - docs/data/astronomy-phase-19-extension.json
    - scripts/ephemeris/check_ut1_utc_bound.py
    - test/features/astronomy/data/jpl_operation_coverage_ledger_test.dart
  modified:
    - lib/features/astronomy/data/jpl_operation_coverage.dart
    - test/features/astronomy/data/jpl_astro_engine_test.dart
    - scripts/ephemeris/README.md
    - docs/runtime-contracts.md
    - .gitignore
    - test/features/astronomy/data/fixed_sky_observing_test.dart
    - test/features/astronomy/data/jpl_observing_ephemeris_test.dart
    - test/features/catalog/presentation/observing_family_example_test.dart
    - test/features/catalog/presentation/screens/object_detail_screen_test.dart
    - test/features/dashboard/presentation/widgets/celestial_detail_sheet_test.dart
    - test/features/dashboard/presentation/widgets/conditions_card_test.dart
    - docs/data/observing-family-vectors.json
    - website/content/source/docs/data/observing-family-vectors.json
    - website/src/lib/astr-observing-family.ts

key-decisions:
  - "Implemented the owner's EPH-MECHANISM answer (B, bounded UTC-as-UT1) exactly: rotationEndUtc is the date continuous UTC takes effect, 2027-05-20, and no later; verifiedUntil does not move because no Bulletin C newer than 72 exists."
  - "The extension is recorded as a stated bound (13.54 arcsec, 19.6 arcsec with the height budget) against limits declared before in the Phase 11 ledger; it is not a comparison against a kernel and the ledger says so."

requirements-completed: []  # UX-02 stays open: D-20 reopens on 2027-05-20 and the narrative documents follow in 19-32

duration: 50 min
completed: 2026-12-28
---

# Phase 19 Plan 09: Extend the Earth-rotation end by the bounded UTC policy Summary

The topocentric end moves from 2027-02-27 to 2027-05-20 under the owner's bounded UTC-as-UT1 policy, so Upcoming events and Events of today no longer read "Date not supported" from late February. The claim is a stated 13.54 arcsec bound, not a measurement, and it is recorded in a ledger that a test compares with the constants.

## What changed

- `JplOperationCoverage.rotationEndUtc` is 2027-05-20T00:00:00Z. `LeapSeconds.verifiedUntil` stays 2027-07-01, as the plan and the owner row require (no Bulletin C newer than 72 on 2026-12-28; the CGPM resolution is not a time-scale source). Effective topocentric end 2027-05-20, geocentric Moon phase end 2027-07-01.
- `docs/data/astronomy-phase-19-extension.json` records the mechanism, both ends, three sources (USNO finals2000A 3,785,756 bytes, BIPM Resolution 5, IERS Bulletin C 72) with URL, retrieval date, bytes and SHA-256, the bound against the limits declared in `astronomy-phase-11-qualification.json`, and the maintenance.
- `scripts/ephemeris/check_ut1_utc_bound.py` (standard library only) verifies the finals file by byte count and SHA-256, requires every row before the end to carry UT1 minus UTC with magnitude below 0.9 s, and checks 0.9 s times 15.0410686 arcsec/s against the 20, 25 and 60 arcsec limits.
- `jpl_operation_coverage_ledger_test.dart` asserts both constants equal the ledger, the end does not pass the date the 0.9 s rule ends, the bound is inside the declared limits, every source carries URL, date, bytes and SHA-256, and the Phase 11 ledger and the withdrawn kernel's pinned hash are intact.
- `jpl_astro_engine_test.dart` derives its cutoff from the constant: the instant one microsecond before is supported through `getPositionForSite`, the end is refused with `AstronomyCoverageLimit.earthRotation`, and the geocentric Moon phase is checked at `verifiedUntil` minus one microsecond and at `verifiedUntil`.
- `docs/runtime-contracts.md` states the new end, the bound, the unmoved time-scale end and that D-20 reopens on 2027-05-20. `scripts/ephemeris/README.md` says how to repeat the check.

## Real verification

- `python3 -I scripts/ephemeris/check_ut1_utc_bound.py <finals file>`: `passed: true`, 19,861 rows checked, largest magnitude 0.8084178 s (1973-01-02), largest from 2027-02-27 to the end 0.2883456 s (2027-05-19), bound 13.54 arcsec, 19.6 with the height budget. The SHA-256 matched the spike's `71d2f74e...af5d`.
- `flutter analyze` on the two lib files and the two tests: no issues. `flutter analyze lib/features/astronomy`: one info, `comment_references` at `i_observing_ephemeris.dart:101`, not from this plan.
- `flutter test --no-pub` on the ledger test and `jpl_astro_engine_test.dart`: all passed.
- The plan's Task 2 command set (astronomy, catalogue services, Moon card, Sky Map suites): all passed after the test edits below.
- Pinned literal check: `rg -l 'DateTime\.utc\(2027, 2, 2[67]\)|DateTime\.utc\(2027, 7\)'` over the seven named suites returns nothing.
- Full `flutter test --no-pub`: 4172 passed, 30 skipped, 0 failed. Before the test edits it had five failures, all listed below.
- `cd website && node scripts/check-observing-families.mjs` and `npm run check`: all ok.
- Acceptance: no Phase 11 ledger or fixture appears in the task commits (`git show --stat` of each lists none of `astronomy-phase-11-*.json` or `phase11_topocentric_reference.json`).

Not run: the Python reference generators and the Dart Phase 11 validators (the bounded option adds no comparison, so there is nothing to regenerate); a run in the simulator; `dart format` (not needed, no machine-formatted file was touched in bulk).

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Suites that pinned an unsupported date by literal or by a 12-hour offset failed after the end moved**
- **Found during:** Task 2, full suite run.
- **Issue:** the plan expected the six 19-31 suites to pass without an edit. Two of them (`fixed_sky_observing_test.dart`, and `jpl_observing_ephemeris_test.dart`, which was never in 19-31's set) asked for a daily-events day 0 or 12 hours past the end. Greenwich keeps summer time in May, so the civil day containing the end starts an hour earlier and is partly supported; the old end fell on a winter midnight. Three more suites held 2027-03 dates that are now supported (`object_detail_screen_test.dart`, `celestial_detail_sheet_test.dart`, `conditions_card_test.dart`) and one held a 1 March 2027 vector (`observing_family_example_test.dart`).
- **Fix:** each unsupported-date case now uses `JplOperationCoverage.rotationEndUtc` plus two days (with hours where the test needed a time of day), so the whole local day lies past the end and the assertion shape is unchanged. The sheet test derives the expected transit text in Europe/London time instead of the literal "12:00".
- **Files modified:** the six test files above.
- **Commit:** 2bcd5a7b.

**2. [Rule 3 - Blocking] Observing-family vectors and the web port carry the end**
- **Found during:** the same run (`the committed vectors are what the app computes today`).
- **Issue:** `docs/data/observing-family-vectors.json` holds an "Unsupported date" case at 2027-03-01, now supported, and the website port holds `ROTATION_END = Date.UTC(2027, 1, 27)`. Neither file is in this plan's list and neither is in 19-32's list.
- **Fix:** moved the case to two days and 22 hours past the end (22 May 2027 22:00 UTC, Sydney), regenerated the vectors with `WRITE_OBSERVING_VECTORS=1` (only that case's two fields changed), ran `npm run sync` (one mirrored copy changed), and set `ROTATION_END` in `website/src/lib/astr-observing-family.ts` to `Date.UTC(2027, 4, 20)`. The website parity check passes.
- **Files modified:** `docs/data/observing-family-vectors.json`, `website/content/source/docs/data/observing-family-vectors.json`, `website/src/lib/astr-observing-family.ts`.
- **Commit:** 2bcd5a7b.

**3. [Rule 3 - Blocking] The new ledger was ignored by git**
- **Found during:** Task 1 staging (`docs/data/*` is ignored with an allowlist).
- **Fix:** added `!docs/data/astronomy-phase-19-extension.json` to `.gitignore`. Not in the plan's file list.
- **Commit:** f85ea97b.

**Total deviations:** 3 auto-fixed (1 bug, 2 blocking). **Impact:** no change to behaviour beyond the planned end; only tests, one vector case and one website constant followed the new end.

## Notes for later plans

- Plan 19-32: the old ends still appear in `docs/astronomy-replacement.md`, `docs/fixed-sky-qualification.md`, `docs/session-handoff.md`, `docs/observing-reference-inputs.md`, `docs/small-body-qualification.md`, `website/content/planets-sky.mdx` (lines 83, 246, 255, 329, 398, 516) and `website/content/components/moon-card.mdx` (line 83: its example says "on 15 March 2027 the Moon's rise and set are not supported", which is no longer true, so that sentence needs a date past 20 May). Plan 19-32's list does not name `website/src/lib/astr-observing-family.ts` or the observing-family vectors; they are already done here.
- `forecast_screen_test.dart` still holds its 2027-07 literals (a forecast cut-off, unrelated to the rotation end); it passed.
- D-20 is met only until 2027-05-20. After that date the 0.9 s rule no longer bounds |UT1 - UTC|; a later end needs a dated NAIF kernel comparison or a UT1 source. The spike noted the kernel `earth_000101_270325_261227.bpc` (byte count and SHA-256 in `19-EPHEMERIS-SPIKE.md`) is retrievable only for days.
- If IERS Bulletin C 73 appears (expected about January 2027), `LeapSeconds.verifiedUntil`, its source string, the ledger and the tests move together.

## Known Stubs

None.

## Threat Flags

None. T-19-10 is mitigated as the plan states: the end equals the end of the fetched evidence (the date the 0.9 s rule holds), the ledger records it and a test asserts the constants equal the ledger.

## Self-Check: PASSED

- Files exist: `docs/data/astronomy-phase-19-extension.json`, `scripts/ephemeris/check_ut1_utc_bound.py`, `test/features/astronomy/data/jpl_operation_coverage_ledger_test.dart`.
- Commits found in history: f85ea97b, 5941474c, 59b2e931, 2bcd5a7b.
