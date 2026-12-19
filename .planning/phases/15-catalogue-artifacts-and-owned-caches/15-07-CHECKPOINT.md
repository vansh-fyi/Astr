# Plan 15-07 tracer review

The plan's first task renders a retained offline Sirius detail card using the existing Status, Readout, Pill and Retry components. The Flutter widget test builds a synthetic release with Python, publishes it to a temporary fake bucket, installs it through the app providers, checks the manifest hash and reads the installed envelope. It also records a visit and confirms a retained fixture record in real Hive boxes. It attaches an offline refresh outcome to the verified envelope and checks the rendered identity, magnitude, release provenance, accessible note and Retry action.

## Review evidence

| Screenshot | Viewport |
| --- | --- |
| `.planning/ui-reviews/phase-15/astr-15-07-tracer-wide.png` | 1440 × 960 |
| `.planning/ui-reviews/phase-15/astr-15-07-tracer-narrow.png` | 390 × 960 |
| `.planning/ui-reviews/phase-15/astr-15-07-tracer-text-200.png` | 390 × 960 with the playground's type tokens doubled |

All three captures show the identity, the two readouts, the release and Retry. At 390 px the readouts stack and Retry wraps below the note. The note wraps in full at doubled text size. The existing site-wide Support control overlaps the surrounding article near the bottom of the narrow viewport, clear of the example in these captures. Headless Chrome exercised Retry at all three widths, observed loading in both cells and confirmed that the same fixture returned.

The production preview for review is `http://127.0.0.1:3157/catalogue-paths#recovery`. Compare the captures and check that the displayed release stays with the retained values. Clicking Retry briefly loads the cells, then restores the example.

## Sources and verification

- Specification and components are in `docs/runtime-contracts.md`, `docs/catalogue-spec.md`, and `website/content/components/status.mdx`. The page and callable compositions are in `website/content/catalogue-paths.mdx`, `website/src/components/app/catalogue-status-example.tsx`, and `website/content/flutter/catalogue_status_example.dart`.
- Generated copies are `website/content/source/lib/core/data/data_envelope.dart` and `website/content/source/lib/features/catalog/data/artifacts/catalogue_manifest.dart`. Both match their originals byte for byte. Shared design mirrors were unnecessary because the task uses the existing components.
- The widget test lives in `test/features/catalog/presentation/catalogue_status_example_test.dart`. One test passed. Targeted Flutter analysis reported zero issues.
- Source sync, TypeScript, ESLint, both production builds and documentation consistency passed. The production check returned HTTP 200 for all expected pages and the icon, with clean browser console and server logs. The complete gate log is `.planning/ui-reviews/phase-15/astr-15-07-tracer-gate.log`.
- The executor corrected an invalid TypeScript type excerpt by selecting supported declarations from the actual React example.

## Continuation

Task 1 is complete in website commit `e8bdbe4` and app-test commit `1eab4e0`. The phase remains open with one of two tasks completed in this plan.

The owner approved the tracer review on December 19, 2026. The continuation resumed at Task 2.

The owner replied approved, satisfying the tracer’s human review before the second task. After approval, a fresh continuation executor should verify the recorded Task 1 commits, apply any in-scope review feedback, then start Task 2, “Demonstrate failure states and reproduce the phase gates.” Run the full Task 2 checks and capture updated evidence. Preserve the independent input gates and record any unavailable real-input builds explicitly. The baseline Python suite ran 129 tests with 128 passes and one skipped OpenNGC real-input test. The designated local input directory `/tmp/astr-d0` was absent. Treat the Task 1 screenshots as the baseline for visual comparison.

Update the reproduction guide and session handoff within Task 2. Complete `15-07-SUMMARY.md` only after verification, with both tasks' commit hashes and measured actuals from the starting HEAD `3ac1a1bb7da324879db6d9d1a81254b4b1884929`. Keep planning artifacts unstaged.

Task 2 executed from that approval. See 15-07-SUMMARY.md for its commits, verification and the owner-approved broad analysis baseline.
