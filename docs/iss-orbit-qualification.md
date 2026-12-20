# ISS orbit element-age qualification (Phase 17, ISS-04)

Status: 2026-12-20. **Nothing is qualified. No ISS position or pass is computed by the app, and no score has been computed from a real capture.** Sections 1 to 3 were committed before any capture was compared; a failed rule is reported as a block, never loosened to make a result pass.

## 1. Scope

A result here is about one object: NORAD 25544, COSPAR 1998-067-A, with CelesTrak SGP4 element sets and the app's own `Sgp4Propagator`. It says nothing about any other satellite. The near-Earth class of [satellite qualification](satellite-qualification.md#3-predeclared-limit-rules) keeps its two-object rule and stays unqualified. Whether an ISS-only limit may be enabled under that rule is the owner's decision (plan 17-07).

## 2. Inputs

| Input | Content | Checked before use |
| --- | --- | --- |
| CelesTrak GP CSV, `CATNR=25544` | One SGP4 mean element set | NORAD number, COSPAR designator, `EPHEMERIS_TYPE` 0, TEME, Earth, UTC, value ranges, at most 16 KiB, SHA-256 |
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

```sh
python3 scripts/ephemeris/qualify_iss_orbit.py self-test
python3 scripts/ephemeris/qualify_iss_orbit.py compare --report
```

`self-test` uses synthetic bytes only: one synthetic arc is accepted and scored, and a changed identity, truncated input, unsupported frame, wrong units and a changed digest are refused. `compare --report` states that the verdict is pending and why.
