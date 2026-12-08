---
phase: 10-current-baseline-and-runtime-consistency
plan: "06"
subsystem: ui
tags: [flutter, design-system, spinner, startup, react, nextjs, reduced-motion, red-mode]

requires:
  - phase: 10-03
    provides: "Shared AstrStatus/AppStatus error status with Retry, .app-body, astr_feedback.dart mirror"
provides:
  - "AstrSpinnerShape { ring, star } / React SpinnerShape 'ring' | 'star'; ring default in the accent (deep space 200), f13 square with an f2 stroke"
  - "Startup star: AstrSize.icon (21) CupertinoIcons.star_fill in the accent, one linear turn a second, still under reduced motion, named Loading"
  - "Shared star glyph in the icon inventory (exact CupertinoIcons.star_fill outline, MIT, credited in NOTICE)"
  - "AstrStartup (Flutter) / AppStartup (React): the shared startup composition with controlled status, failure, onRetry, retryLabel"
affects: [10-07, startup route, bootstrap host, loading states]

actuals:
  tokens: 12600
  tasks: 2
  commits: 7
plan_head_before: 1072712399f9f8cba231c6dd0474a6e396d2f079
plan_head_after: 10c717982fa4120249248d7535f6b75513600c55

tech-stack:
  added: []
  patterns:
    - "One spinner component with a named shape variant instead of a separate startup loader"
    - "Startup readiness is controlled by the caller: status and failure are props, nothing is timed, and removal mid-fade is safe"

key-files:
  created: []
  modified:
    - lib/core/design/astr_widgets.dart
    - lib/core/design/astr_screen.dart
    - test/core/design/astr_widgets_test.dart
    - test/core/design/astr_screen_test.dart
    - website/content/flutter/astr_widgets.dart
    - website/content/flutter/astr_screen.dart
    - website/src/components/app/app-foundations.tsx
    - website/src/components/app/app-icons.tsx
    - website/src/components/app/app-widgets.tsx
    - website/src/components/app/app-ui.css
    - website/content/components/spinner.mdx
    - website/public/licenses/cupertino-icons.txt
    - NOTICE

key-decisions:
  - "D-11 accent ring: the ordinary spinner ring moves from the text colour to AstrRoles.accent / --c-accent (deep space 200). The ring stays the default, so every existing caller keeps compiling unchanged."
  - "The startup star is a shape of the one shared spinner (AstrSpinnerShape.star / shape=\"star\"), not a separate screen spinner. Its glyph is the exact CupertinoIcons.star_fill outline, credited as MIT in NOTICE."
  - "AstrStartup takes the logo as an ImageProvider (the app passes AssetImage('assets/favicon/Icon.png')); the web uses the same mark at /astr-icon.png. Neither is redrawn or recoloured."
  - "The startup sky is the existing AstrGradients.extinction / gradient-extinction at deep space 300 and Mag.m3 / --mag-3 over the 950 ground, so the accent star and the muted step keep their contrast. No new stop, opacity or gradient."
  - "Status and failure are controlled props. Retry appears only when onRetry is given. Logo and name fade together over 300 ms easeOut; only the star turns."

patterns-established:
  - "Startup composition: AstrScreen outside the shell, safe-inset f21 padding, w377 status measure, and a vertical scroll so nothing clips at 200% text or on a short screen"

requirements-completed: [DOC-01, DOC-02, DOC-03, RUN-01]

