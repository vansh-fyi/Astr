---
phase: quick-261108-kji
plan: "15"
subsystem: docs-site
tags: [d-02, d-04, timing, doc-timing, components, graphs, cards]
requires: ["14"]
provides:
  - "Timing sections (last in the page and in its outline, made with DocTiming) on Moon card, Conditions card, Highlights, Visibility card, Sky state, Conditions graph, Cloud cover graph, Object graph, Graph primitives, Graph legend and Graph chrome"
  - "All 33 component pages pass the page-timing guard"
status: complete
commits: 3
plan_head_before: 7f509be2bcef1048ba8d2c933298051e180ea14c
plan_head_after: 241304e1f381a97d8265f027f73b751674d0450e
key-files:
  modified:
    - website/content/components/moon-card.mdx
    - website/content/components/conditions-card.mdx
    - website/content/components/highlights.mdx
    - website/content/components/visibility-card.mdx
    - website/content/components/sky-state.mdx
    - website/content/components/conditions-graph.mdx
    - website/content/components/cloud-cover-graph.mdx
    - website/content/components/object-graph.mdx
    - website/content/components/graph-primitives.mdx
    - website/content/components/graph-legend.mdx
    - website/content/components/graph-chrome.mdx
actuals:
  tokens: 9000
  tasks: 3
  commits: 3
---

# Phase quick-261108-kji Plan 15: Timing sections of the Cards and Graphs pages Summary

The last eleven component pages (Cards and Graphs groups) now carry a Timing section made with `DocTiming`, last in the page and in its outline: the cards state that they carry no glow and no motion of their own, the graphs state the NOW marker pulse (step f144 on `--ease-orbit-in-out`); all 33 component pages pass the `page-timing` guard.

## Commits

| Task | Hash | Files | What |
| --- | --- | --- | --- |
| t151 | `d873958` | moon-card, conditions-card, highlights (`.mdx`) | Timing sections |
| t152 | `d72dfa9` | visibility-card, sky-state, conditions-graph, cloud-cover-graph, object-graph (`.mdx`) | Timing sections |
| t153 | `241304e` | graph-primitives, graph-legend, graph-chrome (`.mdx`) | Timing sections; one stale API row corrected |

All eleven files were tracked and clean at HEAD 7f509be (the owner's work in progress was committed earlier), so, as in plans 13 and 14, the helper `snapshot`, `untracked-snapshot`, `stage`, `audit` and `untracked-report` steps did not apply: whole files were added by explicit path, and t153 is a commit, not a working-tree edit (the plan said no commit, written before the owner's pages were committed). Cached lists equalled the expected files each time (3, 5, 3); no deletions in any commit.

## What each page says

| Page | Timing |
| --- | --- |
| Moon card | `none`: plain glass, no glow and no motion of its own; the painted moon is a still artwork |
| Conditions card | The card does not move. What is inside keeps its own component's timing: cloud bar fill (and its compact form) f55 `orbit-out`, as on the Cloud bar page; the Explore button follows the Button page. Reduced motion shows the new cloud value at once |
| Highlights | The feed does not move. Each tile is an Icon tile (f13 lift and squeeze, f21 glow, `orbit-out`, as the Icon tile page); the loading mark in the head is the Spinner's. Reduced motion removes lift and squeeze, keeps glow |
| Visibility card | `none`: plain glass, static rating bars; loading state shows the Spinner, which has its own timing |
| Sky state | `none`: a still illustration at half opacity under a blue wash |
| Conditions graph, Cloud cover graph, Object graph, Graph primitives | The NOW marker pulse: the dot grows 0.7 to 1.9 times its size while fading out, then starts again, step f144 (1728 ms) on `orbit-in-out`. States that it is the only movement (curves, grid, labels, tooltip have no transition), that it is one ambient loop with a single period so the 1:2:4 rule is not applied (decision A-08), that the Flutter `AstrGraphPulse` does not use this step yet (still two seconds), and that reduced motion stops the pulse |
| Graph legend, Graph chrome | `none`: static (verified: no transition or animation on `.app-legend`, `.app-og-*` or in `app-graph-chrome.tsx`, `app-graphs.tsx`, `app-object-graph.tsx`) |

The map found no graph transition other than the pulse (inventory rows W-045, W-091, W-092 and the owner-line keyframes W-046).

## Deviations from Plan

1. **[Rule 1 - Bug] Stale statement on Graph primitives.** The API row for `.app-pulse` / `AstrGraphPulse` said "Two-second repeat", which contradicts the Timing section (plan 09 moved the web pulse to f144, 1728 ms). Changed to "Repeats once per step f144 on the web (the Flutter pulse is still two seconds; see Timing); no ticker under reduced motion." in t153. The motion map had already flagged this line (graph-primitives.mdx:24).
2. **Plan-text differences** (as in plans 13 and 14): the helper's stage, audit, edit-record and untracked steps did not apply because no file was dirty or untracked at HEAD 7f509be; t153 was committed rather than left in the working tree. The `watch` baseline `p13` was reused (`watch check p13` ok at the end) and was not passed to `post.sh`, because the baseline cannot hold a task's own dirty website paths (eleven were dirty during t151 and t152 gates). The plan's output line names a `14` summary; this file is the 15 summary.
3. **Time page section not edited.** The task also asked for the stale section "Timing lines proposed for pages this task did not edit" in `website/content/time.mdx` (line 289, still listing Pressable, Sheet and Screen) to be rewritten "only if the plan does not already assign it to plan 23". Plan 23 task 1 does assign it ("the table of proposed Timing lines says they are applied"), so it was left as is. It is still stale and plan 23 owns it.

## Verification

- Website gate (`post.sh web`), scratch copy, all ten steps (tsc, lint, guarded sync, sync --check, static check, scratch refresh, webpack build, turbopack build, `check --http prod` on port 3107, owner dev server and `.next` untouched), `RESULT: all website gates passed`, zero NOT RUN: t151 (`baseline/gate-t151.txt`), t152 (`gate-t152.txt`), t153 (`gate-t153.txt`). The gate's scratch clone was healthy; no workaround needed. `owner-check` ok after each; `watch check p13` ok at the end; index empty after each commit.
- `page-timing` guard: ok on each of the eleven pages before its commit, and ok on all 33 files of `website/content/components/` (33 of 33, none fails) at the end.
- Browser: GET only against the owner's dev server on port 3001: all eleven pages return 200 and contain `id="timing"`. No screenshots were taken in this plan.
- Disk 13 GiB free before and after (floor 8 GiB). No push, no Worker or production call, no `git add -A`; STATE.md and PAUSE-FOR-OWNER.md untouched; docs artifacts not committed.

## Notes for later plans

- The Dart column of `DocTiming` names `AstrTime` and `AstrCurves`, which exist only after plan 16. The graph pages' note that the Flutter pulse is "still two seconds" and the Graph primitives API row go stale when plan 18 changes `AstrGraphPulse`; plan 18 or 23 should update them.
- Layout finding L-01/L-02 (Screen page structure) was not touched.

## Known Stubs

None.

## Threat Flags

None. T-kji-40 and T-kji-41 (owner hunks, untracked pages committed by mistake) did not arise: no file had owner hunks and none was untracked; `owner-check` passed throughout. T-kji-42: the pulse period is the Time port's f144 (1728 ms), the figure plan 09 wrote into the CSS (`app-pulse var(--time-f144) var(--ease-orbit-in-out)`).

## Self-Check: PASSED

Commits `d873958`, `d72dfa9`, `241304e` are ancestors of HEAD; all 33 component pages pass `page-timing`; all eleven pages contain `DocTiming` and `id="timing"`.
