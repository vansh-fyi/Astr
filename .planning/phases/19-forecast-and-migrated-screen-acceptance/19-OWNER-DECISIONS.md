# Phase 19 Owner Decisions

Ledger of owner answers. Every later gated task in this phase reads its row from this table and appends its own row here. A decision is never inferred from a missing row.

| Decision ID | Answer | Recorded by plan | Date | Evidence |
| --- | --- | --- | --- | --- |
| EPH-MECHANISM | bounded-utc-policy | 19-03 | 2026-12-28 | Mechanism B in `19-EPHEMERIS-SPIKE.md` (candidate `JplOperationCoverage.rotationEndUtc` 2027-05-20T00:00:00Z, `LeapSeconds.verifiedUntil` unchanged 2027-07-01, worst-case 13.54 arcsec). Spike Failing direction Result line: `Result: extension available: A, B and C`, so keep-current was not offered. |
| OPEN-3 | defaults: occurrence not shown | 19-06 | 2026-12-28 | Owner selected option `defaults` in the 19-06 Task 1 decision dialog (orchestrator AskUserQuestion). A rateable event row shows its visibility tag and viewing window only. |
| OPEN-5 | defaults: 24-hour times | 19-06 | 2026-12-28 | Same answer. Every event time on the row, the page examples and the tests is written in 24-hour form. |
| OQ-4A | informational | 19-07 | 2026-12-28 | Owner selected option `informational` in the 19-07 Task 1 decision dialog (orchestrator AskUserQuestion). A Moon phase event is its time only, with no visibility rating; it is built with `CelestialEvent.informational`. Equinoxes and solstices are informational in both options. |
| OPEN-8 | defaults: per-row note | 19-08 | 2026-12-28 | Owner selected option `defaults` in the 19-08 Task 1 decision dialog (orchestrator AskUserQuestion). A night without usable weather keeps its clear-sky tags with the note Clouds not included on each row (the Phase 18 precedent), not one section pill. |
| OPEN-9 | defaults: captions approved as written | 19-08 | 2026-12-28 | Same answer. Home empty: No events tonight. Forecast empty: No events in these seven nights. Forecast no-night: The sky does not get dark enough. Home no-night keeps its existing words The sky does not get dark enough tonight. |
| OPEN-10 | defaults: date column authored by the website page | 19-08 | 2026-12-28 | Same answer. The website page authors the date column's width, letter case and narrow form within tokens and states them as a proposal; the narrow acceptance width is 320 logical pixels. |
| OQ-2 | same words as Home; Weather unavailable pill beyond coverage | 19-13 | 2026-12-28 | Owner answered the 19-13 Task 1 decision dialog (orchestrator AskUserQuestion): the astronomical-state words are the same as Home, and the existing Weather unavailable pill is used beyond coverage. The owner did not supply a one-sentence sky-states page model entry; the page carries a drafted entry marked as a proposal for owner review. |
| OQ-3 | rate-all-covered | 19-13 | 2026-12-28 | Owner selected option `rate-all-covered` in the same dialog: every night that has usable weather is rated like Home, including nights plus 8 to plus 10; no separate rating-horizon cutoff. |
| OQ-5 | longitude: equal ecliptic longitude, geocentric; accepted proposals 5 degrees (Moon with a planet), 3 degrees (two planets), bodies Mercury to Neptune and the Moon | 19-17 | 2026-12-28 | Owner selected option `longitude` in the 19-17 Task 1 decision dialog (orchestrator AskUserQuestion). The owner wrote no custom limits or body list, so the plan's labelled proposals stand as the owner's accepted proposals: largest qualifying separation at the event 5 degrees for the Moon with a planet and 3 degrees for two planets; bodies Mercury, Venus, Mars, Jupiter, Saturn, Uranus, Neptune and the Moon. |

## Notes on EPH-MECHANISM

- Option chosen: B, a bounded UTC-as-UT1 policy to the leap-second verified limit. Plan 19-09 implements exactly this option and keeps the 0.9 second UTC rule as a stated bound, not a measured comparison.
- The bound rests on the 0.9 second limit of |UT1-UTC|, which holds only until 2027-05-20 (BIPM CGPM 28th meeting, Resolution 5, continuous UTC). A later extension cannot use this mechanism.
- `LeapSeconds.verifiedUntil` stays 2027-07-01: no IERS Bulletin C newer than number 72 existed on 2026-12-28. Treating the resolution as a time-scale source beyond that would be an inference, and plan 19-09 must not claim it.
- Mechanism A (re-qualifying against a dated NAIF kernel) was not chosen, so the withdrawn Phase 11 kernel does not need to be located for this phase.