coverage:
  - id: D1
    description: "Ring/star spinner variants: accent ring by default, 21 accent star turning once a second, still and named Loading under reduced motion and Red Mode"
    requirement: DOC-02
    verification:
      - kind: unit
        ref: "test/core/design/astr_widgets_test.dart#AstrSpinner (a 13 ring named Loading; the star is a 21 accent star turning once a second; holds still under reduced motion; stops when reduced motion is switched on; keeps its name under the red overlay)"
        status: pass
      - kind: unit
        ref: "flutter test test/core/design/token_guard_test.dart test/core/design/token_mirror_test.dart"
        status: pass
    human_judgment: false
  - id: D2
    description: "AstrStartup: actual logo at 89, display(4) Astr, extinction sky at m3, 300 ms brand fade, controlled status, critical error with optional Retry, scroll at 200% text on a short screen, safe removal mid-fade"
    requirement: RUN-01
    verification:
      - kind: unit
        ref: "test/core/design/astr_screen_test.dart#AstrStartup (all cases)"
        status: pass
      - kind: unit
        ref: "flutter test test/core/design/font_assets_test.dart test/core/design/token_mirror_test.dart"
        status: pass
    human_judgment: false
  - id: D3
    description: "Website: AppSpinner shape prop, star glyph, accent ring CSS, AppStartup and its CSS, byte-identical canonical Flutter mirrors; site builds and checks pass on the committed state"
    requirement: DOC-01
    verification:
      - kind: other
        ref: "isolated /tmp/astr10-06-index/website (committed index export): tsc, lint, build (webpack), build:turbo, check, check --http prod (/tmp/10-06-idx2-*.log)"
        status: pass
      - kind: other
        ref: "isolated /tmp/astr10-06/website (working tree incl. owner screen page): same six steps (/tmp/10-06-wt-*.log)"
        status: pass
    human_judgment: false
  - id: D4
    description: "Live ring/star and startup loading/error/fallback previews at desktop/narrow, reduced motion, 200% text and Red Mode look right"
    requirement: DOC-03
    verification:
      - kind: automated_ui
        ref: "/tmp/10-06-startup-visual.json and /tmp/10-06-startup-*.png (re-run 2026-11-02 00:47 IST), /tmp/10-06-spinner-visual.json, /tmp/10-06-flutter-*.png"
        status: pass
    human_judgment: true
    rationale: "Visual adequacy and Red Mode legibility are judgments. The captures are headless and in a widget harness, not a physical device under the red overlay. The screen page that hosts the startup previews is owner-uncommitted."

duration: 2h 42m
completed: 2026-11-02
status: complete
---

# Phase 10 Plan 06: Shared Ring/Star Spinner and Startup Composition Summary

**One shared spinner with an accent (deep space 200) ring default and a 21 accent startup star, plus the AstrStartup/AppStartup composition. The composition shows the actual app icon, a Satoshi display(4) wordmark over the existing extinction gradient, a 300 ms brand fade and a controlled status or critical-error Retry. It scrolls instead of clipping. React, canonical Flutter and app copies are byte-aligned.**

## Performance

- **Duration:** 2h 42m wall clock. This includes the gap after the first executor stopped on a provider quota error (429).
- **Started:** 2026-11-01T16:36:21Z (plan ledger)
- **Completed:** 2026-11-01T19:18:38Z
- **Tasks:** 2 of 2
- **Files modified:** 13 committed (plus owner-untracked `screen.mdx` and `component-playgrounds.tsx`, edited in place)

## Accomplishments

- `AstrSpinnerShape { ring, star }` (Flutter) and `SpinnerShape = "ring" | "star"` (React `AppSpinner({ shape, still })`). The ring is f13 with an f2 stroke and now draws in `AstrRoles.accent` / `--c-accent`. The star is `AstrSize.icon` `CupertinoIcons.star_fill` in the accent and turns linearly once a second. Reduced motion stops the turn, and both shapes keep the `Loading` semantics.
- A shared `star` glyph was added to the React icon inventory. It uses the exact Cupertino outline (U+F822), with the licence file and NOTICE credit updated.
- `AstrStartup({logo, status, failure, onRetry, retryLabel = 'Retry'})` and `AppStartup({status, failure, onRetry, retryLabel, logo = "/astr-icon.png", still})` make up one composition:
  - Layout: an 89 logo with an f21 radius, f13 to the `display(4)` Astr heading, f34 to the star, then f8 to the muted body status.
  - Sky: deep space 300 extinction at m3 over the 950 ground.
  - Motion: a 300 ms easeOut brand fade, off under reduced motion.
  - Failure: the shared error `AstrStatus`/`AppStatus`, with Retry only when `onRetry` is given.
  - Overflow: safe f21 padding and a w377 measure, with a vertical scroll.
- The spinner page documents both shapes. The screen page (owner-untracked) documents the startup composition with Preview, a startup playground (loading, critical error, no step named, retry, long text, short screen, still), React and Flutter source excerpts, the API and tokens.

## Task Commits

