---
phase: 10-current-baseline-and-runtime-consistency
plan: "03"
subsystem: ui
tags: [flutter, react, dialog, toast, accessibility, design-system]
status: complete
requires:
  - phase: 10-01
    provides: Shared AppSpinner/AstrStatus pipeline and verification adapter pattern
  - phase: 10-02
    provides: AstrGlassButton.wrapLabel / AppButton wrapLabel, AppStatus recovery, app-feedback.tsx
provides:
  - AstrDialogResult (primary/secondary/dismissed) and additive showAstrDialogResult; bool showAstrDialog kept compatible
  - AppDialog onActionResult (AppDialogResult) and fallbackFocus beside the compatible onResult
  - One dialog per navigator/page, each caller receiving only its own outcome
  - Factual toast lifecycle - blank shows nothing, full wrapping, screen-reader dismiss, one-at-a-time replacement
  - Dialog and toast pages documenting D-04 GPS usage and every S5 row
affects: [10-05, 10-07, 10-08]
actuals:
  tokens: 13443
  tasks: 2
  commits: 6
plan_head_before: 465cb2d093cf15828de70a26b83333049531d98d
plan_head_after: c88c6c9f1180fc6d2434505af7d224880a732709
tech-stack:
  added: []
  patterns:
    - Detailed modal outcome enum beside a bool compatibility helper
    - Per-navigator dialog turn queue (Expando of Future) instead of shared results
    - Partial index staging of owner-mixed files via HEAD-plus-closure patches and git apply --cached
key-files:
  created:
    - website/content/components/dialog.mdx
    - website/content/components/toast.mdx
  modified:
    - lib/core/design/astr_feedback.dart
    - website/content/flutter/astr_feedback.dart
    - test/core/design/astr_feedback_test.dart
    - website/src/components/app/app-feedback.tsx
    - website/src/components/app/app-ui.css
key-decisions:
  - "Concurrent dialog requests queue per navigator (Flutter) and per page (web); each caller gets only its own outcome. The interrupted run's shared-result coalescing was replaced because a second caller (e.g. GPS) could receive another dialog's explicit action and write a durable Ignore (T-10-05)."
  - "Dialog scrolls as a whole, title included, with padding inside the scroll region so focus rings and pressed glow are never clipped; actions take equal shares and stack Ignore above Understood when both full labels cannot share a row."
  - "Web toast corners use --radius-f34 x 2 to match Flutter's AstrRadius.f34 * 2; --radius-full turned wrapped toasts into an ellipse that cut across the text."
  - "Home's launch-recovery toasts stay in place: plan 10-07 explicitly owns deleting them. This plan documents the S5 policy and fixes the component."
patterns-established:
  - "Use showAstrDialogResult / onActionResult for any durable choice; dismissed never means an explicit secondary action."
  - "Toasts report one known event only; loading, routine refresh, recovery success, partial data and mandatory instructions use placeholders, local status or the dialog."
requirements-completed: [DOC-01, DOC-02, DOC-03, RUN-01]
coverage:
  - id: D1
    description: Shared dialog distinguishes primary, secondary and dismissed (barrier, Escape, back), keeps the bool helper compatible, restores focus, names the route and never stacks.
    requirement: RUN-01
    verification:
      - kind: automated_ui
        ref: test/core/design/astr_feedback_test.dart#AstrDialog
        status: pass
      - kind: automated_ui
        ref: test/features/profile/presentation/widgets/location_options_sheet_test.dart
        status: pass
    human_judgment: false
  - id: D2
    description: Dialog layout at 200% text and short height - s2 heading, f377/f21, scrolled content, stacked full-label f55 actions on web and Flutter.
    requirement: DOC-01
    verification:
      - kind: automated_ui
        ref: test/core/design/astr_feedback_test.dart#short viewport and 200 percent text scroll full stacked actions
        status: pass
      - kind: automated_ui
        ref: /tmp/10-03-dialog-visual.json (playwright, desktop/narrow/text200/reduced)
        status: pass
    human_judgment: true
    rationale: Visual acceptance of the captures (/tmp/10-03-dialog-*.png, /tmp/10-03-flutter-dialog-*.png) and live Red Mode/device review remain owner judgment.
  - id: D3
    description: Toast lifecycle - blank shows nothing, one toast replaced not stacked, expiry and manual dismissal (including screen reader), no stale overlay, full wrapping inside f377/f21, no fallback underline.
    requirement: RUN-01
    verification:
      - kind: automated_ui
        ref: test/core/design/astr_feedback_test.dart#AstrToast
        status: pass
      - kind: automated_ui
        ref: test/core/design/red_mode_components_test.dart
        status: pass
      - kind: automated_ui
        ref: /tmp/10-03-toast-visual.json (playwright replacement/expiry/dismiss/wrap)
        status: pass
    human_judgment: false
  - id: D4
    description: Dialog and toast pages, working React and canonical Flutter mirror byte-identical with the app; all six ordered website checks pass.
    requirement: DOC-01
    verification:
      - kind: other
        ref: "isolated /tmp/astr10-03/website: tsc, lint, webpack, turbo, check, check --http prod (/tmp/10-03-t2-*.log)"
        status: pass
      - kind: unit
        ref: test/core/design/token_mirror_test.dart
        status: pass
    human_judgment: false
