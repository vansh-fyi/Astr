---
phase: 18-extensive-catalogue-discovery-and-observing-details
plan: "13"
subsystem: catalogue-reconciliation
tags: [coverage-matrix, owner-gates, production-eligibility, validation, docs]
requires:
  - phase: 18-01..18-17
    provides: "the search, adapters, portions, Objects screen, detail page and shared visibility that the reconciliation describes"
provides:
  - "reconciliation block in docs/data/catalogue-source-matrix.json: 8 families x 5 modes, 10 operations, 16 release cases, 6 gates, open items"
  - "validate_reconciliation in scripts/catalogue_matrix_check.py with 19 negative fixtures"
  - "generated per-family coverage, operation, case and gate tables in docs/catalogue-spec.md section 12 and the catalogue lookup page"
  - "actual integrated gate results and findings in 18-VALIDATION.md"
affects: [phase-19, phase-20, verify-work]

actuals:
  tokens: 44000
  tasks: 2
  commits: 4
plan_head_before: 6beb61aefcf79e136e1c2a1666f314a453e8f272
plan_head_after: b1a970670093de3dd3c1eb0a1121d0dca1e11859

tech-stack:
  added: []
  patterns:
    - "A generated, checker-enforced reconciliation: every claim names a file that exists and no cell is promoted past its rights status"
    - "Production eligibility is two separate recorded facts (owner permission for the exact operation, representative live capture)"

key-files:
  created: []
  modified:
    - docs/data/catalogue-source-matrix.json
    - scripts/catalogue_matrix_check.py
    - scripts/test_catalogue_matrix_check.py
    - docs/catalogue-spec.md
    - docs/runtime-contracts.md
    - docs/catalogue-source-questions.md
    - docs/catalogue-search-feasibility.md
    - website/content/catalogue-paths.mdx
    - website/content/planets-sky.mdx
    - website/content/source/docs/data/catalogue-source-matrix.json
    - .planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-VALIDATION.md

key-decisions:
  - "A family and mode cell takes the weakest state of the parts its declared sources need: 14 cells are gated on an owner step, 26 are open, none is built for its whole declared scope"
  - "Eligibility for production needs permission cleared and a captured live answer, each recorded on its own; today no operation has either, and an earlier probe or a rights status is neither"
  - "The satellite limit is a checked boundary (extended must be false): the ISS keeps its provisional one-day limit, every other satellite is identity only"
  - "The bare flutter analyze gate fails for reasons outside this plan and is recorded, not weakened"

requirements-completed: [CAT-03, CAT-04, CAT-08]

coverage:
  - id: D1
    description: "Every family and exact/name/alias/prefix/typo mode is reconciled as built, gated or open with an existing evidence file or a named gate"
    requirement: CAT-03
    verification:
      - kind: unit
        ref: "python3 scripts/test_catalogue_matrix_check.py (34 cases, 19 for the reconciliation)"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_matrix_check.py --check and --check-mdx"
        status: pass
    human_judgment: false
  - id: D2
    description: "Production eligibility names current owner permission and representative live evidence separately; no operation is cleared or captured; the satellite limit is not extended"
    requirement: CAT-04
    verification:
      - kind: unit
        ref: "scripts/test_catalogue_matrix_check.py#ReconciliationRules (eligibility, satellite limit, gate closure)"
        status: pass
    human_judgment: true
    rationale: "Whether an operation is cleared is the owner's act; the checker only refuses a record that claims it without both facts"
  - id: D3
    description: "Integrated catalogue and guidance behaviour beyond the first tracer: full app suite, mirrors, shared vectors and the website gates re-run; fixture captures viewed"
    requirement: CAT-08
    verification:
      - kind: integration
        ref: "flutter test --no-pub (3912 passed, 30 skipped, 0 failed)"
        status: pass
      - kind: other
        ref: "website tsc, lint, build, build:turbo, check, check -- --http prod (rc 0)"
        status: pass
    human_judgment: true
    rationale: "No device, TalkBack, VoiceOver or Red Mode hardware check exists; the screenshots are fixture captures and the wording and look are the owner's call"

