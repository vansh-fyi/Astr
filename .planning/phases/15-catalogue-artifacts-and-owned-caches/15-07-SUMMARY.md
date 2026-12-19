---
phase: 15-catalogue-artifacts-and-owned-caches
plan: "07"
subsystem: catalogue
tags: [flutter, react, fixture, recovery, docs]
requires:
  - phase: "15-04"
    provides: Rights-checked fixture publication and isolated scale rehearsal
  - phase: "15-05"
    provides: Verified install, candidate recovery and rollback
  - phase: "15-06"
    provides: Recents ownership, eviction and payload bounds
provides:
  - Callable React and Flutter catalogue recovery examples
  - Runtime-backed widget coverage across ten outcome fixtures
  - Local reproduction and separate pending real-source gates
affects: [15-verification, 16-observing-support, 18-live-adapters, 20-device-qualification]
tech-stack:
  added: []
  patterns: [Verified release envelopes, paired executable documentation examples]
key-files:
  created:
    - website/src/components/app/catalogue-status-example.tsx
    - website/content/flutter/catalogue_status_example.dart
    - test/features/catalog/presentation/catalogue_status_example_test.dart
    - website/content/source/lib/core/data/data_envelope.dart
    - website/content/source/lib/features/catalog/data/artifacts/catalogue_manifest.dart
    - website/content/source/lib/features/catalog/data/artifacts/catalogue_installer.dart
  modified:
    - website/content/catalogue-paths.mdx
    - website/content/source/manifest.json
    - website/src/mdx-components.tsx
    - docs/catalogue-build-reproduction.md
    - docs/session-handoff.md
key-decisions:
  - The owner approved the tracer visual checkpoint.
  - The owner accepted a clean changed-file analyzer run with the verified pre-existing broad analysis baseline.
requirements-completed: [CAT-05, CAT-06]
coverage:
  - id: D1
    description: Usable released detail and provenance survive offline and recoverable update outcomes, with distinct coverage and confirmed absence states.
    requirement: CAT-05
    verification:
      - kind: integration
        ref: test/features/catalog/presentation/catalogue_status_example_test.dart
        status: pass
    human_judgment: false
  - id: D2
    description: Retained detail and evicted detail have distinct outcomes while the search identity and saved reference survive eviction.
    requirement: CAT-06
    verification:
      - kind: integration
        ref: test/features/catalog/presentation/catalogue_status_example_test.dart
        status: pass
    human_judgment: false
  - id: D3
    description: Verify the documentation playground remains readable across wide, narrow and doubled text layouts.
    verification:
      - kind: automated_ui
        ref: .planning/ui-reviews/phase-15/astr-15-07-browser.log
        status: pass
    human_judgment: true
    rationale: The approved early tracer covers the offline slice. The later verify-work design review can address the expanded outcomes.
actuals:
  tokens: 35071
  tasks: 2
  commits: 5
commits: 5
plan_head_before: 3ac1a1bb7da324879db6d9d1a81254b4b1884929
plan_head_after: 2140e55ebddd80d9c4f3ed8cd2acc6c461e3ecbd
duration: 36min
completed: 2026-12-19
status: complete
---

# Phase 15 Plan 07 summary

The catalogue documentation now demonstrates ten recovery and retention outcomes using existing feedback components, verified fixture provenance and matching callable React and Flutter examples. The evidence distinguishes the offline synthetic lifecycle from the pending real inputs and device gates.

## Task Commits

1. **Task 1: Offline Sirius detail with verified install provenance and accessible Retry** — `e8bdbe4` (website), `1eab4e0` (app test). The owner approved the tracer.
2. **Task 2: Catalogue recovery and cache ownership fixtures and examples** — `1e6fe46` (app test), `960f52a` (website), `2140e55` (reproduction and handoff).

Elapsed time is the measured span from the starting HEAD to the final docs commit, including the approval pause. The GSD chars/4 scale measures the realized diff and includes the generated source mirror.

## Specifications, examples and evidence

