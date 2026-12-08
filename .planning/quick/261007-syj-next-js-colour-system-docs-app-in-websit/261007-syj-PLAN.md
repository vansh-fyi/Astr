---
phase: 261007-syj-next-js-colour-system-docs-app-in-websit
plan: 01
type: execute
wave: 1
depends_on: []
files_modified:
  - website/globals.css
  - website/src/app/globals.css
  - website/src/app/styles.css
  - website/src/app/layout.tsx
  - website/src/app/icon.svg
  - website/src/app/page.tsx
  - website/src/app/colour-stops/page.tsx
  - website/src/app/opacity-ladder/page.tsx
  - website/src/app/gradients/page.tsx
  - website/src/mdx-components.tsx
  - website/package.json
  - website/package-lock.json
  - website/next.config.ts
  - website/postcss.config.mjs
  - website/tsconfig.json
  - website/eslint.config.mjs
  - website/.gitignore
  - website/src/components/docs/docs.css
  - website/src/components/docs/docs-shell.tsx
  - website/src/components/docs/brand.tsx
  - website/src/components/docs/documentation.tsx
  - website/src/components/docs/code-block.tsx
  - website/src/components/docs/code-tabs.tsx
  - website/src/components/docs/color-chip.tsx
  - website/src/components/docs/demos/palette-grid.tsx
  - website/src/components/docs/demos/ladder-table.tsx
  - website/src/components/docs/demos/sample-table.tsx
  - website/src/components/docs/demos/css-source.tsx
  - website/src/components/docs/demos/stop-select.tsx
  - website/src/components/docs/demos/opacity-demo.tsx
  - website/src/components/docs/demos/stop-matrix.tsx
  - website/src/components/docs/demos/gradient-playground.tsx
  - website/src/lib/docs-nav.ts
  - website/src/lib/doc-meta.ts
  - website/src/lib/tokens.ts
  - website/src/lib/ladder.ts
  - website/src/lib/gradients.ts
  - website/content/introduction.mdx
  - website/content/colour-stops.mdx
  - website/content/opacity-ladder.mdx
  - website/content/gradients.mdx
  - website/scripts/check-docs.mjs
autonomous: true
requirements: [REQ-1, REQ-2, REQ-3, REQ-4, REQ-5, REQ-6, REQ-7]

must_haves:
  truths:
    - "Visiting /, /colour-stops, /opacity-ladder and /gradients returns 200 and shows the docs shell: header with star mark + Astr wordmark, sidebar with exactly four links (Introduction, Colour stops, Opacity ladder, Gradients), on-this-page outline, skip link, and a Cmd+K search dialog"
    - "Colour stops page lists six palettes x 11 stops (66 chips) whose hex values are parsed at build time from every @theme block in globals.css, and clicking a chip copies its hex"
    - "Opacity ladder page shows the KaTeX-rendered formula alpha(n)=10^(-0.4 n/2), a table of n 0..10 with magnitude, alpha % and --mag-N token, a live demo of any stop at every step over a deep-space background, and a stop x step matrix"
    - "Gradients page shows the KaTeX-rendered extinction (Kasten-Young airmass, k=0.2) and Moffat (beta=3, radius 4a) formulas, live previews that use the real gradient-extinction / gradient-moffat utilities with a selector over all 66 stops, and sampled tables (position, raw alpha, snapped --mag step) computed in code and cross-checked against the CSS in globals.css (a mismatch fails the build)"
    - "Every page has a 'Tokens / CSS' tab and a disabled 'Flutter' tab labelled 'Coming soon'; no Flutter/Dart code exists anywhere in website/"
    - "website/src/app/globals.css is byte-for-byte identical to the original website/globals.css (sha256 3e3d60003ee84a7bface6a8ff088f03c592c141c875c80eb0b8cd79e2231ae1c); dark theme only"
    - "npm run lint and npm run build both exit 0 in website/; dev and production servers serve all four pages with 200 and no error output"
  artifacts:
    - path: "website/src/app/globals.css"
      provides: "Single source of colour tokens (moved, unchanged)"
      contains: "@theme static"
    - path: "website/src/app/styles.css"
      provides: "Single Tailwind compile entry importing globals.css then docs.css"
      contains: "@import \"./globals.css\""
    - path: "website/src/lib/tokens.ts"
      provides: "Multi-@theme-block parser, getPalettes (66 stops), getMagSteps (11), utility/theme source readers, gradient stop parser"
      exports: ["readThemeBlocks", "parseThemeTokens", "getPalettes", "getMagSteps", "readUtilityBlock", "parseGradientStops"]
    - path: "website/src/lib/gradients.ts"
      provides: "Kasten-Young airmass, extinction alpha, Moffat intensity, snapping, build-time CSS cross-check"
      contains: "0.50572"
    - path: "website/content/gradients.mdx"
      provides: "Gradient prose and formulas (source of truth for maths)"
      contains: "96.07995"
    - path: "website/content/opacity-ladder.mdx"
      provides: "Ladder prose and formulas"
      contains: "10^{"
    - path: "website/scripts/check-docs.mjs"
      provides: "Static, HTTP (dev + prod) and byte-identity verification"
  key_links:
    - from: "website/src/app/styles.css"
      to: "website/src/app/globals.css"
      via: "@import so one Tailwind compile sees @theme + docs.css var() usage"
      pattern: "@import \"./globals.css\""
    - from: "website/src/lib/tokens.ts"
      to: "website/src/app/globals.css"
      via: "readFileSync(process.cwd()/src/app/globals.css)"
      pattern: "globals\\.css"
    - from: "website/src/app/*/page.tsx"
      to: "website/content/*.mdx"
      via: "import * as doc from \"@content/<page>.mdx\""
      pattern: "@content/"
    - from: "website/next.config.ts"
      to: "remark-math + rehype-katex"
      via: "createMDX options (string plugin names)"
      pattern: "rehype-katex"
    - from: "website/src/components/docs/demos/gradient-playground.tsx"
      to: "gradient-extinction / gradient-moffat utilities in globals.css"
      via: "className literals + --grad-color inline style"
      pattern: "gradient-(extinction|moffat)"
---

<objective>
Create a dark-only Next.js (App Router, TypeScript, Tailwind 4) documentation app in `/Users/hp/Desktop/Work/Repositories/Astr/website/` that documents the Astr colour system and ONLY the colour system: Introduction, Colour stops, Opacity ladder, Gradients. The sepcare docs shell is reused (header, sidebar, outline, Cmd+K, skip link, DocPage/DocSection/DocNote/CodeBlock/CopyButton/ColorChip); all sepcare clinical/component code is dropped. Prose and maths live in `website/content/*.mdx` (remark-math + rehype-katex). Demos are React components embedded in the MDX. Palettes, ladder values and gradient stops are parsed from `globals.css` at build time, and the gradient sample tables are recomputed from the formulas and cross-checked against the CSS (build fails on mismatch).

Purpose: one browsable reference proving the fixed stops, the Pogson opacity ladder and the two natural-law gradients agree with the CSS that Flutter will later mirror.

Output: working `website/` app, `npm run build` + `npm run lint` green, all four pages verified over HTTP in dev and prod modes.

