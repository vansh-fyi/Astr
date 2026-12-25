# ISS orbit element-age qualification (Phase 17, ISS-04)

Status: 2026-12-25. **Nothing is qualified.** On 2026-12-25 the owner enabled a provisional ISS-only element age of 1 day in the app, by a recorded waiver of the third-capture rule ([section 9](#9-the-owners-provisional-iss-only-limit-2026-12-25)). The station's position and passes are computed inside it and the route says provisional. It is a decision, not a measurement, and no class limit exists: `SatelliteObserving.qualifiedElementAge` is empty. [Section 8](#8-amended-iss-only-criterion-preregistered-2026-12-25) is unchanged and its rule is still pending. Two element sets and one NASA release (fetched twice, byte-identical) are held. The first comparison ([section 7](#7-first-comparison-plan-17-07)) was blocked and stopped on the owner's decision (D-02). On 2026-12-25 the owner delegated that decision, and [section 8](#8-amended-iss-only-criterion-preregistered-2026-12-25) holds the amended criterion, preregistered before any score of its method was read. Sections 1 to 3 are unchanged and were committed before any capture was compared; a failed rule is reported as a block, never loosened to make a result pass.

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

*How the control is built (plan 17-07).* TEME to EME2000 does not use the Earth's rotation, so neither route reads an Earth orientation file or UT1, and "the same Earth orientation on both sides" holds trivially. The ERFA route multiplies the matrices of `eqeq94`, `nutm80` and `pmat76`. The CSPICE route defines the same IAU 1976 and 1980 models as its own parameterized dynamic frames, reads the nutation in longitude and the mean obliquity back out of CSPICE's rotation matrix, and forms the equation of the equinoxes itself. The control instants are every six hours across the held release, which lies beyond the coverage of the Earth kernel; that wording of the rule is moot for a route that needs no Earth kernel, and the 0.01 km limit is unchanged.

**Interpolation (pass timing only).** Never across a segment boundary, a manoeuvre or outside a usable interval. Before use it must reproduce withheld native samples within 0.1 km. The method was not fixed in advance: a cubic through two neighbours was tried first and missed the limit by more than an order of magnitude on any smooth stretch, so a degree-7 Hermite polynomial through the four nearest native states (position and velocity) is used. The limit did not change.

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
| `scripts/ephemeris/qualify_iss_orbit.py compare --report` | Replays the app's SGP4 (through `dart run scripts/ephemeris/validate_iss_orbit.dart`) for each pair of held element sets, checks the two frame routes, the replay against CSPICE `evsgp4` and the interpolation, applies the amended criterion of section 8 and prints one verdict: `qualified`, `blocked` or `pending`, with reasons and the next due captures. The verdict now comes from section 8; the section 3 comparison against the NASA release is still printed, as a diagnostic that decides nothing. Report fields added by section 8: `amendedRule`, `diagnosticPairs`, `oemSecondary`, `legacyOemRule` and `productionLimitEnabled`, which is false for every verdict. Exits 0 for any well-formed verdict and 1 for a failed tool or an unusable, missing or altered input. Run it with the interpreter that holds the pinned wheels of `scripts/ephemeris/requirements.txt`; without them the frame and replay checks are not run and the verdict says so |
| `... compare --require-qualified` | The same, and exits 1 unless a passing eligible window is recorded |
| `... compare --report --reference-uncertainty-km K --uncertainty-source "..."` | How the owner supplies a bound on the NASA `U` once a NASA accuracy, covariance or other flight-dynamics evidence exists. The two flags go together and the source text is printed. Nothing is read from the files automatically. The flags apply to the legacy NASA diagnostic only; the `U` of section 8 is fixed in the rule |

The report prints no element or state value, and no difference except a diagnostic angle per window that ignores `U` and qualifies nothing. Nothing derived from a capture is committed.

`capture` sends `User-Agent: Astr/1.0.0` and nothing personal, follows no redirect and retries nothing. It refuses before any request when the input ledger does not allow the use or when an element set was fetched less than 72 hours ago. A release saved less than 24 hours ago is not requested again: `capture` then fetches the element set alone, and `--oem-only` refuses. Any status but 200 ends the run and stops that source. To lift a stop, look into the answer, then add `"investigated": "<finding>"` to its entry in `data/reference-cache/manifest.json`.

## 5. Captures and due dates

| Fetched (UTC) | Source | HTTP | Bytes | SHA-256 |
| --- | --- | --- | --- | --- |
| 2026-12-20T16:42:26Z | `https://celestrak.org/NORAD/elements/gp.php?CATNR=25544&FORMAT=CSV` | 200 | 374 | `6263ee5c168943db27b6d01eafb08f46065c1f18d01557a94d8d0ff9c4222496` |
| 2026-12-20T16:42:50Z | `https://nasa-public-data.s3.amazonaws.com/iss-coords/current/ISS_OEM/ISS.OEM_J2K_EPH.txt` (created 2026-12-18T16:54:39Z, usable 2026-12-18T12:00 to 2027-01-02T12:00) | 200 | 717431 | `ffc7214b2db8a0b8560c06094478f857a6eed5d98293e9993070e0b84c17c183` |
| 2026-12-25T03:41:02Z | `https://celestrak.org/NORAD/elements/gp.php?CATNR=25544&FORMAT=CSV` | 200 | 373 | `84e4cea88e5aeb46895fca41c88f3bf0512b4752e8c41e0a15253f607b776a0e` |
| 2026-12-25T03:41:03Z | `https://nasa-public-data.s3.amazonaws.com/iss-coords/current/ISS_OEM/ISS.OEM_J2K_EPH.txt` | 200 | 717431 | `ffc7214b2db8a0b8560c06094478f857a6eed5d98293e9993070e0b84c17c183` |

The NASA file of 2026-12-25 is byte-identical to the one of 2026-12-20 and still carries the creation date 2026-12-18T16:54:39Z, so the second fetch added no new release. Element values, epochs and anything computed from them stay in the cache.

The parser first expected the designator of the NASA file in the CelesTrak answer and refused it, which ended that run before the NASA request. The check was corrected, the held bytes pass it, and nothing was requested twice. No rule of section 3 changed.

**Due, run by hand. Nothing is scheduled.**

| Earliest | Recommended | Command |
| --- | --- | --- |
| 2026-12-28T03:41:02Z (third element set; the first the amended rule of section 8 can count) | On or just after that time | `python3 scripts/ephemeris/qualify_iss_orbit.py capture` |
| At least 3 days after each further element set | One element set at a time, never on the date of the previous one | `python3 scripts/ephemeris/qualify_iss_orbit.py capture` |
| Only when NASA has published a newer file | An unchanged file adds nothing | `python3 scripts/ephemeris/qualify_iss_orbit.py capture --oem-only` |

Follow each with `inventory`. A release that is replaced before it is fetched is gone from that address, and the 72-hour lead rule then leaves a hole in the reference. NASA says past releases are archived on data.nasa.gov; that archive did not answer on 2026-12-20, so recovery from it is unproven. A date whose element set is not captured cannot be recovered from the query used here.

**Three element dates are the minimum, not enough for long windows.** The earliest release held starts on 2026-12-18T12:00, and coverage is needed on both sides of each epoch. The first element set reaches the 1-day window and no longer one. A window of W days needs three element sets with epochs at least W days after that start, each with releases saved until W days after its epoch. Keep capturing element sets every three days or more while longer windows are wanted.

## 6. Open gates

| Gate | State | Decides |
| --- | --- | --- |
| Element sets on three dates | 2 of 3 held | Owner runs the captures |
| Counting evidence under section 8 | None before the capture of 2026-12-28T03:41:02Z or later | More captures |
| Bound on the reference uncertainty `U` | For the NASA release (section 3): none held; it has no covariance block and states no accuracy. For the amended method: stated by section 8 as a judgement, open to owner review | Owner |
| Manoeuvre times read from a release | Built: a comment naming a manoeuvre must carry a UTC time or the release is blocked, and the start of every segment after the first counts as one. The held release lists none, so the real comment format is still unseen | Review when a release lists one |
| Frame transform and its CSPICE control, SGP4 states from the app | Built and run (section 7); passes | Closed for the held data |
| A held element set inside the shortest window | Fails before any reference uncertainty is added (section 7). Superseded for counting by section 8 and kept as a diagnostic | Section 8 |
| ISS-only entry under the class rule | Enabled provisionally on 2026-12-25 by the owner's waiver (section 9): 1 day either side of the epoch, not qualified. The section 8 rule still decides qualification; plan 17-07 Task 3 (a qualified entry) is unrun | Owner, then the section 8 evidence |
| Product wording of the 2.0 degree error | The route says Provisional orbit accuracy and Times are approximate. No error figure is shown, because none is measured. Open for the qualified limit, whose wording must carry the stated error | Plan 17-07 Task 3 |

If `U` cannot be bounded, the measurement cannot qualify whatever the captures show. Asking NASA or finding flight-dynamics evidence early is worth more than waiting for the last capture.

## 7. First comparison (plan 17-07)

Run 2026-12-20 on the one element set and the one NASA release held (section 5). Nothing below is a measured limit.

**Checks that ran and passed**

| Check | Result |
| --- | --- |
| Two frame routes (ERFA matrices and CSPICE dynamic frames), 60 instants and three directions | Agree within 0.01 km |
| App SGP4 (Dart, `Sgp4Propagator`) against CSPICE `evsgp4` on the held element set, TEME state | Within the Phase 16 limits of 0.01 km and 1e-5 km/s |
| Interpolation reproducing withheld native samples, degree 7 | Within 0.1 km |
| `qualify_iss_orbit.py self-test` | 76 checks without the pinned wheels, 77 with them |

**Verdict: blocked.** Three reasons, each sufficient:

1. **Element sets.** 1 of the 3 required on distinct dates is held. The second and third element sets are due from 2026-12-23 and 2026-12-26, and a new release from 2026-12-21.
2. **Reference uncertainty.** The held release has no covariance block and states no accuracy, so no `U` can be formed ([section 3](#3-predeclared-rules)).
3. **The shortest window fails by itself.** For the held element set, the worst counting sample inside the 1-day window is over 0.25 degrees even with `U` set to zero. The rule requires every element set to pass, so further captures cannot lift this window and the longer windows are no better. The comparison found this; it was not assumed. The error is small before the epoch and grows after it, as expected for a forecast from mean elements. The limit is tight for the ISS: at a perigee near 410 km, 0.25 degrees is under 2 km.

Reasons 2 and 3 are the cases named in D-02: an inadequate reference, and no eligible window passing. Work stops there and the owner decides. Plan 17-07 was resolved as **hold**: no limit is assumed, the ISS stays unavailable and no age limit enters the app. Hold is not an authorisation to enable an ISS-only entry.

**What this comparison could not show.** Any window longer than 1 day (the held release starts on 2026-12-18T12:00 and each side must be covered); whether the failure repeats on other element sets; anything about manoeuvres (the release lists none); the true error of the reference.

**To resume.** (1) Keep the manual captures of section 5. (2) Ask NASA/JSC TOPO, or find flight-dynamics evidence, for an accuracy or covariance of the OEM states, then pass it with `--reference-uncertainty-km` and `--uncertainty-source`. (3) Decide with the owner whether the 0.25 degree bar, set for half the product bar and for orbits much higher than the ISS, is the right criterion for a low orbit, or whether launch predictions stay withheld. A change to the rule must be written here, before the next score is read, or not made. (4) Run `compare --report` after each capture and `compare --require-qualified` before any app change. (5) Only a recorded pass and the owner's ISS-only authorisation allow plan 17-07 Task 3.

Step (3) was taken up on 2026-12-25 and is written in [section 8](#8-amended-iss-only-criterion-preregistered-2026-12-25).

## 8. Amended ISS-only criterion (preregistered 2026-12-25)

This section was committed before the method it describes was run on any held data. Nothing in sections 1 to 3 changed.

### 8.1 Why

D-02 stopped the work on two facts: the NASA reference has no stated bound, and the 0.25 degree bar (set for orbits much higher than the ISS and as half of the product bar) is under 2 km at an ISS perigee near 410 km. The owner delegated the decision on 2026-12-25, and plan 17-07 allowed a rule change written before the next score is read. This section is that writing.

### 8.2 Seen first

Before this section was written, these were seen, without any value being kept here:

- the first comparison of plan 17-07: the first held element set against 0.25 degrees in the 1-day window, and the diagnostic angles of the longer windows;
- a comparison of the held element sets with the live readings of two public ISS trackers on 2026-12-25, for a set about 16 hours old and one about 5 days old;
- the finding that the second NASA capture equals the first;
- how long after its own epoch each of the two held element sets was fetched, known when the freshness cap of 8.4 was chosen.

The constants below were therefore set after seeing those results. The first and second element sets cannot qualify anything. Only data not used to set the rule may: a truth set fetched on or after 2026-12-28T03:41:00Z, which means the third capture and later ones. Values are not repeated here (section 4), and `compare --report` reproduces the diagnostics locally.

### 8.3 Criterion

ISS only (NORAD 25544). No other object or class changes. `atan((d + U) / h)` is at most 2.0 degrees at every sample of every counting pair, where `d` is the distance between the two propagated positions at the same UTC instant, `U` is 2.0 km (8.4) and `h` is the WGS72 perigee altitude of the element set being propagated (radius 6378.135 km, as in section 3).

Derived from use: the page tells an observer when and where to look for a bright point that crosses the sky in minutes. 2.0 degrees is about 14 km at the ISS perigee, about 1.8 s of travel at about 7.7 km/s, and about a thumb's width at arm's length. It is looser than the 0.5 degree product bar in [satellite qualification](satellite-qualification.md) sections 3 and 5, so the validity wording must carry the stated error when a limit is enabled (plan 17-07 Task 3). The 0.25 degree rule stays in the report as a diagnostic that decides nothing.

### 8.4 Method: a later fresh element set as the reference

| Term | Meaning |
| --- | --- |
| Older set | The earlier element set of a pair, propagated forward |
| Truth set | A later element set that is fresh: fetched at most 24 hours after its own epoch |
| Truth instants | The truth set's epoch plus or minus 6 hours, every 5 minutes |
| Distance | Both sets are propagated with the app's SGP4 (the Dart replay) to TEME at the same instant, so no frame transform is needed. The SGP4 against CSPICE control of section 7 still runs |
| Signed sides | The forward sample: the older set at positive age against the truth set near its epoch. The backward sample: the later set propagated back to the older set's epoch, at negative age, with the older set as truth, so the older set must be fresh too |

`U` = 2.0 km is a stated bound, not a NASA statement and not read from any file. A set about 16 hours old agreed with a live display to well inside it, and truth is used only within 6 hours of its epoch. The live display may share the CelesTrak feed, so that is agreement and not independence. 2.0 km is a judgement with margin; it uses about a seventh of the 14 km budget, and the report says so. It cannot be changed from the command line: the `--reference-uncertainty-km` flag applies only to the legacy NASA diagnostic.

### 8.5 Refusals

Each is reported with its reason and counts nothing:

- the truth set is not later than the older set;
- the truth set was fetched on the same UTC date as the older set;
- the truth set was fetched less than 72 hours after the older set;
- the truth set was older than the 24 hour cap at its fetch;
- the older set was older than the cap at its fetch (no backward truth);
- either propagation returns no state;
- a manoeuvre listed in a held release lies between the two epochs widened by 6 hours (reported, not counted).

### 8.6 Counting and windows

A pair counts only if its truth set was fetched on or after 2026-12-28T03:41:00Z. Every other valid pair is a diagnostic: its angle is printed, and it never counts and never vetoes.

Candidate windows stay 1, 2, 3, 5, 7, 10 and 14 days. A window fails, and so do all longer ones, if any sample of a counting pair with absolute age inside it exceeds the limit. A pair passes when every one of its samples, on both signs, is within the limit. A window is supported when the counting pairs that pass and reach that age on both signs (the largest absolute sample age on each sign is at least the window) involve at least three distinct element sets. Counted element sets are on distinct dates at least 72 hours apart. The window chosen is the largest supported window that has not failed.

Stated assumption: error does not shrink with age between measured ages, so a window shorter than a pair's age rests on the far end of that pair. With captures 72 hours apart the shortest pair is about 3 days old, a transient between pair ages is not seen, and manoeuvres are not covered.

### 8.7 NASA OEM, secondary only

A fresh release is one created on or after 2026-12-28T03:41:00Z. Without one the check reads "not run". With one, the legacy comparison runs on fresh releases alone, and its diagnostic angle (no `U`, since NASA states none) must not exceed 2.0 degrees inside the chosen window (the 1-day window if none is chosen). A failure blocks. It never qualifies and never supplies `U`.

### 8.8 Verdicts

| Verdict | When |
| --- | --- |
| Qualified | A window is chosen, every control passed and the secondary check did not fail |
| Blocked | An input, right, control or the secondary check failed; or the counting pairs involve at least three distinct element sets and no window is chosen. That is a statement about the evidence on hand; the next capture is scored the same way, and D-02 stays with the owner |
| Pending | Otherwise |

### 8.9 Unchanged

Three element sets on distinct dates at least 72 hours apart; both signed sides; the candidate windows; the manoeuvre rule; the owner's ISS-only scope; the frame, SGP4 against CSPICE and interpolation controls; every limit of section 6.

### 8.10 Not done

No product age limit exists. `SatelliteObserving.qualifiedElementAge` stays empty and the ISS route keeps showing `--:--` with the orbit-accuracy pill. Enabling is plan 17-07 Task 3, only after `compare --require-qualified` records a pass and the owner authorises the ISS-only entry.

### 8.11 Change control

A change to 2.0 degrees, `U`, the 24 hour cap, the 6 hour and 5 minute instants, the cutoff, the windows or the support rule is written here before the next score is read, or not made.

### 8.12 Status

Run 2026-12-25, after the rule and the tool were committed, on the held cache and with no network request. Counts and pass or fail only; no angle or distance is kept here (section 4).

| Item | Result |
| --- | --- |
| Element sets held | 2 |
| NASA releases held | 2 files, byte-identical, none created on or after the cutoff |
| Counting pairs | 0 |
| Diagnostic pairs | 1: the first set against the second. It lies outside the 2.0 degree limit; it is reported, counts nothing and vetoes nothing |
| Refused pairs | 0 |
| Frame routes against each other | Pass |
| App SGP4 against CSPICE `evsgp4`, both element sets and the amended replay | Pass |
| Interpolation of withheld native samples | Pass |
| Secondary NASA check | Not run |
| Verdict | Pending |
| `productionLimitEnabled` | false |

The next earliest element capture is 2026-12-28T03:41:02Z; the first pair that can count needs it. No production limit is enabled, `SatelliteObserving.qualifiedElementAge` is empty, and plan 17-07 Task 3 stays unrun.

## 9. The owner's provisional ISS-only limit (2026-12-25)

Sections 1 to 5, 7 and 8 above are unchanged and still say what was written when they were committed. Where section 8.10 and the section 8.12 status say no limit is enabled, this section supersedes them in part: from 2026-12-25 one provisional limit is enabled. They are not edited.

### 9.1 The decision

On 2026-12-25 the owner was offered two options: wait for the third capture (earliest 2026-12-28T03:41:02Z) and a recorded pass of the section 8 rule, or turn the station's predictions on now with a stated limit. The owner chose the second, in these words: "option 2, turn it on now with a 1 day limit". The rule that a limit waits for a third capture is knowingly waived for this one limit. It is recorded as decision D-02 of plan 17-07, taken by the owner.

### 9.2 What is enabled

- NORAD 25544 only, bound at the one preparation boundary of `SatelliteObserving` to the station's Astr ID, a solution ID that begins with `25544@`, the provider `celestrak-gp`, schema 1 (which fixes the CelesTrak GP CSV columns and the SGP4 ephemeris type) and the near-Earth class. Any other object, NORAD number, provider, schema or class keeps its refusal.
- 1 day either side of the element epoch, inclusive on both sides. One microsecond beyond is refused as out of window.
- The prediction horizon is the earliest of the limit, the verified UTC and Earth rotation data and the 10 day search cap, and the result names which. With a fresh set that is about the next 24 hours minus the set's age.
- `SatelliteObserving.qualifiedElementAge` stays empty, so no class is qualified. The limit is a separate constant, `provisionalElementAge`, with one key. The test-only injection constructor carries nothing of it.
- The requests are the one existing CelesTrak query for the station (`CATNR=25544`, `FORMAT=CSV`), single flight, the 2 hour cadence and the durable stop after any refusal. The automatic retry after a 500 or 503 stays off (investigation only), and no repository, client or transport changed.

### 9.3 The evidence, and what it is not

The support is anecdotal and was seen before this decision (section 8.2): a set about 16 hours old agreed closely with a live ISS tracker, and a set about 5 days old had drifted by an amount seen in the along-track timing. The tracker may share CelesTrak's feed, so that is agreement and not independence. There is no counting pair, no independent reference and no measured error. No value from either reading is kept here (section 4).

### 9.4 What is claimed and what is not

Claimed: the owner decided to enable a 1 day limit for the station, and the app says so on the route.

Not claimed: that the limit is qualified under section 3 or section 8; that there is counting evidence; that the 2.0 degree criterion holds at 1 day; that manoeuvres are covered; that any error figure is known. The route shows no error figure because none is measured.

### 9.5 What stays pending

The section 8 rule, unchanged. The third capture, earliest 2026-12-28T03:41:02Z, still happens, followed by `inventory` and `compare --report`. The report's `productionLimitEnabled` field means a limit enabled by a recorded qualified pass. It stays false, and its name predates the waiver. The CelesTrak permission for a retry after a server error is still open.

### 9.6 If the evidence fails

If the first counting evidence blocks the 1 day window, or the section 8 verdict is blocked, the provisional limit is narrowed or removed in the next app change, and this section records it. Removal returns the route to its unavailable state. Whether to narrow, remove or amend the rule is the owner's decision under D-02 and is not made here. If the rule passes, a qualified entry replaces the provisional one under plan 17-07 Task 3, and the provisional wording is removed in the same change.

### 9.7 What a person sees

For the station, inside the day: the next likely visible pass, the live position and the pass list, one quiet pill under the next pass reading Provisional orbit accuracy, a middle dot, Times are approximate, and under Orbit details the orbit epoch, the time it was fetched and the note that station manoeuvres can shift pass times. Beyond a day from the set's epoch: `--:--` with Orbit data too old. Every refusal and every other object are as before, and no sentence promises an update.