1. **Task 1: Align ordinary ring and startup star variants**
   - `9386d6c` test(10-06): add failing ring accent and startup star spinner tests (RED)
   - `c22c9ee` feat(10-06): draw the spinner ring in the accent and add the startup star (GREEN, app)
   - `c60137d` feat(10-06): document the accent ring and startup star spinner (website)
   - `fc546d9` docs(10-06): credit the sourced star outline in NOTICE (root)
2. **Task 2: Add the shared startup composition to screen examples**
   - `e8ca36a` test(10-06): add failing shared startup composition tests (RED)
   - `5573842` feat(10-06): add the shared AstrStartup composition (GREEN, app)
   - `10c7179` feat(10-06): document the shared startup composition and mirror AstrStartup (website)

**Plan metadata:** skipped (`commit_docs: false`; `.planning/` is never staged).

## TDD

- **RED Task 1** (`9386d6c`): `10-06-spinner-red-evidence.json` gave **RED_EVIDENCE_OK** (`target_test_failed`). The target "Spinner star is a 21 accent star turning once a second" ran and failed on its planned size assertion: it expected a 21x21 star and got the 13x13 text-coloured ring. The siblings failed on their planned assertions, such as the ring colour being `AstrRoles.text`. There were no load or compile faults; the commit carried only a compile stub.
- **RED Task 2** (`e8ca36a`): `10-06-startup-red-evidence.json` gave **RED_EVIDENCE_OK** (`target_test_failed`). The target "Startup replaces the busy status with the shared error status and Retry" failed on its planned finder: it expected one `AstrStatus` and found 0 against the compile-only stub that draws an empty `AstrScreen`. The siblings failed on their planned finders: no extinction-sky `Opacity` and no `SingleChildScrollView`.
- **GREEN:** `c22c9ee` and `5573842`. **REFACTOR:** none was needed.

## Verification

