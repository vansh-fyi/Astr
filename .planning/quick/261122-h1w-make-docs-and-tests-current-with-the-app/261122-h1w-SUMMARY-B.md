---
phase: quick-261122-h1w
plan: "02"
subsystem: design-system-app
tags: [design-system, flutter, hero-region, pill, readout, sheet, tests]
status: complete
requirements: [H1W-01, H1W-02, H1W-03, H1W-04, H1W-05, H1W-06, H1W-07, H1W-08, H1W-10, H1W-11, H1W-12]
commits: 7
plan_head_before: 65cff4bf6a2d57b60d150dae1c42795cbb25b7f5
plan_head_after: 9da289ac576d7973873dd4643085f3ffb69387b7
actuals:
  tasks: 3
  commits: 7
---

# Phase quick-261122-h1w Plan B: Components, screens and design tests Summary

Plan B only. The design system and the screens reach the documented end state (no experiment flag, no local copy of a component, tokens only) and the design-level tests are current. Plan A is untouched; plan C was not run.

status: complete (all three tasks, seven commits, no blocker).

## Commits

| Id | Hash | Files |
| --- | --- | --- |
| R1 | e67b712 | astr_widgets.dart, astr_list.dart, astr_glass.dart, astr_nav.dart, astr_feedback.dart |
| R2a | a42864c | home_screen.dart (filtered patch against HEAD; G-10-13 hunk left out) |
| R2b | c547c37 | atmospherics_sheet.dart, hourly_forecast_list.dart |
| R2c | bcdf8c0 | location_sheet.dart, locations_screen.dart |
| R2d | 08c3c94 | home_sky_hero.dart |
| R3 | 53e1c56 | six files under test/core/design |
| R3b | 9da289a | home_sky_hero_test.dart |

All end with `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`. No commit touches website/, docs/ or .planning/.

## What was done

- **Task 1.** AstrHeroRegion uses `AstrLayout.minor` (doc says minor share, component rule, owner decision of 2026-11-22). AstrPill compact: no fixed height, no alignment, no height override, micro style at its natural line, `EdgeInsets.symmetric(horizontal: f5)` (vertical zero), `BorderSide(strokeAlign: strokeAlignOutside)` when compact; non-compact unchanged (f8 by f3, inside stroke). AstrSkyBackground: trial comment removed, doc says magnitude five. `bestTime` doc example uses the hyphen. astr_list.dart: honest docs for AstrHour, AstrHourlyList, AstrListRow (`selectedLabel` null by default), AstrReadout (`badge`, `bars`); the hourly time cell collapsed to `cell(hour.time, values)`. AstrGlassButton `rounded` reads as two named locals (`tileCorner`, `pillCorner`), one radius feeds surface, glow and focus ring. AstrSheet docs say the header tiles sit f3 apart, space grey, 34 with no 55 hit margin (OQ-11), no hit target to be re-added.
- **Task 2.** Home on AstrHeroRegion with f8 under it, flags and the layout import gone, background in its HEAD form. Atmospherics: Visibility readout, no rise-and-set header (the single-child column collapsed to its Row), night window passed, tints, Refresh tile space grey and unwrapped; `HourlyForecastList` doc rewritten (no Now row). Location lists: stale pill gone, `Pinned` stays. Best time joins with ` - `; doc says so.
- **Task 3.** Tests per the plan; see the list below.

## Tests

Baseline (full `flutter test`, taken before the first edit): +1449 ~12 -19. The plan's 17 + the sheet header test = 18, plus `input_recovery_provider_test` "weather that failed offline recovers by itself when the connection returns", which is a timing flake under parallel load (passes alone, 19 of 19; not in Plan B scope; unrelated files).

Red list after Task 1 (`flutter test test/core/design`): astr_list_test 4, red_mode_components_test 1, token_mirror_test 1, astr_feedback_test sheet header 1, and the new AstrHeroRegion share test (as predicted). AstrToast "tap dismisses" showed red once under load and passed alone and on rerun (flake).

