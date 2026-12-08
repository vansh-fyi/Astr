---
phase: quick-261108-kji
plan: "10"
subsystem: docs-site
tags: [d-01, d-02, motion, time-ladder, app-spinner, logo-loader]
requires: ["09"]
provides:
  - AppSpinner shape "logo" (mark image, optional logo prop) with its own CSS on Time tokens
  - Logo option in the Spinner playground (working tree only)
affects: [11, 12, 13, 20]
tech-stack:
  added: []
  patterns: [motion-allow marker on a sum of ladder steps]
key-files:
  created: []
  modified:
    - website/src/components/app/app-foundations.tsx
    - website/src/components/app/app-ui.css
    - website/src/components/app/component-playgrounds.tsx (untracked owner file, working tree only, not committed)
decisions:
  - "A-16: no scrim prop on the logo shape; the dimmed Home and the centring belong to the hand-off in plan 11"
  - "A-15: the star shape is kept for now because AppStartup (plan 11) is still its web consumer; the playground no longer offers it"
status: complete
commits: 1
plan_head_before: dc5997a009924df0989f4d6220b708c1541fa13d
plan_head_after: 938866a6f779d7c0edcc4ca2bbadadf624147a0b
actuals:
  tokens: 2500
  tasks: 1
  commits: 1
---

# Phase quick-261108-kji Plan 10: AppSpinner logo shape Summary

AppSpinner gains a `logo` shape: the Astr mark (`/astr-mark.png`, overridable by a `logo` prop) with no container rises f13 and settles back, each f89 on `--ease-orbit-in-out`, then turns once about the vertical axis in f55 under perspective f233; the cycle is 2088 ms, proved at 2.088 s in a real browser.

## Commit

- `938866a` `feat(website): AppSpinner logo shape, the mark rises, settles and turns (kji 101/24)`: `app-foundations.tsx` (+10 -4, one hunk) and `app-ui.css` (+11 -1, two hunks), staged by the helper; cached list was exactly those two files; `audit t101` ok on both.

## What changed

- `AppSpinner({ still, shape, logo })`: `SpinnerShape` is `"ring" | "star" | "logo"`; the logo shape renders `<img src={logo} alt="">` inside the same `role="status" aria-label="Loading"` span, so the name Loading and the `still` prop are kept; the ring and star are unchanged.
- `app-ui.css`: `.app-spinner.is-logo` (f55 box, no border, perspective `--container-f233`, rise animation), `.app-spinner.is-logo > img` (turn animation), `.app-spinner.is-logo.is-still` rule (animation none on both), keyframes `app-spinner-logo-rise` (offsets 40.23 and 80.46 percent, comment gives the 840/2088 and 1680/2088 shares) and `app-spinner-logo-turn` (`rotate: y`, 80.46 to 100 percent). The existing reduced-motion rule is extended to the logo shape. The cycle is `calc(var(--time-f89) * 2 + var(--time-f55))`; the guard only accepts `calc(var(--time-f*) * N)`, so both uses carry a `motion-allow:` marker (a sum of three ladder steps, D-01). Wrapper rules (`.app-startup-timeline*`, `app-loader-*`) are left in place for plan 11.
- Working tree only: the Spinner playground (`component-playgrounds.tsx`) now offers Ring and Logo, with React code `<AppSpinner shape="logo" ... />` and Flutter code `AstrSpinnerShape.logo`.

## Where the star shape had consumers (A-15)

| Consumer | What happened |
| --- | --- |
| `AppStartup` in `app-widgets.tsx:458` (`AppSpinner shape="star"`) | Left alone: it is a startup row (W-102, M-019) owned by plan 11. REMAINING consumer, so the star shape and its `.is-star` CSS stay until plan 11 replaces it. |
| Spinner playground (`component-playgrounds.tsx`, untracked) | Star option replaced by Logo (working tree only). |
| `website/content/components/spinner.mdx` (CssExcerpt of `.is-star`, shape table row) | Not in this plan's files; left for plans 12 and 13. Still valid while the star CSS exists. |
| Flutter `AstrSpinnerShape.star` (`astr_widgets.dart`, `astr_screen.dart`, mirrored in `lib/core/design/`, tests `astr_widgets_test.dart`, `astr_screen_test.dart`, `splash_screen_test.dart`) | Not touched; plans 20 and 21. |

## Gate and check results

- `post.sh web t101`: `RESULT: all website gates passed`, no NOT RUN, ten steps (tsc, lint, guarded sync, sync --check, static check, scratch refresh, webpack build, turbopack build, `check --http prod`, dev server and output untouched); `owner-check` ok (index empty, 36 untracked owner files intact, 25 tracked files match, 3 owner-line records present). Log `baseline/gate-t101.txt`. Disk free 9.0 GiB before and after (floor 8).
- `css-braces` ok on `app-ui.css` right after each edit and after the final edit.
- `css-motion` with `--selectors "is-logo,app-spinner-scrim,app-loader"`: ok, 2 marked exceptions. Whole `app-ui.css`: 29 findings (the same 29 as after plan 09, all in the startup group for plan 11), 2 marked exceptions (new).
- Real browser (CDP on the owner's server, port 3001, GET only): selecting Logo gives `.app-spinner.is-logo` with `animation-name app-spinner-logo-rise`, duration 2.088 s, `cubic-bezier(0.357, 0, 0.629, 1)` (orbit-in-out), perspective 233px, size 55 by 55, image src `/astr-mark.png`, image animation `app-spinner-logo-turn` 2.088 s, `aria-label` Loading, role status; keyframe offsets 0, 40.23, 80.46 and 100 percent. With `--reduced-motion` both animations are `none`. With the Still preview toggle on, the span gets `is-still` and both animations are `none`. The playground code lines show `<AppSpinner shape="logo" still={true} />`.
- Not covered: the logo was not screenshotted mid-turn; a Flutter gate was not run (no Flutter file touched).

## OWNER-LINE and held edits

None made by this plan. The playground edit is a working-tree edit of the owner's untracked file (recorded by `untracked-snapshot t101`), listed here for the hand-off. The three plan 08 owner-line records remain.

## Deviations from Plan

1. **[Owner decision A-16] No scrim prop.** The plan's optional `scrim` prop, `app-spinner-scrim` rules and fade-in were not built; the shape is inline and only the mark moves.
2. **[Owner decision A-15] Star.** The plan said "leaves the star unchanged"; the amendment says replace consumers and remove the star if none remains. One web consumer (`AppStartup`, plan 11) remains, so the star shape was kept and the one consumer I own (the playground) was switched to Logo.
3. **[Plan text] Cycle as a calc.** The guard rejects a summed calc and a cycle custom property, so the two animation lines carry `motion-allow:` markers instead. The guard reports one note, "unused motion-allow marker" for the second marker (the first marker already covers the next line); it is a note, not a finding.
4. **[Rule 3] Edit records.** The first insertion anchor made `stage` fail on context (the owner moved `.is-still`), so the block was placed after `@keyframes app-spin`; the records were then rewritten as pure insertions and changed lines only, because `audit` requires each recorded line to be an added line.

## Known Stubs

None.

## Threat flags

None. GET requests to `localhost:3001` only; no install, push, Worker or production call; the `/astr-mark.png` image already existed.

## Self-Check: PASSED

`938866a` is an ancestor of HEAD; `git rev-list --count dc5997a..HEAD` is 1; index empty; 146 dirty or untracked paths as at the start; the commit holds exactly `app-foundations.tsx` and `app-ui.css`; no file deleted; the playground remains untracked.
