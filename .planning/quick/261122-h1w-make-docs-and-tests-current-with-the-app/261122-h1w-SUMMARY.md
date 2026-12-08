---
phase: quick-261122-h1w
plan: "01"
subsystem: website-docs
tags: [design-system, docs, website, hero-region, atmospherics, sheet]
status: complete
requirements: [H1W-01, H1W-02, H1W-03, H1W-04, H1W-05, H1W-06, H1W-07, H1W-10, H1W-11, H1W-12]
commits: 5
plan_head_before: c623e1253fa3fd4f4cb2b5cdae7f9bdc41333a04
plan_head_after: 65cff4bf6a2d57b60d150dae1c42795cbb25b7f5
actuals:
  tasks: 3
  commits: 5
---

# Phase quick-261122-h1w Plan A: Website docs made current Summary

Plan A only (docs). The website and two root docs now describe, with live examples, every owner decision that existed only in the working tree: hero region at the golden minor share with an f8 gap, sky picture at Mag.m5, list row without a default selected label, readout badge and bars, hourly tints and no Now word, compact pill, rounded button and top bar, Atmospherics changes, location lists without Stale, sheet header tiles, and the Best time hyphen. No file under lib/ or test/ was edited. Plans B and C were not run.

## Commits

| Id | Hash | Scope | Message |
| --- | --- | --- | --- |
| R0a | eaa5bc2 | root | docs(spec): the Best time line joins its window with a plain hyphen (docs/astr_sky_synthesis.md) |
| W1 | f59153c | website | hero region takes the golden minor share, f8 under it, sky picture at magnitude five, Best time with a hyphen (8 files) |
| W2 | 7f5ea4c | website | list row without a selected pill, readout badge and bars, hourly tints, compact pill, rounded button and top bar (13 files) |
| R0b | 791a871 | root | docs(runtime): saved places show no stale pill; Atmospherics lists the night and shows a Visibility readout (docs/runtime-contracts.md) |
| W3 | 65cff4b | website | Atmospherics readouts, night window and tints; sheet header tiles; location lists without pills (7 files) |

All five end with `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`. No commit touches `.planning/`. Root and website commits are not mixed.

## What was done

- **Task 1.** Spec and Sky states Best time copy is `Best time: 21:00 - 02:00` (hyphen-minus with a space each side); the Highlights feed en dash is stated as untouched. sky-hero.mdx Hero region section, token rows (`--phi-inverse-squared`, `AstrLayout.minor`, `--spacing-f8`, `AstrSpace.f8`, citing spacing rule 6), live examples, usage blocks and API row; `.app-hero-region` at the minor token; the existing `.app-frame > .app-hero-region + *` rule changed to f8 (plan correction 1, no second rule), so the frame example shows the number the prose gives. spacing.mdx: pointer in rule 2 and new rule 6 (owner decision 2026-11-22, proposal for review). layout.mdx: Home is the stated use of the minor share. Sky state page, `.app-state img` and `AppSkyState` comment at `--mag-5` / `Mag.m5` under the deep space 200 wash. opacity-ladder.mdx has no sky-background reference; left unchanged.
- **Task 2.** React: `AppListRow` no default selected label; `AppReadout` `badge` and `bars`; `AppHour` `cloudTone` / `seeingTone`; no pill in the current hourly row (row keeps `aria-current` and wash); `AppPill` `compact`; `AppButton` `rounded`; top bar location and date buttons rounded. CSS tokens only: `.app-zone-pill.is-compact` (no vertical padding, f5 across, stroke drawn outside via a spread-only shadow), `.app-readout-head`, `.app-hourly-list td.is-tinted`, `.app-button.is-rounded` (f21) and `.is-sm` (f13). Playgrounds: pill Compact and Pinned, list-row Selected label, readout Badge and Rating bars (Visibility reading), hourly Tints, button Rounded. Pages list-row, readout, hourly-forecast, pill, button, nav-bar, components.mdx rewritten with the honest accessibility wording (no claim that Now or Selected is drawn; web `aria-current`, Flutter hourly row has no semantic state for the current hour). The phrase "Now pill" does not appear (plan correction 2, the check count is 0).
- **Task 3.** Web `AppSheet` header: optional `trailing`, `.app-sheet-head-tools` (flex, gap f3, space grey 300 tone via a scoped rule, raw small glass buttons, no hit wrapper), sheet playground Trailing Refresh toggle. sheet.mdx and focus-and-hit-targets.mdx state the header tiles (f3, space grey, 34, no 55 margin) and the open conflict OQ-11; location sheet paragraph has no Selected or Stale pill. graphs.mdx: no RISE AND SET header, Visibility readout row (badge Zone N, sky label, xx.xx MPSAS, five bars, loading and No zone data states), night window, cloud and seeing tint rules, Refresh sentence, live `ComponentPreview name="readout"` with badge and bars. weather-clouds.mdx: readouts, cloud tint (0.30, 0.70) and seeing tint bands. docs/runtime-contracts.md: three statements only.

