---
phase: quick-261122-gtu
plan: "01"
type: execute
wave: 1
depends_on: []
files_modified:
  - website/content/components/sky-hero.mdx
  - website/src/components/app/app-ui.css
  - website/src/components/app/app-widgets.tsx
  - lib/core/design/astr_widgets.dart
  - website/content/flutter/astr_widgets.dart
  - test/core/design/astr_widgets_test.dart
  - test/features/dashboard/presentation/widgets/home_sky_hero_test.dart
autonomous: true
requirements: [D-01, D-02, D-03, D-04]

estimate:
  tokens: 40000
  raw_tokens: 40000
  tasks: 3
  confidence: low

must_haves:
  truths:
    - "The Best time line on the sky hero is set one type step below the cause: step -1 (13, token --text-s-1 on the web, AstrText.labelMd in Flutter), muted. The cause line stays at step 0 (AstrText.heading, muted). Nothing else about the line changes: wording, order, gap (AstrSpace.f8 / --spacing-f8), data-state-only rule and the hidden-with-no-window rule."
    - "Leading and tracking come with the step (typography.mdx rule 3): the web rule sets size, line-height and letter-spacing from the one --text-s-1 triple; the Flutter line is AstrText.labelMd.copyWith(color: AstrRoles.muted) and never sets fontSize, height or letterSpacing."
    - "Docs first: the Sky hero page token row, API row, note and CSS excerpt, the new .app-hero-best rule and the React AppSkyHero are committed before any Dart change; the website mirror of astr_widgets.dart carries the same AstrSkyHero hunk, applied by hand, and none of the owner's hunks."
    - "The owner's uncommitted work is neither reverted, stashed, reformatted, staged nor committed: lib/core/design/astr_widgets.dart keeps exactly its two owner hunks (the AstrSkyBackground picture opacity experiment and the AstrPill compact option) after this task's AstrSkyHero hunk is committed."
    - "Tests assert step -1 muted for the Best time line and the unchanged step 0 muted cause line, in test/core/design/astr_widgets_test.dart (AstrSkyHero) and test/features/dashboard/presentation/widgets/home_sky_hero_test.dart (HomeSkyHero on Home)."
  artifacts:
    - path: "website/content/components/sky-hero.mdx"
      provides: "Best time token row at the step -1 token with AstrText.labelMd + AstrRoles.muted; API row and note say it is one step below the cause; CSS excerpt lists .app-hero-best"
    - path: "website/src/components/app/app-ui.css"
      provides: ".app-hero-best: --text-s-1 size, line-height and letter-spacing, weight 500, --c-muted"
    - path: "website/src/components/app/app-widgets.tsx"
      provides: "AppSkyHero renders bestTime (data state only) in its own span with app-hero-best, after the cause"
    - path: "lib/core/design/astr_widgets.dart"
      provides: "AstrSkyHero Best time line at AstrText.labelMd muted"
    - path: "website/content/flutter/astr_widgets.dart"
      provides: "The same AstrSkyHero hunk, by hand"
  key_links:
    - from: "website/src/components/app/app-ui.css (.app-hero-best)"
      to: "website/src/components/app/app-widgets.tsx (AppSkyHero)"
      via: "className app-hero-best on the Best time span"
      pattern: "app-hero-best"
    - from: "website/content/flutter/astr_widgets.dart"
      to: "lib/core/design/astr_widgets.dart"
      via: "the AstrSkyHero class text is byte-identical in both files"
      pattern: "AstrText.labelMd.copyWith(color: AstrRoles.muted)"
    - from: "lib/core/design/astr_widgets.dart"
      to: "test/core/design/astr_widgets_test.dart"
      via: "the AstrSkyHero test asserts AstrText.labelMd muted for Best time and AstrText.heading muted for the cause"
      pattern: "AstrText.labelMd"
---

<objective>
Quick task 261122-gtu. The Best time line on the sky hero (added by 261122-fy7 plan B) shares the cause style today (`AstrText.heading`, step 0, muted). Move only that line one type step lower, to step -1 (13), muted. The cause line stays at step 0.

Locked decisions (owner, cited in the tasks):

