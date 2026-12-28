# Phase 19 Plan 03: Ephemeris extension spike

Retrieved 2026-12-28 (UTC) from public pages only. No user or device coordinate, name or identifier was sent to any host. Every fetched source is listed with URL, retrieval date, byte count and SHA-256. The scratch copies live outside the repository in `/private/tmp/claude-501/s/219819141227/scratchpad/spike-fetch/` and are not committed.

Fetched sources (all retrieved 2026-12-28):

| Source | URL | Bytes | SHA-256 |
| --- | --- | --- | --- |
| NAIF `pck/` directory listing | https://naif.jpl.nasa.gov/pub/naif/generic_kernels/pck/ | 16,540 | `d1cffa4a68edf9b0c3f1cf3d8f83ebb7a5610e89fb4c3b12278ac0d0c872e36b` |
| `earth_000101_270325_261227.bpc` | https://naif.jpl.nasa.gov/pub/naif/generic_kernels/pck/earth_000101_270325_261227.bpc | 5,186,560 | `0aa0bca2fea3429ac88d4d967b7de6c5653ed82609cdecabb54321b942f1f626` |
| `earth_000101_270325_261227.cmt` (identical to `earth_latest_high_prec.cmt`) | https://naif.jpl.nasa.gov/pub/naif/generic_kernels/pck/earth_000101_270325_261227.cmt | 1,966 | `b1b70a5438c1618cf4143982bd52317c54033c68488ee515b1d7041f77c8c96b` |
| `earth_2026_260806_2126_predict.cmt` | https://naif.jpl.nasa.gov/pub/naif/generic_kernels/pck/earth_2026_260806_2126_predict.cmt | 8,182 | `b6261b78638d49d4ec18d11868974313e84434b2ded4de1bb14656b3e2c69589` |
| IERS Bulletin C (current is number 72) | https://hpiers.obspm.fr/iers/bul/bulc/bulletinc.dat | 1,528 | `310e172eadacacca3adf92cb9bd646fcc0d6320e35e996a106d2644ede3b52f0` |
| USNO `finals2000A.all`, whole file (Last-Modified 2026-12-24) | https://maia.usno.navy.mil/ser7/finals2000A.all | 3,785,756 | `71d2f74e5e987a245b6bf3af9444b7fc21d158c7f44d20127d3ab4f8a7d8af5d` |
| same file, header range `bytes=0-1879` | https://maia.usno.navy.mil/ser7/finals2000A.all | 1,880 | `9341d6d18dc71074664f85472f05ea24f6221a3983cbc56701cbbf356e6fd028` |
| same file, tail range (last 3,760 bytes) | https://maia.usno.navy.mil/ser7/finals2000A.all | 3,760 | `ecc78a2df0ec99991459fb407ee92d3b1d0413a6b4d01a4b0457926503c5738f` |
| BIPM CGPM 28th meeting, Resolution 5 (2026) | https://www.bipm.org/en/cgpm-2026/resolution-5 | 229,075 | `0ef55c619ea169040c8a4eaa7507c09cb03a9040f6bb25c8b48f04608bb44739` |

Deviation from the task text: Mechanism B asked for only the header and the last twenty rows of `finals2000A.all`. The last twenty rows are empty calendar placeholders (1 to 19 February 2028 carry a date and MJD but no values), so the last populated row could not be read from them. The whole public file was therefore fetched once; nothing beyond the file's own content was sent or kept in the repository.

## Constants and tests inventory

Search: `rg -n "2027, 2, 27|2027, 7|2027-02-27|2027-07-01|27 February 2027" lib test docs website/content scripts`, plus `rg -n "rotationEndUtc|verifiedUntil"` over `lib test scripts` to catch tests that read the constants instead of repeating the literal.

Constants (the two that must move together with any extension):

| Path | Line | Role |
| --- | --- | --- |
| `lib/features/astronomy/data/jpl_operation_coverage.dart` | 26 | constant: `rotationEndUtc = DateTime.utc(2027, 2, 27)`; line 29 `_effectiveRotationEnd` and line 70 take the earlier of it and `LeapSeconds.verifiedUntil` |
| `lib/core/engine/ephemeris/leap_seconds.dart` | 12 | constant: `verifiedUntil = DateTime.utc(2027, 7)`; doc comment lines 4 to 10 cite Bulletin C 72 and the 2027-07-01 date; lines 57 to 62 split verified and unverified |
| `lib/features/sky_map/sky_geometry.dart` | 52 | consumer: refuses positions at or after `rotationEndUtc` |

