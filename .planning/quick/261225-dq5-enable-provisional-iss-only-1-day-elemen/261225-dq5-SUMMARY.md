---
phase: quick-261225-dq5
plan: 01
subsystem: iss-tracking
tags: [iss, element-age, provisional, owner-waiver, satellite-observing]
requires:
  - phase: 17-iss-tracking-in-objects
    provides: orbit repository, ISS projection, Objects route, preregistered section 8 rule
provides:
  - ISS-only provisional element age of 1 day (owner waiver 2026-12-25), not qualified
  - provisional pill on the station's route
  - docs section 9 and website wording that say provisional, not qualified
affects: [17-07 Task 3, 17-10, CAT-07 (unchanged, still open)]
tech-stack:
  added: []
  patterns: [identity-aware early-out beside the single enforcing boundary]
key-files:
  created: []
  modified:
    - lib/features/catalog/data/services/satellite_observing.dart
    - lib/features/catalog/presentation/providers/iss_tracking_provider.dart
    - lib/features/catalog/presentation/providers/catalogue_observing_provider.dart
    - lib/features/catalog/presentation/widgets/iss_tracking_section.dart
    - docs/iss-orbit-qualification.md
    - website/content/planets-sky.mdx
key-decisions:
  - "D-02 recorded as the owner's waiver of 2026-12-25: station only, 1 day inclusive either side of the epoch, provisional, not qualified"
  - "The class map qualifiedElementAge stays empty and byte-identical; the waiver is a separate one-key constant that the test-only injection never carries"
requirements-completed: [QUICK-261225-dq5]
requirements-advanced: [ISS-04]
status: complete
duration: about 50 min
completed: 2026-12-25
commits: 4
plan_head_before: a8bb11831619639ed8402c8912eb213641989770
plan_head_after: 257f6a4df08a8b1a0a458d8e14c46d6e1892c3ca
actuals:
  tokens: 90000
  tasks: 3
  commits: 4
---

# Quick 261225-dq5: Provisional ISS-only 1 day element age Summary

The station alone now computes position and passes from a CelesTrak set inside 1 day either side of its element epoch (inclusive), by the owner's waiver of 2026-12-25 ("option 2, turn it on now with a 1 day limit"). It is provisional and not qualified, and every changed file says so.

## Commits (not pushed)

| # | Hash | Subject |
|---|------|---------|
| 1 | 40cf2d4 | feat(iss): enable a provisional ISS-only element age of 1 day (owner waiver 2026-12-25) |
| 2 | ab9afd2 | feat(iss): tell the station's route that the orbit limit is provisional |
| 3 | 92c5819 | docs(iss): record the owner's provisional ISS-only 1 day limit and what stays pending |
| 4 | 257f6a4 | docs(website): state the provisional ISS limit on the sky, Readout and List row pages |

All four carry the Co-Authored-By trailer. Nothing under `.planning/` and no `CLAUDE.md` was staged or committed. The `.planning/phases/17-iss-tracking-in-objects/17-UI-SPEC.md` copy-contract row was edited on disk only (it is a tracked file and shows as modified, unstaged, as the plan said).

## What was built

