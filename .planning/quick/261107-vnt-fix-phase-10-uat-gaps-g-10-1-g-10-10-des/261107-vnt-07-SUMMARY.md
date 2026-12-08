---
phase: quick-261107-vnt
plan: "07"
subsystem: top-bar
status: complete
gap_ids: [G-10-4]
requirements: [UX-02, DOC-01]
tags: [top-bar, nav-bar, button, docs-parity]
provides:
  - "AstrTopBar: location pill and arrows-and-date group are the same fixed width (AstrSize.controlCompact*2 + AstrSpace.f55 + AstrSpace.f3*2 = 129), the logo (f34, unchanged) sits on the exact column centre, a long place name ends in an ellipsis on one line"
  - "Date pill AstrSpace.f55 (was f89), group gap AstrSpace.f3 (was f5)"
  - "AstrGlassButton snug / AppButton snug: side padding f5, so a label fits a f55 control"
key-files:
  created:
    - test/core/design/astr_nav_test.dart
  modified:
    - website/content/flutter/astr_nav.dart
    - website/content/flutter/astr_glass.dart
    - lib/core/design/astr_nav.dart (mirror, cmp identical)
    - lib/core/design/astr_glass.dart (mirror, cmp identical)
    - website/content/components/nav-bar.mdx
    - website/content/components/button.mdx
    - website/src/components/app/app-nav-bar.tsx
    - website/src/components/app/app-icons.tsx (own hunks)
    - website/src/components/app/app-ui.css (own hunks)
    - website/src/components/app/playground.tsx (own hunks)
decisions:
  - "Control height is UNCHANGED (AstrSize.controlCompact, 34). The owner chose to run the plan as written: 'one scale lower' is applied only to the date pill width (f89 to f55) and the group gap (f5 to f3). This reading is a proposal for owner review and is stated as such on nav-bar.mdx."
  - "Added a snug option to the shared button (Rule 3). A f55 pill with the compact f13 side padding leaves 27 for the label, so 'Oct 10' would show as 'O...'. Snug uses f5 padding (43 left). Not in the plan's file list; documented on button.mdx (API row, token row, CSS excerpt)."
  - "Narrow guard: when the column is narrower than both flanks plus logo plus two f8 gaps, both flanks shrink together and the stepper group scales down (FittedBox scaleDown), so the logo stays centred and nothing overflows."
actuals:
  tokens: 60000
  tasks: 2
  commits: 4
plan_head_before: f66c6724345e57ca8e7fdc8d4ffe5c0573f2872f
plan_head_after: 5b13991eac38d8e6cf5d339ee769c4f1a42732aa
---

# Phase quick-261107-vnt Plan 07: Top bar equal flanks Summary

**The top bar is now two equal fixed-width flanks (129) around a centred 34 logo, with a truncating location pill and a narrower date pill; control height is unchanged at 34.**

## Control height is unchanged (read this first)

The user was told and chose to run the plan as written. Controls were not made smaller: compact controls stay at `AstrSize.controlCompact` (34), as `website/AGENTS.md` allows no smaller control size. "One scale lower" was applied to the two sizes the docs leave free: the date pill width f89 to f55 and the gap inside the group f5 to f3. This is the owner-requested reading and a proposal for owner review; nav-bar.mdx says so in plain words. If the owner meant smaller controls, that needs a docs decision first.

## What was done

1. **Site first (99da394, with 5b13991 correcting it).** `nav-bar.mdx`: top-bar sentence rewritten, Date pill row changed, new Group width, Equal flanks and Pill truncation rows, a long-place-name example in the preview, Flutter parameter note, CSS excerpt adds `.app-navbar-loc`. `button.mdx`: wrapLabel example now reads Choose last known Location (matches the app, plan 06), `snug` API row, token row and CSS excerpt. React: `AppNavBar` top variant takes `location` and `date` (defaults unchanged), the date pill is `AppButton snug`. CSS: one `--flank` custom property from spacing tokens, both flanks use it, date button f55, group gap f3, `.app-button.is-snug`. Playground: Long place name toggle, code strings in step, wrapLabel label strings updated.
2. **Flutter (c3858db app, 2d7417e website).** Tests first (`astr_nav_test.dart`, 20 tests). `AstrTopBar` keeps its constructor; flanks are `_kTopBarFlank`, a const compound of tokens. Canonical files copied to the mirror with `cp`, `cmp` identical.

## Verification (printed results)

