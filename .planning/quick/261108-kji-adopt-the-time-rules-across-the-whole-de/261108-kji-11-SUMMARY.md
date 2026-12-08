---
phase: quick-261108-kji
plan: "11"
subsystem: docs-site
tags: [d-01, d-02, startup, handoff, a-15-amended, a-16]
requires: ["10"]
provides:
  - "AppStartup is the Time ladder proposal (logo only, ring, wordmark, Moffat glow, no loader, onLeaving)"
  - "StartupHandoff docs demo composed from AppStartup and AppSpinner shape logo"
status: complete
commits: 2
plan_head_before: bc9a0c2628a0ec32e784d73f032cc74a57c6cd0f
plan_head_after: 4cba33dbd63005ff32410d3fc9197dbb4453e98b
key-files:
  created:
    - website/src/components/docs/demos/startup-handoff.tsx
  modified:
    - website/src/components/app/app-widgets.tsx
    - website/src/components/app/app-ui.css
    - website/src/components/app/app-foundations.tsx
    - website/src/mdx-components.tsx
    - website/content/time.mdx
    - website/content/components/screen.mdx
    - website/content/components/spinner.mdx
  deleted:
    - website/src/components/app/app-startup-timeline.tsx
actuals:
  tokens: 40000
  tasks: 2
  commits: 2
---

# Phase quick-261108-kji Plan 11: AppStartup the Time ladder proposal Summary

AppStartup now draws `/astr-mark.png` with no container, the ring and the wordmark at type step 2 over the Moffat glow in deep space 900 on a space grey 950 ground, on the Time ladder, with no loader and a new `onLeaving` callback; the wrapper component and its override CSS are deleted, the Time example is the new `StartupHandoff` composition, and the star spinner shape is gone.

## Commits

| Task | Hash | What |
| --- | --- | --- |
| t111 | `c6f562f` | AppStartup rewrite, `.app-startup*` rules, star shape removal (A-15 amended), Screen and Spinner page selector and table references |
| t112 | `4cba33d` | `StartupHandoff`, wrapper deletion, `.app-handoff*` layout rules, registration and tag swap |

Both commits are plain whole-file explicit-path adds (every file was tracked and clean at HEAD bc9a0c2, so there were no OWNER-LINE or held edits).

## What changed

- **AppStartup** (`app-widgets.tsx`): default logo `/astr-mark.png`, no container (computed radius 0); ring; wordmark at type step 2 with an f3 gap and an f21 pull-up (computed 26 px, margin -21 px, delay 504 ms); sky is `gradient-moffat` in deep space 900 on the space grey 950 ground; no loader inside. The introduction (1752 ms) and the exit (f55) are built from `TIME` (f55 + f21 + f89 + f55, and f55). The status line stays optional at type step -2 (A-14), appears after the wordmark (912 ms) and fades away when ready; a failure still replaces it with the shared error status and never exits. New optional `onLeaving`, called once as the exit starts (also under reduced motion, where the exit is immediate). `ready`, `onFinished`, `failure`, `onRetry`, `retryLabel`, `still`, reduced motion and the accessible roles are kept.
- **Stylesheet** (`app-ui.css`): the old size-animation keyframes are replaced by scale keyframes (`app-startup-dip`, `app-startup-release`); ladder timeline: logo fade f55 orbit-out, dip f21 orbit-out from f55 to 0.618, release f89 on the spring from 504 ms, ring f89 orbit-out with the linear Mag fade, wordmark f55 from 504 ms, exit f55 orbit-in-out. Delays are `calc` sums behind `--t-release` and `--t-status` with four marked `motion-allow` exceptions (the guard accepts no custom-property delay otherwise). `.app-startup-timeline*`, `app-startup-tl-*` and `app-loader-*` rules are deleted. New `.app-handoff*` rules (layout only: relative frame, Home layer, centred scrim layer with `--fill` and the f55 in-out fade).
- **StartupHandoff** (`docs/demos/startup-handoff.tsx`): phone frame, Home (sky hero, cloud bar, visibility card), Replay by re-keying, the reduced-motion hook; renders `AppStartup` with `ready` and `onLeaving`; on leaving it mounts `AppSpinner shape="logo"` on the `--fill` scrim over the dimmed Home (A-16: no scrim prop on the spinner); unmounts the startup when `onFinished` fires. Under reduced motion it shows and holds the final brand, as the old example did.
- **Star removal** (A-15 amended): `SpinnerShape` is `"ring" | "logo"`, the `is-star` branch and `.app-spinner.is-star` rules are gone. No consumer of the star shape remains on the web. The Spinner page lost the `.is-star` CssExcerpt selectors, the star shape row (now a logo row, marked "not yet in Flutter"), the star size row, and the star sentences in its description and Variants and Implementation prose. The `star` glyph of the icon set is untouched (it is an icon).
- **Docs registration**: `mdx-components.tsx` and `time.mdx` swap the wrapper for `StartupHandoff`; the one sentence of the Time proposal note that said the example "wraps" the startup is replaced. The Screen page CssExcerpt selector list follows the renamed rules (`.app-startup-status .app-body`, `@keyframes app-startup-release`).