Constraints that apply to every task:
- Colour stops (`--color-*`) and `--mag-*` values in `globals.css` are ABSOLUTE. The file is moved with `git mv` and never edited, reformatted or re-ordered afterwards (no prettier/eslint --fix on it). Docs-specific CSS lives in separate files that are `@import`ed AFTER it from `styles.css` (this satisfies "add imports after" without touching a byte of globals.css; the file already starts with `@import "tailwindcss";`, so no no-dup fix is needed).
- Touch nothing outside `website/` and `.planning/quick/`. Do not touch `lib/`, `pubspec.yaml`, `build.sh`, `vercel.json` or any Flutter file.
- No Flutter/Dart code. The Flutter tab is a disabled placeholder.
- No Google Fonts or other network fetches at build time: system font stacks only.

Coverage audit (GOAL / REQ / RESEARCH / CONTEXT):
- GOAL (colour system docs app): Tasks 1-3.
- REQ-1 scaffold + globals move: Task 1. REQ-2 shell reuse + docs.css remap + Icon/Wordmark replacement: Task 1. REQ-3 colours-only navigation: Task 1 (nav) + Task 2 (pages). REQ-4 four pages: Task 2. REQ-5 maths from MDX with KaTeX: Task 1 (pipeline) + Task 2 (content). REQ-6 Tokens/CSS + Flutter tab: Task 1 (component) + Task 2 (use). REQ-7 build + lint + dev verify: Task 3 (and gated at end of Tasks 1 and 2).
- RESEARCH: none (skipped by orchestrator; planner ran an inline package audit and a Tailwind nested-import / variable-emission experiment, results recorded below). CONTEXT: no CONTEXT.md, no D-XX decisions, nothing deferred.
</objective>

<execution_context>
@/Users/hp/Desktop/Work/Repositories/Astr/.claude/gsd-core/workflows/execute-plan.md
@/Users/hp/Desktop/Work/Repositories/Astr/.claude/gsd-core/templates/summary.md
</execution_context>

<context>
@/Users/hp/Desktop/Work/Repositories/Astr/.planning/STATE.md
@/Users/hp/Desktop/Work/Repositories/Astr/CLAUDE.md
@/Users/hp/Desktop/Work/Repositories/Astr/website/globals.css

Sepcare template (read-only reference, never edit):
@/Users/hp/Desktop/Work/Repositories/sepcare/src/app/design-system/docs/layout.tsx
@/Users/hp/Desktop/Work/Repositories/sepcare/src/app/design-system/docs/colors/page.tsx
@/Users/hp/Desktop/Work/Repositories/sepcare/src/app/design-system/docs/_lib/tokens.ts
@/Users/hp/Desktop/Work/Repositories/sepcare/src/app/design-system/docs/_lib/categories.ts
@/Users/hp/Desktop/Work/Repositories/sepcare/src/components/docs/documentation.tsx
@/Users/hp/Desktop/Work/Repositories/sepcare/src/components/docs/code-block.tsx
@/Users/hp/Desktop/Work/Repositories/sepcare/src/components/docs/color-chip.tsx
@/Users/hp/Desktop/Work/Repositories/sepcare/src/components/docs/docs.css
@/Users/hp/Desktop/Work/Repositories/sepcare/package.json
@/Users/hp/Desktop/Work/Repositories/sepcare/tsconfig.json
@/Users/hp/Desktop/Work/Repositories/sepcare/eslint.config.mjs
@/Users/hp/Desktop/Work/Repositories/sepcare/next.config.ts
@/Users/hp/Desktop/Work/Repositories/sepcare/postcss.config.mjs

Facts established during planning (do not re-derive):

