---
phase: quick-261107-vnt
plan: "02"
subsystem: design-system
status: complete
gap_ids: [G-10-9, G-10-8, G-10-7, G-10-5]
requirements: [UX-02, DOC-01]
tags: [sheet, dialog, busy-action, golden-section, docs-parity]
provides:
  - "Every AstrSheet opens, snaps and caps at the tall share: AstrLayout.major + AstrLayout.major * AstrLayout.minor (about 85.4 percent); snaps minor, major, tall"
  - "AstrSheet / AppSheet optional footer: fixed under the scrolling body, hairStrong hairline, f21 sides, f13 top, f34 plus inset bottom"
  - "AstrDialog / AppDialog stackActions; showAstrDialogResult / showAstrDialog stackActions and dismissible (false = required decision)"
  - "AstrBusyAction / AppBusyAction minimum width AstrSpace.f89, label centred"
key-files:
  modified:
    - website/content/layout.mdx
    - website/content/components/dialog.mdx
    - website/content/components/status.mdx
    - website/content/components/sheet.mdx (untracked owner page, edited in place, not committed)
    - website/src/components/app/app-feedback.tsx (dialog and busy hunks committed; sheet hunks not)
    - website/src/components/app/app-ui.css (dialog and busy hunks committed; sheet hunks not)
    - website/src/components/app/component-playgrounds.tsx (untracked owner file, edited in place, not committed)
    - website/content/flutter/astr_feedback.dart
    - website/content/flutter/astr_widgets.dart
    - lib/core/design/astr_feedback.dart
    - lib/core/design/astr_widgets.dart
    - test/core/design/astr_feedback_test.dart
    - test/core/design/astr_widgets_test.dart
decisions:
  - "Tall share built as major + major * minor (equal to major times one plus minor) so no numeric literal enters lib/core/design"
  - "Content-fit sheet keeps its single scroll but now puts the scrolling body in a Flexible above a fixed footer; both Columns stretch so a footer fills the width"
  - "Busy-action minimum width is applied with a ConstrainedBox around the compact glass button; the button's Row already centres its label inside the wider box, so astr_glass.dart is untouched"
  - "Required-decision dialog = barrierDismissible false plus PopScope(canPop: false) around the route content; the action buttons use Navigator.pop, which PopScope does not block"
actuals:
  tokens: 40000
  tasks: 2
  commits: 3
plan_head_before: d825501bad284ce67ce2b03fe9ae48bb5d8fceee
plan_head_after: 76a02e6246ba9a34add928191e3ab32c8178acb7
---

# Phase quick-261107-vnt Plan 02: Tall sheets, sheet footer, stacked required-decision dialog, wider busy action Summary

**Every shared bottom sheet now opens at one documented golden share (about 85.4 percent, major + major x minor) with snaps at minor, major and tall; sheets and dialogs gained the footer, stackActions and dismissible pieces that plan 06 needs, and the busy action is at least f89 wide.**

## What was done