## Gate and check results

- `post.sh web t111`: `RESULT: all website gates passed`, ten of ten steps ran (tsc, lint, guarded sync, sync --check, static check, scratch refresh, webpack build, turbopack build, `check --http prod`, owner server and output untouched), no NOT RUN; `owner-check` ok. Log `baseline/gate-t111.txt`.
- `post.sh web t112`: same, ten of ten steps, no NOT RUN, `owner-check` ok. Log `baseline/gate-t112.txt`. `watch check wip` ok after the commits.
- Guards after: `css-motion app-ui.css` 0 findings, 7 marked exceptions (5 new startup ones plus the 2 logo spinner ones from plan 10; 0 findings also with `--head`, the committed tree); `tsx-motion` ok on `app-widgets.tsx`, `app-foundations.tsx`, `startup-handoff.tsx`; `css-braces` ok. Before this plan `css-motion` had 29 findings.
- No reference to `app-startup-timeline`, `AppStartupTimeline`, `app-loader-` or `is-star` remains in `website/src`, `website/content` (outside `content/source`) or `website/scripts`.
- Real browser (CDP, GET only, owner server port 3001): on the Screen page the logo has radius 0 px, animations `app-startup-in, app-startup-dip, app-startup-release` at 0.408, 0.096 and 0.84 s, no star, Moffat radial gradient sky, ground rgb(3,3,3). Seeking the logo's animations gave scale 1 at 100 and 300 ms, 0.756 at 450, 0.618 at 504, 1.096 at 700 (spring peak about 1.10), 0.979 at 1000, 1 at 1400 ms; opacity 0.38 at 100 ms, 1 from 450 ms. On the Time page the example has `.docs-phone .app-startup`, no wrapper, the loader appears after the exit starts (`/astr-mark.png` in `.app-spinner.is-logo`, scrim colour is the `--fill` ink at magnitude 1), and the startup is removed after the exit.
- Screenshots of the Time example (about 0.7 s after Replay, about 1.9 s, about 3.0 s, and reduced motion) are in `motion/shots-startup/`. The headless capture adds about 0.7 s, so the early frame is later than its label; the exact timeline was verified by seeking the animations as above. Reduced motion shows the final brand (logo, wordmark, glow, no ring) held.

## Deviations from Plan

1. **[Rule 1 - Bug] Release fill mode.** The proposal's rules (and the deleted wrapper) listed the release with `both` after the dip, so the release's first keyframe (scale 0.618) applied from time zero and hid the dip. The release now uses `forwards`; verified by the seek probe above (scale 1 until the dip starts).
2. **[Owner decisions A-15, A-16]** Star shape removed rather than kept; no scrim prop (the plan text "AppSpinner shape=logo scrim" is superseded).
3. **[Plan sizing]** The star removal went into the t111 commit (five files) rather than a third commit, because it is the direct consequence of AppStartup no longer using the star.
4. **[Plan text] `--t-release` and `--t-status` custom properties** need `motion-allow` markers; the guard accepts only token durations, so each delay line carries a marker with its sum.
5. **Status container.** The status area uses a margin (empty means none) instead of a body gap so the brand stays centred when no step is named.

## Known Stubs

None. Remaining prose that is stale and is plan 12's job (not touched): Screen page prose and tables still describe the star, 1450 ms and 300 ms values, the old extinction sky and the 600 ms spring; Time page prose still says "the app today" differs from the component in the sky and logo and says the component draws the extinction gradient; the Spinner page Timing and Turn row still describe the one second turn and the page lists the logo shape as "not yet in Flutter". Flutter `AstrSpinnerShape.star` and `AstrStartup` are unchanged (plans 20 and 21).

## Threat flags

None. GET requests to `localhost:3001` only; no install, push, Worker or production call; no `.planning`, STATE, docs or android file touched or committed.

## Self-Check: PASSED

`c6f562f` and `4cba33d` are ancestors of HEAD; `git rev-list --count bc9a0c2..HEAD` is 2; index empty; `git status -- website` is empty; only the deleted wrapper file is a deletion in the commits; `owner-check` ok.