1. globals.css layout (146 lines): first `@theme { ... }` holds 66 `--color-*` stops (6 palettes x steps 50,100,200,300,400,500,600,700,800,900,950); a SECOND block `@theme static { ... }` holds `--mag-0` .. `--mag-10` (100%, 63.1%, 39.81%, 25.12%, 15.85%, 10%, 6.31%, 3.98%, 2.51%, 1.58%, 1%); then `@utility gradient-extinction` and `@utility gradient-moffat`. sepcare's `readThemeBlock` reads only the FIRST `@theme`, so the new parser must read every `@theme` block (default, `static`, `inline`).
2. Palette ids: space-grey, deep-space, aurora-pink, aurora-green, sodium-airglow, oxygen-airglow (display names Space Grey, Deep Space, Aurora Pink, Aurora Green, Sodium Airglow, Oxygen Airglow). Token pattern `--color-{id}-{step}`.
3. Tailwind 4 experiment (run in scratchpad against sepcare's tailwindcss 4.3.3): (a) a CSS entry that does `@import "./globals.css"; @import "./docs.css";` compiles in ONE pass, nested `@import "tailwindcss"` works, and `--color-*` variables referenced via var() in docs.css ARE emitted; (b) separately imported CSS files compile independently, so var(--color-*) in a separate docs.css would NOT be emitted (Tailwind only emits theme variables it sees used). Therefore `src/app/styles.css` is the only app CSS entry and `layout.tsx` must NOT import `globals.css` directly. (c) `@theme static` vars (--mag-*) are always emitted; (d) `gradient-extinction` / `gradient-moffat` are emitted when the literal class string appears in a scanned source file; lightningcss keeps `in srgb` and `color-mix(...)` and adds guarded fallbacks. Because inline-style `var(--color-x)` in TSX would not be seen by Tailwind, demos set `--grad-color` and swatch colours from HEX values parsed at build time, never from `var(--color-*)` in TSX.
4. Reference computations (planner-verified; the code must reproduce them). Snapping rule: n_raw = -5*log10(alpha); if n_raw >= 10.5 the stop is `transparent`; otherwise step = clamp(round(n_raw), 0, 10). Clamp alpha to at most 1 first (Kasten-Young gives X(0)=0.99971, alpha 1.0001).
   Extinction (k = 0.2): z=0 -> X 1.000, alpha 1.0000 (clamped), mag-0, 0%; z=60 -> X 1.994, alpha 0.8326, mag-0, 66.7%; z=70 -> X 2.903, 0.7043, mag-1, 77.8%; z=78 -> X 4.709, 0.5050, mag-1, 86.7%; z=84 -> X 8.841, 0.2359, mag-3, 93.3%; z=88 -> X 19.433, 0.0335, mag-7, 97.8%; z=90 -> X 37.920, 0.0011 (below the 0.794% half-step floor), transparent, 100%.
   Moffat (beta 3, position p% => r/a = 4p/100): 0% -> 1.0000, mag-0; 10% -> 0.6406, mag-1; 20% -> 0.2267, mag-3; 30% -> 0.0688, mag-6; 40% -> 0.0222, mag-8; 50% -> 0.0080, mag-10; 60% -> 0.0032, transparent; 100% -> 0.0002, transparent. These equal the CSS stops in globals.css exactly (the extinction CSS ends `transparent 100%`; Moffat ends `transparent 60%, transparent 100%`).

Package Legitimacy Audit (planner inline audit via npm registry; slopcheck not installed; RESEARCH.md skipped by orchestrator):

| Package | Version | Evidence | Verdict |
|---------|---------|----------|---------|
| next, react, react-dom, tailwindcss, @tailwindcss/postcss, eslint, eslint-config-next, typescript, @types/node, @types/react, @types/react-dom | mirror sepcare (next 16.3.5, react 19.2.8, tailwind ^4.3.3, eslint ^9, ts ^5) | already installed and in use in sepcare | [VERIFIED by reuse] |
| @next/mdx | 16.3.5 | vercel-release-bot, vercel/next.js, created 2019, ~2.3M weekly downloads | [VERIFIED] |
| @mdx-js/loader, @mdx-js/react | ^3.1.1 | mdx-js/mdx, 2018/2019, 2.7M / 26M weekly | [VERIFIED] |
| @types/mdx | ^2.0.14 | DefinitelyTyped, 30M weekly | [VERIFIED] |
| remark-math | ^6.0.0 | remarkjs, 2017, 10M weekly | [VERIFIED] |
| rehype-katex | ^7.0.1 | remarkjs/remark-math, 2017, 8.9M weekly | [VERIFIED] |
| katex | ^0.16.47 (range rehype-katex depends on; keep a single copy) | KaTeX org, 2014, 32M weekly | [VERIFIED] |

No [ASSUMED]/[SUS]/[SLOP] entries, so no blocking legitimacy checkpoint is required. Do not add any other package.
</context>

<tasks>

<task type="auto">
  <name>Task 1: Scaffold app, move globals.css unchanged, port the docs shell (dark, Astr-remapped) and wire the MDX + KaTeX pipeline with stub pages</name>
  <files>website/package.json, website/package-lock.json, website/next.config.ts, website/postcss.config.mjs, website/tsconfig.json, website/eslint.config.mjs, website/.gitignore, website/src/app/globals.css, website/src/app/styles.css, website/src/app/layout.tsx, website/src/app/icon.svg, website/src/app/page.tsx, website/src/app/colour-stops/page.tsx, website/src/app/opacity-ladder/page.tsx, website/src/app/gradients/page.tsx, website/src/mdx-components.tsx, website/src/components/docs/docs.css, website/src/components/docs/docs-shell.tsx, website/src/components/docs/brand.tsx, website/src/components/docs/documentation.tsx, website/src/components/docs/code-block.tsx, website/src/components/docs/code-tabs.tsx, website/src/components/docs/color-chip.tsx, website/src/lib/docs-nav.ts, website/src/lib/doc-meta.ts, website/content/introduction.mdx, website/content/colour-stops.mdx, website/content/opacity-ladder.mdx, website/content/gradients.mdx</files>
  <read_first>
    /Users/hp/Desktop/Work/Repositories/sepcare/src/app/design-system/docs/layout.tsx
    /Users/hp/Desktop/Work/Repositories/sepcare/src/components/docs/docs.css
    /Users/hp/Desktop/Work/Repositories/sepcare/src/components/docs/documentation.tsx
    /Users/hp/Desktop/Work/Repositories/sepcare/src/components/docs/code-block.tsx
    /Users/hp/Desktop/Work/Repositories/sepcare/src/components/docs/color-chip.tsx
    /Users/hp/Desktop/Work/Repositories/sepcare/package.json
    /Users/hp/Desktop/Work/Repositories/sepcare/tsconfig.json
    /Users/hp/Desktop/Work/Repositories/sepcare/eslint.config.mjs
  </read_first>
  <action>
**A. Move the tokens file, byte-identical (REQ-1).** Run `mkdir -p website/src/app` then `git mv website/globals.css website/src/app/globals.css`. Immediately run `shasum -a 256 website/src/app/globals.css`; it MUST equal 3e3d60003ee84a7bface6a8ff088f03c592c141c875c80eb0b8cd79e2231ae1c. Never write to this file again in any task. If the hash ever differs, restore with `git show HEAD:website/globals.css > website/src/app/globals.css` (HEAD still has the original) and re-check.

**B. Scaffold config (REQ-1), mirroring sepcare.** In `website/` create:
- `package.json`: name `astr-website`, private, version 0.1.0. Scripts: `dev` = `next dev`; `build` = `next build --webpack` (as sepcare); `build:turbo` = `next build --turbopack`; `start` = `next start`; `lint` = `eslint`; `check` = `node scripts/check-docs.mjs`. Dependencies: next 16.3.5, react 19.2.8, react-dom 19.2.8 (exact, as sepcare), @next/mdx 16.3.5 (exact, same as next), @mdx-js/loader ^3.1.1, @mdx-js/react ^3.1.1, remark-math ^6.0.0, rehype-katex ^7.0.1, katex ^0.16.47. DevDependencies: @tailwindcss/postcss ^4.3.3, tailwindcss ^4.3.3, typescript ^5, @types/node ^20, @types/react ^19, @types/react-dom ^19, @types/mdx ^2.0.14, eslint ^9, eslint-config-next 16.3.5. Then run `npm install` in `website/` and keep `package-lock.json`. After install run `npm ls katex` and confirm a single katex copy (if rehype-katex pulled a second one, align the katex range so only one copy exists, because the CSS and renderer versions must match).
- `postcss.config.mjs`: same as sepcare but name the object `config` before `export default config` (avoids the anonymous-default lint warning).
- `tsconfig.json`: copy sepcare's, and extend `paths` with `"@content/*": ["./content/*"]` next to `"@/*": ["./src/*"]`.
- `eslint.config.mjs`: copy sepcare's verbatim (nextVitals + nextTs + globalIgnores for .next, out, build, next-env.d.ts).
- `.gitignore`: node_modules/, /.next/, /out/, /build, *.tsbuildinfo, next-env.d.ts, .DS_Store, .env*, /coverage (the repo-root .gitignore does NOT cover website/node_modules).
- `next.config.ts`: `import createMDX from "@next/mdx"`; `const withMDX = createMDX({ options: { remarkPlugins: ["remark-math"], rehypePlugins: [["rehype-katex", { throwOnError: true }]] } })`; export `withMDX(nextConfig)` with an otherwise empty NextConfig. String plugin names are used because @next/mdx 16.3.5 resolves them in both the webpack loader (verified in its mdx-js-loader.js) and Turbopack. `throwOnError: true` makes a malformed formula fail the build. Do NOT set KaTeX `trust`. Contingency: if `next build --webpack` or `next dev` rejects the string form, or TypeScript rejects the option typing, switch to imported plugin functions and make BOTH `dev` and `build` scripts use `--webpack`, and note the change in the SUMMARY.

**C. CSS entry and docs.css (REQ-2).**
- `src/app/styles.css` contains exactly two statements: `@import "./globals.css";` then `@import "../components/docs/docs.css";`. This is the single Tailwind compile (see context fact 3). `layout.tsx` imports `katex/dist/katex.min.css` first and `./styles.css` second, and never imports globals.css directly.
- `src/components/docs/docs.css`: start with `cp /Users/hp/Desktop/Work/Repositories/sepcare/src/components/docs/docs.css website/src/components/docs/docs.css` and edit in place (do not retype 840 lines). Keep the `@layer components` wrapper and replace the file's top comment (it mentions clinical controls) with a one-line Astr colour-docs description. (1) Delete component/clinical-specific rule groups: `.docs-example-source*`, `.docs-prop-default`, `.docs-outline-link`, `.docs-token*`, `.docs-example-row`, `.docs-example-stack`, `.docs-variant*`, `.docs-link-list*`, `.docs-overview-*`, `.docs-font-*`, `.docs-type-*`, the whole second `@layer components` block (`.docs-page[data-wide]`, `.docs-example-article`, `-heading`, `-title-row`, `-options`, `-sample-label`, `-stage`, `-frame`), and every reference to those classes inside the media queries. Keep `.docs-example`, `.docs-example-controls`, `.docs-preview`, `.docs-example-caption` (reused by demos). (2) Replace every sepcare semantic token with an Astr stop. On `.docs-root` define `--docs-surface`: deep-space-950; `--docs-raised` (was --color-bg, hover/code/raised panels): deep-space-900; `--docs-line` (was border-subtle): space-grey-800; `--docs-line-strong` (was --color-border): space-grey-700; `--docs-text` (was --color-text): space-grey-100; `--docs-text-strong` (was text-strong): space-grey-50; `--docs-text-secondary`: space-grey-300; `--docs-muted` (was text-muted): space-grey-400; `--docs-subtle` (was text-subtle, line numbers): space-grey-600; `--docs-canvas` (was page-canvas): space-grey-950; `--docs-accent` (was --color-brand, links/hover/keywords): aurora-green-400; `--docs-string` (was safe-dark): sodium-airglow-300; `--docs-tag` (was critical-fill): aurora-pink-300; `--docs-on-accent` (was text-inverse): deep-space-950; each defined as `var(--color-<palette>-<step>)`. Then replace `var(--color-surface|bg|text|text-strong|text-secondary|text-muted|text-subtle|border|border-subtle|brand|page-canvas|text-inverse|safe-dark|critical-fill)` throughout with the matching `var(--docs-*)`. Also define `--docs-font` (system sans stack: ui-sans-serif, system-ui, -apple-system, "Segoe UI", Roboto, sans-serif) and `--docs-font-mono` (ui-monospace, SFMono-Regular, Menlo, Consolas, monospace) and replace `var(--font-heading)` / `var(--font-sans)` with `var(--docs-font)`; give `.docs-code pre` and inline `code` `var(--docs-font-mono)`. Remove `--shadow-floating`/`--radius-card` references (dialog shadow: `0 24px 64px color-mix(in srgb, var(--color-space-grey-950) var(--mag-2), transparent)`; dialog `::backdrop`: `color-mix(in srgb, var(--color-space-grey-950) var(--mag-1), transparent)`). Swatch outlines (`.docs-color-chip > span`) use `box-shadow: inset 0 0 0 1px color-mix(in srgb, var(--color-space-grey-50) var(--mag-6), transparent)` so dark stops stay visible. (3) Make the ramp 11 columns: `.docs-ramp-steps` -> `repeat(11, minmax(0, 1fr))`, and 4 columns in the max-width 600px query. (4) Add `@layer base { html { color-scheme: dark; background: var(--color-deep-space-950); } body { margin: 0; background: var(--color-deep-space-950); } }`. (5) Add new rules, all consuming `--docs-*`: article prose (`.docs-article h3`, `ul`/`ol` with disc/decimal markers because preflight removes them, `strong`, inline `:not(pre) > code` chip style, links in prose using `--docs-accent`), `.docs-tabs` (tablist, tab, `[aria-selected="true"]` underline in accent, `[disabled]` dimmed with a `.docs-tab-soon` pill, panel), `.docs-swatch-strip`, `.docs-ladder-swatch`, `.docs-matrix` (grid: first column row labels + 11 step columns, button cells), `.docs-gradient-stage` (backdrop deep-space-950 via inline style; min-height 18rem; `.docs-gradient-fill` fills it; `[data-kind="moffat"]` square, max-width 22rem, aspect-ratio 1), `.docs-ok` / `.docs-bad` for match marks, `.docs-select` styling. (6) After the closing of the layer, add UNLAYERED KaTeX overrides (KaTeX's own stylesheet is unlayered and would beat layered rules): `.katex { color: var(--docs-text-strong); }`, `.katex-display { margin: 20px 0; padding: 4px 0; overflow-x: auto; overflow-y: hidden; }`.

