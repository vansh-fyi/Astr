---
phase: 14-rebuilt-and-validated-zone-release
plan: "04"
subsystem: calibration-inputs
provides: [licensed ground snapshot, deterministic reading IDs, Sun and Moon screening]
requirements-completed: [ZREL-01]
completed: 2026-12-09
status: complete
---

# Plan 14-04 summary

Froze 2,099 Globe at Night SQM readings in the 2023-01-01 to 2025-06-30 UTC window, with the ordered exclusions, source hashes, attribution and Phase 14.1 join key recorded.

The owner approved proceeding with Globe at Night and verified TESS-W as a separate stratum. No in-window TESS-W file passed licence and station metadata verification during acquisition. No TESS-W values were merged into the SQM sample. GaN-MN was also excluded pending licence and coordinate confirmation.

Five Python tests and `freeze.py --verify` passed. The JPL reference fixture covers five locations and ten instants, each with Sun and Moon altitude. Raw CSV files are ignored. Coverage/independence and scientific adequacy of the frozen sample remain to be established by Plan 14-09.
