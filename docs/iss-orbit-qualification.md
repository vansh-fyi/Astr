# ISS orbit element-age qualification (Phase 17, ISS-04)

Status: 2026-12-20. **Nothing is qualified. No ISS position or pass is computed by the app, and no score has been computed from a real capture.** One element set and one NASA release are held; two more element capture dates are the minimum still missing. Sections 1 to 3 were committed before any capture was compared; a failed rule is reported as a block, never loosened to make a result pass.

## 1. Scope

A result here is about one object: NORAD 25544, COSPAR 1998-067-A, with CelesTrak SGP4 element sets and the app's own `Sgp4Propagator`. It says nothing about any other satellite. The near-Earth class of [satellite qualification](satellite-qualification.md#3-predeclared-limit-rules) keeps its two-object rule and stays unqualified. Whether an ISS-only limit may be enabled under that rule is the owner's decision (plan 17-07).

## 2. Inputs

| Input | Content | Checked before use |
| --- | --- | --- |
| CelesTrak GP CSV, `CATNR=25544` | One SGP4 mean element set | NORAD number, COSPAR designator (CelesTrak writes it `1998-067A`), `EPHEMERIS_TYPE` 0, TEME, Earth, UTC, value ranges, at most 16 KiB, SHA-256 |
| NASA/JSC TOPO public ISS OEM | States at four-minute steps over 15 days, closer in reboosts | COSPAR designator, Earth centre, EME2000, UTC, kilometres and kilometres per second, segment and usable intervals, manoeuvre comments, at most 8 MiB, SHA-256 |

A file that fails a check is refused whole. Truncation is detected from the final line end, the field count and the segment's stated start and stop.

The reference is an operator's projection of the orbit, updated about three times a week, not a reconstructed truth. Both inputs are compared on a developer machine only. Neither becomes an app feed through this work ([input ledger](observing-reference-inputs.md)).

## 3. Predeclared rules

**Element sets.** At least three, fetched at least 72 hours apart, each with its own bytes and its own epoch. A repeated element set counts once.

**Candidate windows.** 1, 2, 3, 5, 7, 10 and 14 days either side of the element epoch, inclusive. Age is the sample time minus the epoch.

**Samples.** Native OEM states only, inside each segment's usable interval. No interpolation enters the age criterion.

**Lead and lag.** Every sample keeps its release's creation time, file digest and fetch time. Where releases overlap, the one with the smallest lead or lag is used; on a tie the later release. A state more than 72 hours ahead of its release's creation is not used.

**Criterion.** `atan((d + U) / h) <= 0.25 degrees` at every counting sample within the window, for every element set held. `d` is the distance between the propagated and the reference position at the same UTC instant, `U` the reference position uncertainty in kilometres, `h` the perigee altitude of the element set (WGS72, radius 6378.135 km). The window chosen is the largest candidate that passes and is covered.

**Reference uncertainty.** `U` comes only from a stated NASA accuracy or covariance for the states used, or from other flight-dynamics evidence that bounds them. Differences between overlapping releases are reported as a diagnostic. They measure disagreement between projections, not error, and never serve as `U` on their own. With no bound, nothing qualifies, however small `d` is.

**Coverage.** A window is covered for an element set when counting samples run from the epoch to the window's end on both sides with no gap over eight minutes. At least three element sets must cover it on both sides.