duration: "not clock-measured"
completed: 2026-12-26
status: complete
---

# Phase 18 Plan 13: Coverage, evidence and owner-gate reconciliation Summary

**Every family and search mode is reconciled as built, gated on an owner step or open in a checker-enforced matrix block and generated spec and site tables (14 gated, 26 open, none built for its whole scope), production eligibility records owner permission and live evidence as separate facts (none has either), the satellite limit is unchanged, and the integrated gates were re-run with actual results.**

## Accomplishments

- `reconciliation` in the source matrix: 40 family-by-mode cells (state, what is built today, gate or open item, evidence files), 10 operations (the 8 registered discovery operations, the published name portions and the saved active satellites), 16 release cases from spec section 12, gates G1 to G6 (unchanged: no clearance, reply, capture or device run happened) and 17 open items.
- `validate_reconciliation`: evidence must be an existing repository file; a gated or open cell names what is outstanding; no source selected means open; built cannot rest on an uncleared source; eligibility needs `cleared` and `captured` each on its own; a gate is never closed; the satellite limit must say `extended: false`; markup characters are refused. 19 negative fixtures.
- Generated tables in `docs/catalogue-spec.md` section 12 (coverage, operations, cases, gates and open items) and three tables in the catalogue lookup page; short notes in the runtime contracts, the questions file and the feasibility doc. The observing acceptance audit baseline is recorded.
- Integrated gates re-run and recorded in `18-VALIDATION.md`, with 84 fixture captures viewed (normal, 320 wide at 200% text, Red Mode).

## Task Commits

1. **Task 1 (docs, matrix, checker):** `805dec69`
2. **Task 1 (website pages and mirror):** `6abbde26`
3. **Task 2 findings, matrix and spec:** `d4891193`
4. **Task 2 findings, site copy:** `b1a97067`

Task 2 changes only `18-VALIDATION.md` (a planning file, committed here with the plan metadata, never staged in a task commit).

## Reconciliation by family and mode (as recorded)

| Family | exact | name | alias | prefix | typo |
|---|---|---|---|---|---|
| stars-bright-core | open | gated | gated | open | open |
| stars-deep | gated | open | open | open | open |
| deep-sky-core | gated | gated | gated | gated | gated |
| deep-sky-deep | open | open | open | open | open |
| solar-system | open | open | open | open | open |
| small-bodies | gated | gated | gated | open | open |
| artificial-satellites | gated | gated | open | gated | open |
| constellations | open | open | open | open | open |

Release cases: built on fixtures (7 of 16): missing photometry, natural satellite with unsupported kernel, large satellite identifiers, stale and decayed non-ISS satellites, service down, offline versus outage, rapid query and observer changes; gated (7): exact comet (C/2025 R3 pending proof), PANSTARRS, deep stellar IDs, non-Messier deep sky, parent and component, renamed and fragmented comets, failed publication; open (2): hyperbolic orbit (no SPK ID path), ISS gates (CAT-07 open).

## Verification Results (actual)

- `python3 scripts/catalogue_matrix_check.py --check`, `--check-mdx`: ok. `scripts/test_catalogue_matrix_check.py`: 34 passed. `unittest discover test_catalogue_*.py`: 244 passed, 1 skipped.
- `python3 scripts/astr_catalogue_paths.py --check`, `dart run scripts/astr_catalogue_paths.dart`: ok.
- Observing acceptance audit `--check` (separate): exit 1 by design, `CAT-07 OPEN: 2 of 10 families blocked` (satellite-near-earth, satellite-deep-space). `--self-test`: ok, independent of that gate.
- `check-observing-families.mjs`, `check-object-visibility.mjs`: rc 0, rc 0. Four `cmp` mirrors identical. `sync-source` and `--check`: 150 copies match.
- Website `tsc`, `lint`, `build`, `build:turbo`, `check`, `check -- --http prod`: rc 0, run twice (before and after the last edits), serialized, no other website process.
- `flutter test --no-pub`: 3912 passed, 30 skipped, 0 failed.
- `flutter analyze` as written: **exit 1** (see Deviations).