**D. Shell components (REQ-2, REQ-3), all under `src/components/docs/` plus `src/lib/`.**
- `src/lib/docs-nav.ts`: export `DOCS_LINKS` (readonly) = Introduction `/`, Colour stops `/colour-stops`, Opacity ladder `/opacity-ladder`, Gradients `/gradients`, and `DOCS_GROUP = "Colour system"`. Single source for sidebar, header nav, search and mobile dialog. No component categories anywhere.
- `brand.tsx`: `AstrMark` (inline SVG four-point star, `currentColor`) and `Wordmark` (renders the text "Astr"). These replace sepcare's Icon and Wordmark; no Icon component is ported.
- `docs-shell.tsx` ("use client"): port sepcare layout.tsx as `DocsShell({ children })`: skip link ("Skip to content" -> `#documentation-content`), header (mobile menu trigger, logo = mark + Wordmark linking to `/`, header nav built from DOCS_LINKS with `aria-current`, search trigger showing "Search the colour system..." and the `⌘ K` kbd), sidebar with one group "Colour system", `<main id="documentation-content" key={pathname} className="docs-content" tabIndex={-1}>`, Cmd/Ctrl+K toggling the search `<dialog>` (results filtered from DOCS_LINKS; empty state "No pages found for ... Try a page name."), and the mobile navigation `<dialog>`. Keep the sepcare behaviours, including closing dialogs on navigation and backdrop click. Inline SVGs for hamburger/search icons.
- `documentation.tsx` (server): export `DocMeta` type `{ title: string; description: string; sections: { id: string; title: string }[] }`; `DocPage({ meta, children })` (eyebrow "Colour system", h1, lead, article with `tabIndex={0}`, "On this page" outline of `meta.sections`, no "Explore examples" link, no `data-wide` mode); `DocSection({ id, title, description?, children })` unchanged; `DocNote`; `DemoFrame({ controls?, caption?, children })` rendering `.docs-example` > controls row > `.docs-preview` > caption.
- `code-block.tsx` ("use client" only where needed): `CopyButton` (inline SVG copy/check icons, same states as sepcare) and `CodeBlock({ code, filename?, lang?, embedded? })`. Replace sepcare's TSX keyword highlighter with a small CSS-aware one: whole-line comments for `/* ... */` and lines starting with `*` or `*/` or `//`; `@theme|@utility|@import|@layer` at-rules as keyword; `--custom-property` names as tag; strings and `#hex` as string. Header label = `filename ?? lang ?? "code"`.
- `code-tabs.tsx` ("use client"): `CodeTabs({ children })` with ARIA tablist: tab 1 "Tokens / CSS" (selected, panel renders `children`); tab 2 "Flutter" rendered as `<button role="tab" disabled aria-disabled="true">` containing the text Flutter and a `.docs-tab-soon` pill with the text "Coming soon". No Dart/Flutter code or panel content. Per REQ-6.
- `color-chip.tsx` ("use client"): sepcare ColorChip with extra `label` prop (e.g. `aurora-green-400`), `aria-label` "Copy {label} {hex}", click copies the hex, shows Copied / Copy failed.
- `doc-meta.ts`: `docMeta(mod: unknown): DocMeta` reads the named `meta` export from an imported MDX module namespace and throws a descriptive error if missing (avoids augmenting the `*.mdx` module typings from @types/mdx).

