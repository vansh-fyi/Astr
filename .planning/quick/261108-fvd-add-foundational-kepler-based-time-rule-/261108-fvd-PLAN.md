---
phase: quick-261108-fvd
plan: 01
type: execute
wave: 1
depends_on: []
files_modified:
  - .planning/quick/261108-fvd-add-foundational-kepler-based-time-rule-/261108-fvd-stage-mine.py
  - .planning/quick/261108-fvd-add-foundational-kepler-based-time-rule-/261108-fvd-css-probe.cjs
  - website/scripts/time-derive.js
  - website/scripts/time-port-probe.mjs
  - website/content/data/time-fit.json
  - website/src/app/scale.css
  - website/src/components/app/tokens.ts
  - website/scripts/check-docs.mjs
  - website/src/lib/time.ts
  - website/src/components/docs/demos/time-demos.tsx
  - website/src/components/docs/demos/time-demos-client.tsx
  - website/src/components/docs/docs.css
  - website/content/time.mdx
  - website/src/app/time/page.tsx
  - website/src/lib/docs-nav.ts
  - website/src/mdx-components.tsx
  - website/content/source/manifest.json
  - website/content/source/website/scripts/time-derive.js
  - website/src/components/app/app-startup-timeline.tsx
  - website/src/components/app/app-ui.css
  - website/content/components/spinner.mdx
  - website/content/components/toast.mdx
  - website/content/components/dialog.mdx
  - website/content/components/status.mdx
autonomous: true
requirements: [QUICK-261108-FVD]

estimate:
  tokens: 260000
  raw_tokens: 260000
  tasks: 6
  confidence: low

must_haves:
  truths:
    - "A foundation page /time exists in the Proportion system group, with KaTeX derivations, exactly one code-tabs block, and every declared section present"
    - "Duration tokens --time-f1 to --time-f144 equal round(f^1.5) ms (1, 3, 5, 11, 23, 47, 96, 198, 408, 840, 1728); f13 to f144 are the interface steps, f1 to f8 are derivation-only"
    - "Easing tokens --ease-orbit-in, --ease-orbit-out, --ease-orbit-in-out are 3-decimal least-squares cubic-bezier fits of the Kepler-equation (e = 0.0167) quarter and half orbit projections; the fit threshold is the measured maximum plus a stated margin, and the TS port reproduces the JSON at its recorded sample points"
    - "Every error figure on the page and in the JSON carries its span and normalisation (for the literal path-length curve: 0.53 percent over a normalised half orbit, 0.27 percent over the full orbit)"
    - "The honest finding is stated: speed ratio (1+e)/(1-e) is 1.0340, the literal path-length curve is linear, the shaped ease comes from the edge-on projection; the Kepler skew is at most 0.0083 of the range"
    - "Spring tokens come from a damped harmonic oscillator, T0 = f55, damping ratio phi^-2 (bouncy) or phi^-1 (soft); the linear() sampling horizon (840 ms), the snapped end and its error, and the fact that the token is valid only at the f89 duration are in the JSON and on the page"
    - "Only P is a ladder step in the 1:2:4 ambient sets; 2P and 4P are exact multiples written calc(var(--time-f144) * 2) and * 4; ladder-neighbour periods are shown NOT to carry the Laplace guarantee"
    - "The startup animation is specified as a PROPOSAL with every duration and curve on the ladder, a live example, a reduced-motion rule, and a table of differences from lib/core/design/astr_screen.dart"
    - "The derivation script that generates time-fit.json is a tracked file at website/scripts/time-derive.js and is in the commit; the committed manifest references only committed files"
    - "No file under lib/, test/ or website/content/flutter changed; npm run check passes without a Dart mirror; AGENTS.md and the untracked owner pages pressable.mdx, sheet.mdx, screen.mdx are not edited"
    - "Every commit holds only hunks this plan authored: immutable owner snapshots, a recorded edit list, a printed patch, and a post-commit audit per dirty path; check-docs.mjs loses no line except the PAGES and LABELS lines"
  artifacts:
    - path: "website/scripts/time-derive.js"
      provides: "Deterministic derivation and fit script with --check mode; quoted verbatim on the page"
    - path: "website/content/data/time-fit.json"
      provides: "Ladder, Earth facts, skew, bezier fits with spans and thresholds, spring samples, resonance numbers, port sample points, provenance"
    - path: "website/src/app/scale.css"
      provides: "--time-unit, --time-f*, --ease-orbit-*, and (when the build keeps them) --ease-spring*"
    - path: "website/src/lib/time.ts"
      provides: "Dependency-free TypeScript port: ladder, Kepler solve, orbit profiles, bezier evaluation, oscillator"
    - path: "website/content/time.mdx"
      provides: "The Time foundation page"
    - path: "website/src/components/app/app-startup-timeline.tsx"
      provides: "Live startup proposal example wrapping the existing AppStartup"
  key_links:
    - from: "website/src/app/scale.css"
      to: "website/content/data/time-fit.json"
      via: "timeChecks() in website/scripts/check-docs.mjs compares token strings to the JSON"
      pattern: "timeChecks"
    - from: "website/src/lib/time.ts"
      to: "website/content/data/time-fit.json"
      via: "website/scripts/time-port-probe.mjs evaluates the port at the JSON sample points; timePortChecks() asserts equality"
      pattern: "timePortChecks"
    - from: "website/src/components/app/app-ui.css"
      to: "website/src/app/scale.css"
      via: "startup timeline rules use only var(--time-f*) and var(--ease-*)"
      pattern: "app-startup-timeline"
    - from: "website/content/source/manifest.json"
      to: "website/scripts/time-derive.js"
      via: "manifest lists a tracked path; the page shows the copy with SourceFile"
      pattern: "time-derive"
---

<objective>
Add a foundational TIME rule to the website design system docs ONLY (no Dart, no lib/, no app change). The app adopts it later in a separate quick task the owner requests after review.

