---
phase: 14-rebuilt-and-validated-zone-release
plan: "01"
subsystem: data-release
provides: [schema-2 contract, ASTR readers and writer, single-cell Worker and Flutter tracer]
requirements-completed: [ZREL-03]
completed: 2026-12-09
status: complete
---

# Plan 14-01 summary

Recorded Option A following the owner's approval to proceed. The contract makes sparse darkness an upper bound within verified coverage. The local tracer exposes one stored versioned cell from a 2,611-record Python fixture through a single matched R2 range read with CRC validation to Flutter. No live Worker was deployed. Plans 14-07 and 14-08 own the remaining response types.

## Verification

- Python format suite 5/5, including exact float32 boundaries and Zone 10, with byte-reproducible fixture.
- Worker suite 22/22, including the shared response, matched ranged read, CRC and failure cases.
- Flutter tracer and legacy regressions 35/35. All four changed or added Dart files pass analysis with no issues.
- Whole-folder Flutter analysis reports one warning and info-level lints in other files. The warning is an existing unused import in `coordinate_validation_service_provider.dart`. A nonfatal-warning/info run has no errors.
- Website TypeScript, lint, both builds, documentation and production HTTP checks passed. Turbopack retained its existing dynamic filesystem tracing warning.
- Scoped ignore rules allow published evidence and keep raw shard data ignored.

## Commits

- `5b0f206` Contract and tracer.
- `bf40b56` Website source mirrors.