**Manoeuvres.** A sample separated from the element epoch by a manoeuvre listed in any held OEM is reported with its difference and does not count, so the side is not covered past that point. An age limit found this way does not cover manoeuvres ([satellite qualification](satellite-qualification.md#7-open-gates)).

**Frames.** The OEM states (EME2000) and the SGP4 states (TEME) are compared in one Earth-centred frame at the same instant, using ERFA's IAU 1976 precession, IAU 1980 nutation and equation of the equinoxes. Before any score, that transform must agree within 0.01 km with a CSPICE route written separately, at control instants inside the Earth kernel's coverage, with the same Earth orientation on both sides. The Phase 16 implementation tolerances stay unchanged.

**Interpolation (pass timing only).** Never across a segment boundary, a manoeuvre or outside a usable interval. Before use it must reproduce withheld native samples within 0.1 km.

### What prevents qualification

Any one of these leaves ISS unavailable:

- fewer than three qualifying element sets;
- no candidate window covered on both sides by three element sets;
- a counting sample over the limit inside every covered window;
- no bound on the reference uncertainty;
- a failed input, frame or interpolation check;
- the right to use an input locally being withdrawn or unclear.

If the NASA files cannot support the measurement, work stops and the owner is asked (D-02). No limit is assumed.

## 4. Commands

Run from the repository root. Python's standard library and `curl` are enough.

| Command | What it does |
| --- | --- |
| `python3 scripts/ephemeris/qualify_iss_orbit.py self-test` | Synthetic bytes and a fake transport only: one synthetic arc is accepted and scored; a changed identity, truncated input, unsupported frame, wrong units, a changed digest and the request rules are checked |
| `python3 scripts/ephemeris/qualify_iss_orbit.py capture` | One GET to CelesTrak, then one to NASA, saved under `data/reference-cache/` (never committed) |
| `python3 scripts/ephemeris/qualify_iss_orbit.py capture --oem-only` | The NASA release only |
| `python3 scripts/ephemeris/qualify_iss_orbit.py inventory` | Reads the cache: what is held, what each element set's reference coverage reaches, and `captured`, `needs-capture` or `blocked` |
| `python3 scripts/ephemeris/qualify_iss_orbit.py compare --report` | States that the verdict is pending and why |

`capture` sends `User-Agent: Astr/1.0.0` and nothing personal, follows no redirect and retries nothing. It refuses before any request when the input ledger does not allow the use or when an element set was fetched less than 72 hours ago. A release saved less than 24 hours ago is not requested again: `capture` then fetches the element set alone, and `--oem-only` refuses. Any status but 200 ends the run and stops that source. To lift a stop, look into the answer, then add `"investigated": "<finding>"` to its entry in `data/reference-cache/manifest.json`.

## 5. Captures and due dates

| Fetched (UTC) | Source | HTTP | Bytes | SHA-256 |
| --- | --- | --- | --- | --- |
| 2026-12-20T16:42:26Z | `https://celestrak.org/NORAD/elements/gp.php?CATNR=25544&FORMAT=CSV` | 200 | 374 | `6263ee5c168943db27b6d01eafb08f46065c1f18d01557a94d8d0ff9c4222496` |
| 2026-12-20T16:42:50Z | `https://nasa-public-data.s3.amazonaws.com/iss-coords/current/ISS_OEM/ISS.OEM_J2K_EPH.txt` (created 2026-12-18T16:54:39Z, usable 2026-12-18T12:00 to 2027-01-02T12:00) | 200 | 717431 | `ffc7214b2db8a0b8560c06094478f857a6eed5d98293e9993070e0b84c17c183` |

Element values, epochs and anything computed from them stay in the cache.

The parser first expected the designator of the NASA file in the CelesTrak answer and refused it, which ended that run before the NASA request. The check was corrected, the held bytes pass it, and nothing was requested twice. No rule of section 3 changed.

**Due, run by hand. Nothing is scheduled.**

| Earliest | Recommended | Command |
| --- | --- | --- |
| 2026-12-21T16:43Z | 2026-12-22, then at least every second day | `python3 scripts/ephemeris/qualify_iss_orbit.py capture --oem-only` |
| 2026-12-23T16:43Z (second element set) | 2026-12-24 | `python3 scripts/ephemeris/qualify_iss_orbit.py capture` |
| 72 hours after the second (third element set) | 2026-12-28 | `python3 scripts/ephemeris/qualify_iss_orbit.py capture` |

Follow each with `inventory`. A release that is replaced before it is fetched is gone from that address, and the 72-hour lead rule then leaves a hole in the reference. NASA says past releases are archived on data.nasa.gov; that archive did not answer on 2026-12-20, so recovery from it is unproven. A date whose element set is not captured cannot be recovered from the query used here.

**Three element dates are the minimum, not enough for long windows.** The earliest release held starts on 2026-12-18T12:00, and coverage is needed on both sides of each epoch. The first element set reaches the 1-day window and no longer one. A window of W days needs three element sets with epochs at least W days after that start, each with releases saved until W days after its epoch. Keep capturing element sets every three days or more while longer windows are wanted.

## 6. Open gates

| Gate | State | Decides |
| --- | --- | --- |
| Element sets on three dates | 1 of 3 held | Owner runs the captures |
| Both-sided coverage of any window by three element sets | None | More captures |
| Bound on the reference uncertainty `U` | None held. The held release has no covariance block and states no accuracy | Owner (D-02) if none can be obtained |
| Manoeuvre times read from a release | Not built; the held release's comments list none, so their format is unseen | Plan 17-07 |
| Frame transform and its CSPICE control, SGP4 states from the app | Not built | Plan 17-07 |
| ISS-only entry under the two-object class rule | Not decided | Owner (plan 17-07) |

If `U` cannot be bounded, the measurement cannot qualify whatever the captures show. Asking NASA or finding flight-dynamics evidence early is worth more than waiting for the last capture.