Locked owner decisions, referenced by ID in every task:
- D-01 Duration rule: a motion spanning spacing step fN takes 1 ms times fN^1.5 (Kepler's third law, T proportional to a^(3/2)). Decide and state the rounding and which steps are for the interface. Show the derivation with KaTeX like spacing.mdx.
- D-02 Easing from Earth's orbit, with the HONEST FINDING stated: eccentricity 0.0167 makes the speed vary only (1+e)/(1-e), so a literal speed curve is useless as an ease. Derive the curves from the edge-on projection with the true Kepler equation M = E - e sin E, fit cubic-beziers by least squares with a script, report the error. Document vis-viva and Kepler's second law correctly. Define a spring from a damped harmonic oscillator, damping ratio on the ladder, marked proposal.
- D-03 Ambient-loop staggering from the Laplace resonance 1:2:4 (Io 1.769 d, Europa 3.551 d, Ganymede 7.155 d), only if the maths holds, with concrete periods on the ladder.
- D-04 Startup animation in the docs only: live React example (extend the existing AppStartup docs example), spec table, every duration and curve on the new ladder, reduced-motion rule, marked PROPOSAL, differences from the app listed.
- D-05 Do not change Dart or the app. Put time tokens where the scale and token-mirror check demands no Dart mirror and say so. If the check cannot pass without Dart, STOP and report.
- D-06 Documentation pipeline: content/time.mdx in group "Proportion system", registered in docs-nav, sections list, meta; tokens only where AGENTS.md says they live; live demos; token-only values; one code-tabs block. Update motion-documenting component pages ONLY where a statement would now contradict the time rule, as a short Timing line marked proposal; list what is left for the adoption task.
- D-07 Commit hygiene: 146 paths are dirty or untracked. NEVER git add -A or git add . Stage only hunks this plan authored; never revert the owner's changes.
- D-08 No network calls to production, no Worker calls, no deploy, no push.

Purpose: give the app one derived, documented time scale and easing set so motion stops being free numbers, in the same way spacing and the opacity ladder are derived from nature.

Shape (revision 1): six separately committed tasks, each sized for one context, in this order: (1) tracer: derivation script, JSON, tokens, drift check, real-build test of the linear() tokens; (2) TypeScript port, port-vs-JSON check, server tables; (3) client demos and docs.css; (4) the time.mdx page, route and registration; (5) the startup wrapper, additive CSS, startup and adoption sections; (6) Timing cross-references on tracked clean pages, final full gate, screenshots, SUMMARY. Task 1 retires the one architectural risk (D-05) and the linear() build risk before anything else is built on top. Every task ends with a commit and a verify that includes the full website gate, so a context reset between tasks loses nothing. See "Resume procedure" below.
</objective>

<execution_context>
@/Users/hp/Desktop/Work/Repositories/Astr/.claude/gsd-core/workflows/execute-plan.md
@/Users/hp/Desktop/Work/Repositories/Astr/.claude/gsd-core/templates/summary.md
</execution_context>

<context>
@website/AGENTS.md
@website/content/spacing.mdx
@website/src/app/scale.css
@.planning/quick/261107-vnt-fix-phase-10-uat-gaps-g-10-1-g-10-10-des/261107-vnt-verify-website.sh

Paths in this plan are repo-root-relative; every command assumes cwd is the checkout root. In commands, T means the task dir `.planning/quick/261108-fvd-add-foundational-kepler-based-time-rule-` and G means the gate `.planning/quick/261107-vnt-fix-phase-10-uat-gaps-g-10-1-g-10-10-des/261107-vnt-verify-website.sh`. website/AGENTS.md says not to start a GSD workflow unless the owner asks; the owner asked for this quick task explicitly, so it applies. AGENTS.md has no row for motion tokens; do NOT edit AGENTS.md, but state in the final SUMMARY that the owner should add one.

## Facts established while planning (verify, do not trust)

- website/src/app/scale.css is the single place for spacing, radii, widths, type, golden ratios, and is clean in git. check-docs.mjs scaleChecks reads every custom property in it but compares only the --spacing-f, --radius-f, --container-f, --breakpoint-f, --text-s and --phi groups to Dart. A new --time-* and --ease-* family is not demanded in Dart. test/core/design/token_mirror_test.dart compares only the bytes of lib/core/design/astr_*.dart with website/content/flutter/astr_*.dart, which this plan never touches. lib/, test/ and website/content/flutter are clean now; no Next dev server is running now (re-check; the gate skips its build steps if one starts).
- The startup composition is AppStartup in website/src/components/app/app-widgets.tsx with CSS at the .app-startup rules in app-ui.css. The owner has uncommitted hunks INSIDE AppStartup, so this plan makes zero edits to app-widgets.tsx, app-foundations.tsx, playground.tsx and component-playgrounds.tsx. The proposal is a new wrapper component that reuses AppStartup plus an additive CSS block.
- The Flutter startup is AstrStartup in lib/core/design/astr_screen.dart, mirrored from website/content/flutter/astr_screen.dart (the brief's astr_startup.dart does not exist). Today: logo fade 300 ms; dip 150 ms from 300 (size 89 to 55); spring 600 ms easeOutBack from 450; ring 1000 ms from 450, 89 to 233, Mag fade; wordmark 300 ms from 450; star and status 300 ms from 750; sequence 1450; exit 300 ms ease-out, earliest end 1750. Read the Dart read-only.
- Dirty (owner) tracked files this plan edits: website/scripts/check-docs.mjs (its PAGES and LABELS lines are the owner's changed lines), website/src/components/app/tokens.ts, website/src/lib/docs-nav.ts, website/src/mdx-components.tsx, website/src/components/app/app-ui.css, website/content/source/manifest.json. Clean tracked files edited: website/src/app/scale.css, website/src/components/docs/docs.css, and (only if a statement contradicts the rule) website/content/components/spinner.mdx, toast.mdx, dialog.mdx, status.mdx. Untracked owner files that must NOT be edited at all: website/content/components/pressable.mdx, sheet.mdx, screen.mdx.
- website/src/lib/source.ts languageOf accepts .py .js .dart .json only, and readSource only reads manifest-listed paths copied from the repo root. So the derivation script is website/scripts/time-derive.js (not .cjs), written with no import and no require (use process.getBuiltinModule("fs") and ("path")) so it runs unchanged whatever the package module type, passes eslint, and is not touched by tsc (tsconfig includes only ts, tsx, mts). Its manifest path is website/scripts/time-derive.js and its copy lands at website/content/source/website/scripts/time-derive.js.
- Numbers computed by the planner (re-derive in the script; if a result differs, the script wins and the difference goes in the SUMMARY): phi^1.5 = 2.0582; ladder 1, 3, 5, 11, 23, 47, 96, 198, 408, 840, 1728 (144^1.5 = 12^3); (1+e)/(1-e) = 1.0340 (the brief says 1.0346, which does not match e = 0.0167: use the computed value and report the discrepancy); its square root 1.0168 (plus or minus 1.7 percent about the circular speed); Earth speeds 30.29 and 29.29 km/s from IAU nominal constants; literal path length versus time: maximum deviation from linear 0.0053 over the half orbit (mean anomaly 0 to pi, normalised by the half-orbit path length) and 0.0027 over the full orbit; Kepler skew versus pure sine at most 0.0083 (in-out), 0.0043 (in), 0.0041 (out); pure-sine fits near in 0.361, 0, 0.674, 0.487; oscillator overshoot 0.2730 for damping ratio 0.382 (second 0.0745) and 0.0846 for 0.618; for T0 = 408 ms the bouncy response is within 1/34 by 532 ms and is 0.9958 at 840 ms (so a snapped end carries an error of about 0.004); Laplace residual with the three-decimal periods about -0.006 degrees per day against input rounding of about 0.06, i.e. zero within the rounding; ladder-neighbour factor (r-1)(r-2)/r^2 = 0.0145 with r = phi^1.5.

## Page design decisions (the planner's choices; all are labelled proposal on the page where they are not measurements)

- Rounding: nearest whole millisecond. The finest display interval in use is 120 Hz (8.33 ms), so sub-millisecond differences are invisible, and integers mirror exactly into Dart Duration(milliseconds:) later. Consecutive rounded interface steps stay within 1 percent of the ratio phi^1.5.
- Interface steps f13 to f144 (47, 96, 198, 408, 840, 1728). f1 to f8 are 1 to 23 ms, under 1.4 frames at 60 Hz, which reads as a cut: shown as derivation only. Classes as guidance: feedback (f13, f21: a response to touch), transition (f34, f55: a surface changing while the user waits; never above f55), ambient and brand (f89, f144: nobody is waiting).
- Curves: orbit-out for things that arrive, orbit-in for things that leave, orbit-in-out for a change between two resting states, linear for uniform rotation (the mean anomaly itself) and the Mag-stepped fade, spring for a one-time tap. No other curve.
- Spring: step response of x'' + 2 zeta omega0 x' + omega0^2 x = 0 with T0 = 2 pi / omega0 = f55 (408 ms). Damping ratio phi^-2 = 0.382 (the existing --phi-inverse-squared) is bouncy; phi^-1 = 0.618 is soft. The linear() list is sampled over a horizon of f89 (840 ms) and normalised to the unit interval, so it is valid ONLY when used with a duration of f89 (840 ms); at any other duration the effective T0 changes. The last sample is snapped to exactly 1; the snapped end error is recorded.
- Ambient loops: P is a ladder step (f144 or f89); 2P and 4P are exact multiples, not ladder steps, written calc(var(--time-f144) * 2) and calc(var(--time-f144) * 4) (and the same with f89). Sets: 1728, 3456, 6912 ms and 840, 1680, 3360 ms. Start phases (pi, 0, 0) so phi1 - 3 phi2 + 2 phi3 = pi forever.
- Startup proposal (ms from first frame): logo fade f55 from 0, orbit-out; dip f21 from f55 (408), orbit-out, scale 1 to phi^-1 (f55 over f89 is 0.618); release f89 from f55+f21 (504), spring bouncy, scale phi^-1 to 1 (peak about 1.10, about 98 of 89); ring f89 from 504, orbit-out grow 89 to 233 (233/89 is phi squared), stroke f2, Mag m2 to m10 fade linear; wordmark f55 from 504, orbit-out; star and status f55 from 912, orbit-out; introduction ends 1344; exit f55 orbit-in-out at or after 1344 when ready, earliest end 1752. Reduced motion: every movement and fade removed, final brand at once, a ready app finishes with no fade (the existing rule).
- Error figures always carry a span and normalisation, in the JSON field name or a sibling `span` string and in the page text: for example "fraction of the 0 to 1 range, 2001 points over x in [0, 1]", "normalised by the half-orbit path length", "over the sampled horizon of 840 ms".

## Staging protocol (D-07) for any file that was dirty before this plan

Planning-only helper: T/261108-fvd-stage-mine.py (written in Task 1; it and its files stay in T and are never committed by this plan; .planning is not committed). Subcommands, with task ids t1 to t6:
- `original <path>`: Task 1 only, before any edit anywhere. Copies the working-tree file to T/owner/ORIGINAL__<flat-path> (flat-path: slashes replaced by double underscores), mode 0444, records its sha256 and the HEAD blob id in T/owner/MANIFEST.json. Refuses to overwrite. A second line of defence for the resume procedure.
- `snapshot <task> <path>`: once per file per task, BEFORE that task's first edit of the file. Copies the working-tree file to T/owner/<task>__<flat-path>, mode 0444, records sha256 in MANIFEST.json. Refuses if an entry or file already exists (immutable; never overwrite, never delete, never re-snapshot after editing began). Also compares the working sha with the afterSha recorded when the previous task's commit finished; on mismatch it prints both and refuses unless `--accept-owner-changes` is given (use only after reading the diff and confirming it holds no line this plan wrote).
- Edit record: right after each edit, write or extend T/edits/<task>__<flat-path>.json, a JSON array of objects with `old` (exact text replaced, empty for a pure insertion) and `new` (exact text written). The record is the only definition of "lines this plan wrote".
- `stage <task> <path> [--replay]`: verifies the snapshot sha against the manifest; computes the patch snapshot to working file; PRINTS the full patch; aborts (index untouched) if any added line is not a line of some `new`, or any removed line is not a line of some `old`; applies the patch with fuzz to the HEAD blob (or, with --replay, makes the same exact replacement on the HEAD blob, asserting exactly one occurrence, for lines where the owner and this plan changed the same line); writes the blob with git hash-object -w and sets the index with git update-index --cacheinfo; then re-checks that `git diff --cached -U0 -- <path>` has exactly the printed added and removed lines and equal numstat, else restores the previous index entry and aborts. Refuses paths under lib/, test/, website/content/flutter, .planning, and AGENTS.md and CLAUDE.md files.
- `committed <task> <commit>`: after the commit, records the commit id and the sha256 of each staged file's working copy as afterSha.
- `audit <task> <path> [--allow-removed-prefix TEXT ...]`: after the commit, runs `git diff HEAD~1 HEAD -U0 -- <path>` and fails unless every added line is a line of some `new`, every removed line is a line of some `old` or starts with an allowed prefix, and no recorded `new` line is missing.
- `status`: for every task and file prints snapshot present, snapshot sha ok, edit record present, staged or committed, working sha versus afterSha.
New files and clean tracked files with only this plan's edits use `git add <explicit path>`. Never `git add` a dirty tracked file, never `git add -A` or `.`. Before every commit `git diff --cached --name-only` must equal the task's expected list exactly. Commit subjects end with `(fvd N/6)`; messages end with the attribution line from the session reminder. Do not push.

## Resume procedure after a context reset

1. `git log --oneline -10 -- website` and `python3 T/261108-fvd-stage-mine.py status`. The highest N with a commit subject ending `(fvd N/6)` is done; resume at task N+1. Do not redo a committed task; its verify can be re-run.
2. If task N+1 already has snapshots, they are authoritative. Do not re-snapshot, do not delete, do not revert the working tree. Read the edit records, `git diff` the working file against the snapshot, finish the edits, extend the records, then stage.
3. If a file has no snapshot for this task but its working sha differs from afterSha (or from ORIGINAL for Task 1): either the owner edited it or edits were made before the snapshot. Do NOT snapshot blindly. Compare against ORIGINAL and the edit records; if every difference can be attributed to a recorded edit, rebuild the snapshot by reverting only those recorded edits in a copy and register that copy with `snapshot --from-reconstruction`; if anything cannot be attributed, STOP and report to the orchestrator.
4. Re-run the helper's `stage` for each dirty file (its printed patch is the review) and `audit` after the commit.
5. Gate results are never carried across a reset: re-run the gate in the resumed task.

## Gate wrapper (used by every verify)

`bash G > T/baseline/gate-N.txt 2>&1`, then require the file to contain `RESULT: all website gates passed.` and to contain no line marked as not run (the gate prints that marker when it skips builds because a Next dev server is running). A skipped build is a FAILED verify, not a pass: never stop the owner's dev server; wait or report. The untracked owner pages are also protected: Task 1 records their sha256 in T/baseline/untracked-owner.sha256 and every verify runs `shasum -a 256 -c` on it.
</context>

<tasks>

<task type="tracer">
  <name>Task 1 (fvd 1/6): Derivation script, data, tokens, drift check, real-build test of the linear() tokens</name>
  <files>.planning/quick/261108-fvd-add-foundational-kepler-based-time-rule-/261108-fvd-stage-mine.py, .planning/quick/261108-fvd-add-foundational-kepler-based-time-rule-/261108-fvd-css-probe.cjs, website/scripts/time-derive.js, website/content/data/time-fit.json, website/src/app/scale.css, website/src/components/app/tokens.ts, website/scripts/check-docs.mjs</files>
  <precondition>`git status --porcelain -- lib test website/content/flutter` prints nothing and `git diff --cached --name-only` prints nothing (otherwise STOP and report; D-05, D-07)</precondition>
  <action>
Baseline and protection (D-05, D-07). Create T/baseline, T/owner, T/edits, T/shots. Save `git status --short` to T/baseline/status-before.txt and the output of `pgrep -fl "next dev"`. Record sha256 of the untracked owner pages pressable.mdx, sheet.mdx, screen.mdx in T/baseline/untracked-owner.sha256. Write T/261108-fvd-stage-mine.py exactly as the staging protocol in the context block specifies (all subcommands, the manifest, immutability, the printed patch, the edit-list gate, the post-commit audit, the resume-aware snapshot rules) and use `original` on check-docs.mjs and tokens.ts and, for the later tasks, docs-nav.ts, mdx-components.tsx, app-ui.css and manifest.json now, before any edit anywhere, then `snapshot t1` for check-docs.mjs and tokens.ts. Run the gate once on the untouched tree into T/baseline/gate-before.txt; a failure in a file this plan does not touch is recorded as pre-existing and reported unchanged at the end; STOP only if it makes every later run unusable.

Write website/scripts/time-derive.js: plain script, no import and no require (process.getBuiltinModule for fs and path), deterministic (no clock, no random, fixed iteration counts and seeds), prose comments only, because the page shows it verbatim (AGENTS rule 9). Constants at the top: e = 0.0167, SPRING_DELIVERY = "css". Modes: default prints a labelled report and writes website/content/data/time-fit.json (path resolved from the script location); `--check` recomputes in memory and exits non-zero when the file differs. Compute and record, each with a one-line provenance note and a `span` string saying what the number is measured over (D-01, D-02, D-03):
(a) Ladder: raw f^1.5, nearest-whole-millisecond value for f in 1, 2, 3, 5, 8, 13, 21, 34, 55, 89, 144; ratio of consecutive rounded steps against phi^1.5; frames at 60 and 120 Hz; note 144^1.5 = 1728 = 12 cubed.
(b) Earth facts: perihelion and aphelion speed from vis-viva v squared = GM(2/r - 1/a), r = a(1-e) and a(1+e), with IAU nominal GM of the Sun 1.32712440018e20 and the astronomical unit 1.495978707e11 m, flagged checked false in the JSON; the speed ratio (1+e)/(1-e) and its square root; the literal curve, path length of the ellipse against mean anomaly, with its maximum deviation from linear reported twice, once normalised over the half orbit (0 to pi) and once over the full orbit (0 to 2 pi), each with its span.
(c) Kepler profiles: solve M = E - e sin E by Newton iteration. Progress along the apsidal axis from perihelion to aphelion over mean anomaly M = pi u is half(u) = (1 - cos E(pi u))/2. Ease-in-out is half(u). Ease-in is half(u/2) divided by half(1/2). Ease-out is (half(1/2 + u/2) - half(1/2)) divided by (1 - half(1/2)). Also the pure-sine references. Record half(1/2) and the maximum absolute skew of each Kepler profile against its sine reference, with span (fraction of the 0 to 1 range, over u in [0, 1], 2001 points).
(d) Fit: cubic-bezier, endpoints fixed, four free numbers, x1 and x2 within 0 and 1 (CSS), y1 and y2 within 0 and 1 (a design choice: no overshoot, the spring owns overshoot). Least squares by Nelder-Mead on 401 samples uniform in x, three fixed seeds each, best kept, control points rounded to 3 decimals; rms and maximum error on 2001 points for the unrounded and rounded curve, each with its span. Fit the Kepler profiles (these become the tokens) and the sine references (comparison) and record the largest control-point shift between them. Record `margin` 0.10 with its rationale ("ten percent over the measured maximum, to absorb floating-point differences between machines; it is not a quality target") and `threshold` = maximum rounded error times (1 + margin). No threshold is chosen in advance of the measurement.
(e) Spring: step response of the damped harmonic oscillator for zeta = phi^-2 and phi^-1 with T0 = f55 ms: overshoot exp(-pi zeta / sqrt(1 - zeta^2)), peak time, second overshoot, last time the error exceeds 1/34 (one pixel of the 34 pixel travel from 55 to 89), value at the horizon. The CSS linear() list is sampled over a horizon of f89 = 840 ms, normalised to the unit interval, with the fewest points not below 16 whose linear interpolation stays within 0.002 of the true response (record count, interpolation error and span), the last sample snapped to exactly 1 (record the value before snapping and the snapped end error), the decimals used (`linearDecimals`), `t0Ms` 408, `horizonMs` 840 and `validOnlyAtDurationMs` 840. Each linear() value is a single line. Record SPRING_DELIVERY in the JSON as `springDelivery`.
(f) Resonance: from the brief's periods 1.769, 3.551, 7.155 days: pairwise ratios, mean motions 360/P, residual n1 - 3 n2 + 2 n3 and the rounding tolerance of the inputs (the report says "zero within rounding", not "exactly zero"); the exact 1:2:4 set residual; the ladder-neighbour factor (r-1)(r-2)/r^2 with r = phi^1.5; the ambient sets with P = f144 and f89 stating that only P is a ladder step and 2P, 4P are exact multiples; start phases (pi, 0, 0) and the identity that phi1 - 3 phi2 + 2 phi3 stays pi so all three cannot coincide. Try ONE WebFetch of the JPL planetary satellite mean elements page to confirm the three periods; if it works store the source and the six-digit values, otherwise store checked false (a documentation read, not a production call).
(g) Port sample points: 21 points u = 0, 0.05, ..., 1 with the Kepler and sine profile values, the token bezier values, and the oscillator responses at t = u times 840 ms, rounded to 9 decimals, with `precision` 1e-9 recorded. Task 2's port check reproduces these.
Run the script, run it twice more and then `--check` to prove byte-for-byte determinism. Any number that differs from the planner's facts is reported in the SUMMARY (never silently adopt the brief's 1.0346).

Tokens (D-01, D-02, D-05). In website/src/app/scale.css add one group inside the existing theme block after the golden rectangle lines, touching no existing line: a header comment saying this is the Time group, derived from the spacing steps, a PROPOSAL, with no Dart mirror yet by design; `--time-unit: 1ms;`; `--time-f1` to `--time-f144` as calc of the unit times the rounded integer; `--ease-orbit-in`, `--ease-orbit-out`, `--ease-orbit-in-out` as cubic-bezier lists copied from the JSON; and, when springDelivery is css, `--ease-spring` and `--ease-spring-soft` as the one-line linear() lists. No colour, no hex, no px in the block; names must not collide with Tailwind's default ease-in, ease-out, ease-in-out. Append to website/src/components/app/tokens.ts (dirty: append only, after the last export) the exports TIME (ms by step f1 to f144, as const), EASE_ORBIT (the three control point arrays), SPRING (zeta, t0 taken from TIME.f55, horizon from TIME.f89, and the `linear` string for soft and bouncy) with doc comments saying they mirror scale.css and are verified by check-docs. The `linear` strings stay in tokens.ts in BOTH delivery modes, so the inline-style fallback is always reachable.

Real-build test of the linear() tokens BEFORE anything is committed. Write T/261108-fvd-css-probe.cjs: it finds every css file under website/.next/static, extracts the `--ease-spring` and `--ease-spring-soft` declarations, parses their numbers and compares them to the JSON at the JSON's recorded `linearDecimals` (half a unit in the last place), failing if a declaration is missing, mangled or unparsed. Run `npm --prefix website run build` then the probe, then `npm --prefix website run build:turbo` then the probe. If either probe fails, set SPRING_DELIVERY to "inline" at the top of the script, regenerate the JSON, remove the two spring tokens from scale.css (tokens.ts keeps SPRING.*.linear and the later startup example uses it through an inline style) and re-run both builds and the probe to confirm no spring declaration is expected. Do not hand-write any easing number.

Drift check (D-05). In website/scripts/check-docs.mjs (dirty file) ADD a function timeChecks() before the static-checks banner and ONE call line directly after the existing scaleChecks() call; no existing line is edited or removed. It strips comments from scale.css and asserts: --time-unit is 1ms; each --time-fN is calc of the unit times Math.round(N ** 1.5); the three --ease-orbit tokens equal cubic-bezier of the JSON points joined by comma and space; springDelivery css means both spring tokens exist and equal the JSON strings, springDelivery inline means neither exists in scale.css; tokens.ts TIME, EASE_ORBIT and SPRING.linear equal the same numbers and strings (regex parse); each JSON fit threshold equals its maximum rounded error times (1 + margin) within the JSON precision. It ends with ok(...). This is a new drift check for a new token family, in the spirit of the existing recompute checks; flag it in the SUMMARY for owner review.

Prove D-05: `npm --prefix website run check` passes with no edit to lib/, test/ or website/content/flutter. If the only way to pass is a Dart mirror, STOP: restore the two dirty files from their t1 snapshots, remove the scale.css group, and report.

Commit (D-07): record every edit in T/edits/t1__*.json; `git add` website/scripts/time-derive.js, website/content/data/time-fit.json and website/src/app/scale.css (explicit paths); stage tokens.ts and check-docs.mjs with the helper (read the printed patches); confirm `git diff --cached --name-only` is exactly those five website paths; commit `feat(website): time ladder and orbit easing tokens from Kepler's third law (proposal) (fvd 1/6)`; run `committed t1 <hash>`.
  </action>
  <verify>
    <automated>T=.planning/quick/261108-fvd-add-foundational-kepler-based-time-rule-; G=.planning/quick/261107-vnt-fix-phase-10-uat-gaps-g-10-1-g-10-10-des/261107-vnt-verify-website.sh; H=$T/261108-fvd-stage-mine.py; node website/scripts/time-derive.js --check && ! pgrep -f "next dev" >/dev/null && bash $G > $T/baseline/gate-1.txt 2>&1 && grep -q 'RESULT: all website gates passed.' $T/baseline/gate-1.txt && ! grep -q 'NOT RUN' $T/baseline/gate-1.txt && node $T/261108-fvd-css-probe.cjs && test "$(grep -v '^[[:space:]]*\(/\*\|\*\)' website/src/app/scale.css | grep -c -- '--time-f')" -ge 11 && test -z "$(git status --porcelain -- lib test website/content/flutter)" && test -z "$(git diff --cached --name-only)" && shasum -a 256 -c $T/baseline/untracked-owner.sha256 && python3 $H audit t1 website/src/components/app/tokens.ts && python3 $H audit t1 website/scripts/check-docs.mjs && D=$(git show HEAD --format= -U0 -- website/scripts/check-docs.mjs) && test -z "$(printf '%s\n' "$D" | grep '^-[^-]')" && C=$(git show --name-only --format= HEAD) && test "$(printf '%s\n' "$C" | sort)" = "$(printf '%s\n' website/content/data/time-fit.json website/scripts/check-docs.mjs website/scripts/time-derive.js website/src/app/scale.css website/src/components/app/tokens.ts | sort)"</automated>
  </verify>
  <done>The script is tracked, deterministic, and its --check passes; the JSON carries spans, thresholds derived from measured maxima, the spring horizon and snapped end, resonance numbers and port sample points; the tokens are in scale.css and tokens.ts; both real builds were probed for the linear() tokens (or the inline fallback was taken and recorded); timeChecks() passes inside npm run check with no Dart change (D-05 proven); the gate passed with no skipped build step; the commit holds exactly five website paths and only this task's recorded lines, with check-docs.mjs losing no line; the owner's untracked pages are byte-identical.</done>
</task>

<task type="auto">
  <name>Task 2 (fvd 2/6): TypeScript port, port-versus-JSON check, server-side tables</name>
  <files>website/src/lib/time.ts, website/scripts/time-port-probe.mjs, website/scripts/check-docs.mjs, website/src/components/docs/demos/time-demos.tsx</files>
  <action>
Resume check first (see Resume procedure): `status` must show t1 committed. Snapshot check-docs.mjs for t2 (`snapshot t2 website/scripts/check-docs.mjs`) before the edit. Read website/src/lib/scale.ts and the spacing-scale and ratio-table demos for the house pattern.

Write website/src/lib/time.ts (D-01, D-02, D-03): a dependency-free port with erasable TypeScript syntax only (types and interfaces; no enums, no imports) so Node can import it directly with type stripping. All inputs are parameters (the constants arrive as arguments, never imported). Export: the Fibonacci list; durationRaw(f) and durationMs(f); framesAt(ms, hz); keplerE(M, e) by Newton; orbitProfile(kind, u, e) for in, out, in-out; sineProfile(kind, u); bezierY(points, x) by bisection on the curve parameter; oscillatorStep(t, t0, zeta); literalCurveDeviation(e, span); ladderNeighbourFactor(r); laplaceResidual(periods). No hex, no pixel literals.

Write website/scripts/time-port-probe.mjs: imports ../src/lib/time.ts and reads ../content/data/time-fit.json, evaluates the port at every JSON sample point (Kepler and sine profiles, token bezier, oscillator responses, ladder values) and also re-measures the maximum error of each shipped bezier against its Kepler profile over 2001 points, then prints one JSON object of maximum absolute differences and re-measured errors.

In website/scripts/check-docs.mjs ADD (no existing line edited) a function timePortChecks() and one call line right after the timeChecks() call: it runs the probe synchronously with child_process (already imported in the file), then asserts every maximum difference is at most the JSON `precision`, and every re-measured fit error is at most that fit's JSON `threshold` (the threshold derived from the measured maximum plus the stated margin; no number chosen in advance). If any assertion fails the fix is in the port or the JSON, never in the check.

Write website/src/components/docs/demos/time-demos.tsx (server-safe, tokens only, same table classes as spacing-scale.tsx): DurationTable (step, f, raw f^1.5, token ms, frames at 60 Hz, class, interface or derivation only; interface rows f13 to f144) and EaseTable (token, control points to three decimals, rms and maximum error for unrounded and rounded with their spans, the sine-fit comparison and shift, threshold and margin), all numbers read from the JSON and the port, none typed.

Record every edit in T/edits/t2__*.json. Commit (D-07): `git add` the three new files; stage check-docs.mjs with the helper; confirm the cached list is exactly website/scripts/check-docs.mjs, website/scripts/time-port-probe.mjs, website/src/components/docs/demos/time-demos.tsx, website/src/lib/time.ts; commit `feat(website): TypeScript port of the time maths with a check against the derivation data (fvd 2/6)`; run `committed t2 <hash>`.
  </action>
  <verify>
    <automated>T=.planning/quick/261108-fvd-add-foundational-kepler-based-time-rule-; G=.planning/quick/261107-vnt-fix-phase-10-uat-gaps-g-10-1-g-10-10-des/261107-vnt-verify-website.sh; H=$T/261108-fvd-stage-mine.py; node website/scripts/time-derive.js --check && node website/scripts/time-port-probe.mjs > /dev/null && ! pgrep -f "next dev" >/dev/null && bash $G > $T/baseline/gate-2.txt 2>&1 && grep -q 'RESULT: all website gates passed.' $T/baseline/gate-2.txt && ! grep -q 'NOT RUN' $T/baseline/gate-2.txt && test -z "$(git status --porcelain -- lib test website/content/flutter)" && test -z "$(git diff --cached --name-only)" && shasum -a 256 -c $T/baseline/untracked-owner.sha256 && python3 $H audit t2 website/scripts/check-docs.mjs && D=$(git show HEAD --format= -U0 -- website/scripts/check-docs.mjs) && test -z "$(printf '%s\n' "$D" | grep '^-[^-]')" && C=$(git show --name-only --format= HEAD) && test "$(printf '%s\n' "$C" | sort)" = "$(printf '%s\n' website/scripts/check-docs.mjs website/scripts/time-port-probe.mjs website/src/components/docs/demos/time-demos.tsx website/src/lib/time.ts | sort)"</automated>
  </verify>
  <done>The port reproduces the JSON at its sample points within the JSON's recorded precision and every shipped fit still meets its derived threshold, both enforced by npm run check; the tables read all numbers from data; the gate passed with no skipped step; the commit holds exactly four paths and only this task's lines, with check-docs.mjs losing no line.</done>
</task>

<task type="auto">
  <name>Task 3 (fvd 3/6): Client demos and docs stylesheet</name>
  <files>website/src/components/docs/demos/time-demos-client.tsx, website/src/components/docs/docs.css</files>
  <action>
Resume check; `status` must show t2 committed. website/src/components/docs/docs.css is clean in git: confirm with `git status --porcelain` before editing (if not clean, treat it as a dirty file and use the staging protocol). Read opacity-demo-client.tsx, stop-matrix-client.tsx and the existing docs.css demo classes first and reuse them (docs-table-wrap, docs-bar, the card material variables, the app-button classes for controls); do not invent chrome (AGENTS: the check fails if chrome gets its own button or card styling).

Write website/src/components/docs/demos/time-demos-client.tsx with "use client" (D-01, D-02, D-03), tokens only (stop() and F from tokens.ts for SVG, dot radii 3, 5 or 8, strokes 2 or 3, labels 10 or 13, sizes from the Fibonacci tokens), numbers from the TS port, the JSON and TIME, EASE_ORBIT, SPRING in tokens.ts, never typed. Meaning is never carried by hue alone: every series has a label and a line form (solid, dashed, dotted, filled). Components:
- DurationLanes: one lane per interface step f13 to f144; a dot travels fN spacing units with duration `--time-fN` and curve `--ease-orbit-in-out`, looping with a gap; Play and Pause quiet app-button controls.
- EasingPlot: SVG plot of the Kepler profile (solid), the sine reference (dashed) and the fitted bezier (dotted), with a segment control for in, out, in-out and a moving dot using the fitted token; the live maximum error is computed by the port.
- SkewPlot: the Kepler minus sine difference magnified, maximum labelled with its span.
- SpringPlot: oscillator step response for both damping ratios with the 1.0 line, the overshoot labelled, and the 840 ms horizon and snapped end marked.
- ResonanceDemo: three dots on three concentric tracks with radii from the spacing tokens, periods P, calc(P * 2), calc(P * 4) with a base selector f144 or f89 (state in the UI label that only P is a ladder step), a live readout of phi1 - 3 phi2 + 2 phi3 in degrees staying 180, and a toggle to ladder-neighbour periods where the readout drifts and the label says the guarantee is lost.
Every moving or looping demo is stopped and drawn at rest under prefers-reduced-motion (a media query on the CSS loops and a matchMedia check in the client logic), and a Play control starts only on request.

Add the .docs-time-* rules to docs.css using only tokens and the card material variables; no raw pixel value outside media and container queries (the check forbids it); run a brace-balance check on the file after editing (AGENTS pitfall).

The components are registered in mdx-components.tsx in Task 4; they compile and lint now. Record any edit made to a dirty file in T/edits/t3__*.json. Commit (D-07): `git add` the two explicit paths; confirm the cached list; commit `feat(website): live demos for the time page (duration lanes, easing, skew, spring, resonance) (fvd 3/6)`; `committed t3 <hash>`.
  </action>
  <verify>
    <automated>T=.planning/quick/261108-fvd-add-foundational-kepler-based-time-rule-; G=.planning/quick/261107-vnt-fix-phase-10-uat-gaps-g-10-1-g-10-10-des/261107-vnt-verify-website.sh; node website/scripts/time-derive.js --check && ! pgrep -f "next dev" >/dev/null && bash $G > $T/baseline/gate-3.txt 2>&1 && grep -q 'RESULT: all website gates passed.' $T/baseline/gate-3.txt && ! grep -q 'NOT RUN' $T/baseline/gate-3.txt && test -z "$(git status --porcelain -- lib test website/content/flutter)" && test -z "$(git diff --cached --name-only)" && shasum -a 256 -c $T/baseline/untracked-owner.sha256 && C=$(git show --name-only --format= HEAD) && test "$(printf '%s\n' "$C" | sort)" = "$(printf '%s\n' website/src/components/docs/demos/time-demos-client.tsx website/src/components/docs/docs.css | sort)"</automated>
  </verify>
  <done>The five client demos exist, use only tokens and data, stop under reduced motion, and compile and lint; docs.css additions are token-only with balanced braces; the gate passed with no skipped step; the commit holds exactly two paths.</done>
</task>

<task type="auto">
  <name>Task 4 (fvd 4/6): The Time page, route and registration</name>
  <files>website/content/time.mdx, website/src/app/time/page.tsx, website/src/lib/docs-nav.ts, website/src/mdx-components.tsx, website/scripts/check-docs.mjs, website/content/source/manifest.json, website/content/source/website/scripts/time-derive.js</files>
  <action>
Resume check; `status` must show t3 committed. Snapshot for t4, before any edit: docs-nav.ts, mdx-components.tsx, check-docs.mjs, manifest.json. Read the spacing page route and website/AGENTS.md "Writing pages" again.

Write website/content/time.mdx (D-01 to D-03, D-05, D-06): `export const meta` with title "Time", group "Proportion system", description, and section ids duration, ladder, easing, skew, spring, resonance, rules, usage; one DocSection per id; KaTeX in the style of spacing.mdx; DocTable for tables; British spelling; short, factual, no marketing words; every design choice that is not a measurement is labelled a proposal in the visible text and every unchecked claim is marked unverified. Required content:
- duration: Kepler's third law T^2 = 4 pi^2 a^3 / (G M) so T is proportional to a^(3/2); the rule T(fN) = 1 ms times fN^(3/2) with the steps standing in for orbit sizes by convention (state plainly the screen is not an orbit: a proportion rule borrowed from the law, a proposal); the ratio phi^(3/2) = 2.058 per step and why F(n+1)/F(n) tends to phi; the rounding rule with its reason; the 12 cubed remark for f144.
- ladder: DurationTable and DurationLanes; interface steps versus derivation-only steps with the frame-count reason; the three classes (feedback, transition, ambient and brand) as guidance.
- easing: the HONEST FINDING first and plainly: eccentricity 0.0167 gives the speed ratio (1+e)/(1-e) = 1.0340 (say that the owner's working figure 1.0346 was an arithmetic slip and show the computed value), plus or minus 1.7 percent about the circular speed; vis-viva v^2 = GM(2/r - 1/a) with perihelion and aphelion speeds in km/s (unverified: constants not re-checked); Kepler's second law (equal areas in equal times, so M is proportional to the swept area and runs uniformly in time); the literal path-length curve is linear to within 0.53 percent over the half orbit normalised by its path length and 0.27 percent over the full orbit, so it is useless as an ease; normalising the speed wobble to 0 and 1 would give a cosine only by magnifying a 3.4 percent change about thirty times, which is not what Earth does. Then the derivation that has a shape: uniform motion on a circle seen edge-on is a sine; ease-in, ease-out and ease-in-out as quarter and half orbit; the Kepler equation with e; the fitted cubic-beziers with 3-decimal control points, rms and maximum errors each with its span, threshold and margin, via EaseTable and EasingPlot. State that the fit is a least-squares fit by the quoted script and cite nothing the maths does not give.
- skew: the skew computed and shown (SkewPlot), maxima with spans (0.0083 for in-out, about 0.004 for the quarters, as fractions of the 0 to 1 range), the control-point shift it causes (a few thousandths), and that it is real but visually negligible, included because the brief asked for the true Kepler equation; the in-out token is slightly asymmetric for that reason (it starts at perihelion).
- spring: the damped harmonic oscillator, overshoot formula, T0 = f55, damping ratio phi^-2 (bouncy, 27.3 percent overshoot, second 7.5 percent) and phi^-1 (soft, 8.5 percent), SpringPlot, the linear() sampling horizon of 840 ms, that the last sample is snapped to 1 and the snapped error, and that the token is valid only with a duration of f89 (840 ms); mark the section a proposal. If springDelivery in the JSON is inline, say the curve is delivered by the component rather than by a CSS token.
- resonance: the Laplace relation n1 - 3 n2 + 2 n3 = 0 for Io, Europa and Ganymede with the brief's periods and the honest tolerance statement (zero within the rounding of the quoted periods; periods not checked against a primary source unless the script recorded a fetch); why the resonance angle phi1 - 3 phi2 + 2 phi3 = 180 degrees forbids a triple conjunction (all equal would give 0); the rule for ambient loops (periods P, 2P, 4P with phases pi, 0, 0); that only P is a ladder step and 2P and 4P are exact multiples written calc(var(--time-f144) * 2) and calc(var(--time-f144) * 4); the concrete sets 1728, 3456, 6912 ms and 840, 1680, 3360 ms; the explicit negative result that three consecutive ladder steps do NOT carry the guarantee (factor 0.0145); ResonanceDemo. Mark the rule a proposal.
- rules: numbered rules in the style of spacing.mdx: pick the step by span with the class cap; curves by role; spring only for one-time taps, only at f89; ambient loops in 1:2:4; reduced motion sets every movement, fade and loop to none and shows the final or rest state while colour and glow feedback (not motion) keeps its ladder duration; never a free number; never a duration or curve not defined here except the exact 2 and 4 multiples in the form above. Add a DocNote that the Dart mirror (AstrTime) does not exist yet by design and the tokens sit in scale.css where the scale check demands no Dart.
- usage: exactly ONE code-tabs block with `labels={["CSS", "Derivation script"]}` and `second={<SourceFile file="website/scripts/time-derive.js" />}`; the first panel has a short css fence using the tokens (a transition with var(--time-f13) and var(--ease-orbit-out)) then ScaleSource with prefixes --time- and --ease-. Never write the opening tag of that component anywhere else in the file, prose included.

Write website/src/app/time/page.tsx as the exact pattern of website/src/app/spacing/page.tsx with @content/time.mdx.

Register (D-06): add `{ href: "/time", label: "Time" }` after Layout and size in the Proportion system group of docs-nav.ts; import and register DurationTable, EaseTable, DurationLanes, EasingPlot, SkewPlot, SpringPlot, ResonanceDemo in mdx-components.tsx next to the other docs demos. In check-docs.mjs: add "/time" to the PAGES array and "Time" to LABELS (single long lines the owner also changed: stage them with the helper's --replay; these two lines are the ONLY lines this plan may remove or change in that file), and ADD without removing any line a function timePageChecks() plus one call line after the timePortChecks() call (it reads content/time.mdx and asserts the meta block, every declared section id has a DocSection, exactly one code-tabs opening tag, and a second panel) and a new `if (path === "/time")` branch in checkPage asserting class="katex", --time-f144, 1728 and 1.034. Do NOT edit the existing content-page name list. In website/content/source/manifest.json insert the line "website/scripts/time-derive.js" as a NEW line directly after the first array element (an insertion that changes no existing line, so the JSON stays valid without touching the last element's comma), then run `node website/scripts/sync-source.mjs` so the copy exists (a tracked website file; the manifest now references only a committed file).

Visual check (AGENTS rule): after the gate, run `next start` on port 3109 yourself, take headless Chrome screenshots of /time at 1280 and 500 px wide into T/shots (names time-1280.png, time-500.png), view them, review the lanes, plots, resonance demo and tables for overflow and for anything read by hue alone, then stop only the server you started.

Commit (D-07): record edits in T/edits/t4__*.json; `git add` time.mdx, time/page.tsx and the source copy; stage docs-nav.ts, mdx-components.tsx, check-docs.mjs, manifest.json with the helper; confirm the cached list is exactly the seven expected paths; commit `docs(website): add the Time foundation page (Kepler ladder, orbit easing, spring, resonance; proposal) (fvd 4/6)`; `committed t4 <hash>`.
  </action>
  <verify>
    <automated>T=.planning/quick/261108-fvd-add-foundational-kepler-based-time-rule-; G=.planning/quick/261107-vnt-fix-phase-10-uat-gaps-g-10-1-g-10-10-des/261107-vnt-verify-website.sh; H=$T/261108-fvd-stage-mine.py; node website/scripts/time-derive.js --check && grep -q '<CodeTabs' website/content/time.mdx && ! pgrep -f "next dev" >/dev/null && bash $G > $T/baseline/gate-4.txt 2>&1 && grep -q 'RESULT: all website gates passed.' $T/baseline/gate-4.txt && ! grep -q 'NOT RUN' $T/baseline/gate-4.txt && test -z "$(git status --porcelain -- lib test website/content/flutter)" && test -z "$(git diff --cached --name-only)" && shasum -a 256 -c $T/baseline/untracked-owner.sha256 && python3 $H audit t4 website/src/lib/docs-nav.ts && python3 $H audit t4 website/src/mdx-components.tsx && python3 $H audit t4 website/content/source/manifest.json && python3 $H audit t4 website/scripts/check-docs.mjs --allow-removed-prefix 'const PAGES =' --allow-removed-prefix 'const LABELS =' && D=$(git show HEAD --format= -U0 -- website/scripts/check-docs.mjs) && test "$(printf '%s\n' "$D" | grep '^-[^-]' | grep -vc '^-const \(PAGES\|LABELS\) =')" = 0 && test "$(printf '%s\n' "$D" | grep '^-[^-]' | grep -c '^-const \(PAGES\|LABELS\) =')" -ge 2 && C=$(git show --name-only --format= HEAD) && test "$(printf '%s\n' "$C" | sort)" = "$(printf '%s\n' website/content/source/manifest.json website/content/source/website/scripts/time-derive.js website/content/time.mdx website/scripts/check-docs.mjs website/src/app/time/page.tsx website/src/lib/docs-nav.ts website/src/mdx-components.tsx | sort)" && test "$(ls $T/shots/time-*.png | wc -l)" -ge 2</automated>
  </verify>
  <done>/time renders in the Proportion system group with KaTeX, all eight declared sections, one code-tabs block showing the tracked derivation script verbatim, and live demos; nav, PAGES, LABELS, the manifest and its tracked-file copy are registered; check-docs.mjs lost only the PAGES and LABELS lines; every number on the page comes from the JSON, the script or the port; the gate passed with no skipped step; screenshots at 1280 and 500 px were viewed; the commit holds exactly seven paths and only this task's lines.</done>
</task>

<task type="auto">
  <name>Task 5 (fvd 5/6): Startup animation proposal: wrapper component, additive CSS, startup and adoption sections</name>
  <files>website/src/components/app/app-startup-timeline.tsx, website/src/components/app/app-ui.css, website/src/mdx-components.tsx, website/content/time.mdx</files>
  <action>
Resume check; `status` must show t4 committed. Snapshot for t5, before any edit: app-ui.css and mdx-components.tsx. Re-run `git status --porcelain -- lib test website/content/flutter` (must be empty). Do not edit app-widgets.tsx.

Live example (D-04, D-06). Create website/src/components/app/app-startup-timeline.tsx exporting AppStartupTimeline: a client component that wraps the existing AppStartup from app-widgets.tsx (reuse, do not copy its markup). It renders the browser frame already styled by the app-startup-frame and app-startup-demo classes, a "Home appears here" layer behind the startup (the app-screen and app-label-md classes), a wrapper element with the class app-startup-timeline, AppStartup with a sample status and `still` set from a local reduced-motion hook (useReducedMotion in app-widgets.tsx is not exported: define a small matchMedia hook locally), and a Replay quiet app-button. The wrapper owns the timeline in JS from TIME in tokens.ts: it never passes ready or onFinished to AppStartup; after INTRO = TIME.f55 + TIME.f21 + TIME.f89 it adds the leaving class, and after TIME.f55 more it marks finished. Replay re-keys the subtree. Under reduced motion it shows the final brand at once, no leaving, no motion. If springDelivery in the JSON is inline, apply the spring through an inline style from SPRING in tokens.ts instead of a CSS token.

Add an additive block to website/src/components/app/app-ui.css, placed directly after the existing .app-startup.is-still rules and before the keyframes (the owner's hunks are elsewhere in that file): rules scoped by `.app-startup-timeline` that override the animations of .app-startup-logo, .app-startup-ring, .app-startup-name and .app-startup-wait-in, the wait transition and the leaving fade, using ONLY var(--time-f*) and var(--ease-*) tokens, calc sums of them for delays, and the existing ring-grow and ring-fade keyframes. New keyframes for the dip and the release use the `scale` property from 1 to var(--phi-inverse) and back (the logo radius then follows the scale, 21 to 13); the release uses the bouncy spring at the f89 duration only. Timeline (ms from the first frame): logo fade f55 orbit-out; dip starts f55, lasts f21, orbit-out; release starts f55+f21, lasts f89, spring bouncy; ring starts f55+f21, lasts f89, orbit-out grow with the existing Mag fade linear; wordmark starts f55+f21, lasts f55, orbit-out; star and status start f55+f21+f55, last f55, orbit-out; exit f55 orbit-in-out. Add the reduced-motion media block that sets animation none on the same selectors and hides the ring, because the override rules are more specific than the existing reduced-motion rules. No hex, no rgb, no pixel numbers, no new colour, no glow. The check's scan of app-ui.css must stay clean.

Register AppStartupTimeline in mdx-components.tsx (one import line and one entry).

Extend website/content/time.mdx (a file authored by this plan; add `startup` and `adoption` to its meta sections and as DocSections): startup titled "Startup animation (proposal)": a prominent DocNote that this is a PROPOSAL for owner review and changes nothing in the app; the AppStartupTimeline example; the spec DocTable with columns step, starts at (ms), duration token and ms, curve token, what moves, and the app today, with rows exactly as in the planner's startup decisions (logo fade, dip, release, ring, wordmark, star and status, introduction end 1344, exit earliest end 1752) and the sums shown as a formula; the reduced-motion rule; the owner's words for the sequence (logo fades in, bouncy shrink, deep space ring pulses radiating from the logo as if it taps, the Astr wordmark in the heading font fades in below, the whole screen fades to Home); a statement that the dip depth (f89 to f55), the damping ratio, the delays and the ring size are open to change. Adoption titled "Adoption and differences": the table of differences from lib/core/design/astr_screen.dart (AstrStartup; read it, do not edit it) and from the .app-startup rules; the list of what the adoption task must do (add astr_time.dart to website/content/flutter and lib/core/design, add time to the token_mirror_test list, extend the check's Dart comparison to AstrTime and the curves, implement the spring as a Dart Curve valid at f89 only and the dip as a scale, update AstrStartup, AppStartup, screen.mdx and the component pages, extend the playground); and a note that the brief's astr_startup.dart does not exist.

Visual check: after the gate, `next start` on port 3109 (yours), headless Chrome screenshots of the startup section at 1280 and 500 px and of the example at two virtual-time budgets (about 700 ms for mid-ring, about 2500 ms for the finished brand) into T/shots (names startup-*.png), view them, stop only your server.

Commit (D-07): record edits in T/edits/t5__*.json; `git add` app-startup-timeline.tsx and time.mdx; stage app-ui.css and mdx-components.tsx with the helper; confirm the cached list is exactly the four paths; commit `docs(website): startup animation proposal on the time ladder (fvd 5/6)`; `committed t5 <hash>`.
  </action>
  <verify>
    <automated>T=.planning/quick/261108-fvd-add-foundational-kepler-based-time-rule-; G=.planning/quick/261107-vnt-fix-phase-10-uat-gaps-g-10-1-g-10-10-des/261107-vnt-verify-website.sh; H=$T/261108-fvd-stage-mine.py; node website/scripts/time-derive.js --check && grep -q 'id: "startup"' website/content/time.mdx && grep -q 'id: "adoption"' website/content/time.mdx && ! pgrep -f "next dev" >/dev/null && bash $G > $T/baseline/gate-5.txt 2>&1 && grep -q 'RESULT: all website gates passed.' $T/baseline/gate-5.txt && ! grep -q 'NOT RUN' $T/baseline/gate-5.txt && test -z "$(git status --porcelain -- lib test website/content/flutter)" && test -z "$(git diff --cached --name-only)" && shasum -a 256 -c $T/baseline/untracked-owner.sha256 && python3 $H audit t5 website/src/components/app/app-ui.css && python3 $H audit t5 website/src/mdx-components.tsx && C=$(git show --name-only --format= HEAD) && test "$(printf '%s\n' "$C" | sort)" = "$(printf '%s\n' website/content/time.mdx website/src/components/app/app-startup-timeline.tsx website/src/components/app/app-ui.css website/src/mdx-components.tsx | sort)" && test "$(ls $T/shots/startup-*.png | wc -l)" -ge 2</automated>
  </verify>
  <done>The startup proposal is on the page as a clearly marked PROPOSAL with a live example that uses only ladder and curve tokens, a reduced-motion rule, the spec table and the differences table; app-widgets.tsx is untouched; app-ui.css gains only an additive block; the gate passed with no skipped step; screenshots were viewed; the commit holds exactly four paths and only this task's lines.</done>
</task>

<task type="auto">
  <name>Task 6 (fvd 6/6): Timing cross-references on tracked pages, final full gate, screenshots, SUMMARY</name>
  <files>website/content/components/spinner.mdx, website/content/components/toast.mdx, website/content/components/dialog.mdx, website/content/components/status.mdx, website/content/time.mdx</files>
  <action>
Resume check; `status` must show t5 committed. Confirm `git status --porcelain` is empty for spinner.mdx, toast.mdx, dialog.mdx, status.mdx (clean tracked files; if one is not clean, do not edit it: list it instead). Do NOT edit the untracked owner pages pressable.mdx, sheet.mdx, screen.mdx or AGENTS.md (D-07).

Timing cross-references (D-06). Read spinner.mdx, toast.mdx, dialog.mdx and status.mdx and search each for statements of a motion duration, curve, spring or animation. Only where a statement would now contradict the time rule, add one short line starting with the bold word Timing, marked proposal, linking to /time with the matching section, after the contradicting paragraph or table row; do not rewrite existing text. Expected hit: spinner (the one second turn is not on the ladder; proposal: a continuous uniform rotation, linear, one turn per f89, 840 ms). A page with no motion statement is left untouched and named in the adoption section.

Then read pressable.mdx, sheet.mdx and screen.mdx read-only, find every statement that would contradict the rule (expected for screen: the startup durations rows and the 1450 ms sequence text; check pressable and sheet), and write the proposed Timing lines for them as a list in the adoption section of website/content/time.mdx (page, the quoted statement or row, the proposed line text), under the heading of the adoption section; also list the tracked pages left untouched because they state nothing that contradicts. These three pages are not edited.

Final verification and visuals. Run the full gate G into T/baseline/gate-6.txt and report every step of it: tsc, lint, sync, sync --check, build, build:turbo, check, check --http prod. A skipped build step is a failure of this task, not a pass. Run `next start` on port 3109 yourself, take headless Chrome screenshots of /time at 1280 and 500 px (names final-1280.png, final-500.png), and the startup example at the two virtual-time budgets (final-startup-700.png, final-startup-2500.png) into T/shots, view them, stop only your server. Confirm `git status --porcelain -- lib test website/content/flutter` is empty and that `git diff HEAD --stat` for those paths is empty. Confirm AGENTS.md and the three untracked pages are unchanged (the untracked sha256 check).

Commit (D-07): record edits in T/edits/t6__*.json; `git add` the explicit tracked-clean pages actually edited and time.mdx; confirm the cached list; commit `docs(website): Timing cross-references and adoption list for the time rule (proposal) (fvd 6/6)`; `committed t6 <hash>`.

Write T/261108-fvd-SUMMARY.md with: the gate results by step for each task, the six commit hashes, any step not run, the files that could not be committed or were deliberately not edited (the three untracked owner pages), the discrepancies (1.0346 versus the computed 1.0340; astr_startup.dart versus astr_screen.dart; the check-docs additions timeChecks, timePortChecks, timePageChecks and the /time branch; the derivation script quoted from its tracked path through the manifest; the springDelivery outcome of the real-build test), the list left for the adoption task, everything marked unverified (GM, AU, satellite periods unless fetched), and a note that website/AGENTS.md has no row for motion tokens and the owner should add one (not edited by this plan). Do not push.
  </action>
  <verify>
    <automated>T=.planning/quick/261108-fvd-add-foundational-kepler-based-time-rule-; G=.planning/quick/261107-vnt-fix-phase-10-uat-gaps-g-10-1-g-10-10-des/261107-vnt-verify-website.sh; H=$T/261108-fvd-stage-mine.py; node website/scripts/time-derive.js --check && ! pgrep -f "next dev" >/dev/null && bash $G > $T/baseline/gate-6.txt 2>&1 && grep -q 'RESULT: all website gates passed.' $T/baseline/gate-6.txt && ! grep -q 'NOT RUN' $T/baseline/gate-6.txt && grep -q 'check --http prod' $T/baseline/gate-6.txt && test -z "$(git status --porcelain -- lib test website/content/flutter website/AGENTS.md)" && test -z "$(git diff --cached --name-only)" && shasum -a 256 -c $T/baseline/untracked-owner.sha256 && C=$(git show --name-only --format= HEAD) && test -z "$(printf '%s\n' "$C" | grep -vE '^website/content/(time\.mdx|components/(spinner|toast|dialog|status)\.mdx)$')" && test "$(ls $T/shots/final-*.png | wc -l)" -ge 4 && test -f $T/261108-fvd-SUMMARY.md</automated>
  </verify>
  <done>Timing lines exist only on tracked clean pages where a statement contradicted the rule; the proposed lines for the untracked owner pages are listed in the adoption section and those pages are byte-identical; the full gate passed with no skipped build step; lib/, test/, website/content/flutter and AGENTS.md have no diff; the final commit holds only listed website content paths; the SUMMARY records results, hashes, discrepancies, unverified items, the uncommitted-owner-file list and the AGENTS.md note.</done>
</task>

</tasks>

<threat_model>
## Trust Boundaries

| Boundary | Description |
|----------|-------------|
| working tree to git index | 146 owner-dirty paths share files this plan edits; a careless stage would publish the owner's unreviewed changes |
| committed manifest to repository files | a manifest entry that points at an uncommitted file would break a clean checkout |
| derivation script to repo files | the script writes website/content/data/time-fit.json, is read by the checks, and is shown verbatim |
| client demos to browser | animation demos run client-side only; no user input, no network |
| docs reader to physical claims | astronomical constants and periods are presented as fact |

## STRIDE Threat Register

| Threat ID | Category | Component | Severity | Disposition | Mitigation Plan |
|-----------|----------|-----------|----------|-------------|-----------------|
| T-fvd-01 | Tampering | git staging of dirty files (check-docs.mjs, tokens.ts, docs-nav.ts, mdx-components.tsx, app-ui.css, manifest.json) | high | mitigate | immutable sha256-recorded snapshots, ORIGINAL copies, recorded edit list as the only definition of authored lines, printed patch, edit-list gate before staging, post-commit audit per dirty path, empty-cache check before each commit, no git add -A or . ; resume procedure forbids re-snapshotting |
| T-fvd-02 | Tampering | lib/, test/, website/content/flutter, AGENTS.md, untracked owner pages | high | mitigate | helper refuses those paths; every verify asserts empty git status for lib, test, website/content/flutter, AGENTS.md and checks the recorded sha256 of the three untracked pages |
| T-fvd-03 | Tampering | committed manifest pointing at an uncommitted script | medium | mitigate | the script lives at tracked website/scripts/time-derive.js and is committed in Task 1, before the manifest entry lands in Task 4 |
| T-fvd-04 | Repudiation | claims on the page that were not checked | medium | mitigate | JSON records checked false for GM, AU and satellite periods unless fetched; the page marks them unverified; design choices (rounding, class caps, damping ratio, loop sets, startup timeline) are labelled proposal; every error figure carries its span |
| T-fvd-05 | Tampering | weakening the check script | medium | mitigate | only additive functions and the PAGES and LABELS registration lines; audits fail if any other line of check-docs.mjs is removed; fit thresholds derive from measured maxima plus a stated margin, never a number chosen in advance; additions flagged for owner review |
| T-fvd-06 | Information disclosure | production calls | high | mitigate | D-08: no Worker, production or deploy call; the only network use is at most one documentation read of a public JPL page; local next start on port 3109 only; no push |
| T-fvd-07 | Denial of service | owner's dev server and .next | medium | mitigate | the gate skips builds when a Next dev server runs; every verify FAILS on a skipped build, so a skipped step can never be reported as a pass; the executor never stops a server it did not start |
| T-fvd-08 | Elevation of privilege | motion accessibility | medium | mitigate | every moving or looping demo stops under prefers-reduced-motion; meaning never by hue alone; the startup example shows the final brand at once when motion is reduced |
| T-fvd-SC | Tampering | npm/pip/cargo installs | high | accept | no package is installed or added; KaTeX is already a dependency; the script is dependency-free |
</threat_model>

<verification>
Overall, after Task 6:
1. The gate output files T/baseline/gate-1.txt to gate-6.txt each contain the passing result line and no skipped build step.
2. `node website/scripts/time-derive.js --check` exits 0.
3. `git status --porcelain -- lib test website/content/flutter website/AGENTS.md` prints nothing, and the untracked-owner sha256 check passes.
4. `git log --oneline -6` shows six commits ending (fvd 1/6) to (fvd 6/6); `git show --name-only` of each lists only the per-task paths; no path under .planning, lib, test or website/content/flutter; check-docs.mjs lost only its PAGES and LABELS lines; the owner's remaining dirty hunks are still in the working tree.
5. /time visible at 1280 and 500 px in T/shots, viewed and reviewed.
</verification>

<success_criteria>
- The Time foundation page exists, derives every number from the tracked script, JSON or port, states the eccentricity finding honestly with spans on every error figure, and marks proposals as proposals.
- Time tokens live in scale.css with drift and port checks and need no Dart (D-05 proven by a passing npm run check); the linear() tokens were proven through real builds or the inline fallback was recorded.
- The startup proposal is documented with a live example, a reduced-motion rule and a differences table, using only ladder and curve tokens.
- No lib/, test/, website/content/flutter, AGENTS.md or untracked-owner-page change; no push; no production call.
- Six commits contain only this plan's hunks; files deliberately not edited are named; the SUMMARY notes that AGENTS.md lacks a motion-token row.
</success_criteria>

<output>
Create `.planning/quick/261108-fvd-add-foundational-kepler-based-time-rule-/261108-fvd-SUMMARY.md` when done.
</output>