**E. MDX pipeline and routing (REQ-5).**
- `src/mdx-components.tsx` (required by @next/mdx for App Router when `src/` exists): export `useMDXComponents(components)` returning the incoming components merged with: `DocSection`, `DocNote`, `CodeTabs`, `p` -> `<p className="docs-description">`, `h3`, `a` (next/link for internal `/` links, plain `<a>` for hash/external), and `pre` -> `CodeBlock` extracting the code string and `language-*` class from the child `code` element. (Task 2 adds the demo components to this map.)
- `src/app/layout.tsx` (server): `<html lang="en" className="dark">`, body wraps children in `DocsShell`; metadata title `{ default: "Astr colour system", template: "%s · Astr colour system" }`; imports `katex/dist/katex.min.css` then `./styles.css`.
- `src/app/icon.svg`: a small four-point star on a deep-space-950 rounded square in aurora-green-400 (hand-copy the two hex values from globals.css) so the browser's favicon request does not 404 and pollute the console.
- Four routes, each a server `page.tsx`: `/` (introduction.mdx), `/colour-stops`, `/opacity-ladder`, `/gradients`. Pattern: `import * as doc from "@content/<name>.mdx"`; `const meta = docMeta(doc)`; `const Content = doc.default`; `export const metadata = { title: meta.title }`; render `<DocPage meta={meta}><Content /></DocPage>`.
- Four STUB MDX files in `website/content/` (Task 2 replaces their bodies): each exports `meta` (`title`, `description`, `sections` array with at least one `{ id, title }`) and contains one `<DocSection id=...>` with a sentence; `opacity-ladder.mdx` additionally contains the display equation `$$ \alpha(n) = 10^{-0.4\,n/2} $$` and one `<CodeTabs>` with a fenced css block, so the whole pipeline (MDX, KaTeX, CodeBlock, tabs) is proven before Task 2. In MDX, leave blank lines between JSX tags and markdown, and never put raw `{`, `}` or `<` in prose outside math/code.

**F. Gate.** Run `cd website && npm run lint && npm run build`; both must exit 0. Then `shasum -a 256 src/app/globals.css` must still equal the recorded hash. Fix anything that fails before finishing the task.
  </action>
  <verify>
    <automated>cd /Users/hp/Desktop/Work/Repositories/Astr/website && test "$(shasum -a 256 src/app/globals.css | cut -d' ' -f1)" = "3e3d60003ee84a7bface6a8ff088f03c592c141c875c80eb0b8cd79e2231ae1c" && test ! -e globals.css && npm run lint && npm run build && test "$(grep -o 'class="katex"' .next/server/app/opacity-ladder.html | wc -l | tr -d ' ')" -ge 1 && test "$(grep -l 'Coming soon' .next/server/app/*.html | wc -l | tr -d ' ')" = 4 && grep -rl -- '--color-deep-space-950' .next/static | head -1 | grep -q css</automated>
  </verify>
  <done>website/ builds and lints clean; globals.css lives at src/app/globals.css with an unchanged sha256; the four routes prerender with the docs shell, a KaTeX-rendered equation appears in the opacity-ladder stub, every page contains the "Tokens / CSS" tab plus a disabled Flutter tab marked "Coming soon", and the built CSS contains the remapped --color-* variables. No sepcare/clinical identifiers remain in website/src.</done>
</task>

<task type="auto">
  <name>Task 2: Token/ladder/gradient libraries with build-time CSS cross-check, demo components, and the four MDX content pages</name>
  <files>website/src/lib/tokens.ts, website/src/lib/ladder.ts, website/src/lib/gradients.ts, website/src/components/docs/demos/palette-grid.tsx, website/src/components/docs/demos/ladder-table.tsx, website/src/components/docs/demos/sample-table.tsx, website/src/components/docs/demos/css-source.tsx, website/src/components/docs/demos/stop-select.tsx, website/src/components/docs/demos/opacity-demo.tsx, website/src/components/docs/demos/stop-matrix.tsx, website/src/components/docs/demos/gradient-playground.tsx, website/src/mdx-components.tsx, website/content/introduction.mdx, website/content/colour-stops.mdx, website/content/opacity-ladder.mdx, website/content/gradients.mdx</files>
  <read_first>
    /Users/hp/Desktop/Work/Repositories/sepcare/src/app/design-system/docs/_lib/tokens.ts
    /Users/hp/Desktop/Work/Repositories/Astr/website/src/app/globals.css
    /Users/hp/Desktop/Work/Repositories/Astr/website/src/components/docs/documentation.tsx
    /Users/hp/Desktop/Work/Repositories/Astr/website/src/components/docs/code-tabs.tsx
    /Users/hp/Desktop/Work/Repositories/Astr/website/src/mdx-components.tsx
  </read_first>
  <action>
**A. `src/lib/tokens.ts` (server-only, REQ-4).** Port sepcare's helper approach but fix the single-block limitation. `GLOBALS_CSS_PATH = join(process.cwd(), "src/app/globals.css")` is a fixed constant (no caller-supplied paths). Export:
- `readGlobalsCss()`; internal `stripComments()` (remove `/* */` before scanning, so comment text can never be mistaken for a block).
- `readThemeBlocks()`: scan the comment-stripped CSS for every `@theme` (optionally followed by `static` or `inline`) and brace-match each body; return `{ kind: "default" | "static" | "inline"; body: string }[]`; throw if none. `readThemeBlock()` returns all bodies joined (so callers see every block, per REQ-4).
- `parseThemeTokens(block, prefix)`: same regex approach as sepcare (name, whitespace-normalised value, prefix filter).
- `PALETTES` (the six ids/names in context fact 2) and `STEPS` = [50,100,200,300,400,500,600,700,800,900,950]. `getPalettes()` returns `{ id, name, stops: { step, token, hex }[] }[]`; throws unless every one of the 66 stops exists and matches /^#[0-9a-f]{6}$/i. `getStopHex(id, step)` convenience.
- `getMagSteps()` returns 11 `{ n, token, value, percent }` (value like "63.1%", percent numeric); throws if any of `--mag-0..10` is missing.
- `readThemeSource(prefix)`: returns display text for the `@theme`/`@theme static` block lines whose names start with `prefix`, wrapped as `@theme {` / `@theme static {` ... `}` using the original line text from globals.css (used by CssSource).
- `readUtilityBlock(name)`: returns the verbatim `@utility <name> { ... }` text (comments excluded).
- `parseGradientStops(name)`: from that utility body return ordered `{ pos: number; step: number | null }[]`, using a regex over the whitespace-collapsed body that matches `color-mix(in srgb, var(--grad-color) var(--mag-N), transparent) P%` (step N) and bare `transparent P%` (step null). Expected: extinction 7 stops, moffat 8 stops.