## Gate results

| Gate | Result |
| --- | --- |
| `tsc --noEmit` (website, run as `./node_modules/.bin/tsc --noEmit`) | clean after each task |
| `npm --prefix website run lint` | clean after each task |
| Stylesheet brace balance | balanced after each task |
| `fy7-check-gate.mjs` | passes every time: baseline failure unchanged, exactly the 6 known drifted owner copies (location_sheet, home_screen, visibility_provider, atmospherics_sheet, conditions_graph, hourly_forecast_list) |
| `fy7-scratch-gate.sh` (run once, after all W3 edits were in the tree, before the W3 commit) | passed: build, build:turbo, `check --http prod` (all pages 200, Chrome console clean, server log clean); owner's `.next` and port 3001 untouched |
| Per-task automated greps | all passed |

Note: `npm --prefix website exec -- tsc --noEmit` as written in the plan printed tsc usage text and did not type-check in this environment, so tsc was run from `website/node_modules/.bin/tsc` instead (same check, exit 0).

## Not run

- Visual check of the changed pages: NOT RUN (no browser session was available to this agent; the owner's dev server was not started or stopped). The scratch gate's headless Chrome only confirmed a clean console.
- `check-docs` itself still halts on the known drifted source copies, so its CSS-literal and selector rules ran only inside the scratch build (which passed). Mirrors are plan C.

## Deviations from Plan

- **[Rule 3 - Blocking]** tsc invoked via the local binary (see above).
- The session was cut off by a rate limit after R0a and part of Task 1; I re-read the diff of every partial edit, kept them (all correct), and finished from there.
- No other deviation. No file under lib/ or test/ edited; no `sync-source` run; no `git add -A`.

## Known Stubs

None.

## Open questions for the owner (touched by this plan)

- **OQ-1** Spacing: new rule 6 plus a pointer in rule 2; keep the 8 a Home-only documented use?
- **OQ-2** layout.mdx now says Home's hero region is the upper minor share (38.2%), cards in the rest, beside the general 61.8 / 38.2 split. Confirm.
- **OQ-3** The docs sky tile follows `Mag.m5`, so the six Sky states gallery tiles are now much darker. Alternative: keep the tile at the old step.
- **OQ-4** Prime rule 7 asks for meaning beyond hue; the owner accepted dropping the words Now and Selected, so selection and the current hour are carried by edge, wash and position (and `Semantics` selected on rows).
- **OQ-5** Flutter hourly rows have no semantic state for the current hour (the word was the only carrier). Web row has `aria-current`. Reported, not invented.
- **OQ-7** Tints use oxygen airglow, the error colour, for cloud above 0.70 and for seeing below 5.
- **OQ-9** The Visibility readout detail says MPSAS (as Home's card does), while the site's unit rule names magnitudes per square arcsecond.
- **OQ-10** Best time uses a hyphen; the Highlights feed keeps an en dash.
- **OQ-11** Sheet header tiles are drawn 34 with no 55 hit margin (Sheet and Focus and hit targets pages say so plainly), against the rule that a control drawn smaller than 55 keeps a 55 hit area; the top bar's arrow tiles are the precedent. website/AGENTS.md unchanged.

## Self-Check: PASSED

- Commits exist and are ancestors of HEAD: eaa5bc2, f59153c, 7f5ea4c, 791a871, 65cff4b (`git rev-list` count since plan start = 5).
- Owner files still modified and uncommitted: lib/, test/, docs/next-steps.md, docs/catalogue-spec.md, android gradle wrapper, .gitignore, .planning (untouched by this plan).
