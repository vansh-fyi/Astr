---
phase: quick-261122-fy7
plan: "02"
subsystem: sky-hero
tags: [sky-hero, best-time, design-system, website, dart]
status: complete
requires: ["01"]
provides:
  - "AstrSkyHero.bestTime (data state, cause style) and HomeSkyHero.bestTimeLabel (observed place's local time, or null)"
affects: [sky-hero page, sky-states page, astr_sky_synthesis spec, playground]
key-files:
  modified:
    - docs/astr_sky_synthesis.md
    - website/content/sky-states.mdx
    - website/content/components/sky-hero.mdx
    - website/content/components.mdx
    - website/src/components/app/app-widgets.tsx
    - website/src/components/app/playground.tsx
    - lib/core/design/astr_widgets.dart
    - website/content/flutter/astr_widgets.dart
    - lib/features/dashboard/presentation/widgets/home_sky_hero.dart
    - test/features/dashboard/presentation/widgets/home_sky_hero_test.dart
    - test/core/design/astr_widgets_test.dart
    - website/content/source/lib/features/dashboard/presentation/widgets/home_sky_hero.dart
decisions:
  - "D-02: line reads `Best time: HH:mm – HH:mm` (en dash with spaces), cause style (AstrText.heading, AstrRoles.muted, AstrSpace.f8), hidden with no window, no place or a failed zone lookup"
plan_head_before: 929b8ea94959ae8c0f94743cf7929544eb496e4c
plan_head_after: 5f16c627cb46b6f73925e3e934cc9f0fa4f147d1
commits: 4
actuals:
  tokens: 14000
  tasks: 3
  commits: 4
---

# Phase quick-261122-fy7 Plan B: Best time hero line Summary

The sky hero now shows one muted line under the cause, `Best time: 21:00 – 02:00`, in the observed place's local time, only when a window speaks for the night; docs, website component and playground came first, then `AstrSkyHero`, `HomeSkyHero`, tests.

## Commits

| Id | Hash | Message | Files |
|----|------|---------|-------|
| R0b | 778aff6 | docs(spec): the hero shows Best time only when a window speaks for the night | docs/astr_sky_synthesis.md |
| W1b | 7bb42d1 | docs(website): Best time line on the sky hero | sky-states.mdx, sky-hero.mdx, components.mdx, app-widgets.tsx, playground.tsx |
| R1b | ac49fcf | feat(home): the sky hero shows Best time in the observed place's local time | astr_widgets.dart (AstrSkyHero hunks only), home_sky_hero.dart, home_sky_hero_test.dart, astr_widgets_test.dart |
| W2b | 5f16c62 | docs(website): mirror AstrSkyHero bestTime and sync home_sky_hero | website/content/flutter/astr_widgets.dart (hand hunk), content/source copy of home_sky_hero.dart (cp) |

R1b has no website path; W2b has website paths only. Nothing under `.planning/` committed; ROADMAP.md untouched; `sync-source.mjs` / `npm run sync` never run.

## What was done

- Spec section 9 Hero bullet, Sky states Hero bullet and a new copy bullet; Sky hero page: preview text, `bestTime` on the Starry skies and Planets visible examples (Cloudy has none), variants text, Flutter and React usage, API row, tokens row, DocNote (zone and right-now chips stay removed); components overview row.
- `AppSkyHero` `bestTime` prop rendered after the cause with `app-hero-cause`; playground "Best time" toggle (initial on, data state only, never with cause cloud), React and Flutter code generated through existing formatting.
- `AstrSkyHero.bestTime` (data state only; loading, unavailable and no-night ignore it), existing tokens only.
- `HomeSkyHero.bestTimeLabel(SkyVerdict, GeoLocation?)`: converts both window instants with `observerTime`, two-digit hour and minute like the highlights feed, joined by en dash with spaces; null on a null edge, a null place or any thrown zone lookup. `build` watches `astrContextProvider.select(valueOrNull?.location)` and passes `bestTime` to the data hero only.
- Tests: hero test replaced the old "no text containing Best" assertion (line shown once, below the cause; Zone and Now chips still absent); Keswick shows 16:30 – 21:30 after selecting the place; whole-night fallback shows no line; `bestTimeLabel` null cases, midnight crossing and half-hour zone (Delhi), a cleared zone database hides the line; no Best time in polar day, unavailable (zone missing) and loading; `AstrSkyHero` test for order, identical `TextStyle` to the cause, hidden when null, ignored outside data.

