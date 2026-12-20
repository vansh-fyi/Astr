---
phase: 16-per-family-observing-support
plan: "07"
subsystem: docs
tags: [website, flutter-example, typescript-port, vectors, rights-matrix, observing]

requires:
  - phase: 16-per-family-observing-support
    provides: 16-01 fixed-sky records; 16-02 observing contract and moon listing; 16-03 and 16-04 adapters; 16-06 observing service with owned orbits; 16-09 input ledger
provides:
  - ObservingFamilyExample (Flutter) and AppObservingFamilyExample / AppObservingFamilyPlayground (React)
  - docs/data/observing-family-vectors.json, 14 cases written and checked by the Flutter test
  - website/src/lib/astr-observing-family.ts and website/scripts/check-observing-families.mjs
  - capability, validity and evidence tables on Planets and the sky; saved-orbit states on Catalogue lookup
  - corrected JPL SSD FAQ wording and the jpl-ssd-satellites matrix row
affects: [16-08, 17, 18]

actuals:
  tokens: 31000
  tasks: 2
  commits: 4
commits: 4
plan_head_before: 63c6eb6e4322f50cd82f01b15513924e418c54dd
plan_head_after: 0a0af7c9177c86743d11de12144756fdd254c8e3

tech-stack:
  added: []
  patterns:
    - "The Flutter test writes the public vectors from the app's typed operations; the web port is held to the same file"
    - "A web port takes Earth orientation and ephemeris states as stated inputs instead of carrying them"

key-files:
  created:
    - website/content/flutter/observing_family_example.dart
    - website/src/components/app/observing-family-example.tsx
    - website/src/lib/astr-observing-family.ts
    - website/scripts/check-observing-families.mjs
    - docs/data/observing-family-vectors.json
    - test/features/catalog/presentation/observing_family_example_test.dart
  modified:
    - website/content/planets-sky.mdx
    - website/content/catalogue-paths.mdx
    - website/content/source/manifest.json
    - website/src/mdx-components.tsx
    - docs/astronomy-replacement.md
    - docs/catalogue-spec.md
    - docs/catalogue-d0-report.md
    - docs/data/catalogue-source-matrix.json

key-decisions:
  - "No computed satellite pass is shown: the examples show the product's refusal while element ages are unmeasured"
  - "No web SGP4 port: owner approval B covers translating it into the app only; sgp4_propagator.dart is not mirrored to the website"
  - "The moon listing is recorded as matrix row jpl-ssd-satellites (core, cleared-stated-licence) on the ledger's approval E; no gate state changes"

requirements-completed: []  # CAT-07 still needs plan 16-08

coverage:
  - id: D1
    description: "Each family and its reasons has a React and a Flutter example from shared public and made-up vectors"
    requirement: CAT-07
    verification:
      - kind: unit
        ref: "test/features/catalog/presentation/observing_family_example_test.dart"
        status: pass
      - kind: other
        ref: "node website/scripts/check-observing-families.mjs"
        status: pass
    human_judgment: false
  - id: D2
    description: "Unavailable values read --:-- with one reason, identity stays, orbit cases show the original fetch date"
    requirement: CAT-07
    verification:
      - kind: unit
        ref: "observing_family_example_test.dart#every family has a case and every unavailable one says why"
        status: pass
    human_judgment: false
  - id: D3
    description: "The rendered examples and tables read well at desktop and narrow widths"
    verification:
      - kind: other
        ref: "headless Chrome at 1440 and 390 px, screenshots reviewed by the executor"
        status: pass
    human_judgment: true
    rationale: "The owner has not looked at the pages; red mode and keyboard use were not exercised"

completed: 2026-12-20
status: complete
---

# Phase 16 Plan 07: Observing-family examples and limits Summary

**Fourteen example cases, computed or refused by the app's own operations and held against a TypeScript port, with per-family limits and evidence on the science pages.**

## Performance

- **Run:** one session on 2026-12-20, ending about 06:20Z, roughly 30 minutes. The start was not recorded.
- **Tasks:** 2 of 2
- **Files:** 21 across the four commits

## Task Commits

1. **Task 1 (tracer):** `3875586` (test, vectors and Flutter test), `0d55376` (feat, website)
2. **Task 2:** `cacb626` (docs, root), `0a0af7c` (feat, website)

The root commit of Task 1 imports an example that arrives in the next commit, so `3875586` alone does not compile.

## Verification (final run)

| Check | Result |
| --- | --- |
| `flutter test --no-pub` on the new example test and `catalogue_status_example_test.dart` | 40 passed |
| `flutter analyze` on the Dart example and its test | no issues |
| `check-observing-families.mjs` | ok: 14 cases, 7 computed by the port, 8 unavailable |
| `sync-source.mjs --check` | 127 copies match |
| `tsc --noEmit`, `lint`, `build`, `build:turbo`, `check`, `check -- --http prod` | all exit 0. `build:turbo` keeps a file-tracing warning from `web-source.ts`, not from this plan |
| `catalogue_matrix_check.py --check` and `--check-mdx`, `catalogue_identity_check.py --check`, `check:catalogue`, ledger check | ok |
| `unittest` matrix and release tests | 154 passed, 1 skipped |
| Render review | planets-sky and catalogue-paths at 1440 and 390 px: no overflow, no page exceptions; analytics requests blocked in these renders |

**References (difference / limit):** Arcturus 0.005″ / 0.1″ and Andromeda 0.004″ / 0.1″ (SOFA); Moon 0.320″ / 20″, Jupiter 0.324″ / 20″ (CSPICE on DE442s); made-up asteroid 1.280″ / 60″, comet 0.678″ / 60″ (CSPICE two-body). All model agreement. Web against app: within 1e-7 degrees, formula parity only.

**Unrun:** the full Flutter suite (no `lib/` file changed); any device or release build; red mode and keyboard use on the rendered page; a rendered screenshot of the Flutter example (widget tests only); any live provider request.

`--http prod` runs headless Chrome over the built site, which carries its Clarity analytics tag, so those required runs may have reached Clarity.

## Deviations from Plan

**1. [Rule 3 - Blocking] `website/src/mdx-components.tsx`** registers the playground; it is not in the plan's file list. Commit `0d55376`.

**2. Satellite pass shown only as refused.** The plan lists a "satellite geometric pass" sample. Its evidence is pending, so the page shows the unqualified operation. The pass-to-times reading is covered by one test with a test-only element age, and is not on the page.

**3. Offline and decayed cases** come from the app's repository over made-up provider answers inside the test. No provider-format text is committed to the vectors.

**4. Web port limits.** It takes Earth rotation, observer and Sun states and planet vectors from the app, and ports neither the close-approach rule nor SGP4. Stated on the page.

**5. Root finder.** The port solves the universal Kepler equation by bisection, not the app's Newton and bisection; parity holds in every case shown.

**6. TDD:** neither task is a TDD task; the code came before the tests.

## Open points

- Element ages unmeasured, low-orbit height source missing, `NOTICE` lines (SGP4, JPL SSD) missing: all in `deferred-items.md` and broken-windows entry 22.
- Many comets read unsupported (epoch older than 365 days). Stated on the page; no limit widened.

## Known Stubs

None.

## Self-Check: PASSED

- Created files exist and are tracked: the six listed above.
- Commits `3875586`, `0d55376`, `cacb626`, `0a0af7c` are ancestors of HEAD.