- Both tasks follow `docs/runtime-contracts.md`, `docs/catalogue-spec.md`, `docs/catalogue-pack-format.md` and `website/content/components/status.mdx`. The page is `website/content/catalogue-paths.mdx`, and the callable examples are `website/src/components/app/catalogue-status-example.tsx` and `website/content/flutter/catalogue_status_example.dart`. Task 1 also registers the playground in `website/src/mdx-components.tsx`.
- The manifest declares registry-backed copies in `website/content/source/lib/core/data/data_envelope.dart` and `website/content/source/lib/features/catalog/data/artifacts/catalogue_manifest.dart` for Task 1, and `website/content/source/lib/features/catalog/data/artifacts/catalogue_installer.dart` for Task 2. Shared component mirrors were inapplicable because the tasks reused existing components.
- `test/features/catalog/presentation/catalogue_status_example_test.dart` builds fixture releases, publishes to a temporary fake bucket and verifies them through production providers. It exercises installer refusal types, a failed candidate open, a missing optional pack, confirmed absence from a complete synthetic source, and Hive eviction with its saved reference and searchable identity intact.
- Reproduction and open input conditions are in `docs/catalogue-build-reproduction.md`. The record of checks and screenshot paths is in `docs/session-handoff.md`.

## Verification

| Scope | Actual result |
| --- | --- |
| Task 1 exact website gate | Source sync, typecheck, lint, Webpack, Turbopack, documentation consistency and production HTTP passed. Chrome and server logs clean |
| Task 1 Flutter | 1 widget test passed, targeted analysis clean |
| `python3 -m unittest scripts/test_catalogue_release.py` | 129 executed, 128 passed, one skipped because the pinned OpenNGC files were absent |
| `flutter test --no-pub test/features/catalog test/app test/core/engine/database` | 611 passed |
| `flutter analyze lib/features/catalog test/features/catalog` | Exit 1. The final broad run with `--no-pub` reported 0 errors, 1 existing warning and 119 existing infos. All 24 diagnosed files matched the pre-plan HEAD byte for byte. The `_ref` warning in `object_detail_notifier.dart` was already recorded in the 15-06 summary |
| `flutter analyze --no-pub website/content/flutter/catalogue_status_example.dart test/features/catalog/presentation/catalogue_status_example_test.dart` | Exit 0, no issues |
| `python3 scripts/catalogue_matrix_check.py --check-mdx` and `node website/scripts/sync-source.mjs --check` | Passed. Tables and 121 copies match |
| Website `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo` and `npm run check` | Passed on the final revision |
| Website `npm run check -- --http prod` and `npm run check:catalogue` | Passed. Expected pages and icon returned HTTP 200. Chrome and server logs were clean. Python contracts and Dart's 27 shared reads passed |
| `flutter test --no-pub test/features/catalog/presentation/catalogue_status_example_test.dart` | 10 passed after the final test edits |
| `python3 scripts/catalogue_identity_check.py --check` | Shared identity vectors passed |
| Catalogue capacity bucket gate and measurements reports | Bucket state `partial` and device measurements `not-measured` because the measurements file was absent |

The literal Task 2 chain stopped at the broad analyzer. The remaining commands ran independently. The owner approved the baseline comparison as the analysis gate for Phase 15. Logs are under `.planning/ui-reviews/phase-15/` in `astr-15-07-tracer-gate.log`, `astr-15-07-recovery-gate.log`, `astr-15-07-analysis.log`, `astr-15-07-website-final.log`, `astr-15-07-widget.log` and `astr-15-07-browser.log`.

## Visual review

Task 1 baseline captures are `astr-15-07-tracer-{wide,narrow,text-200}.png`. Final captures are `astr-15-07-recovery-{wide,narrow,text-200}.png`, with named stale, low-space, missing coverage, absence and eviction images in each format. Inspect `astr-15-07-review-contact-sheet.png` and the three `astr-15-07-diff-{wide,narrow,text-200}.png` comparisons in the same evidence directory. Chrome exercised all ten cases at 1440 × 960, 390 × 960 and 390 × 960 with the playground type tokens doubled. Provenance and controls fit without clipping. Offline Retry entered Loading and restored the original value. Visual inspection caught raw Markdown table text, which was replaced with DocTable and reverified as a six-row table. The existing narrow Support control can overlap the surrounding article below the example.

## Deviations and pending evidence

- Fixed the invalid TypeScript excerpt during Task 1. Fixed the new widget test's diagnostic findings and the raw recovery table during Task 2. The owner accepted the broad analyzer baseline after the changed-file analysis passed. No dependency additions or auth gates.
- The pinned OpenNGC pair was absent under `/tmp/astr-d0`, and its targeted real-input test skipped. The selected and pinned bright-star CSV and final G3 decision remain pending. No lawfully supplied owner-authorized local scratch sample was identified. The commands and input prerequisites are in the reproduction guide.
- Production publication, the production-domain bucket range/cache test, the kill-switch rehearsal, physical-device performance and release qualification stayed outside the executed verification. D0 remains open with its bucket gate partial.

## Self-Check: PASSED

All delivered paths exist, all five task commits are reachable, the task changes are committed separately from planning, and the literal analyzer result is recorded.
