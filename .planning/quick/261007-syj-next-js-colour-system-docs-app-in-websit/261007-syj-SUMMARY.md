---
phase: 261007-syj-next-js-colour-system-docs-app-in-websit
plan: 01
subsystem: website
tags: [nextjs, tailwind4, mdx, katex, design-system-docs]
requires: []
provides:
  - "website/: dark-only Next.js 16 docs app for the Astr colour system (Introduction, Colour stops, Opacity ladder, Gradients)"
affects: [website]
tech-stack:
  added: ["next 16.3.5", "react 19.2.8", "tailwindcss 4", "@next/mdx 16.3.5", "@mdx-js/loader", "@mdx-js/react", "remark-math 6", "rehype-katex 7", "katex 0.16.47"]
  patterns:
    - "Single Tailwind compile entry styles.css importing globals.css then docs.css"
    - "Tokens parsed at build time from every @theme block; gradient samples recomputed and cross-checked against CSS (build throws on drift)"
    - "Server wrappers pass parsed data as props to client demos (no fs in client bundles)"
key-files:
  created:
    - website/src/lib/tokens.ts
    - website/src/lib/ladder.ts
    - website/src/lib/gradients.ts
    - website/src/components/docs/docs-shell.tsx
    - website/src/components/docs/docs.css
    - website/src/components/docs/demos/
    - website/content/*.mdx
    - website/scripts/check-docs.mjs
  modified:
    - website/src/app/globals.css (git mv from website/globals.css, byte-identical)
decisions:
  - "String plugin names (remark-math, rehype-katex) in next.config.ts work in webpack, dev and turbopack builds"
  - "KaTeX throwOnError true, trust left off"
metrics:
  tasks: 3
  completed: 2026-10-07
---

# Quick Task 261007-syj: Next.js colour-system docs app Summary

Dark-only Next.js (App Router, Tailwind 4) docs app in `website/` documenting the Astr colour stops, Pogson opacity ladder and extinction/Moffat gradients, with all values parsed from `globals.css` and the gradient tables cross-checked against the CSS at build time.

## Tasks and commits

| Task | Name | Commit |
| ---- | ---- | ------ |
| 1 | Scaffold, move globals.css unchanged, docs shell, MDX + KaTeX pipeline, stub pages | 5d28380 |
| 2 | Token/ladder/gradient libs, demos, four MDX content pages | 838d6e1 |
| 3 | check-docs.mjs verification script and full gate | 118b364 |

## Results

- `website/src/app/globals.css` sha256 is `3e3d6000...231ae1c` (unchanged); also byte-identical to the original in git history.
- Colour stops: 66 chips from multi-`@theme` parse; ladder: 11 steps checked against `alpha(n)=10^(-0.4 n/2)`.
- Gradient sample tables match the plan's reference values (extinction z=0..90, Moffat 0..100%), all rows match CSS.
- `npx tsc --noEmit`, `npm run lint`, `npm run build` (webpack) exit 0. `npm run build:turbo` also succeeds (non-blocking attempt).
- `check-docs.mjs` passes in static, `--http prod` and `--http dev` modes. All four pages 200, `/icon.svg` 200, headless Chrome console clean, server logs clean.
- Built CSS contains `.gradient-extinction`, `.gradient-moffat`, `--mag-10`, `--color-space-grey-100`, `--color-aurora-green-400`.
- Plugin form in next.config.ts: strings (`"remark-math"`, `["rehype-katex", { throwOnError: true }]`). Build mode: `next build --webpack`.

## Deviations from Plan

**1. [Rule 3 - Blocking] Repo-root .gitignore ignores `docs/` directories**
- **Found during:** Task 1 commit
- **Issue:** `website/src/components/docs/` was silently ignored by root `.gitignore` line 88.
- **Fix:** Added `!/src/components/docs/` to `website/.gitignore` (root .gitignore untouched).
- **Commit:** 5d28380

**2. [Rule 3 - Blocking] Dev-generated agent files**
- `next dev` generates `website/AGENTS.md` and `website/CLAUDE.md`. Added both to `website/.gitignore` rather than committing them. Commit 118b364.

**3. [Rule 1 - Bug] Invalid CSS in usage snippets**
- Plan-literal Tailwind utilities inside CSS rules are not valid CSS; the Introduction, Opacity ladder and Gradients usage snippets show them as HTML `class` attributes instead (plain CSS shown where equivalent). Commit 838d6e1.

**4. Minor**
- `check-docs.mjs` counts declarations (`^\s*--color-...:`) rather than raw substrings, since a comment mentions `--color-` once. Compares against the original file via git history (`rev-list` of the deleting commit) because HEAD no longer holds the old path.
- `.docs-preview` made a column flex so demo controls/readouts stack.
- Tab component `CodeTabs` is a server component (no state needed).
- Dropped `.docs-root a/button/input` reset rules (Tailwind preflight already handles them, and they out-ranked component rules).

## Notes for caller

- `npm audit` reports advisories (critical in `next` 16.3.5 `next/og`, low in katex chain). Versions mirror sepcare / the audited plan; not changed. `next/og` is not used.
- Plan Task 3 scope check `git status --porcelain -- . ':!website' ':!.planning'` prints ` M CLAUDE.md`, which is the pre-existing user modification (not touched).
- Not committed (per constraints): this SUMMARY, STATE.md, PLAN.md. ROADMAP.md untouched.

## Known Stubs

None.

## Self-Check: PASSED

Files and commits 5d28380, 838d6e1, 118b364 verified present.
