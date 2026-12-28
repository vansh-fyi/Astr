---
phase: 19-forecast-and-migrated-screen-acceptance
plan: "32"
subsystem: documentation
tags: [docs, earth-rotation, weather-window, d-20, d-11, d-13]
status: complete

requires:
  - phase: 19-forecast-and-migrated-screen-acceptance
    provides: "19-09 ledger docs/data/astronomy-phase-19-extension.json (rotation end 2027-05-20, UTC-TAI end 2027-07-01); 19-05 weather window today +/-10"
provides:
  - "Narrative documents and pages that state the extended Earth-rotation end and the +/-10 weather range, agreeing with the ledger and the contract"
affects: [19-33, 19-34, 19-35 documentation consumers]

commits: 4
plan_head_before: ee662ad3447bf08cdc2e5bb043f6c86097585901
plan_head_after: 597f5132f5c8a59636fead0ed3a0a653bf318d44

actuals:
  tokens: 5200
  tasks: 2
  commits: 4

tech-stack:
  added: []
  patterns:
    - "Dated measured records keep their measured end as history; current-behaviour statements carry the ledger end and name the bound"

key-files:
  created: []
  modified:
    - docs/astronomy-replacement.md
    - docs/fixed-sky-qualification.md
    - docs/session-handoff.md
    - docs/observing-reference-inputs.md
    - docs/small-body-qualification.md
    - docs/next-steps.md
    - website/content/planets-sky.mdx
    - website/content/components/moon-card.mdx
    - website/content/offline.mdx

key-decisions:
  - "The Phase 16 observing-acceptance JSON claims in session-handoff.md keep until_exclusive 2027-02-27: they record what was compared on 2026-12-20. A note in the new top section says so. The bound is not measured agreement."
  - "The moon-card example moved from 15 March 2027 (now supported) to 1 June 2027, which is past the rotation end and before the 1 July 2027 time-scale end, so the example stays true and keeps its meaning."

requirements-completed: []  # UX-01 and UX-02 stay open; this plan is documentation only

duration: 30 min
completed: 2026-12-28
---

# Phase 19 Plan 32: Coverage ends and weather range in the narrative documents Summary

Every narrative document and page that stated the Earth-rotation end or the weather window as current behaviour now states 2027-05-20 (by a stated bound) and today +/-10 (aerosol to about today +4), agreeing with docs/data/astronomy-phase-19-extension.json and plan 19-05.

## What changed

- **docs/astronomy-replacement.md**: dated "Phase 19 extension, 2026-12-28" paragraph in the acceptance record (mechanism, new end, ledger link, limits, reopening on 2027-05-20); Unsupported or unresolved sentence now gives 20 May 2027; the operations table, the Phase 16 sentence and the per-family row carry the new end with the measured end named as history.
- **docs/fixed-sky-qualification.md, docs/observing-reference-inputs.md, docs/small-body-qualification.md**: current ends updated; compared range kept as stated history.
- **docs/session-handoff.md**: new top section for the ends and the weather range; the Phase 11 "Found" sentence points to it; the binding-decision line reads today +/-10.
- **docs/next-steps.md**: line 25 and the acceptance sentence updated; the earlier owner decision text kept and one dated sentence appended for the owner's 2026-12-28 revision (D-11, D-19).
- **website/content/planets-sky.mdx**: new paragraph on the bound with the BIPM source; position and listed-star table rows, the limit sentence, the pass-prediction ends and the still-open item updated. The 26 February 2027 "tested policy" sentence is kept as the compared range.
- **website/content/components/moon-card.mdx**: example date 1 June 2027.
- **website/content/offline.mdx**: weather cache row states +/-10 and the aerosol limit.

## Verification (real results)

| Check | Result |
| --- | --- |
| `rg astronomy-phase-19-extension` in astronomy-replacement.md and session-handoff.md | both match |
| `node website/scripts/sync-source.mjs` and `--check` | 150 copies match |
| `python3 scripts/ephemeris/check_observing_reference_inputs.py --check-ledger` | ok, ledger valid (26 inputs) |
| `python3 scripts/ephemeris/check_observing_family_acceptance.py --check` | exits with the existing "CAT-07 OPEN: 2 of 10 families blocked" (satellite-deep-space and one other, unchanged by this plan; not caused by it) |
| `tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod` in website/ | all exit 0 |

Not run: no Flutter test or analyze (no Dart file changed); no visual check of the changed pages at 1440 and 500 wide (text and a table cell only).

## Deviations from Plan

None to code. Notes:

- The plan's rg pattern did not catch every form of the end (for example "27 February", "2027-02-26", "02-27 exclusive"); a wider search was used. All matches were updated or kept as dated history.
- The Phase 11 sentences "uses dates ... through 26 February 2027" (planets-sky.mdx) and the candidate-policy sentence (astronomy-replacement.md) stay as the compared range.

## Notes for later plans

- docs/stellarium-map-research.md line 21 still says the topocentric window ends at 2027-02-27. It is gitignored and untracked (`docs/*` rule), so it is outside the repository and was not edited. Anyone using it should treat the end as 2027-05-20.
- docs/celestial-events.md names `LeapSeconds.verifiedUntil` (2027-07-01) and the Earth-rotation limit without a date; it is correct and unchanged.
- The Phase 16 acceptance JSON domains remain 2027-02-27 on purpose. If the owner wants the acceptance claims re-dated, that needs a comparison, not a bound.

## Known Stubs

None.

## Threat Flags

None. T-19-38: every end stated equals rotationEndUtc 2027-05-20 or verifiedUntil 2027-07-01 from the ledger, and astronomy-replacement.md links the ledger.

## Self-Check: PASSED

Four commits exist (962e1093, f620e6dd, 2a3e0929, 597f5132); the nine listed files are modified and committed; no file outside the plan list is changed in the repository.