Tests that pin or read the dates:

| Path | Role |
| --- | --- |
| `test/features/astronomy/data/jpl_astro_engine_test.dart` | test boundary, literal `DateTime.utc(2027, 2, 27)` at line 185 and `DateTime.utc(2027, 7)` at line 205 |
| `test/features/astronomy/data/jpl_observing_ephemeris_test.dart` | test boundary, reads both constants (lines 163, 328, 730, 731; lines 205, 404, 586, 687 build a custom `JplOperationCoverage(rotationEndUtc: ...)`) |
| `test/features/astronomy/data/fixed_sky_observing_test.dart` | test boundary, ceiling is the earlier of the two constants (lines 372 to 374) |
| `test/features/sky_map/sky_map_test.dart` | test boundary, earlier of the two constants (lines 130 to 132) |
| `test/features/dashboard/presentation/widgets/moon_mini_card_test.dart` | test boundary, midpoint between the two constants (lines 309 to 339); skips its middle case when `rotationEndUtc` is not before `verifiedUntil` |
| `test/features/catalog/data/services/satellite_observing_test.dart` | test boundary, earlier of the two constants (lines 556 to 560) |
| `test/features/catalog/data/services/small_body_observing_test.dart` | test boundary, earlier of the two constants (lines 372 to 374) |
| `test/features/catalog/data/services/iss_pass_visibility_test.dart` | test boundary, earlier of the two constants (lines 383, 459 to 463) |
| `test/features/forecast/presentation/forecast_screen_test.dart` | literal `DateTime.utc(2027, 7)` and `DateTime.utc(2027, 7, 3)` at lines 344 to 381, 567 to 573 (a forecast cut-off, independent of the constants) |

That is eight test files that read the constants (one of them, `jpl_astro_engine_test.dart`, also repeats the literal) plus the forecast test with its own July 2027 literals; the plan text said seven. `test/features/events/domain/event_coverage_test.dart` (line 28, 2027-12) is far from both ends and does not pin them.

Scripts and generated references (ledger and fixture roles):

| Path | Role |
| --- | --- |
| `scripts/ephemeris/generate_phase11_topocentric_reference.py` | `SOURCES['eop']` pins the withdrawn `earth_000101_270227_261201.bpc` by URL, 5,172,224 bytes and SHA-256 `28a5b236...ff882`; `EPOCHS` last entry `2027-02-26T23:59:59Z`; `FINALS` pins the USNO revision 2026-11-26 (3,780,492 bytes) |
| `scripts/ephemeris/generate_phase11_event_reference.py` | line 75 event window `2027-02-25` ends the matrix |
| `scripts/ephemeris/generate_fixed_sky_reference.py` | line 76 `INSTANTS` ends `2027-02-20T05:00:00Z` |
| `docs/data/astronomy-phase-11-qualification.json` | ledger: `utcTai.endExclusiveUtc` 2027-07-01, `earthRotation.candidateEndExclusiveUtc` 2027-02-27, `maximumPolicyDut1Seconds` 0.9, `preTransitionPolicyEndsUtc` 2027-05-20 (BIPM CGPM 2026 Resolution 5), largest-angle cases at `2027-02-26T23:59:59Z` |
| `docs/data/astronomy-phase-11-event-qualification.json` | ledger: UTC policy limits (25 arcsec, 30 s) |
| `test/fixtures/ephemeris/phase11_topocentric_reference.json`, `phase11_event_reference.json`, `phase11_iers_ut1.json`, `fixed_sky_sofa_reference.json` | fixtures that end at the current limit |

Prose (must change with any extension):

| Path | Lines |
| --- | --- |
| `docs/astronomy-replacement.md` | 111, 159, 162, 164, 186 |
| `docs/runtime-contracts.md` | 635, 679, 682 |
| `docs/session-handoff.md` | 152 to 214 (domain JSON), 376 (withdrawn kernel record) |
| `website/content/planets-sky.mdx` | 246, 255, 329, 398, 516 (mirrored on the live website) |

## Mechanism A

Re-qualify against a newer dated NAIF Earth-orientation kernel.

Evidence (listing retrieved 2026-12-28, see the sources table):