- **Flutter:** `flutter test test/core/design/astr_screen_test.dart test/core/design/font_assets_test.dart test/core/design/token_mirror_test.dart test/core/design/astr_widgets_test.dart test/core/design/token_guard_test.dart` passed all 49 tests. `flutter analyze` on the four changed Dart files found no issues.
- **Mirrors:** `website/content/flutter/astr_widgets.dart` and `astr_screen.dart` are byte-identical to `lib/core/design/` at HEAD, and every file they import is identical between the two trees at HEAD.
- **Website, committed state:** the index was exported to `/tmp/astr10-06-index` (`git checkout-index`, `node_modules` copied, ignored Satoshi fonts copied). The steps ran in order: `npx --no-install tsc --noEmit` 0, `npm run lint` 0, `npm run build` (webpack) 0, `npm run build:turbo` 0, `npm run check` 0 (59 source copies match), then a webpack rebuild and `npm run check -- --http prod` 0. All pages returned 200, and the headless Chrome console and server log were clean. Logs are `/tmp/10-06-idx2-*.log`.
- **Website, working tree** (including the owner's untracked screen page and playgrounds): the same six steps all exited 0 in `/tmp/astr10-06/website`. Logs are `/tmp/10-06-wt-*.log`.
- **Visual:**
  - The startup captures were re-run against a fresh production build on port 3126 (`/tmp/10-06-startup-*.png`, `/tmp/10-06-startup-visual.json`).
  - In every state the logo is 89x89 from `/astr-icon.png` with `alt=""`, the logo-to-name gap is 13, and the name is Satoshi 42px/700 with the heading role.
  - With reduced motion, name-to-star is 34 and star-to-step is 8. While the star turns, its rotated bounding box reads about 30/4.6.
  - The brand fade is `app-startup-fade` 0.3s and `none` under reduced motion. The sky opacity is 0.2512 (m3).
  - The short-screen long failure scrolls (scrollHeight 442/696 against client 233). Retry is present only when it can recover, and pressing it returns to the real step. The console had no errors.
  - Spinner captures are in `/tmp/10-06-spinner-*.png`. Flutter real-font captures, including Red Mode, are in `/tmp/10-06-flutter-*.png` from `10-06-visual_test.dart`.
- **Ports:** the first executor's leftover server on 3126 (cwd `/tmp/astr10-06/website`) was stopped. The re-run server on 3126 and the check's server on 3107 are closed. The owner's server on 3000 was not touched.

## Files Created/Modified

- `lib/core/design/astr_widgets.dart`: `AstrSpinnerShape`; accent ring; turning star
- `lib/core/design/astr_screen.dart`: `AstrStartup`
- `test/core/design/astr_widgets_test.dart`, `test/core/design/astr_screen_test.dart`: spinner and startup widget tests
- `website/content/flutter/astr_widgets.dart`, `website/content/flutter/astr_screen.dart`: canonical mirrors
- `website/src/components/app/app-foundations.tsx`: `AppSpinner` shape prop, `SpinnerShape`
- `website/src/components/app/app-icons.tsx`: shared `star` glyph
- `website/src/components/app/app-widgets.tsx`: `AppStartup`
- `website/src/components/app/app-ui.css`: accent ring, `.is-star`, `.app-startup*`, `app-startup-fade`
- `website/content/components/spinner.mdx`: shapes, API, tokens
- `website/public/licenses/cupertino-icons.txt`, `NOTICE`: star outline credit

## Decisions Made

See `key-decisions`. Final API names are listed below.

- Flutter: `AstrSpinnerShape.ring | .star`, `AstrSpinner({shape})`, `AstrStartup({required logo, status, failure, onRetry, retryLabel})`.
- React: `SpinnerShape`, `AppSpinner({ shape, still })`, `AppStartup({ status, failure, onRetry, retryLabel, logo, still })`.

## Deviations from Plan

### Auto-fixed Issues

None in this continuation. The first executor's commits were kept unchanged.

### Scope and staging notes

- **Owner hunks were left unstaged.** `app-widgets.tsx` and `app-ui.css` were staged as HEAD plus only the 10-06 hunks through a `git apply --cached` patch:
  - In `app-widgets.tsx`: the `AppStatus` import and `AppStartup`.
  - In `app-ui.css`: the `.app-startup*` block.
  - The owner's `AppPill`/`AppRatingBars` import and refactors, the CSS foundations block and the relocation of `.app-spinner.is-still` stay in the working tree.
  - The `AppStatus` import is not an owner prerequisite, because `AppStatus` was already committed (10-03).
- **Not committed (10-03 precedent):** `website/content/components/screen.mdx` and `website/src/components/app/component-playgrounds.tsx` are owner-untracked files. The screen route, `ComponentPreview` registration and nav entries are owner-uncommitted too. The 10-06 edits stay in place:
  - in `screen.mdx`: the startup section, excerpts, API rows and token rows;
  - in `component-playgrounds.tsx`: the spinner shape control and the `startup` playground with `StartupPreview`.
  - Both are verified in the working-tree build and the visual run. They reach git when the owner commits those pages.
- **Order:** the app commits (`c22c9ee`, `5573842`) came before the matching website commits (`c60137d`, `10c7179`), as `website/AGENTS.md` requires for app-caused synced copies. The website content still matches the app byte for byte.

---

**Total deviations:** 0 auto-fixed. **Impact on plan:** none. The website commit for Task 2 omits the owner-untracked page and playground files, as described above.

## Issues Encountered

- The first executor stopped on a provider quota error (429) after `5573842`. This continuation found the Task 2 website work complete in the working tree. It verified the work, staged only the 10-06 hunks and committed `10c7179`.
- For Task 1 alone, the first executor's logs show only tsc, lint and check on its index export (`/tmp/10-06-idx1-*.log`). The full six-step sequence ran on the final committed state, which includes Task 1.

## Known Stubs

None. The startup composition is intentionally not wired into the real bootstrap or startup route yet; plan 10-07 does that. Real startup behaviour is not claimed here.

## User Setup Required

None.

## Next Phase Readiness

- 10-07 can adopt `AstrStartup` in the bootstrap host and the routed startup, passing real-work `status`/`failure`/`onRetry`. It can then remove the startup Lottie and the misleading copy (D-14).
- Ordinary loading can use `AstrSpinner()` (the accent ring) in place of the in-app loading Lottie.
- Still open for a human: a device check under the physical Red Mode overlay, and the owner committing the screen page and playgrounds.

---
*Phase: 10-current-baseline-and-runtime-consistency*
*Completed: 2026-11-02*

## Self-Check: PASSED