- **D-01 Style.** Type steps are -2 10, -1 13, 0 16, 1 20 (typography.mdx). Rule 1: use only these steps. Rule 3: leading and tracking come with the step and are never set independently. The Best time line is step -1 muted: `AstrText.labelMd` with `copyWith(color: AstrRoles.muted)` in Flutter (labelMd's own colour is `AstrRoles.text`; this copyWith is the established muted step -1 pattern in `astr_widgets.dart` and `astr_graph.dart`), the `--text-s-1` triple on the web. No height, letter spacing or font size is set by hand. The cause line is unchanged.
- **D-02 Order (binding).** Website docs first (Sky hero page, the web stylesheet and React component), then `lib/core/design/astr_widgets.dart` with the hand-applied website mirror, then tests.
- **D-03 Working tree (binding).** Main working tree, no worktree. The tree holds uncommitted owner work that must not be reverted, stashed, reformatted, staged or committed: `lib/core/design/astr_widgets.dart` carries two owner hunks (the `AstrSkyBackground` picture opacity experiment, and the `AstrPill` compact option, which the owner will rework), plus `lib/core/design/astr_list.dart`, `hourly_forecast_list.dart`, `atmospherics_sheet.dart`, `home_screen.dart`, `location_sheet.dart`, `locations_screen.dart`, `conditions_graph.dart` and its test, `docs/next-steps.md`, `.planning/*`. Never `git add -A`. Stage explicit paths. Never run `sync-source.mjs` or `npm run sync`.
- **D-04 Commits.** Root and website commits are never mixed. The docs commit comes before the app commit. Every commit message ends with the line `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`.

Purpose: the cause is the main reason line; the Best time is a quieter secondary line, so it sits one type step lower.

Output: website docs and component, the design-system widget and its mirror hunk, updated tests, three commits (one website docs, one root app, one website mirror).
</objective>

<execution_context>
@.claude/gsd-core/workflows/execute-plan.md
@.claude/gsd-core/templates/summary.md
</execution_context>

<context>
@CLAUDE.md
@website/AGENTS.md
@.planning/STATE.md
@.planning/quick/261122-fy7-sky-verdict-window-must-cover-0-618-of-d/261122-fy7-SUMMARY-B.md
@website/content/typography.mdx
@website/content/components/sky-hero.mdx

## Findings from planning (verified against the tree on 2026-11-22; read before editing)

**Tokens.** `website/src/app/scale.css` defines the step -1 triple: `--text-s-1` (size), `--text-s-1--line-height` (1.786) and `--text-s-1--letter-spacing`. In Dart, `AstrText.labelMd` is `AstrType.style(-1, fontFamily: 'Satoshi')` at weight 500 with colour `AstrRoles.text`, so size, leading and tracking already come with the step. Muted step -1 text is already written as `AstrText.labelMd.copyWith(color: AstrRoles.muted)` in `lib/core/design/astr_widgets.dart` (cloud bar) and `lib/core/design/astr_graph.dart`. `AstrType` has `sNeg1` (13) and `s0` (16).

**Web has no muted step -1 hero class.** `.app-label-md` is step -1 in the text colour; `.app-hero-cause` is step 0 muted. Component-specific rules already pair the step -1 triple with `--c-muted` (`.app-cloudbar-error`, `.app-chart-key`). The established pattern is one named rule per hero line next to `.app-hero-cause`, so Task 1 adds `.app-hero-best` there using only existing tokens. That is a new selector, not a new value.

**Where the Best time line is today.**
- `AppSkyHero` in `website/src/components/app/app-widgets.tsx` puts `bestTime` into the same `why` list as the cause, rendered with `app-hero-cause`. The loading state also uses `app-hero-cause` for "Reading the sky" and stays as it is.
- `AstrSkyHero` in `lib/core/design/astr_widgets.dart` puts `bestTime` into the same `why` list and draws every `why` line with `AstrText.heading.copyWith(color: AstrRoles.muted)`. Its doc comments say the line "uses the cause's style".
- `website/content/components/sky-hero.mdx` token table row "Best time" says `--text-s0, muted` with `AstrText.heading, AstrRoles.muted`. The `bestTime` API row and the DocNote do not mention style.
- The playground (`website/src/components/app/playground.tsx`) only passes the `bestTime` string and generates code from it; it does not describe the style.
- A grep of `docs/astr_sky_synthesis.md`, `website/content/sky-states.mdx`, `website/content/components.mdx`, `website/content/components/sky-hero.mdx` and `website/src` for "cause's style", "cause style", "same style" and "as the cause" found nothing besides the token row above. So the spec, Sky states page and components overview need no text change and there is no root docs commit. The executor repeats the grep in Task 1; a hit in `docs/astr_sky_synthesis.md` would be a separate root docs commit before the website commit.

**Tests.**
- `test/core/design/astr_widgets_test.dart`, group `AstrSkyHero`, test "Best time sits below the cause in the cause's style...": one assertion, `tester.widget<Text>(best).style` equals the cause's. The file does not import `astr_type.dart`.
- `test/features/dashboard/presentation/widgets/home_sky_hero_test.dart`: no style assertion exists. The first test ("a verdict shows the state, its cause and the Best time below it, and no chips") is where the Home-level style assertion goes. The file imports `astr_glass.dart` and `astr_widgets.dart` but not `astr_roles.dart`.

**Mirror.** `git show HEAD:lib/core/design/astr_widgets.dart` and `git show HEAD:website/content/flutter/astr_widgets.dart` are byte-identical; the website mirror file is clean in the working tree. So the mirror edited by hand is exactly HEAD plus this task's hunk, and a copy of it is the "temporary file equal to HEAD plus only this task's changes" the staged patch is built from (technique: 261122-fy7-SUMMARY-B.md, deviation 1).

**Baselines (SUMMARY-B).** `flutter analyze` on both Dart files and both tests reports "No issues found!"; `home_sky_hero_test.dart` plus `astr_widgets_test.dart` pass (87). `check-docs` fails at the source-copy assertion on exactly six drifted owner copies; `.planning/quick/261122-fy7-sky-verdict-window-must-cover-0-618-of-d/fy7-check-gate.mjs` treats exactly that as the baseline. Known failures that are not this task's and are reported, never fixed: `home_screen_test.dart` (4), `hourly_forecast_list_test.dart`, `atmospherics_sheet_test.dart`, `astr_list_test.dart`, `token_mirror_test.dart` at "widgets" (owner hunks), and `check-docs` on drifted copies.

**Tracer-first note.** The default tracer-first decomposition is not applied: the owner's order (docs, design-system code, tests) is binding (D-02), and the change is one line of style across one web component and one Flutter widget, so the docs-first task already wires the whole web path end to end.

## Commit and staging protocol (D-03, D-04)

Before the first edit run `git status --porcelain` on every path this plan edits: each must be clean except `lib/core/design/astr_widgets.dart` (the owner's two hunks). Any other dirty path among them: stop and report. Stage explicit paths only. Never stage `.planning`, `website/CLAUDE.md` or anything not listed below. Every commit is made with two `-m` options: the subject, then the line `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>` as the last line.

1. **W1c, end of Task 1 (website):** `docs(website): the sky hero Best time line is one type step below the cause`. Files: `website/content/components/sky-hero.mdx`, `website/src/components/app/app-ui.css`, `website/src/components/app/app-widgets.tsx`.
2. **R1c, end of Task 3 (root):** `feat(design): sky hero Best time line at type step -1, muted`. Files: `lib/core/design/astr_widgets.dart` (this task's AstrSkyHero hunks only, by the filtered patch below), `test/core/design/astr_widgets_test.dart`, `test/features/dashboard/presentation/widgets/home_sky_hero_test.dart`.
3. **W2c, after R1c (website):** `docs(website): mirror the AstrSkyHero Best time step -1 line`. File: `website/content/flutter/astr_widgets.dart`. It comes after the app commit because website/AGENTS.md says edits caused by an app change are website commits made after the app commit (SUMMARY-B did the same). The mirror is edited in Task 2 but committed here.

**Filtered patch for `lib/core/design/astr_widgets.dart` in R1c.** Do not diff the working tree and delete hunks: zero-context insertions then land at the wrong lines because the owner's earlier hunks shift the new-side numbers. Instead build the patch against HEAD:
- Save `git show HEAD:lib/core/design/astr_widgets.dart` to `head.dart` in a scratch folder outside the repository (the session scratchpad).
- Copy the edited `website/content/flutter/astr_widgets.dart` to `mine.dart` there (it is HEAD plus only this task's hunk).
- Write `diff -U0` of `head.dart` against `mine.dart` to `skyhero.patch`, using `--label a/lib/core/design/astr_widgets.dart` and `--label b/lib/core/design/astr_widgets.dart` so the paths are the repository's (diff exits 1 when the files differ; that is expected).
- `git apply --cached --unidiff-zero skyhero.patch`.
- If it is rejected: run `git restore --staged lib/core/design/astr_widgets.dart` (index only), stop and report. Never fall back to `git add` of the file, `git add -p`, `git checkout`, `git stash` or any command that touches the working-tree file.
- Then `git diff --cached -- lib/core/design/astr_widgets.dart` must show only AstrSkyHero hunks, and `git diff -U0 -- lib/core/design/astr_widgets.dart` must show only the owner's two hunks.
</context>

<tasks>

<task type="auto">
  <name>Task 1: Docs first - Sky hero page, .app-hero-best rule and the React AppSkyHero</name>
  <precondition>`git status --porcelain -- website` prints nothing (the website tree is clean), and `.planning/quick/261122-fy7-sky-verdict-window-must-cover-0-618-of-d/fy7-check-gate.mjs` exists.</precondition>
  <files>website/content/components/sky-hero.mdx, website/src/components/app/app-ui.css, website/src/components/app/app-widgets.tsx</files>
  <action>
Read website/AGENTS.md (Components, Adding or changing a component, Workflow, Pitfalls), website/content/typography.mdx rules, `scripts/check-docs.mjs` rules touching `app-ui.css`, and each file before editing it. Implements D-01 in the docs and the web component first (D-02). Run `node .planning/quick/261122-fy7-sky-verdict-window-must-cover-0-618-of-d/fy7-check-gate.mjs` once before any edit and record that it passes in its baseline case (six drifted owner copies).

1. Repeat the planning grep for prose that says the Best time line shares the cause style across `docs/astr_sky_synthesis.md`, `website/content/sky-states.mdx`, `website/content/components.mdx`, `website/content/components/sky-hero.mdx` and `website/src` (patterns: cause's style, cause style, same style, as the cause). Expected: no prose hit; the only place is the token row edited in step 4. Report any other hit and fix it here if it is a website file.

2. `website/src/components/app/app-ui.css`: directly under the `.app-hero-cause` rule add one single-line rule `.app-hero-best`, written in the same property format as its neighbours, with exactly these declarations in this order: `font-size: var(--text-s-1);`, `line-height: var(--text-s-1--line-height);`, `letter-spacing: var(--text-s-1--letter-spacing);`, `font-weight: 500;`, `color: var(--c-muted);`. Size, leading and tracking come together from the one step (typography.mdx rule 3). No pixel, rem, hex or new token. Do not touch `.app-hero-cause`, `.app-hero-title` or the gap. After the edit confirm the braces in the file balance (website/AGENTS.md pitfalls).

3. `website/src/components/app/app-widgets.tsx`, `AppSkyHero`: in the data branch the `why` list holds the cause only. After the line that maps `why` to `app-hero-cause` spans and before the data-state note span, render the Best time as its own span with className `app-hero-best`, only when `state === "data"` and `bestTime` is set. Same position as before (after the cause, before the note), same visibility rules, the loading state keeps `app-hero-cause` for "Reading the sky". Update the `bestTime` JSDoc to say it is set one type step below the cause (step -1, muted). No other prop or behaviour changes.

4. `website/content/components/sky-hero.mdx`:
   - Design tokens table, row "Best time": change its CSS token cell to the step -1 token with muted (`--text-s-1, muted`) and its Dart token cell to `AstrText.labelMd, AstrRoles.muted`; keep its first and last cells and keep the "Cause" row at step 0 (`--text-s0, muted`, `AstrText.heading, AstrRoles.muted`).
   - Implementation, CSS excerpt: add `.app-hero-best` to the `selectors` list of the `CssExcerpt` after `.app-hero-cause`.
   - API table, `bestTime` row, Meaning: add one sentence that the line is set one type step below the cause, step -1 against the cause's step 0, muted (typography.mdx).
   - DocNote: in the sentence about the Best time line add that it is set one type step below the cause, so the cause stays the main reason line. Keep "The wording is a proposal for owner review."
   Leave the Preview, Variants and examples alone: they pass the `bestTime` string and render it through the component.

5. The playground, the Sky states page, the components overview and the spec are not edited unless step 1 found a hit. Do not run `sync-source.mjs`. Run tsc, lint and the gate helper (verify), then stage only the three files and commit W1c per the protocol.
  </action>
  <verify>
    <automated>node -e "const s=require('fs').readFileSync('website/src/components/app/app-ui.css','utf8');process.exit(s.split('{').length===s.split('}').length?0:1)" && R=$(grep '^\.app-hero-best ' website/src/components/app/app-ui.css) && test "$(printf '%s\n' "$R" | wc -l | tr -d ' ')" = 1 && for t in 'font-size: var(--text-s-1);' 'line-height: var(--text-s-1--line-height);' 'letter-spacing: var(--text-s-1--letter-spacing);' 'color: var(--c-muted);'; do printf '%s' "$R" | grep -qF -- "$t" || { echo "missing $t"; exit 1; }; done && grep -qF 'className="app-hero-best"' website/src/components/app/app-widgets.tsx && grep -qF '"--text-s-1, muted", "AstrText.labelMd, AstrRoles.muted"' website/content/components/sky-hero.mdx && grep -qF '".app-hero-best"' website/content/components/sky-hero.mdx && npm --prefix website exec -- tsc --noEmit -p website/tsconfig.json && npm --prefix website run lint && node .planning/quick/261122-fy7-sky-verdict-window-must-cover-0-618-of-d/fy7-check-gate.mjs && W1=$(git log -1 --format=%H --grep='^docs(website): the sky hero Best time line is one type step below the cause') && test -n "$W1" && F=$(git show --name-only --format= $W1) && test "$(printf '%s\n' "$F" | LC_ALL=C sort | tr '\n' ' ')" = "website/content/components/sky-hero.mdx website/src/components/app/app-ui.css website/src/components/app/app-widgets.tsx " && M=$(git log -1 --format=%B $W1) && test "$(printf '%s\n' "$M" | sed '/^$/d' | tail -1)" = "Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>"</automated>
  </verify>
  <done>The Sky hero page documents the Best time line at the step -1 token with `AstrText.labelMd` and `AstrRoles.muted` while the cause row stays at step 0; the page's CSS excerpt shows `.app-hero-best`; `AppSkyHero` draws Best time in its own `app-hero-best` span (data state only, after the cause) and the cause keeps `app-hero-cause`; the new rule uses only `--text-s-1`, its line-height and letter-spacing, and `--c-muted`; tsc and lint are clean; the gate helper reports the unchanged baseline failure (the same six drifted owner copies) and nothing from this task; W1c is committed with exactly the three files and no root path, and nothing else was staged.</done>
</task>

<task type="auto">
  <name>Task 2: AstrSkyHero Best time line at step -1 muted, plus the hand-applied website mirror</name>
  <precondition>Task 1 is committed (W1c exists), and `git status --porcelain -- website/content/flutter/astr_widgets.dart` prints nothing (the mirror is clean).</precondition>
  <files>lib/core/design/astr_widgets.dart, website/content/flutter/astr_widgets.dart</files>
  <action>
Implements D-01 in Flutter after the docs (D-02), under the working-tree rules (D-03). Read the `AstrSkyHero` class first (doc comment through the closing brace, about 90 lines). Use the Edit tool with small scoped `old_string` anchors inside `AstrSkyHero` only: never Write, never a formatter, never a whole-file change. Edit the website mirror first (it is HEAD plus nothing), then repeat the identical edits in `lib/core/design/astr_widgets.dart`, whose working copy also holds the owner's two hunks; those stay exactly as they are and are not copied into the mirror.

Edits, identical in both files:
1. Class doc comment: reword the sentence about the Best time so it says the cause is followed by the Best time line, one type step lower, when a window speaks for the night.
2. `bestTime` field doc comment: replace the sentence saying it uses the cause's style with one saying it is set one type step below the cause (step -1, muted) and sits after it. Keep the rest of the comment.
3. In `build`, in the data-state case of the `why` switch, drop the Best time entry so the list holds the cause only. The loading, unavailable and noNight cases are unchanged.
4. In the Column's children, directly after the `for` loop over `why` and before the data-state note, add a conditional `Text` that shows `bestTime!` only when `state == AstrHeroState.data` and `bestTime != null`, with `textAlign: TextAlign.center` and style `AstrText.labelMd.copyWith(color: AstrRoles.muted)` (per D-01: step -1, muted, the same copyWith pattern as the cloud bar). Do not set `height`, `letterSpacing` or `fontSize`. The Column's `spacing: AstrSpace.f8` and every other token stay as they are, so the spacing between the cause and the Best time is unchanged. The cause lines keep `AstrText.heading.copyWith(color: AstrRoles.muted)`.

Do not copy any owner hunk into the mirror: the mirror keeps the documented `AstrSkyBackground` picture opacity and the `AstrPill` without the compact option, exactly as at HEAD. Do not touch `home_sky_hero.dart` (it only passes the string) or the `content/source` copy of it. Never run `sync-source.mjs`. Do not stage or commit anything in this task (R1c needs the tests from Task 3 first, so the app commit is not red).
  </action>
  <verify>
    <automated>flutter analyze lib/core/design/astr_widgets.dart website/content/flutter/astr_widgets.dart && L=$(git rev-parse HEAD:lib/core/design/astr_widgets.dart) && M=$(git rev-parse HEAD:website/content/flutter/astr_widgets.dart) && test -n "$L" && test "$L" = "$M" && test "$(awk '/^\/\/\/ The home hero:/,/^}/' lib/core/design/astr_widgets.dart | shasum)" = "$(awk '/^\/\/\/ The home hero:/,/^}/' website/content/flutter/astr_widgets.dart | shasum)" && awk '/^\/\/\/ The home hero:/,/^}/' lib/core/design/astr_widgets.dart | grep -qF 'AstrText.labelMd.copyWith(color: AstrRoles.muted)' && awk '/^\/\/\/ The home hero:/,/^}/' lib/core/design/astr_widgets.dart | grep -qF 'AstrText.heading.copyWith(color: AstrRoles.muted)' && test -z "$(awk '/^\/\/\/ The home hero:/,/^}/' lib/core/design/astr_widgets.dart | grep -E 'fontSize|letterSpacing|height:')" && grep -qF '// Experiment' lib/core/design/astr_widgets.dart && grep -qF 'compact ? AstrSize.iconSmall + AstrSpace.f5' lib/core/design/astr_widgets.dart && ! grep -qF '// Experiment' website/content/flutter/astr_widgets.dart && ! grep -qF 'compact ? AstrSize.iconSmall + AstrSpace.f5' website/content/flutter/astr_widgets.dart && C=$(git diff --cached --name-only) && test -z "$C"</automated>
  </verify>
  <done>In both files `AstrSkyHero` draws the cause at `AstrText.heading` muted and the Best time line, data state only and after the cause, at `AstrText.labelMd.copyWith(color: AstrRoles.muted)` with no font size, height or letter spacing set; the AstrSkyHero class text is byte-identical in `lib` and the mirror; HEAD's two files are still byte-identical; `lib/core/design/astr_widgets.dart` still holds both owner hunks and the mirror holds neither; `flutter analyze` reports no issues on both files; nothing is staged.</done>
</task>

<task type="auto">
  <name>Task 3: Tests for step -1 muted, then the app commit and the mirror commit</name>
  <precondition>Task 2's edits are in place in both Dart files and nothing is staged (`git diff --cached --name-only` prints nothing).</precondition>
  <files>test/core/design/astr_widgets_test.dart, test/features/dashboard/presentation/widgets/home_sky_hero_test.dart</files>
  <action>
Implements D-01 as test assertions (D-02: tests last), then commits under D-03 and D-04.

1. Red check first: run `flutter test test/core/design/astr_widgets_test.dart --plain-name 'Best time'`. It must fail on the old assertion that the Best time style equals the cause style; that proves Task 2 took effect. Record it.

2. `test/core/design/astr_widgets_test.dart`: add `import 'package:astr/core/design/astr_type.dart';` in sorted position between the `astr_time.dart` and `astr_widgets.dart` imports. In the `AstrSkyHero` group, rename the Best time test to say it sits below the cause one type step lower, hidden when null, ignored outside data. Replace the single assertion that the two `Text` styles are equal with: the Best time `Text` style equals `AstrText.labelMd.copyWith(color: AstrRoles.muted)`; its `fontSize` is `AstrType.sNeg1` and its `height` and `letterSpacing` equal `AstrText.labelMd`'s (they come with the step); the cause `Text` style equals `AstrText.heading.copyWith(color: AstrRoles.muted)` with `fontSize` `AstrType.s0`, so the cause line is unchanged and larger than Best time. Keep every other assertion in the test (order below the cause, hidden when null, ignored in loading, unavailable and noNight).

3. `test/features/dashboard/presentation/widgets/home_sky_hero_test.dart`: add `import 'package:astr/core/design/astr_roles.dart';` between the `astr_glass.dart` and `astr_widgets.dart` imports. In the first test (a verdict shows the state, its cause and the Best time below it), after the existing order assertion add the Home-level style assertions on the rendered `Text` widgets: Best time `'Best time: 21:00 – 02:00'` has style `AstrText.labelMd.copyWith(color: AstrRoles.muted)` and the cause `'Limited by light pollution'` has style `AstrText.heading.copyWith(color: AstrRoles.muted)`. This file had no style assertion; the screen-level one is added so the Home path is proven too. Do not edit `home_sky_hero.dart`. Leave every other test as it is.

4. Run both test files and `flutter analyze` on them and on `lib/core/design/astr_widgets.dart`. Expect green and "No issues found". If a test fails outside the `AstrSkyHero` and hero tests (for example one touching the owner's AstrPill compact hunk), report it and do not fix it.

5. Commit R1c per the protocol. Build `mine.dart` and `head.dart` in a scratch folder outside the repository from the mirror and from HEAD, write `skyhero.patch` with the repository path labels and apply it with `git apply --cached --unidiff-zero`. Stage the two test files by explicit path. Check `git diff --cached --name-only` is exactly `lib/core/design/astr_widgets.dart`, `test/core/design/astr_widgets_test.dart` and `test/features/dashboard/presentation/widgets/home_sky_hero_test.dart`; check `git diff --cached -- lib/core/design/astr_widgets.dart` shows only AstrSkyHero hunks; commit with the subject from the protocol and the Co-Authored-By trailer. Then check `git diff -U0 -- lib/core/design/astr_widgets.dart` shows only the owner's two hunks (no Best time, labelMd or AstrSkyHero lines).

6. Commit W2c: stage only `website/content/flutter/astr_widgets.dart` by explicit path (the whole file is this task's hunk, because the mirror was HEAD plus Task 2's edit only), check `git diff --cached --name-only` is exactly that path, commit with the subject from the protocol and the trailer. Afterwards the two files at HEAD are byte-identical again.

7. Gates for the final state. Run, in order: `npm --prefix website exec -- tsc --noEmit -p website/tsconfig.json`, `npm --prefix website run lint`, the gate helper. Then run the scratch-copy build gate `bash .planning/quick/261122-fy7-sky-verdict-window-must-cover-0-618-of-d/fy7-scratch-gate.sh` (build, build:turbo and check --http prod in a scratch copy on port 3107; it never builds into `website/.next` and never touches the owner's dev server on port 3001). It takes minutes: if it cannot run, report NOT RUN with the reason, never as passed. A visual check of `/components/sky-hero` at about 1280 and 500 wide is run only through a dev server started by the executor on a free port and stopped afterwards, otherwise report it as not run. Never start, stop or signal the owner's server.

Write the SUMMARY into the task directory with real results; do not commit anything under `.planning`.
  </action>
  <verify>
    <automated>flutter test test/core/design/astr_widgets_test.dart test/features/dashboard/presentation/widgets/home_sky_hero_test.dart && flutter analyze test/core/design/astr_widgets_test.dart test/features/dashboard/presentation/widgets/home_sky_hero_test.dart lib/core/design/astr_widgets.dart && W1=$(git log -1 --format=%H --grep='^docs(website): the sky hero Best time line is one type step below the cause') && R1=$(git log -1 --format=%H --grep='^feat(design): sky hero Best time line at type step -1, muted') && W2=$(git log -1 --format=%H --grep='^docs(website): mirror the AstrSkyHero Best time step -1 line') && test -n "$W1" && test -n "$R1" && test -n "$W2" && git merge-base --is-ancestor $W1 $R1 && git merge-base --is-ancestor $R1 $W2 && FR=$(git show --name-only --format= $R1) && test "$(printf '%s\n' "$FR" | LC_ALL=C sort | tr '\n' ' ')" = "lib/core/design/astr_widgets.dart test/core/design/astr_widgets_test.dart test/features/dashboard/presentation/widgets/home_sky_hero_test.dart " && FW=$(git show --name-only --format= $W2) && test "$(printf '%s\n' "$FW" | tr '\n' ' ')" = "website/content/flutter/astr_widgets.dart " && MR=$(git log -1 --format=%B $R1) && test "$(printf '%s\n' "$MR" | sed '/^$/d' | tail -1)" = "Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>" && MW=$(git log -1 --format=%B $W2) && test "$(printf '%s\n' "$MW" | sed '/^$/d' | tail -1)" = "Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>" && L=$(git rev-parse HEAD:lib/core/design/astr_widgets.dart) && M=$(git rev-parse HEAD:website/content/flutter/astr_widgets.dart) && test -n "$L" && test "$L" = "$M" && C=$(git diff --cached --name-only) && test -z "$C" && D=$(git diff -U0 -- lib/core/design/astr_widgets.dart) && test -n "$D" && test -z "$(printf '%s\n' "$D" | grep '^[+-]' | grep -E 'bestTime|labelMd|AstrSkyHero')" && printf '%s\n' "$D" | grep -qF 'Mag.m5' && printf '%s\n' "$D" | grep -qF 'compact ? AstrSize.iconSmall + AstrSpace.f5'</automated>
  </verify>
  <done>Both test files pass and analyze reports no issues; the AstrSkyHero test asserts Best time at `AstrText.labelMd` muted (13) and the cause at `AstrText.heading` muted (16), and the Home-level test asserts the same on the rendered text; W1c, R1c and W2c exist in that order, R1c has only the AstrSkyHero hunk of `astr_widgets.dart` plus the two test files and no website path, W2c has only the mirror, every message ends with the Co-Authored-By line; nothing is staged; `git diff -U0` of `lib/core/design/astr_widgets.dart` shows only the owner's two hunks; HEAD's lib and mirror copies are byte-identical. tsc, lint and the gate helper are reported (gate helper: baseline failure unchanged); the scratch gate and the visual check are reported as passed or as NOT RUN with the reason. The known failures stay exactly as they were and are reported, not fixed: `home_screen_test.dart` (4), `hourly_forecast_list_test.dart`, `atmospherics_sheet_test.dart`, `astr_list_test.dart`, `token_mirror_test.dart` at "widgets" (owner hunks), `check-docs` on drifted owner copies.</done>
</task>

</tasks>

<threat_model>
## Trust Boundaries

| Boundary | Description |
|----------|-------------|
| Working tree to git index | The tree holds uncommitted owner work in files this plan also edits; a wrong staging command can commit or lose it |
| lib to website mirror | A hand-applied mirror hunk can drift from the app file |

## STRIDE Threat Register

| Threat ID | Category | Component | Severity | Disposition | Mitigation Plan |
|-----------|----------|-----------|----------|-------------|-----------------|
| T-gtu-01 | Tampering | `lib/core/design/astr_widgets.dart` staging (owner hunks) | high | mitigate | Explicit paths only; the AstrSkyHero hunk is staged through a patch built against HEAD plus only this task's change; `git diff --cached` and `git diff -U0` checks before and after the commit; no checkout, stash, restore of the working file or `git add` of the whole file |
| T-gtu-02 | Tampering | Mirror drift between `lib` and `website/content/flutter` | medium | mitigate | The AstrSkyHero class text is compared by checksum between the two files; HEAD copies are checked byte-identical after W2c |
| T-gtu-03 | Tampering | `sync-source.mjs` bakes owner experiments into the website | medium | mitigate | Never run; the mirror and the pages are edited by hand, and the gate helper confirms the drifted-copy set is unchanged |
| T-gtu-04 | Denial of service | Scratch website build disturbing the owner's dev server or `.next` | low | mitigate | The scratch gate builds in a copy on port 3107 and the executor never touches port 3001 or `website/.next` |
| T-gtu-SC | Tampering | npm/pip/cargo installs | high | accept | No package is installed or added by this task; no package manager install task exists |
</threat_model>

<verification>
Run from the repository root after Task 3:

1. Docs and web: `npm --prefix website exec -- tsc --noEmit -p website/tsconfig.json` and `npm --prefix website run lint` are clean.
2. `node .planning/quick/261122-fy7-sky-verdict-window-must-cover-0-618-of-d/fy7-check-gate.mjs`: `check-docs` passes everything up to its source-copy assertion and fails only on the six known drifted owner copies (none of this task's files). Report it as "baseline failure unchanged", never as a pass.
3. `bash .planning/quick/261122-fy7-sky-verdict-window-must-cover-0-618-of-d/fy7-scratch-gate.sh` (scratch copy; minutes): passes, or NOT RUN with the reason.
4. `flutter test test/core/design/astr_widgets_test.dart test/features/dashboard/presentation/widgets/home_sky_hero_test.dart` and `flutter analyze` on the two Dart files and both tests.
5. Optionally `flutter test test/core/design/token_mirror_test.dart`: it still fails only at "widgets" (the owner's hunks); that is the baseline, not this task's.
6. `git log --oneline -3` shows W2c, R1c, W1c; `git status --porcelain` still lists every owner file as modified and uncommitted; `git diff --cached --name-only` is empty.
</verification>

<success_criteria>
- The sky hero's Best time line is at type step -1 (13), muted, on the web (`.app-hero-best`, `--text-s-1`) and in Flutter (`AstrText.labelMd.copyWith(color: AstrRoles.muted)`), with no height, letter spacing or size set by hand; the cause line is still step 0 muted.
- The Sky hero page documents it (token row, API row, note, CSS excerpt) before the Dart changes.
- The website mirror carries the same AstrSkyHero hunk by hand and none of the owner's hunks; the AstrSkyHero class text is identical in both files.
- Tests assert step -1 muted for Best time and the unchanged cause style, at the widget and at the Home level.
- Three commits in order (website docs, root app, website mirror), each ending with the Co-Authored-By line; the owner's uncommitted work is untouched and still uncommitted.
</success_criteria>

<output>
Create `.planning/quick/261122-gtu-sky-hero-best-time-line-one-type-step-lo/261122-gtu-SUMMARY.md` when done (not committed; `.planning` is never committed).
</output>