| Check | Result |
|---|---|
| `tsc --noEmit`, `npm run lint`, CSS brace balance | pass |
| `cmp` canonical vs `lib/core/design` for astr_nav.dart and astr_glass.dart | identical |
| `flutter test test/core/design test/app/router test/navigation test/features/context` | 333 passed, 0 failed (includes token_guard and token_mirror) |
| `astr_nav_test.dart` | 20 passed: pill and group both exactly 129 for five label/date pairs, logo centre equals column centre (0.5 tolerance), 600 wide host holds the 377 column, date pill f55, gap f3, heights 34, ellipsis and single line for a long name with unchanged pill width, semantics label keeps full name, 200 percent text with no exception, disabled state with no handlers, each handler fires, snug fits a 39 wide label in f55 where the regular padding does not |
| `flutter analyze` on touched libs and `astr_nav_test.dart` | no issues in my files (remaining infos in other tests are pre-existing) |
| Website gate script | `RESULT: all website gates passed.` (tsc, lint, sync, sync --check, build, build:turbo, check with 89 copies matching, check --http prod: console and server log clean) |

## Deviations from Plan

**1. [Rule 3 - blocking] `snug` on the shared button.** Not in the plan's files (adds `astr_glass.dart`, `app-icons.tsx`, `button.mdx` beyond the list). Without it the f55 date pill cannot show its text. Documented 1:1 in button.mdx, React and Flutter.

**2. [Plan claim not true] "Every drawn 34 control keeps a 55 by 55 hit area".** The top bar never had it (the tiles and pills are not wrapped in `AstrHitTarget`; `focus-and-hit-targets.mdx`, the owner's untracked page, says so). It cannot be added inside this flank: the group is 129 wide and three 55 targets are 165, so they would overlap. I did not add it and did not assert it in tests. nav-bar.mdx states it as an open item for the owner. This is a pre-existing gap, not a regression.

**3. [Process] Mistaken staging, corrected.** `git add` of whole `nav-bar.mdx` in 99da394 swept in the owner's two uncommitted hunks (a NightPickerSheet excerpt of an untracked source copy and a note linking an untracked page), which would break a clean checkout. 5b13991 removes them from the committed file; they are still in the working tree. History therefore holds an add and a remove of those lines.

**4. [TDD] Red phase was a compile failure** (snug parameter did not exist, tests written first); I wrote the implementation before re-running the behavioural tests individually. One assertion needed a tolerance (Ahem width 39.09) and a `pumpAndSettle` for the padding animation.

`scaffold_date_stepper_test.dart` and `navigation_test.dart` needed no edits; they pass unchanged.

## Not verified (stated plainly)

- No screenshot or visual review at desktop or narrow width, in a browser or on a device. Layout is proven by widget tests with the Ahem test font (13 px per glyph, wider than Satoshi); Satoshi's real rendering of "Oct 10" and "May 28" in the 43 wide snug content area was not measured (estimated about 38 to 43).
- 55 hit areas on the top bar (see deviation 2).
- No Cloudflare deploy and no production call.

## Known Stubs

None.

## Threat Flags

None new. T-vnt-17: truncation hides nothing that is not available elsewhere; the Semantics label keeps the full name (test) and the location sheet shows it. T-vnt-18: owner hunks in app-ui.css, app-icons.tsx, playground.tsx and nav-bar.mdx left in the tree (nav-bar.mdx after correction 5b13991).

## Commits (plan base f66c672)

- 99da394 site: nav-bar.mdx, button.mdx, React, CSS, playground
- c3858db app: mirror of astr_nav.dart and astr_glass.dart, astr_nav_test.dart
- 2d7417e website: canonical astr_nav.dart and astr_glass.dart
- 5b13991 website: take the owner's untracked-page references back out of nav-bar.mdx

## Left unstaged / uncommitted (owner hunks, untouched)

`.gitignore`, `android/gradle/wrapper/gradle-wrapper.properties`, `android/build/`, `docs/catalogue-spec.md`, `docs/next-steps.md`, the owner hunks of `website/content/components/nav-bar.mdx` (NightPickerSheet excerpt and hit-target note), the rest of `app-ui.css`, `app-icons.tsx`, `playground.tsx`, `app-feedback.tsx`, `app-foundations.tsx`, `app-graphs.tsx`, `app-object-graph.tsx`, `app-widgets.tsx`, `graph-pill.tsx`, `tokens.ts`, `styles.css`, `docs-nav.ts`, `mdx-components.tsx`, `check-docs.mjs`, `manifest.json`, other component pages, the deleted source copies and untracked owner pages, and `.planning` files. SUMMARY, STATE and PLAN are not committed (orchestrator).

## Self-Check: PASSED

- 99da394, c3858db, 2d7417e, 5b13991 are ancestors of HEAD; `git rev-list --count f66c672..HEAD` = 4.
- `astr_nav_test.dart` exists; `cmp` identical for both mirrors.