## Deviations from Plan

**1. [Gate not passable as written] Bare `flutter analyze` is not clean.**
- **Command and output:** `flutter analyze` -> `5895 issues found`: 4195 errors, 94 warnings, 1606 infos. All 4195 errors are in `website/content/...` (mirrored sources that import packages the website tree does not resolve, 4191) and `archive/common` (4). `flutter analyze lib test`: 0 errors, 33 warnings, 1394 infos, all in files this plan did not touch. `flutter analyze lib/features/catalog/presentation` and `lib/features/sky_map`: No issues found.
- **Treatment:** pre-existing and outside this plan's changes (it edits no Dart); recorded, not weakened, not fixed (scope boundary). Earlier plans ran scoped analysis for the same reason.

**2. [Rule 2] Reconciliation validator, tests and generated tables.** The plan names a matrix checker but no rules; the rules and the 19 fixtures were added so a cell cannot be promoted past its evidence (D-07, D-14, T-18-13). Files: `scripts/catalogue_matrix_check.py`, `scripts/test_catalogue_matrix_check.py`.

**3. [Scope] Task 2 evidence was the existing suites and opt-in captures.** No new device or live evidence was possible; no TalkBack, VoiceOver, device Red Mode, offline-on-device or installed-build observation was made, and none is claimed.

**Total deviations:** 1 gate recorded as not passable as written, 1 Rule 2 addition, 1 scope note.

## Findings from viewing the captures (for verify-work, not fixed)

1. A non-ISS satellite detail page shows two pills (Brightness unknown under the readouts, Orbit accuracy not yet verified under Position); D-09 and 18-10 say one, and the existing test counts only the orbit pill.
2. At 320 wide and 200% text the detail Visibility graph title breaks inside the word; the 18 px page overflow remains unlocated.
3. The detail captures pair scripted values that disagree (altitude 62 degrees beside Not observable tonight). That is the fixture, not data.

## Open items carried out of Phase 18 (all recorded in the matrix and spec)

Comet and asteroid SPK ID (owner decision; chosen small bodies read `--:--`); `AstrListRow titleMaxLines` row-title ellipsis (website first); shared pill does not wrap and clips below 320 wide at 200% text (the guidance card uses the wrapping info pill); eye, eye-off and clock glyph paths in `app-icons.tsx` are hand-written and not byte-verified, the Too cloudy cloud mark is a proposal; quiet info pill is faint in Red Mode; 18 px detail overflow at 320 wide and 200% text; deep-sky and comet families get no naked-eye verdict by design; ISS hand-over via `/sky-map?satellite=25544` untested; every threshold and limit is an unmeasured proposal; `check-docs.mjs` does not call `check-object-visibility.mjs`; plus the two findings above, moons and dwarf planets not searchable, stored planet brightness, Popular rows built together.

## Owner gates that stay open

No operation is cleared and none has a live capture: `sesame_name`, `sesame_designation`, `vizier_gaia_dr3`, `esa_gaia_dr3`, `jpl_sbdb_exact`, `jpl_sbdb_name`, `celestrak_satcat_exact`, `celestrak_satcat_name` (each its own clearance), then permitted captures (C/2025 R3, a PANSTARRS list, an obscure Gaia ID, a SATCAT record, a Sesame answer). Gates G1 (open), G2, G3 (narrowed), G4 (open), G5 (narrowed), G6 (open) are unchanged. R2 publication and O3/O4, AT-HYG licence chain, constellation source, phone budgets and device validation are Phase 20 or owner steps. The satellite limit is not extended.

## Known Stubs

None added. The stub-like states are the reconciled gates themselves.

## Threat Flags

None new. T-18-13 mitigated: rights, fixtures and runtime support are reconciled separately and enforced by the checker. T-18-SC: no dependency added.

## Self-Check

Commits `805dec69`, `6abbde26`, `d4891193`, `b1a97067` are ancestors of HEAD; `docs/next-steps.md` and `.planning/phases/19-*` untouched and unstaged; no `.planning` file staged in a task commit.

## Self-Check: PASSED