| File | Bytes | Last-Modified | Predicted end encoded in the name and the comment |
| --- | --- | --- | --- |
| `earth_000101_270325_261227.bpc` (newest dated) | 5,186,560 | Mon, 28 Dec 2026 01:07:45 GMT (listed 2026-12-27 17:07) | 2027-03-25; comment: ET stop `2027 MAR 25 00:01:09.185 TDB`, which is 2027-03-25T00:00:00 UTC; last datum 2026-12-27 UTC; ITRF93; 1976 precession, 1980 nutation, Chebyshev degree 20 |
| `earth_latest_high_prec.bpc` | 5,186,560 | Mon, 28 Dec 2026 01:07:45 GMT | identical comment to the file above (an alias that is overwritten at each release) |
| `earth_2026_260806_2126_predict.bpc` | 19,169,280 | Sat, 08 Aug 2026 15:05:07 GMT | to 2126-11-03 but low accuracy: after the source file's predicts end (2026-11-02) the orientation is held constant, differing from the IAU Earth model by 1.5 to 5.6 milliradians (about 5 to 19 arcminutes). Not usable for an arcsecond claim. Rejected. |
| `earth_000101_270227_261201.bpc` (the file the Phase 11 fixtures pin) | HTTP 404 | none | withdrawn (confirmed again on 2026-12-28) |
| `earth_000101_270301_261203.bpc` (the replacement the plan expects) | HTTP 404 | none | also already superseded; do not plan against it |

Source limitation: NAIF replaces each dated kernel within days. Phase 11's pinned kernel is gone from NAIF and from the Internet Archive; `docs/session-handoff.md` line 376 records "a locally preserved copy that matches the pinned hash" but no copy was found under `/tmp` on this machine and its path is not recorded. The existing fixtures can be byte-reproduced only if that preserved copy is located and committed to durable storage (or the fixtures are regenerated against the new kernel). The new kernel above is retrievable now and its SHA-256 is recorded here; it should be preserved outside NAIF before it too is withdrawn.

Candidates: `rotationEndUtc` = 2027-03-25T00:00:00Z (exclusive end, +26 days over 2027-02-27). `LeapSeconds.verifiedUntil` unchanged, 2027-07-01 (A does not touch the time scale).

Evidence URL: the NAIF directory listing, `.bpc` and `.cmt` rows in the sources table.

Error bound: the same measured comparison as Phase 11. Predeclared limits in `docs/data/astronomy-phase-11-qualification.json`: 1 arcsec with measured IERS UT1, 20 arcsec with UTC as UT1 at a verified height, 25 arcsec with UTC as UT1 at the 0 m fallback, 25 arcsec against predicted orientation, 60 arcsec product display budget. The new kernel measures through 2026-12-27 and predicts 88 days to 2027-03-25, the same shape as Phase 11 (measured through 2026-12-01, predicted 88 days). The result is a measurement, not a bound, and only after the comparison is rerun.

Regeneration list: `generate_phase11_topocentric_reference.py` (new `SOURCES['eop']` URL, bytes and SHA-256, coverage fields, `EPOCHS` last entry, `FINALS` pin to a new revision because the file is republished weekly; the pinned revision is 2026-11-26, current is 2026-12-24 with 3,785,756 bytes), `generate_phase11_event_reference.py` (new event windows near the end and a new IERS archive), `validate_phase11_topocentric.dart`, `validate_phase11_events.dart`, both fixtures and `phase11_iers_ut1.json`, both Phase 11 ledgers in `docs/data`, `JplOperationCoverage.rotationEndUtc`, the tests above, the docs and website prose above, and `scripts/ephemeris/README.md` reproduction commands.

Recurring maintenance: every roll forward means the same list again, roughly every few weeks, since the kernel's predicted end is days to a few weeks ahead of its release. The app would ship a fixed limit that goes stale again.

## Mechanism B

A bounded UTC-as-UT1 policy to the leap-second verified limit.

Evidence:

1. IERS Bulletin C (Paris, 6 July 2026), number 72, is the current bulletin (Last-Modified 2026-07-06). It says "NO leap second will be introduced at the end of December 2026" and UTC-TAI = -37 s until further notice. No Bulletin C newer than 72 exists on 2026-12-28; Bulletin C 73 is the one that would speak to the end of June 2027 and the page says Bulletin C is issued every six months (expected January 2027, an inference from that cadence).
2. BIPM CGPM 28th meeting, Resolution 5 (2026), "On the technical actions needed to ensure the continuity of UTC": "decides that continuous UTC will become effective on 20 May 2027, the maximum value for the difference |UT1-UTC| will be 3 600 seconds (1 hour)". This changes the bound the policy rests on: the 0.9 second limit on |UT1-UTC| is a rule of UTC only until 2027-05-20. It is the date already recorded as `preTransitionPolicyEndsUtc` in `docs/data/astronomy-phase-11-qualification.json`.
3. USNO `finals2000A.all` (revision of 2026-12-24, 3,785,756 bytes, 20,137 rows with MJD 41684 to 61820): the last measured (`I`) UT1-UTC is on 2026-12-24 (-0.1148429 s), the first predicted (`P`) row is 2026-12-25, and the last row with values is 2027-12-31 (-0.3293133 s, formal uncertainty 0.0254096 s). Rows from 2028-01-01 to 2028-02-19 are empty. Predicted UT1-UTC and formal uncertainty: 2027-02-27 -0.1838575 s (0.0065737), 2027-03-25 -0.2193876 s (0.0086008), 2027-05-20 -0.2890048 s (0.0125040), 2027-07-01 -0.3061487 s (0.0151717). Largest magnitude from 2027-02-27 to 2027-07-01 is 0.3061487 s.