duration: 26min (resume only; the interrupted Codex session's time was not measured)
completed: 2026-11-01
---

# Phase 10 Plan 03: Shared dialog outcomes and factual toast lifecycle Summary

**The shared dialog now separates explicit primary/secondary actions from dismissal through `AstrDialogResult`/`showAstrDialogResult` and `AppDialog.onActionResult`, with an s2 heading, scrolling content, stacked full-label f55 actions and one-at-a-time queuing on both platforms. The toast shows nothing for a blank message, wraps in full, can be dismissed by screen readers, replaces rather than stacks, and no longer inherits Flutter's fallback underline.**

## Performance

- **Duration:** 26 min for this resumed run (2026-11-01T13:21:57Z to 13:48Z). The interrupted Codex session (RED commit at 17:20 IST and the in-progress GREEN edits) was not measured.
- **Tasks:** 2 of 2
- **Files committed:** 7 (854 insertions, 146 deletions over `465cb2d..c88c6c9`)

## Accomplishments

- **D-04 dialog contract.** `enum AstrDialogResult { primary, secondary, dismissed }` and `showAstrDialogResult({context, title, message, confirmLabel, cancelLabel = 'Cancel', confirmTone, FocusNode? fallbackFocus})` are additive. `showAstrDialog` still returns `bool` (only primary is true), and its live caller `location_options_sheet.dart` passes unchanged. React `AppDialog` adds `onActionResult(AppDialogResult)` and `fallbackFocus` beside the compatible `onResult`. Barrier, Escape and back resolve `dismissed`, never secondary.
- **Layout.** The title uses `AstrText.display(2)` and the web s2 tuple at Satoshi 700. Measure is f377 with f21 safe insets, f21 padding and radius, and f13/f8 gaps. Content scrolls within the safe height. Actions take equal shares and stack Ignore above Understood when both full labels cannot share a row at the current text scale. Labels wrap; f55 height is never reduced.
- **Focus and modality.** Flutter uses `closedLoop` traversal, names the route via the title (`namesRoute`), and restores focus to the trigger or a fallback. On the web the native `<dialog>` handles this, and focus returns before a waiting modal records its own trigger. Reduced motion removes the Flutter route transition.
- **Toast S5.** A blank message is ignored by `showAstrToast` and draws nothing in `AstrToast`/`AppToast`. Text wraps in full (the 3-line ellipsis is gone). The live region exposes a Dismiss tap action. Many messages leave one toast; a torn-down overlay leaves no handle to remove twice. Info expires at 3 s and error at 5 s; the override and above-nav placement are preserved. The web timer no longer restarts on parent re-render, and the error mark is `role="img"` named Error.
- **Docs.** The dialog page documents GPS usage (Ignore, then filled deep-space Understood), outcomes, focus, one-at-a-time behaviour and large text. The toast page covers all eight S5 rows, including which persistent surfaces replace toasts and the Flutter overlay versus inline web preview.

## Task Commits

1. **Task 1: Refine the shared dialog and preserve dismissal meaning**
   - `ca74f9f` test (RED, interrupted session): s2 heading mismatch
   - `2efdde6` feat (app): detailed outcomes, scroll/stack layout, queue, focus
   - `868ef29` feat (website): AppDialog outcomes, CSS, dialog page, canonical mirror
2. **Task 2: Finish factual toast lifecycle and presentation parity**
   - `01839ce` test (RED): empty shell, truncation, unreachable dismissal
   - `55143b8` feat (app): blank/wrap/semantics dismiss/Material fix
   - `c88c6c9` feat (website): AppToast lifecycle, radius parity, toast page, mirror

No REFACTOR commits; the small `AstrToast.build` tidy landed in GREEN. Plan metadata commit intentionally skipped (`skipped_commit_docs_false`): `commit_docs=false`, `.planning` is never staged.

## TDD Gate Compliance

- **Task 1 RED** (`ca74f9f`, prior session): `10-03-dialog-red-evidence.json`. The dialog heading test failed on the planned `TextStyle` assertion (s1/500 actual versus s2/700 expected).
- **Task 2 RED** (`01839ce`): `10-03-toast-red-evidence.json` returned **RED_EVIDENCE_OK** (`target_test_failed`, 3 tests, 3 failing) from `node --test --test-reporter=tap .planning/.../10-03-toast-red.test.cjs`, which runs the real Flutter targets. Semantic assessment: the target failed on its planned finder assertion (one `AstrToast` found for a blank message). The siblings failed on `didExceedMaxLines` (maxLines 3 truncation) and missing semantics `[tap]`. There were no load, syntax or fixture faults. The first capture attempt exited 127 because zsh does not word-split `$CMD`; the classifier correctly rejected it as INVALID_RED, and the rerun under bash produced the record above.
- Tests that were already green (replacement/teardown characterization) or added during GREEN (dialog queue/unmount/route-name, toast underline) are not claimed as RED. The underline test was run failing first (`/tmp/10-03-t2-underline-red.log`: actual `TextDecoration.underline`) before the fix.

## Verification

- **Flutter:** 151 focused tests passed, zero failures/skips (`/tmp/10-03-t2-green.log`). This covers `test/core/design/` (feedback, red_mode_components, token_mirror, token_guard and the other design tests), scaffold location label, home screen, add location, navigation and location options sheet. Task 1's verify (`astr_feedback_test` + `token_mirror_test`) passed 32 tests including the bool caller.
- **Analysis:** `flutter analyze` on `lib/core/design/astr_feedback.dart` and `test/core/design/astr_feedback_test.dart` reports no issues. Five pre-existing infos remain in unchanged caller files (add_location_screen et al.). Whole-project analysis was not rerun.
- **Website:** the full ordered sequence passed after each task in isolated `/tmp/astr10-03/website`: `npx --no-install tsc --noEmit`, `npm run lint`, `npm run build` (webpack), `npm run build:turbo`, `npm run check`, `npm run check -- --http prod`. Logs are `/tmp/10-03-t1-*.log` and `/tmp/10-03-t2-*.log`. HTTP: all pages 200, Chrome console clean, server log clean. The root static check in the real tree passed, including the tracked-Satoshi guard (`/tmp/10-03-t2-root-check.log`). Ports 3107 and 3127 were owned and are now closed; the owner's server on 3000 was untouched.
- **Mirrors:** the canonical and app `astr_feedback.dart` are byte-identical at HEAD and in the working tree. `git diff --check 465cb2d..HEAD` passes.
- **Web captures reviewed:** `/tmp/10-03-dialog-{desktop,narrow,narrow-text200,reduced}.png` and `/tmp/10-03-dialog-visual.json`. Heading is 26px/700 (52px at 200%), Ignore precedes Understood, buttons are ≥55 high and unclipped, the f21 inset holds, focus is inside the modal and returns to the trigger, and outcomes are Escape→Dismissed, Ignore→Secondary, backdrop→Dismissed, Understood→Primary. Actions stack and the dialog scrolls at 200% on a short viewport. Toast: `/tmp/10-03-toast-*.png` and `/tmp/10-03-toast-visual.json` show `role=status`, polite and atomic, width ≤377, no clipping or ellipsis, a 55-high Dismiss, error mark `img`/Error, replacement restarting expiry, and expiry and manual dismissal working.
- **Flutter real-font captures reviewed:** `/tmp/10-03-flutter-dialog-{desktop,narrow,text200-short,narrow-red}.png` and `/tmp/10-03-flutter-toast-{narrow-error-long,text200-error-long,narrow-red-error-long}.png` (harness `10-03-visual_test.dart` in the phase directory, untracked).

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Concurrent dialog requests shared another dialog's result**
- **Found during:** Task 1 review of the interrupted GREEN edits
- **Issue:** The coalescing returned the active dialog's future to a second caller. A GPS caller arriving while a delete dialog was open could receive "secondary" (Keep place) and persist a durable Ignore (T-10-05).
- **Fix:** Per-navigator turn queue: the second request waits, then opens its own dialog. An unmounted waiting caller resolves `dismissed` unopened. Web was already waiting; its focus release was reordered so the next modal records the real trigger.
- **Files:** `lib/core/design/astr_feedback.dart`, `website/content/flutter/astr_feedback.dart`, `website/src/components/app/app-feedback.tsx`, test
- **Committed in:** `2efdde6`, `868ef29`

**2. [Rule 1 - Bug] Action stacking measured labels in Inter instead of the button's Satoshi**
- **Found during:** Task 1 (the app copy measured with `AstrText.body`; the canonical copy had an unfinished `AstrType.style(0, 'Satoshi')` hunk and the copies differed)
- **Fix:** Measure with `AstrText.heading` at w700 (the filled button label style), with no extra import. Canonical and app are now byte-identical.
- **Committed in:** `2efdde6`, `868ef29`

**3. [Rule 1 - Bug] Scroll container clipped focus rings and glow; Chrome drew a default blue ring on the scrolling body**
- **Found during:** Task 1 web captures at narrow and 200% text
- **Fix:** The dialog element itself scrolls (title included, matching Flutter). Flutter moves its f21 padding inside `SingleChildScrollView`. Web actions use `flex: 1 0 0; min-width: fit-content` for equal shares, matching Flutter's `Expanded`.
- **Committed in:** `2efdde6`, `868ef29`

**4. [Rule 2 - Missing critical] Modal title association for assistive technology (Flutter)**
- **Fix:** `Semantics(scopesRoute, explicitChildNodes)` around the dialog and `namesRoute` on the header, with a test.
- **Committed in:** `2efdde6`

**5. [Rule 1 - Bug] Root-overlay toast text drew Flutter's fallback yellow double underline**
- **Found during:** Task 2 Flutter captures. The live `MaterialApp.builder` adds only `RedModeOverlay`, so overlay entries have no `Material`; this was pre-existing.
- **Fix:** `AstrToast` wraps its content in a transparent `Material`, with a regression test (run failing first).
- **Committed in:** `55143b8`, `c88c6c9`

**6. [Rule 1 - Bug] Web toast ellipse at large text**
- **Found during:** Task 2 web 200% capture
- **Fix:** `.app-toast` radius changed from `--radius-full` to `calc(var(--radius-f34) * 2)`, the same compound token as Flutter. The token table gained a Radius row.
- **Committed in:** `c88c6c9`

**7. [Scope] Owner-mixed and owner-untracked files**
- `dialog.mdx` and `toast.mdx` were untracked owner pages (2026-10-13) that 10-03 edited. Each was committed whole as the minimal prerequisite for its 10-03 content, following 10-02's `status.mdx` precedent. Their routes, nav, mdx registration and check-list entries remain owner-uncommitted.
- `app-feedback.tsx` and `app-ui.css` were staged as HEAD plus only the dialog/toast closure, using `git apply --cached` patches. That closure is `useModal`/`outside`, `AppDialog`, `AppToast`, `.app-body`, `.app-modal*`, `.app-dialog*` and `.app-toast*`. `AppSheet`, the `ReactNode` import and all foundations hunks stay in the working tree; in `app-ui.css` the remaining diff is only the owner's relocation of identical rules.
- **Not committed:** `website/src/components/app/component-playgrounds.tsx`, an owner-untracked file importing owner-only foundations such as `app-graph-chrome.tsx`. Its 10-03 hunks (dialog Usage control with GPS guidance; toast Long text toggle) remain in the working tree and are verified in the isolated build.
- **Not staged:** `website/content/source/lib/app/router/night_picker_sheet.dart` is a byte-identical sync of the existing `AstrSheet` caller. It is registered by the owner's uncommitted manifest hunk and quoted by the owner's `sheet.mdx`. It is not a 10-03 dialog caller.

---

**Total deviations:** 6 auto-fixed (4 Rule 1 bugs, 1 Rule 2, plus 1 Rule 1 visual parity fix) and 1 scope note. **Impact:** all fixes are inside the shared dialog/toast components and their pages. There is no new component family, dependency or caller migration.

## Issues Encountered

The resumed state had diverging canonical and app copies (mirror test failing). The interrupted run had left an unfinished measurement hunk and missing `if` braces in only one copy; both were resolved by rewriting the canonical section and copying it.

## Known Stubs and Remaining Limits

- No goal-blocking stubs. The dialog token table's "GPS host integration follows" is intentional: GPS reminder policy, Ignore persistence and the ten-minute reminder belong to plan 10-05.
- Home's launch-recovery toasts (`home_screen.dart`) still carry recovery instructions. Plan 10-07 owns deleting them; this plan left the live callers intact.
- Live simulator/physical-device review (Red Mode overlay, platform back gesture, screen-reader announcement and dismiss, OS-level large text) was **not run**. It is recorded in `.planning/WINDOWS.md` as unrun-verify. Widget renders and headless captures are not device evidence.
- A web `role="status"` region that mounts already populated may be announced inconsistently by some screen readers. This was not tested with a real screen reader.

## Next Phase Readiness

Plans 10-05 and 10-07 can call `showAstrDialogResult` (title "Location services are off", Ignore/Understood) and must persist Ignore only on `AstrDialogResult.secondary`. Treat `dismissed` as "remind again no sooner than ten minutes". Pass `fallbackFocus` for automatic startup/resume prompts. A queued request resolves only after earlier dialogs close, so a host should recheck applicability before calling.

## Self-Check: PASSED