- `SatelliteObserving`: new `provisionalElementAge` (one key, the station's Astr ID, 1 day); `hasElementAgeFor` and `isProvisionalFor`; the single lookup in `_prepare` takes a class limit first, then the provisional one only for near-Earth, the station's object ID and a solution ID beginning `25544@` (source and schema were already pinned earlier in `_prepare`). Everything after the lookup is reused unchanged. `qualifiedElementAge` is empty and its declaration line is byte-identical; the injection constructor carries an empty provisional map.
- `iss_tracking_provider.dart`: the two class-only checks became the identity-aware early-out; `IssOrbitDetails.provisionalLimit` (in equality, carried by the refresh copy).
- `iss_tracking_section.dart`: one quiet info pill under the next pass, "Provisional orbit accuracy" middle dot "Times are approximate", spoken form, told once per build, only while a value is computed.
- Docs: `iss-orbit-qualification.md` section 9 (decision, what is enabled, evidence and its limits, claimed and not claimed, what stays pending, what happens if the evidence fails, what a person sees); status paragraph and two section 6 rows updated; satellite-qualification, runtime-contracts, session-handoff (family table and evidence map untouched), catalogue-spec, orbit-provider-contracts and the on-disk-only twilight-and-iss delivery paragraph.
- Website: Readout, List row, planets-sky (opening, family table, satellite paragraphs, route section rewritten, evidence table row added, open items) and the synced source copy.

## What the user sees on the ISS route now

Opening the station sends one CelesTrak request (`CATNR=25544`, `FORMAT=CSV`; the 500/503 retry stays off). Inside a day of the set's epoch: next likely visible pass, live position, pass rows, one quiet pill "Provisional orbit accuracy · Times are approximate" under the next pass, and under Orbit details the orbit epoch, fetch time and "Station manoeuvres can shift pass times." More than a day from the epoch: `--:--` with "Orbit data too old" and no provisional pill. Any state with no limit: "Orbit accuracy not yet verified". No Retry, no update promise. With a fresh set the horizon is about the next 24 hours minus its age.

## Verification (real results)

| Check | Result |
|---|---|
| Task 1 guards: class declaration byte-identical, single occurrence, injection constructor not referenced in lib outside its file, no diff in repositories/scripts/website, observing provider diff is comments only, no new test line names the real transport | all pass |
| `flutter analyze` on the four changed lib files and six changed test files | No issues found |
| Task 1 test set (satellite_observing, iss_tracking_provider, iss_pass_visibility, catalogue_orbit_integration, orbit_provider_client, catalog/presentation, iss_observer_site_provider) | 440 passed, 0 failed |
| `flutter test test/features/catalog/presentation test/core/design` (after Task 2) | 633 passed |
| Whole suite `flutter test --no-pub` | exit 0: 3197 passed, 12 skipped, 0 failed |
| `qualify_iss_orbit.py self-test` | ok, 125 checks (frame-route self-check not run: pinned wheels not installed) |
| `catalogue_matrix_check.py --check` | ok |
| `check_observing_family_acceptance.py --self-test` / `--check` | self-test ok; `--check` exit 1, output identical to the baseline (diff empty) |
| Sections 1 to 5, 7 and 8 of the qualification doc | byte-identical to base 87840e5 |
| Long-decimal gate on added doc and website lines; "paused until" grep over lib, website/content, docs | none found |
| `node website/scripts/sync-source.mjs` and `--check` | ok, 130 copies match |
| Website `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check` | all exit 0 (no dev server was running) |

## Renders and screenshots

Flutter test-engine renders (icons draw as boxes; not a device render), temporary file deleted, tree confirmed clean of it: `/private/tmp/claude-501/s/052942791630/scratchpad/shots/provisional-390.png`, `provisional-1200.png`, `provisional-390-150pct.png`. Viewed: the pill sits under the next pass and above Live position at all three sizes, no overflow; at 150 percent the pill wraps to two lines inside itself.

Real headless Chrome captures (CDP, served by `next start` on port 3917, then stopped by PID) in `/private/tmp/claude-501/s/052942791630/scratchpad/dq5shots/`: `planets-route`, `planets-evidence`, `readout`, `list-row`, each at 1440 and 500 wide. Horizontal overflow false and zero console errors for all eight. I viewed planets-route 1440 and 500, planets-evidence 1440, readout 500 and list-row 1440; I did not open planets-evidence 500, readout 1440 or list-row 500 (the same script reported no overflow or error for them).

## Deviations from Plan

1. **[Rule 3 - Blocker] Diff-guard base.** The plan names 87840e5, but two later commits (map-star, a8bb118) changed `website/`, so the guard `git diff --quiet 87840e5 -- ... website` could not pass. I used a8bb118 (HEAD at start) for the repository/scripts/website/design guards and 87840e5 for the observing-provider comment-only guard and the doc byte-identity check. The "signed equals total" gate against 87840e5 counts the two earlier map-star commits (6 total, 4 signed); measured from a8bb118 it is 4 of 4.
2. **Tracer RED was by compile failure.** The new satellite test group was run first and failed to compile (the new API did not exist), then passed after the code. The provider and route tests were written beside the code in the same pass.
3. **Provisional pill placement.** Shown in the next-pass region's data branches, and under the position only when no pass region could say it (the told-once guard prevents a second one).

Total deviations: 3, none changing behaviour asked for.

## Known findings, not fixed

- At 150 percent text at 390 wide the screen title "International Space Station" breaks inside a word (Internatio / nal). It already appeared in the 17-10 audit at 320 wide and 200 percent; it is the shared detail header, not this change.
- `IssRefusal.orbitUnqualified` stays for a service with no limit; its doc comment was reworded.

## Not run

`npm run check -- --http prod` (production request), any `capture`, any network or production request, a device or simulator, a screen reader, Red Mode on a device, the third capture (earliest 2026-12-28T03:41:02Z), and the 516 pre-existing `flutter analyze lib` findings (not part of this plan).

## Open items

- Third capture on or after 2026-12-28T03:41:02Z, then `inventory` and `compare --report`; scoring of the preregistered 2.0 degree rule is still pending.
- If that evidence blocks the 1 day window, narrow or remove the provisional limit (docs section 9.6); that is the owner's decision under D-02.
- CelesTrak written permission for a retry after a 500 or 503 (still keep-stopped, retry off).
- Device, VoiceOver, TalkBack, Red Mode and reduced-motion runs on the real route.
- STATE.md row and ROADMAP left to the orchestrator; ISS-01 to ISS-04 stay unchecked.

## Self-Check: PASSED

Commits 40cf2d4, ab9afd2, 92c5819, 257f6a4 exist on main; the changed lib, test, docs and website files exist; `qualifiedElementAge` declaration present; nothing staged.
