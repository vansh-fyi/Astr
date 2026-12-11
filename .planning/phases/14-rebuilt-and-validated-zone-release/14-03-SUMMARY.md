---
phase: 14-rebuilt-and-validated-zone-release
plan: "03"
subsystem: zone-scale
tags: [calibration, falchi, citations, python]
provides:
  - Published scale provenance and source-bound edge tests
  - Test evidence for the proposed 8% dark-zone split
affects: [14-09, 14-13, 14-14, 14-15, 14-20]
actuals:
  tasks: 2
  commits: 3
requirements-completed: [ZREL-01]
completed: 2026-12-09
status: complete
---

# Plan 14-03 summary

Verified the implemented eight boundaries at the printed precision of Falchi Table 1 and documented Astr's choice to merge the six darkest bands into Zone 1. The proposed ten-zone profile has a test at 0.08 and retains its held-out validation gate. The implemented constants and shared vectors match their pre-task versions.

## Changes

- `docs/data/zones/scale-sources.json` records Falchi intervals and colours, reference brightness, Astr's mapping, the provisional profile and citations for the visual and map comparators.
- `scripts/test_astr_zone.py` verifies the published record against the current implementation and tests both sides of the proposed split.
- `docs/astr_zone_scale.md` and `scripts/astr_zone.py` cite the source record. The Python mirror is synced in `website/content/source/scripts/astr_zone.py`.
- Plan 14-20 still owns final live-profile and release-evidence copy for the Sky Science page. The existing proposal page edit remains in the working tree.

## Verification

- Python zone tests 14/14 and sky tests 28/28. Flutter zone-scale tests 9/9.
- AST comparison confirmed the Python implementation differs only in documentation, and the website source mirror was checked.
- Website TypeScript, lint, webpack build, Turbopack build, documentation and production HTTP checks passed. Turbopack reported an existing dynamic-filesystem tracing warning in `website/src/lib/web-source.ts`.
- No visual component changed in this plan. The preceding website proposal edit had desktop and 500 px screenshots reviewed.

## Commits

- `54f217d` Source record and tests.
- `0429a55` Specification and Python reference citations.
- `8a6c1e0` Website source mirror.