1. **Site first (Task 1).** `layout.mdx` (golden section) states the tall share, its snaps and the content-fit cap. `dialog.mdx` documents `stackActions`, `dismissible` and the location-recovery usage (Couldn't find your location / Choose a place manually or try again. / glass Try again above filled Choose location) on the existing dialog, with API and token rows. `status.mdx` documents the f89 busy-action minimum width. `sheet.mdx` was updated in place (tall share, footer, API and token rows, footer rows with tokens, `.app-sheet[data-snap="tall"]` and `.app-sheet-footer` excerpt selectors). React: `AppSheet` gets `footer` and `snap` of minor, major or tall (default tall); `AppDialog` gets `stackActions` and `dismissible`. CSS: tall calc of `--phi-inverse` times one plus `--phi-inverse-squared` for max-height and `data-snap="tall"`, `.app-sheet-footer`, `.app-sheet.has-footer`, `.app-dialog.is-stacked` (column, stretched, `flex: none`), `.app-busy-action .app-button { min-width: var(--spacing-f89) }`. Playground: sheet gets a Footer toggle and the tall snap (default), dialog gets the Location recovery usage with `stackActions` and `dismissible={false}`; every React and Flutter code string follows the same values.
2. **Flutter (Task 2, TDD).** Tests written and watched fail (compile failure on the new parameters; the busy-width case failed at 54.06 versus 89), then the canonical sources were changed and copied over the mirrors with `cp`, confirmed with `cmp`.

## Proposals for owner review

- **Tall share** = `AstrLayout.major` times one plus `AstrLayout.minor` (about 85.4 percent of the height below the status bar). Taken from the owner's "take much more"; no page stated a value. Marked as a proposal in `layout.mdx` and `sheet.mdx`.
- **Busy-action minimum width** = `AstrSpace.f89`, one scale above f55 on the spacing scale, from "one scale wider". Marked as a proposal in `status.mdx` and in the CSS comment.
- **Footer top padding f13** (between hairline and actions) is my choice from the sheet's own header gap; the plan listed hairline, f21 sides and f34 bottom only. Documented in the `sheet.mdx` token row.

## Verification (printed results)

| Check | Result |
|---|---|
| `tsc --noEmit` and `npm run lint` | passed (also steps 1 and 2 of the gate) |
| CSS brace balance | 309 and 309 (working tree), 248 and 248 (committed blob) |
| `cmp` canonical vs mirror, both files | identical |
| `flutter analyze lib/core/design test/core/design` | 8 infos, none in a line this plan introduced (pre-existing `astr_gradients`, `astr_opacity`, `astr_type`, `red_mode_components_test`); one `unawaited_futures` I introduced was fixed |
| `flutter test test/core/design test/app test/features/context test/features/dashboard test/features/profile` | 630 passed, 0 failed |
| Wider run `test/navigation test/features test/core test/app` | 1271 passed, 12 skipped, 0 failed |
| `token_guard_test` and `token_mirror_test` | passed |
| Website gate script | 1/8 tsc, 2/8 lint, 3/8 sync (87 copied, none changed by this plan), 4/8 sync --check, 5/8 build, 6/8 build:turbo, 7/8 check, 8/8 check --http prod all passed; `RESULT: all website gates passed.` The turbo build prints a pre-existing "Dynamic filesystem access" warning for `src/lib/web-source.ts` (not touched). No `next dev` was running |

## Not done / explicit statements

- **No visual review in a browser or device.** The sheet, dialog and busy-action previews were not screenshotted at desktop or narrow width; the "only if a headless browser is available" step was not run. Heights and positions are proved by widget tests (390 by 844 was not used; the default 800 by 600 test host was, as in the existing sheet tests).
- No Cloudflare deploy, no production call. The only network use was the local `next start` of the gate.
- Screens do not use the new pieces yet (plans 05 and 06).

## Deviations from Plan

- **[Rule 3 - Commit scope]** `sheet.mdx` and `component-playgrounds.tsx` are untracked owner files, and `AppSheet`, its CSS and the sheet playground exist only in the owner's uncommitted working tree (HEAD has no `AppSheet`). I edited them in place but could not stage them without adding the owner's whole file, so the Task 1 commit contains only the tracked, separable work (layout.mdx, dialog.mdx, status.mdx, AppDialog, AppBusyAction and their CSS). The sheet/footer/tall React and CSS and the playground changes are in the working tree, unstaged.
- The tall constant is written `major + major * minor` rather than `major * (1 + minor)` to keep a numeric `1` out of `lib/core/design`; the value is the same.
- Content-fit `AstrSheet` structure changed (a `Column` with a `Flexible` scroll view above the footer) and both sheet Columns now stretch; with no footer the rendered output is unchanged apart from height, asserted by a test.

## Known Stubs

None.

## Threat Flags

None. T-vnt-04: a test asserts a busy action does not call back on a second press. T-vnt-05: edits made in place, only own hunks staged, mirrors checked with `cmp` and `token_mirror_test`. T-vnt-06: `dismissible: false` is opt-in; tests cover barrier, Escape and back leaving the dialog open and both actions returning their result.

## Commits (plan base d825501)

- 0b3669b docs/site: layout.mdx, dialog.mdx, status.mdx, AppDialog, AppBusyAction and their CSS (own hunks only, staged through a blob built from HEAD)
- 3479e10 canonical `website/content/flutter/astr_feedback.dart` and `astr_widgets.dart`
- 76a02e6 app mirror (`lib/core/design/astr_feedback.dart`, `astr_widgets.dart`) and the two test files

## Left unstaged / uncommitted (owner files carrying my edits)

- `website/content/components/sheet.mdx` (untracked owner page, contains my tall share, footer, API and token edits).
- `website/src/components/app/component-playgrounds.tsx` (untracked owner file, contains my sheet Footer and tall snap, dialog Location recovery usage).
- `website/src/components/app/app-feedback.tsx` and `app-ui.css`: the working tree still holds the owner's hunks plus my `AppSheet` (footer, tall snap) and sheet CSS (tall, `.app-sheet-footer`, `.has-footer`) hunks; only my dialog/busy hunks were committed. Note `dialog.mdx` (committed) references the Location recovery playground usage that lives only in the untracked playground file until the owner commits it.
- Other pre-dirty files untouched: `website/content/components/*.mdx` (other pages), `website/content/graphs.mdx`, `website/content/source/*` deletions and `manifest.json`, `website/src/components/app/app-foundations.tsx` and siblings, `.planning/*`, `.gitignore`.

## Self-Check: PASSED

- Commits 0b3669b, 3479e10, 76a02e6 are ancestors of HEAD; `git rev-list --count d825501..HEAD` = 3.
- Mirrors identical to canonical files (`cmp`); all listed files exist; SUMMARY not committed per the instructions.