**B. `src/lib/ladder.ts`.** `pogsonAlpha(n) = 10 ** (-0.4 * n / 2)`; `magnitudeOf(n) = n / 2`; `snapStep(alpha): number | null` implementing the rule in context fact 4 exactly (clamp alpha to <= 1; n_raw = -5*log10(alpha); n_raw >= 10.5 -> null; else clamp(round(n_raw), 0, 10)); `formatPercent`; `assertLadderMatchesCss(steps)` which throws if any parsed `--mag-N` percent differs from `pogsonAlpha(N)*100` by more than 0.05 percentage points. Call it from `getMagSteps()` consumers (LadderTable) so drift fails the build.

**C. `src/lib/gradients.ts`.** Constants `K_EXTINCTION = 0.2`, `MOFFAT_BETA = 3`, `MOFFAT_RADIUS_IN_A = 4`, `EXTINCTION_ZS = [0,60,70,78,84,88,90]`, `MOFFAT_POSITIONS = [0,10,20,30,40,50,60,100]` (percent). Functions: `airmass(zDeg)` = 1 / (cos z + 0.50572 * (96.07995 - z) ** -1.6364) with z in degrees converted to radians only for the cosine; `extinctionAlpha(zDeg)` = min(1, 10 ** (-0.4 * K * (airmass - 1))); `moffatIntensity(rOverA)` = (1 + rOverA**2) ** -BETA; `extinctionRows()` and `moffatRows()` returning rows with input, position (extinction: round(z/90*1000)/10; Moffat: the percent itself, with r/a = MOFFAT_RADIUS_IN_A * p / 100), raw alpha, `snapStep(raw)`, snapped alpha, and the CSS stop at the same index from `parseGradientStops(...)` plus `match` (positions within 0.05 and identical step or both null). `crossCheckedRows(kind)` throws a descriptive Error (naming kind, index, model vs CSS) when row counts differ or any row does not match, so `next build` fails if the CSS and the formulas drift. Expected results are the reference table in context fact 4.

**D. Server demo components (`src/components/docs/demos/`).**
- `palette-grid.tsx`: `PaletteGrid` renders, for each palette from `getPalettes()`, a `.docs-ramp` with an h3 name, a line showing the token pattern `--color-{id}-{step}`, and `.docs-ramp-steps` of 11 `ColorChip`s (step, hex, label `{id}-{step}`). `PaletteStrip`: compact non-interactive 6 x 11 swatch rows (`.docs-swatch-strip`) for the Introduction.
- `ladder-table.tsx`: `LadderTable` table with columns Step n, Magnitude (n/2, one decimal), Alpha computed (two decimals) , Alpha in CSS (token value), Token `--mag-N`, and a swatch cell showing aurora-green-400 at that alpha over deep-space-950 (inline `backgroundColor: color-mix(in srgb, <hex> var(--mag-N), transparent)`). Calls `assertLadderMatchesCss`.
- `sample-table.tsx`: `SampleTable({ kind })` from `crossCheckedRows(kind)`. Extinction columns: z (deg), airmass X, position (z/90), raw alpha (4 dp), snapped step (`--mag-N` or transparent), snapped alpha, CSS stop (`--mag-N @ P%`), match mark (`.docs-ok` check). Moffat columns: position p (percent), r/a (= 4p/100), I(r) raw, snapped step, snapped alpha, CSS stop, match. Caption states the snapping rule and that all rows are verified against globals.css at build time.
- `css-source.tsx`: `CssSource({ theme?, utility? })` renders `CodeBlock` (filename `globals.css`, lang css) with `readThemeSource(theme)` or `readUtilityBlock(utility)`. Only author-supplied literals are passed in from MDX.