Candidates: `rotationEndUtc` = 2027-05-20T00:00:00Z (+82 days over 2027-02-27; the end of the date on which the 0.9 s rule holds, not a forecast). `LeapSeconds.verifiedUntil` = 2027-07-01 unchanged: no Bulletin C newer than 72 exists to move it. Under the resolution UTC-TAI would stay -37 s after 2027-05-20, but the resolution is not an IERS Bulletin C and its text does not say "no further leap seconds"; treating it as the time-scale source is an inference the owner would be accepting, not evidence retrieved. The effective geocentric and topocentric coverage ends at the earlier of the two constants, so positions end 2027-05-20 and the geocentric Moon phase ends 2027-07-01.

Error bound: worst-case hour-angle error of UTC used as UT1 = 0.9 s x 15.041 arcsec per second = 13.54 arcsec (the plan's 13.5). On the sky the separation is at most 13.54 arcsec times cos(declination). Against the existing combined limits: inside the 20 arcsec UTC verified-height limit; with the 6.07 arcsec fallback-height budget added it is 19.6 arcsec, inside the 25 arcsec UTC zero-height and predicted limits and the 60 arcsec display budget. Rise and set times keep the existing UTC allowance of 25 arcsec and 30 s from `astronomy-phase-11-event-qualification.json`; a 0.9 s clock error shifts a non-grazing event by about 1 s, and grazing geometry amplifies it as in Phase 11. The published prediction above shows the real error through 2027-07-01 is at most 4.6 arcsec (0.306 s), so 0.9 s is a conservative envelope, not an expected error. The claim is a stated bound, not a comparison against a kernel.

Recurring maintenance: none for the bound itself until 2027-05-20. After that date the rule no longer bounds |UT1-UTC| at 0.9 s, so a later extension cannot rest on this mechanism. A bound taken from the published IERS UT1-UTC prediction (reaching 2027-12-31 above) would need a recurring UT1 data source; that is a different mechanism from A, B and C, was not asked for, and is mentioned only so the owner knows the data exists.

## Mechanism C

A for the measured span, B beyond it.

Combined claim: positions and events are qualified from 2000-01-01 to 2027-03-25 by the measured comparison against the new NAIF kernel (Mechanism A: 1 arcsec measured, 25 arcsec predicted limits), and from 2027-03-25 to 2027-05-20 by the stated 0.9 s bound (Mechanism B: at most 13.54 arcsec).

Candidates: `rotationEndUtc` = 2027-05-20T00:00:00Z (the end of B). `LeapSeconds.verifiedUntil` = 2027-07-01 unchanged (same reasoning as B).

Evidence URL: the union of A and B (NAIF listing, `.bpc`, `.cmt`, Bulletin C 72, BIPM Resolution 5, USNO file), each pinned in the sources table.

Error bound: measured limits to 2027-03-25, then at most 13.54 arcsec to 2027-05-20.

Recurring maintenance: the one-time A work above (the same regeneration list) and the B wording. The measured span is the cost; the reach equals B alone (2027-05-20). Two claims appear in the ledgers, docs and website prose.

## Failing direction

Rule: if no mechanism has a candidate end later than 2027-02-27 backed by a fetched source, the spike result is no extension available now, and plan 19-09 must keep the current limits and document it.

Application: Mechanism A's end 2027-03-25 is backed by the fetched NAIF listing, `.cmt` and `.bpc` (later than 2027-02-27). Mechanism B's end 2027-05-20 is backed by the fetched BIPM Resolution 5 text, Bulletin C 72 and the USNO file (later than 2027-02-27). Mechanism C's end 2027-05-20 is backed by both. The condition for "no extension available now" is not met.

Caveats the owner should see with the Result line: A's source file will be withdrawn by NAIF within days to weeks, so the comparison cannot be reproduced later unless the file is preserved; B's reach stops at 2027-05-20 because the 0.9 s rule ends with the move to continuous UTC; no mechanism here carries rotation support past 2027-05-20, so D-20 is met for roughly three more months and then reopens.

Result: extension available: A, B and C

## Wheels

Directory for the downloaded wheels (new, empty before download, outside the repository): `/private/tmp/claude-501/s/219819141227/scratchpad/wheels-scratch/`. File URLs were taken from the official PyPI JSON metadata for each version (`https://pypi.org/pypi/<package>/<version>/json`; the JSON files are 31,864, 63,184 and 15,721 bytes, SHA-256 `39b4e30c...a9223`, `cb030faf...51453` and `c2871895...bea87`), all three files are listed as not yanked. Nothing is installed.

| Wheel | Bytes | SHA-256 computed on the downloaded file | Download URL |
| --- | --- | --- | --- |
| `spiceypy-8.2.0-cp314-cp314-macosx_11_0_arm64.whl` | 1,907,284 | `f356e910bc5a080a898e234c077cd7b500e29bd81215f8063d27698d48a6b55d` | https://files.pythonhosted.org/packages/f9/a0/402cd979a6cc5f6e285241646e539664cfb7ffaf1a72be5cc5a2f5ff79aa/spiceypy-8.2.0-cp314-cp314-macosx_11_0_arm64.whl |
| `numpy-2.5.4-cp314-cp314-macosx_14_0_arm64.whl` | 5,455,617 | `956555e0603a4d38019ae6925711cb9dc43195c076a928accf7ea5d50bddfe53` | https://files.pythonhosted.org/packages/d5/b2/c6ce165acffceb15a82c07b9cc77d391f86b3f379ba62911908ae5d34b91/numpy-2.5.4-cp314-cp314-macosx_14_0_arm64.whl |
| `pyerfa-2.0.1.5-cp39-abi3-macosx_11_0_arm64.whl` | 329,370 | `be1aeb70390dd03a34faf96749d5cabc58437410b4aab7213c512323932427df` | https://files.pythonhosted.org/packages/11/4a/31a363370478b63c6289a34743f2ba2d3ae1bd8223e004d18ab28fb92385/pyerfa-2.0.1.5-cp39-abi3-macosx_11_0_arm64.whl |

Machine observation only, not an approval: each computed digest and byte count equals the `scripts/ephemeris/README.md` table (section Phase 11 position reference) and the digest and size in the PyPI JSON metadata. The comparison against the human-readable PyPI version pages is the Task 2 owner checkpoint and has not been done.

## Tool install

Owner approval (Task 2, 2026-12-28): all three digests match both the official PyPI version pages and the `scripts/ephemeris/README.md` table. Before installing, the on-disk SHA-256 of each wheel was recomputed and still equals the approved value.

| Wheel | SHA-256 (approved, re-verified before install) |
| --- | --- |
| `spiceypy-8.2.0-cp314-cp314-macosx_11_0_arm64.whl` | `f356e910bc5a080a898e234c077cd7b500e29bd81215f8063d27698d48a6b55d` |
| `numpy-2.5.4-cp314-cp314-macosx_14_0_arm64.whl` | `956555e0603a4d38019ae6925711cb9dc43195c076a928accf7ea5d50bddfe53` |
| `pyerfa-2.0.1.5-cp39-abi3-macosx_11_0_arm64.whl` | `be1aeb70390dd03a34faf96749d5cabc58437410b4aab7213c512323932427df` |

Interpreter: Python 3.14.6 (`/opt/homebrew/bin/python3.14`), virtual environment `/tmp/astr-spice-validation` (not committed).

Install command, run from the wheel scratch directory, never from the network index:

```
/tmp/astr-spice-validation/bin/python -m pip install --no-index --no-deps wheels-scratch/*.whl
```

Result: `Successfully installed numpy-2.5.4 pyerfa-2.0.1.5 spiceypy-8.2.0`.

Smoke test, `python -c "import spiceypy, numpy, erfa; print(spiceypy.__version__, numpy.__version__, erfa.__version__)"`:

```
8.2.0 2.5.4 2.0.1.5
```

Toolkit check: `(spiceypy.__version__, spiceypy.tkvrsn('TOOLKIT'))` is `('8.2.0', 'CSPICE_N0067')`, which equals `EXPECTED_TOOLKIT` in `scripts/ephemeris/generate_phase11_topocentric_reference.py`. No other package was installed and nothing was fetched from the network in this task.
