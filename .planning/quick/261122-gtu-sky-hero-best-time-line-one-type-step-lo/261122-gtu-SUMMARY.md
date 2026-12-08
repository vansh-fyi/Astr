---
phase: quick-261122-gtu
plan: "01"
subsystem: sky-hero
tags: [sky-hero, best-time, typography, design-system, website, dart]
status: complete
requires: [261122-fy7]
provides:
  - "Sky hero Best time line at type step -1 (13), muted; cause stays at step 0"
key-files:
  modified:
    - website/content/components/sky-hero.mdx
    - website/src/components/app/app-ui.css
    - website/src/components/app/app-widgets.tsx
    - lib/core/design/astr_widgets.dart
    - website/content/flutter/astr_widgets.dart
    - test/core/design/astr_widgets_test.dart
    - test/features/dashboard/presentation/widgets/home_sky_hero_test.dart
plan_head_before: 5f16c627cb46b6f73925e3e934cc9f0fa4f147d1
plan_head_after: c623e12 (see git log)
commits: 3
actuals:
  tokens: 6000
  tasks: 3
  commits: 3
---

# Quick 261122-gtu: Best time line one type step lower Summary

The Best time line on the sky hero is now step -1 (13) muted (`.app-hero-best` on the web, `AstrText.labelMd.copyWith(color: AstrRoles.muted)` in Flutter), while the cause stays at step 0 muted. Wording, order, gap, data-state-only and hidden-with-no-window rules are unchanged.

## Commits

| Id | Hash | Message | Files |
|----|------|---------|-------|
| W1c | 651cf6a | docs(website): the sky hero Best time line is one type step below the cause | sky-hero.mdx, app-ui.css, app-widgets.tsx |
| R1c | af5fd1b | feat(design): sky hero Best time line at type step -1, muted | astr_widgets.dart (AstrSkyHero hunks only, 4 hunks), astr_widgets_test.dart, home_sky_hero_test.dart |
| W2c | c623e12 | docs(website): mirror the AstrSkyHero Best time step -1 line | website/content/flutter/astr_widgets.dart |

Every message ends with the Co-Authored-By line. No path under `.planning/` committed; ROADMAP.md untouched; `sync-source.mjs` / `npm run sync` never run. Nothing staged afterwards.

## What was done

- Planning grep for "cause's style / same style / as the cause" over the spec, Sky states page, components overview, sky-hero page and `website/src`: no hit, so no root docs commit and no other page edited.
- Web: new single-line `.app-hero-best` under `.app-hero-cause` (`--text-s-1` size, line-height, letter-spacing; weight 500; `--c-muted`; existing tokens only, selector approved by the orchestrator). `AppSkyHero` renders `bestTime` in its own `app-hero-best` span (data state only, after the cause, before the note). Sky hero page: token row `--text-s-1, muted` / `AstrText.labelMd, AstrRoles.muted` (Cause row stays `--text-s0`), CSS excerpt lists `.app-hero-best`, `bestTime` API row and DocNote say it is one step below the cause.
- Flutter: `AstrSkyHero` class and field doc comments reworded; `why` list in the data state holds the cause only; a separate `Text(bestTime!)` after the `why` loop, data state only, style `AstrText.labelMd.copyWith(color: AstrRoles.muted)`, no height, letterSpacing or fontSize set. Same edit applied by hand to the website mirror (HEAD plus only this hunk); `AstrSkyHero` text identical in both files.
- Tests: `AstrSkyHero` test now asserts Best time style equals labelMd muted, fontSize `AstrType.sNeg1`, height and letterSpacing equal labelMd's, and the cause equals `AstrText.heading` muted at `AstrType.s0`, larger than Best time (other assertions kept). `home_sky_hero_test.dart` first test asserts the same two styles on the rendered Home texts.
- Red check: before editing the test, the old "Best time style equals cause style" assertion failed (astr_widgets_test.dart line 884), proving Task 2 took effect.

## Results

| Check | Before | After |
|-------|--------|-------|
| flutter test astr_widgets_test.dart + home_sky_hero_test.dart | 87 passed (SUMMARY-B) | 87 passed, 0 failed |
| flutter analyze (astr_widgets.dart, mirror, both tests) | No issues found | No issues found |
| tsc --noEmit / website lint | clean | clean |
| fy7-check-gate.mjs (check-docs) | baseline failure, 6 drifted owner copies | baseline failure unchanged (case B): same six copies (location_sheet, home_screen, visibility_provider, atmospherics_sheet, conditions_graph, hourly_forecast_list). Helper baseline not extended. astr_glass.dart and astr_nav.dart did not appear in the drift set |
| fy7-scratch-gate.sh (build, build:turbo, check --http prod, port 3107) | passed (plan B) | passed; scratch build deleted; owner `.next` and dev server untouched |
| token_mirror_test.dart | 1 failing (owner hunks in astr_widgets.dart at "widgets") | still 1 failing, byte comparison of lib vs mirror, which still differ by the owner's two hunks; HEAD lib and mirror copies are byte-identical (checked with rev-parse) |
| home_screen_test, hourly_forecast_list_test, atmospherics_sheet_test, astr_list_test | known failing | not run again; unrelated, not touched |

Not run: visual check of `/components/sky-hero` at about 1280 and 500 wide (no dev server started), the full `flutter test` suite, a device launch.

Owner hunks: after R1c, `git diff -U0 -- lib/core/design/astr_widgets.dart` shows only the owner's AstrPill `compact` hunks and the AstrSkyBackground Mag.m5 experiment (0 lines matching bestTime, labelMd or AstrSkyHero). Other owner files (astr_list, astr_glass, astr_nav, hourly_forecast_list, atmospherics_sheet, home_screen, location_sheet, locations_screen, conditions_graph and its test, docs/next-steps.md, docs/catalogue-spec.md, .planning/*) remain modified and uncommitted.

## Deviations from Plan

None in substance. The filtered patch built against HEAD (head.dart vs the edited mirror, `--label` paths, `git apply --cached --unidiff-zero`) applied cleanly on the first try; staged diff had four AstrSkyHero hunks only (hunk 1's header context reads AstrBusyAction because it is the class doc comment just above AstrSkyHero).

## Notes for the owner

- `android/gradle/wrapper/gradle-wrapper.properties` shows as modified in the tree (a Gradle-written timestamp from 2026-11-01 and a changed distribution URL). It is not part of this task and was not touched or staged.
- The Sky hero page sentence cites "(typography)" as plain text for the type-step rule, not a link.

## Known Stubs

None.

## Threat Flags

None new. T-gtu-01/02/03 mitigated: explicit paths only, patch staged against HEAD, `git diff --cached` and `git diff -U0` checked before and after, lib and mirror HEAD copies byte-identical, sync never run.

## Self-Check: PASSED

- Commits 651cf6a, af5fd1b, c623e12 are in HEAD history in that order; `git rev-list --count 5f16c62..HEAD` is 3.
- Staged list empty; no file deletions in any commit.