After Task 2 (targeted feature tests, recorded not fixed): home_screen_test two layout tests turned green by themselves (offline verdict, Reading the sky); still red: major share, f55 under the region (plan C). home_sky_hero_test 3 red on the en dash (repaired in Task 3). The other baseline reds unchanged (location_sheet, locations_screen, atmospherics_sheet 3, conditions_card 1, hourly_forecast_list 1).

After (full `flutter test`): +1479 ~12 -10. The 10: token_mirror_test (plan C mirrors the five files), home_screen_test 2, atmospherics_sheet_test 3, conditions_card_test 1, hourly_forecast_list_test 1, location_sheet_test 1, locations_screen_test 1 (all plan C). `flutter test test/core/design` plus home_sky_hero_test: all pass except token_mirror_test.

New or repaired tests: AstrPill compact height computed from `AstrText.micro` and `labelSm` (not a literal), no fixed constraints, padding, text style, outside stroke known and quiet, non-compact regression; AstrHeroRegion minor share; AstrSkyBackground (Opacity at Mag.m5 over ink, wash gradient); AstrHour tints; AstrReadout badge, icon fallback, hidden while loading and unavailable, bars with `3 of 5`, bars over meter, badge readout as tall as icon readout at 100 and 200 percent text; AstrListRow without the Selected pill, `isSelected` on pressable and static rows, `selectedLabel` opt-in; red mode test no Selected/Now words; AstrGlassButton rounded (radius, focus ring, heights, type step); top bar buttons rounded; sheet header tiles (Close tile, space grey, sm edge, f3 gap, no AstrHitTarget, tap area is the tile); Best time hyphen with an en/em dash absence check.

Gates: `flutter analyze` on the five design files, the six app files and the seven tests: No issues found. token_guard_test and astr_graph_test pass.

## Deviations from Plan

- **[Rule 1 - Bug]** `AstrListRow` built the trailing Wrap when `selected` was true even without a label or a trailing widget; an empty Wrap still added the row's f13 spacing. The condition is now `trailing != null || (selected && selectedLabel != null)` (commit R1).
- **[Rule 3 - Blocking]** `red_mode_components_test.dart` used deprecated `SemanticsNode.hasFlag` (three infos, pre-existing); the plan's analyze gate needs "No issues found", so it now uses `flagsCollection.isSelected`.
- The hourly time cell column was collapsed, and the single-Row Atmospherics column too (both as the plan allows; layout identical).
- Baseline had one extra red that is a flake (see Tests). No other deviation.

## Out-of-scope state verified

`git diff -U0` of home_screen.dart is one hunk (the `onRefresh` G-10-13 hunk naming SelectionOrigin); conditions_graph.dart and its test, docs/next-steps.md, docs/catalogue-spec.md, the gradle wrapper, .gitignore and .planning stay modified and unstaged; the index is empty; highlights_feed.dart untouched.

## Known Stubs

None.

## Not run

Device or visual check of the compact pill (the outside hairline sits one stroke beyond the 20-tall box), the rounded buttons and the sheet header: widget tests only. check-docs and the website mirror are plan C.

## Open questions touched

- **OQ-4** Selected and Now carry no word; the selected row is told by edge, wash and Semantics (proven by tests).
- **OQ-5** The hourly rows still have no Semantics for the current hour; no behaviour exists to test, none invented (AstrHour docs say so).
- **OQ-6** home_screen.dart (G-10-13) and conditions_graph.dart stay uncommitted, so check-docs still sees their drift.
- **OQ-8** The outside stroke paints one hairline beyond the pill box; proven by a widget test (strokeAlign and height), not on a device.
- **OQ-10** Best time hyphen against the Highlights feed en dash (feed untouched).
- **OQ-11** Sheet header tiles drawn 34 with no 55 margin; the test asserts it as it is.

## Self-Check: PASSED

Seven commits exist and are ancestors of HEAD (`git rev-list --count 65cff4b..HEAD` = 7); the listed files exist.