**E. Client demo components (`"use client"`).** Data (palettes, steps, backdrop hex = deep-space-950 from tokens) is passed as props from small server wrapper exports so client bundles never read the file system: export server components `OpacityDemo`, `StopMatrix`, `GradientPlayground` from their files as thin wrappers (or place the client part in a `*-client.tsx` sibling and keep the registered MDX name server-side). Use hex values from props everywhere, not `var(--color-*)` (context fact 3).
- `stop-select.tsx`: controlled `<select className="docs-select">` with one `<optgroup>` per palette and 11 `<option>`s each (66 total), value `{id}-{step}`, label `{id}-{step}  {hex}`; export `findStop(palettes, value)`.
- `opacity-demo.tsx`: inside `DemoFrame`: StopSelect (default aurora-green-400); preview shows 11 tiles on the deep-space-950 backdrop, tile n background `color-mix(in srgb, <hex> var(--mag-n), transparent)`, labelled `--mag-n` and its percent; a readout of the Tailwind form `bg-{stop}/(--mag-N)` for the hovered/last-clicked tile with a CopyButton. Caption: same result as the Tailwind class form.
- `stop-matrix.tsx`: palette tabs (6 `aria-pressed` buttons, default aurora-green) and a `.docs-matrix` of 11 stops (rows) x 11 steps (columns) over the backdrop; each cell is a button with aria-label like "aurora-green-400 at --mag-3, 25.12%"; click copies `bg-{stop}/(--mag-N)` and updates an `aria-live` readout.
- `gradient-playground.tsx`: props `kind: "extinction" | "moffat"`; StopSelect over all 66 stops (default aurora-green-400); extinction also gets a direction select (to bottom, to top, to right, to left) mapped to `--grad-dir`. The stage is `.docs-gradient-stage` with the backdrop colour; the fill element carries the LITERAL class string `gradient-extinction` or `gradient-moffat` (two separate string literals in the source so Tailwind's scanner emits both utilities) and inline style `{ "--grad-color": hex, "--grad-dir": direction } as CSSProperties` (typed cast). Show the usage line (`gradient-extinction [--grad-color:var(--color-aurora-green-400)]`) with CopyButton, and a short note that top is the zenith for the default direction.

**F. Register components.** Extend `src/mdx-components.tsx` with `PaletteGrid`, `PaletteStrip`, `LadderTable`, `SampleTable`, `CssSource`, `OpacityDemo`, `StopMatrix`, `GradientPlayground` so MDX files need no imports.

**G. Content (REQ-4, REQ-5, REQ-6): replace the four stub MDX files.** Each exports `meta` with the section ids listed (the ids MUST also appear as `<DocSection id="...">` in the same file). Prose and ALL formulas live in the MDX as LaTeX (`$...$` inline, `$$ ... $$` display). Do not restate formulas in other pages. Each page has exactly one `<CodeTabs>` usage block (Tokens / CSS tab content only; no Dart). Keep blank lines around JSX/markdown boundaries; no raw braces or angle brackets in prose.
- `introduction.mdx` (title "Introduction"; sections what-it-is, layers, any-stop-any-opacity, source-of-truth): the colour stops are fixed, absolute hex values (never tinted or recomputed); the 6 palettes x 11 steps = 66 stops with `<PaletteStrip />`; three layers: fixed stops, then the opacity ladder and the two gradients as natural-law layers applied ON TOP of stops; any stop may be used at any ladder step and any gradient takes any stop via `--grad-color`; dark theme only; links to the other three pages; source of truth is `src/app/globals.css` (`@theme`, `@theme static`, `@utility`), parsed at build time; CodeTabs with a fenced css usage example (`bg-aurora-green-400/(--mag-3)` and the gradient utility with `--grad-color`).
- `colour-stops.mdx` (title "Colour stops"; sections palettes, naming, usage): `<PaletteGrid />` plus a DocNote "Select a swatch to copy its hex value."; naming `--color-{palette}-{step}`, steps 50 (lightest) to 950 (darkest), Tailwind utilities such as `bg-space-grey-100`; DocNote that stops are absolute; usage CodeTabs containing a fenced example and `<CssSource theme="--color-aurora-green-" />`.
- `opacity-ladder.mdx` (title "Opacity ladder"; sections formula, scale, demo, matrix, usage): display equations `$$ \alpha(n) = 10^{-0.4\,n/2} $$` (every step is half a magnitude), the Pogson relation `$$ m_2 - m_1 = -2.5\,\log_{10}\frac{F_2}{F_1} $$` with the per-magnitude ratio `$100^{1/5} \approx 2.512$`, `$\alpha(10) = 10^{-2} = 1\%$` so ten steps are five magnitudes and exactly 100x dimmer, and the inverse `$$ n = -5\,\log_{10}\alpha $$`; `<LadderTable />` under "scale"; `<OpacityDemo />` under "demo"; `<StopMatrix />` under "matrix"; usage CodeTabs with `bg-aurora-green-400/(--mag-3)`, the equivalent `color-mix(in srgb, var(--color-aurora-green-400) var(--mag-3), transparent)`, and `<CssSource theme="--mag-" />`.
- `gradients.mdx` (title "Gradients"; sections shared, extinction, moffat, usage): shared rules (colour from `--grad-color`, direction from `--grad-dir`, every alpha a `--mag-*` step, sRGB interpolation so Flutter renders identically, snapping rule `$$ n^{*} = \operatorname{clamp}\bigl(\operatorname{round}(-5\log_{10}\alpha),\,0,\,10\bigr) $$` and the floor: when `$-5\log_{10}\alpha \ge 10.5$` the stop is transparent). Extinction: `$$ \alpha(z) = 10^{-0.4\,k\,(X(z)-1)},\qquad k = 0.2 $$`, Kasten-Young `$$ X(z) = \frac{1}{\cos z + 0.50572\,\left(96.07995^{\circ} - z\right)^{-1.6364}} $$` (z in degrees), stops at z = 0, 60, 70, 78, 84, 88, 90 with position `$p = z / 90^{\circ}$`, then `<GradientPlayground kind="extinction" />` and `<SampleTable kind="extinction" />`. Moffat: `$$ I(r) = \left(1 + (r/a)^2\right)^{-\beta},\qquad \beta = 3 $$`, radius `$R = 4a$`, position `$p = r / (4a)$`, then `<GradientPlayground kind="moffat" />` and `<SampleTable kind="moffat" />`. Usage CodeTabs with `<CssSource utility="gradient-extinction" />`, `<CssSource utility="gradient-moffat" />` and a fenced usage snippet.

**H. Gate.** `cd website && npx tsc --noEmit && npm run lint && npm run build` must pass (the build executes the cross-checks; a thrown mismatch error means the code, not globals.css, is wrong, because globals.css must never change). Then confirm `shasum -a 256 src/app/globals.css` is still the recorded hash.
  </action>
  <verify>
    <automated>cd /Users/hp/Desktop/Work/Repositories/Astr/website && test "$(shasum -a 256 src/app/globals.css | cut -d' ' -f1)" = "3e3d60003ee84a7bface6a8ff088f03c592c141c875c80eb0b8cd79e2231ae1c" && npx tsc --noEmit && npm run lint && npm run build && test "$(grep -o 'class="docs-color-chip"' .next/server/app/colour-stops.html | wc -l | tr -d ' ')" = 66 && grep -q 'katex' .next/server/app/gradients.html && grep -q 'gradient-extinction' .next/server/app/gradients.html && test "$(grep -o '<option' .next/server/app/gradients.html | wc -l | tr -d ' ')" -ge 132</automated>
  </verify>
  <done>All four pages render real content. Colour stops shows 66 click-to-copy chips from a multi-@theme parse; the Opacity ladder page shows the formula, the n=0..10 table (computed vs CSS agree), a live single-stop demo and a stop x step matrix; the Gradients page renders both formulas, two live previews driven by the real gradient-extinction / gradient-moffat utilities with a 66-option stop selector, and sample tables that equal the reference values in context fact 4 and match the CSS (build throws otherwise). Formulas exist only in MDX. Flutter tab is a disabled placeholder; globals.css hash unchanged.</done>
</task>

<task type="auto">
  <name>Task 3: End-to-end verification script, byte-identity and scope checks, lint/build, dev and production HTTP checks</name>
  <files>website/scripts/check-docs.mjs</files>
  <read_first>
    /Users/hp/Desktop/Work/Repositories/Astr/website/package.json
    /Users/hp/Desktop/Work/Repositories/Astr/website/src/app/globals.css
    /Users/hp/Desktop/Work/Repositories/Astr/website/content/gradients.mdx
  </read_first>
  <action>
**A. Write `website/scripts/check-docs.mjs`** (plain Node ESM, no dependencies, Node 18+ `fetch`; runnable as `npm run check`). Three modes selected by CLI args:

1. Default (static) mode, exit non-zero on first failure with a clear message:
   - sha256 of `src/app/globals.css` equals 3e3d60003ee84a7bface6a8ff088f03c592c141c875c80eb0b8cd79e2231ae1c; `website/globals.css` no longer exists; if `git show HEAD:website/globals.css` succeeds, its bytes equal the current file (informational: skip when HEAD no longer has the old path).
   - globals.css contains 66 `--color-` stop declarations and 11 `--mag-` declarations, two `@utility` blocks, and the string `@theme static`.
   - For each of the four `content/*.mdx`: has `export const meta`; every `id: "..."` inside meta appears as `id="..."` on a `<DocSection`; exactly one `<CodeTabs>`.
   - Formula presence in markdown (normalise by deleting whitespace and `\,`): opacity-ladder.mdx contains `10^{-0.4n/2}`; gradients.mdx contains `0.50572`, `96.07995`, `1.6364`, `k=0.2`, `^{-\beta}`, `\beta=3`, `4a`. Code constants agree: `src/lib/gradients.ts` contains the same three Kasten-Young literals.
   - Scope hygiene: no `*.dart` files, no `package:flutter` string and no dart-tagged code fences anywhere under website/ (excluding node_modules and .next); no case-insensitive matches for `sepcare`, `clinical`, `infant`, `pulse` in `src/` or `content/`.
2. `--http prod` and `--http dev`: spawn `node node_modules/next/dist/bin/next start -p 3107` (prod; requires a prior `npm run build`) or `... dev -p 3108` (dev), poll `/` until 200 (timeout 90 s), fetch `/`, `/colour-stops`, `/opacity-ladder`, `/gradients`, and assert for each: status 200; body contains `Skip to content`, `Tokens / CSS`, `Coming soon`, `<dialog`, `On this page`; body contains none of `Application error`, `NEXT_NOT_FOUND`, `Unhandled Runtime Error`, `Minified React error`; sidebar contains the four link labels and no others from the old template. Page specifics: `/colour-stops` has exactly 66 `docs-color-chip` and contains `#a6ee8e`; `/opacity-ladder` contains `class="katex"` and `--mag-10`; `/gradients` contains `class="katex"`, `gradient-extinction`, `gradient-moffat`, at least 132 `<option`, and the TeX annotation text `0.50572`; `/` contains `class="docs-swatch-strip"` (or the PaletteStrip class actually used). Also fetch `/icon.svg` expecting 200 (favicon must not 404). Capture child stdout/stderr and fail if any line matches /error|⨯|failed to compile|module not found|hydration/i (ignore the benign Next telemetry/banner lines). Always kill the child (SIGTERM, then SIGKILL after 5 s) in a finally block and exit.
3. Best-effort console check inside `--http` modes: if Google Chrome exists at `/Applications/Google Chrome.app/Contents/MacOS/Google Chrome`, run it headless per page (`--headless=new --disable-gpu --enable-logging=stderr --v=0 --virtual-time-budget=5000 --dump-dom <url>`, 30 s timeout) and fail on stderr lines that contain `CONSOLE` together with `error` or `Hydration` (case-insensitive); silently skip if Chrome is absent.

**B. Run the full gate** from `website/`: `node scripts/check-docs.mjs && npm run lint && npm run build && node scripts/check-docs.mjs --http prod && node scripts/check-docs.mjs --http dev`. Fix every failure in the owning file (never in globals.css). Typical expected fixes: a formula needle spelled differently in the MDX; a class name not matching the script's assertion; a Tailwind utility not emitted because its class string was constructed dynamically.

**C. Built-CSS confirmation.** After the build, assert (grep) the emitted CSS under `.next/static` contains `.gradient-extinction`, `.gradient-moffat`, `--mag-10`, `--color-space-grey-100` and `--color-aurora-green-400`; if a utility is missing, make its class string a literal in `gradient-playground.tsx`.

**D. Scope check.** `cd /Users/hp/Desktop/Work/Repositories/Astr && git status --porcelain -- . ':!website' ':!.planning'` must print nothing (no files outside website/ and .planning/ changed; `lib/` untouched). Final `shasum -a 256 website/src/app/globals.css` equals the recorded hash. Record in the SUMMARY: the build mode used (`--webpack`), whether `build:turbo` was also attempted (optional, non-blocking), the plugin form used in next.config.ts, and any deviations.
  </action>
  <verify>
    <automated>cd /Users/hp/Desktop/Work/Repositories/Astr/website && node scripts/check-docs.mjs && npm run lint && npm run build && node scripts/check-docs.mjs --http prod && node scripts/check-docs.mjs --http dev && cd .. && test -z "$(git status --porcelain -- . ':!website' ':!.planning')" && test "$(shasum -a 256 website/src/app/globals.css | cut -d' ' -f1)" = "3e3d60003ee84a7bface6a8ff088f03c592c141c875c80eb0b8cd79e2231ae1c"</automated>
  </verify>
  <done>check-docs.mjs passes in static, prod-HTTP and dev-HTTP modes; lint and build exit 0; all four pages return 200 with the expected content and no server-log, HTML or (when Chrome is available) console errors; globals.css is byte-identical; nothing outside website/ and .planning/ changed; no Dart code or sepcare residue present.</done>
</task>

</tasks>

<threat_model>
## Trust Boundaries

| Boundary | Description |
|----------|-------------|
| repo files -> build | `globals.css` and `content/*.mdx` are read/executed at build time; both are in-repo, author-controlled |
| npm registry -> website/node_modules | third-party packages installed once, lockfile committed |
| browser -> static pages | public read-only docs, no user input beyond a client-side search filter and clipboard writes |

## STRIDE Threat Register

| Threat ID | Category | Component | Disposition | Mitigation Plan |
|-----------|----------|-----------|-------------|-----------------|
| T-syj-01 | Tampering | globals.css colour stops / --mag values | mitigate | `git mv` only; sha256 gate in Tasks 1, 2, 3 and `check-docs.mjs`; build-time cross-check (`crossCheckedRows`, `assertLadderMatchesCss`) throws if code and CSS disagree, so fixes must happen in code, never in the CSS |
| T-syj-02 | Elevation of privilege | MDX compiles to JS at build | accept | Only in-repo, author-written MDX; no remote or user-supplied MDX; do not add next-mdx-remote or any runtime MDX evaluation |
| T-syj-03 | Information disclosure | fs reads in tokens.ts / CssSource | mitigate | Single fixed path constant `src/app/globals.css`; CssSource/ColorChip props are author-supplied literals from MDX, no request-time or user-controlled paths; pages are statically prerendered |
| T-syj-04 | Tampering (XSS) | KaTeX / code rendering | mitigate | No `dangerouslySetInnerHTML`; KaTeX runs at build via rehype with `trust` left at its default (false); code is rendered as escaped text nodes |
| T-syj-05 | Denial of service | public static docs | accept | No dynamic server work, no secrets, no PII; low-value target |
| T-syj-SC | Tampering | npm installs | mitigate | Inline legitimacy audit in context (all [VERIFIED], none [ASSUMED]/[SUS]/[SLOP]); versions mirror sepcare or are official remark/rehype/MDX/KaTeX packages; `package-lock.json` committed; no packages beyond the audited list |
</threat_model>

<verification>
Final acceptance (Task 3 gate), all from `/Users/hp/Desktop/Work/Repositories/Astr/website`:
1. `node scripts/check-docs.mjs` (static) passes: byte-identity, counts, MDX meta/section consistency, formula needles, no Dart, no sepcare residue.
2. `npm run lint` and `npm run build` exit 0.
3. `node scripts/check-docs.mjs --http prod` and `--http dev`: four routes 200, expected content, no error output.
4. `git status --porcelain -- . ':!website' ':!.planning'` is empty; `shasum -a 256 website/src/app/globals.css` = 3e3d60003ee84a7bface6a8ff088f03c592c141c875c80eb0b8cd79e2231ae1c.
</verification>

<success_criteria>
- Dark-only Next.js 16 / Tailwind 4 / TypeScript docs app in website/ with Introduction, Colour stops, Opacity ladder, Gradients and no component docs.
- 66 stops parsed at build time from all @theme blocks; ladder and gradient sample tables computed from the formulas and verified against the CSS (matching the reference values in context fact 4).
- Formulas authored in MDX and rendered by remark-math + rehype-katex with dark-themed KaTeX.
- Live demos: single-stop ladder demo, stop x step matrix, extinction and Moffat playgrounds with a 66-stop selector using the real gradient utilities.
- Each page has a "Tokens / CSS" tab and a disabled "Flutter - Coming soon" tab; zero Dart/Flutter code.
- globals.css byte-for-byte unchanged (moved to src/app/globals.css); nothing outside website/ and .planning/ modified; lint and build green; dev and prod servers verified.
</success_criteria>

<output>
Create `.planning/quick/261007-syj-next-js-colour-system-docs-app-in-websit/261007-syj-SUMMARY.md` when done
</output>