## Test and gate results

| Check | Before | After |
|-------|--------|-------|
| flutter test home_sky_hero_test.dart + astr_widgets_test.dart | passing (baseline) | 87 passed, 0 failed |
| flutter analyze (astr_widgets.dart, home_sky_hero.dart, website mirror, both test files) | No issues found | No issues found |
| `npm --prefix website exec -- tsc --noEmit` / `npm --prefix website run lint` | clean | clean |
| fy7-check-gate.mjs (check-docs) | baseline failure, 6 drifted owner copies | baseline failure unchanged: same six copies (location_sheet, home_screen, visibility_provider, atmospherics_sheet, conditions_graph, hourly_forecast_list); `home_sky_hero.dart` copy matches. Helper baseline not extended: astr_list.dart and astr_widgets.dart are not in the source manifest |
| fy7-scratch-gate.sh (build, build:turbo, check --http prod, port 3107, scratch copy) | passed (plan A) | passed; scratch `.next` deleted; owner dev server untouched. The turbopack "Dynamic filesystem access" warning in `web-source.ts` is pre-existing |
| home_screen_test.dart (pages/) | 4 failing | 4 failing (same) |
| hourly_forecast_list_test.dart | 1 failing | 1 failing (same) |
| token_mirror_test.dart | 1 failing at "widgets" | 1 failing at "widgets" (owner opacity experiment and compact AstrPill; at HEAD the lib and mirror files are byte-identical, verified with diff) |
| atmospherics_sheet_test.dart / astr_list_test.dart | not baselined | 3 and 4 failing: owner in-progress files, no mention of Best time, not touched |

Not run: the visual screenshot check at about 1280 and 500 wide (no dev server was started; the scratch gate's headless Chrome only checked console and status), a device launch, the full `flutter test` suite.

## Deviations from Plan

**1. [Process, Rule 3 - staging] Filtered patch needed rebuilding.** Applying a filtered `git diff -U0` of the working tree with `git apply --cached --unidiff-zero` placed the zero-context insertions at the wrong lines (git positions pure insertions by the new-side number, which includes the owner's earlier hunks). I unstaged that path and regenerated the patch against a temporary file equal to HEAD plus only the AstrSkyHero changes (scratchpad), then applied it with the same `git apply --cached --unidiff-zero`. `git diff --cached` showed only the AstrSkyHero hunks; `git diff -U0` afterwards showed only the owner's compact AstrPill hunks and the Mag.m5 opacity experiment (both still uncommitted and unmirrored).

**2. [Plan wording] Task 2 verify grep.** The plan's mirror-difference grep expected only the opacity experiment; the owner's new compact AstrPill hunk also differs. Checked by hand: the lib and mirror differ only by the two owner hunks, and `git show HEAD:lib/core/design/astr_widgets.dart` equals the mirror byte for byte.

**3. [Rule 2 - test] Unresolvable-zone test.** NaN coordinates do not make `lat_lng_to_timezone` throw, so the hidden-on-failed-lookup case clears the timezone database in the test (restored with `addTearDown`).

**4. [Process] Red-first was not observed.** Per D-03 the code (Task 2) precedes the tests (Task 3); no separate red run was made, except that the plan expected the old "Best" assertion to fail until replaced.

**5. [Drift list] Six drifted source copies, not five** (as in plan A), the sixth being `hourly_forecast_list.dart`; the gate treats the set as the baseline.

## Known Stubs

None.

## Threat Flags

None new. T-fy7-05: `bestTimeLabel` uses only the observed place's zone; a null place or a failed lookup hides the line (tested with two places and a cleared database). T-fy7-06: staged lists checked before each commit; owner experiments were neither committed, reverted nor mirrored.

## Open item for the owner

The playground hides Best time for the Cloud cause because a Cloudy night never has a window; the live gallery follows the same rule. The wording and the en dash form remain proposals for review.

## Self-Check: PASSED

- Commits 778aff6, 7bb42d1, ac49fcf, 5f16c62 are ancestors of HEAD; `git rev-list --count 929b8ea..HEAD` is 4.
- Staged list is empty; every owner file (astr_list.dart, astr_widgets.dart owner hunks, home_screen.dart, location_sheet.dart, locations_screen.dart, atmospherics_sheet.dart, conditions_graph.dart and test, hourly_forecast_list.dart, docs/next-steps.md, docs/catalogue-spec.md) is still modified and uncommitted.
- No file deletions in any commit.
