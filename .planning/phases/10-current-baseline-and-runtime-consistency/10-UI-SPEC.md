---
phase: "10"
slug: "current-baseline-and-runtime-consistency"
status: approved
shadcn_initialized: false
preset: not-applicable-existing-astr-system
created: "2026-10-31"
reviewed_at: "2026-10-31T17:02:32.357967+00:00"
---

# Phase 10 — UI Design Contract

Visual and interaction contract for the current-baseline/runtime phase and the owner's explicit startup/loading/feedback additions. This is a contract, not implemented or visually accepted work. Its foundation is the designer's existing Astr system, not a new visual direction.

## Authority and Scope

The owner's latest instruction is binding: absolutely use the design system and respect all documented spacing, layout, typography and colour rules; nothing is independent. Read `website/AGENTS.md` in full. It and the foundation pages below override generic UI-template defaults, including multiples-of-four spacing, a two-weight ceiling and a 60/30/10 numerical colour quota. Do not modify the immutable colour/opacity foundations to satisfy this contract. If a genuine foundation conflict remains, stop and ask the owner rather than inventing a value or bypassing a check.

Required scope inputs: `.planning/phases/10-current-baseline-and-runtime-consistency/10-CONTEXT.md` (D-01–D-23), `.planning/REQUIREMENTS.md` (DOC-01–03, RUN-01–02), `.planning/ROADMAP.md` (Phase 10 and cross-phase delivery gates), `docs/next-steps.md` §11, `docs/runtime-contracts.md` and `docs/session-handoff.md`. Historical handoff status does not override completed migration evidence or current owner decisions.

Foundation references: `website/content/spacing.mdx`, `website/content/layout.mdx`, `website/content/typography.mdx`, `website/content/colour-stops.mdx`, `website/content/opacity-ladder.mdx`, `website/content/gradients.mdx`; exact values from `website/src/app/globals.css`, `website/src/app/scale.css`, `website/src/components/app/app-ui.css`, `website/src/components/app/tokens.ts` and their canonical `website/content/flutter/astr_*.dart` mirrors. A component's existing documented role takes precedence over a generic style suggestion.

Preserve the completed UI migration, active JPL backend and pre-existing working-tree edits. Do not redesign screens, add new sensor features, implement the PWA, replace the astronomy model or expand catalogue scope. Complete shared nightly Forecast logic remains Phase 19 and physical-device release qualification remains Phase 20. No RESEARCH.md exists yet; the established Flutter/Riverpod and React documentation stack is already fixed.

## Design System

| Property | Binding contract |
|----------|------------------|
| Tool | Existing first-party Astr design system; no shadcn initialization or replacement framework |
| Preset | Not applicable; use the designer's documented tokens and components |
| Component library | `App*` React components and `Astr*` Flutter components; extend shared components before introducing one |
| Icons | Existing supplied app glyphs/assets and `website/src/components/app/app-icons.tsx`; a star loading glyph may be added to the shared inventory, never drawn independently in a screen |
| Fonts | Satoshi headings, wordmark and component labels; Inter prose/body; no additional or substitute typeface |
| Theme | Dark only; Red Mode preserves all meaning through words, shapes and interaction semantics |
| Brand | Actual Astr app icon, unmodified; do not redraw, recolour or replace it |
| Pipeline | Component page and roles/working React → canonical Flutter in `website/content/flutter/` → byte-identical `lib/core/design/` mirror → screen adoption |

## Component Inventory

Enumerated by `python3 -c 'import pathlib,re; p=pathlib.Path("website/content/flutter"); names=sorted({n for f in p.glob("astr_*.dart") for n in re.findall(r"^class (Astr\w+)\b",f.read_text(),re.M)}); print(len(names)); print("\n".join(names))'` — 46 public Astr classes — first-party local source at Git HEAD `89bc56f` plus the existing working tree — 2026-10-31.

This is a source enumeration, not an installed-package export count: Astr has no independently versioned component package. `astr-website@0.1.0` is the local site's package metadata, not a claimed resolved registry version. The count includes model/helper classes and is not a count of 46 rendered widgets. This table is a non-exhaustive set of relevant existing components, never a closed allowlist. Inspect documented exports before adding anything; unlisted components remain eligible.

| Component / React counterpart | Canonical Flutter source | Required use/change |
|------------------------------|--------------------------|---------------------|
| AstrScreen / AppScreen | `website/content/flutter/astr_screen.dart` | Existing page ground, safe-area/layout frame; startup composition uses this instead of a custom scaffold |
| AstrGlassButton / AppButton; AstrHitTarget / AppHitTarget | `website/content/flutter/astr_glass.dart`, `website/content/flutter/astr_list.dart` | All dialog/recovery/Retry actions and compact hit-area treatment; preserve all interaction states |
| AstrDialog / AppDialog | `website/content/flutter/astr_feedback.dart` | Refine shared larger popup; add GPS-guidance usage and explicit action/dismissal semantics |
| AstrToast / AppToast | `website/content/flutter/astr_feedback.dart` | Refine/reconcile existing factual toast; no routine refresh or recovery-success notifications |
| AstrStatus / AppStatus | `website/content/flutter/astr_feedback.dart` | Local unavailable/error/fallback messages, actionable only where relevant |
| AstrSpinner / AppSpinner | `website/content/flutter/astr_widgets.dart` | Ordinary blue ring; add documented simple star variant for startup rather than a screen-specific loader |
| AstrCloudBar / AppCloudBar; AstrReadoutGrid / AppReadoutGrid | `website/content/flutter/astr_widgets.dart`, `website/content/flutter/astr_list.dart` | Shared changed-input loading placeholders; never carry old numeric values into the new selection |
| AstrSkyHero / AppSkyHero and existing data cards | `website/content/flutter/astr_widgets.dart` | Withhold dependent verdicts, reveal independent results progressively; quiet valid same-selection refresh |
| AstrTopBar / AppTopBar and existing date/location controls | `website/content/flutter/astr_nav.dart` | Immediate shared selection label, truthful previous-context fallback identity |

**Documented extensions, not parallel components:** add spinner shape `ring`/`star` with ring as ordinary default; add a shared skeleton/value-placeholder primitive or shared data-state variant; add shared startup composition/preview to the screen documentation (or a registered startup component page if not representable there). Keep all new roles in `app-ui.css` and matching canonical Flutter components. Exact API decomposition belongs to planning; no screen may own its own visual tokens, loader drawing, feedback card or text styles.

## Spacing Scale

Use the existing Fibonacci scale, not multiples of four. Numbers below describe the existing token values in logical pixels at the standard base; code references tokens rather than literals. Do not change the base or scale elements by viewport.

| CSS token family / Dart token | Existing values | Use |
|------------------------------|-----------------|-----|
| `--spacing-f*` / `AstrSpace.f*` | 1, 2, 3, 5, 8, 13, 21, 34, 55, 89, 144 | Only allowed spacing/size steps |
| `--radius-f*` / `AstrRadius.f*` | 3, 5, 8, 13, 21, 34 | Only allowed corner radii; full-round uses the existing pill shape |
| `--container-f*` / `AstrLayout.w*` | 233, 377, 610, 987 | Existing container limits, not arbitrary pane widths |
| `--phi-inverse`, `--phi-inverse-squared` / `AstrLayout.major`, `.minor` | 0.618, 0.382 | Existing proportional arrangement/sheet splits; never invent a percentage size |

Binding relationship rules from the spacing page: related inner spacing is one step below surrounding spacing; card padding is f21, card separation f21/f34, major sections f55. To make two gaps visibly different, skip a step (e.g. f8 versus f21). Never subdivide a token; restructure instead. Separation also needs alignment, a boundary or a label.

| Phase surface | Exact token prescription |
|---------------|--------------------------|
| GPS dialog | Max measure `--container-f377` / `AstrLayout.w377`; safe outer inset f21; radius f21; padding f21; title/body/action-group gap f13; action gap f8; default button height f55 |
| Dialog small-width/large-text treatment | Keep f21 safe inset; let content scroll within available safe height; stack actions when both labels cannot fit at the current text scale. Do not shrink text, buttons or the gap. Ignore precedes Understood in both layouts |
| Toast | Existing f377 max measure, f13 vertical/f21 horizontal padding, f8 inner gap, full pill radius, f1 edge and f13 blur; above nav with existing `AstrNavBar.height + AstrSpace.f34 + safe inset` clearance |
| Local status | Reuse shared f21 padding, f8 gap, f377 max measure. Compact inline variant may use the containing component's documented spacing; document the variant before adoption |
| Ring spinner | Existing f13 square and f2 stroke; colour changes to accent, not dimensions |
| Startup cluster | Actual logo at `AstrSize.markLarge` / f89; logo-to-wordmark f13; brand-group-to-loader/status f34; star at `AstrSize.icon` / f21; star-to-status f8; safe outer inset f21; reading measure capped by existing 76-character rule |
| Skeleton/value placeholder | Preserve the containing value region's intended layout; short value block f55 wide by f13 high, radius f5, within its existing cell; longer prose placeholder f144 wide by f13 high, constrained to available space. No fake numeric text or proportional filled cloud value |

Liquid layout changes arrangement at existing breakpoints f377/f610/f987/f1597. Fixed elements remain fixed token sizes; text follows platform scaling. The startup brand cluster is centred within the safe available area and may scroll vertically on constrained height/large text instead of clipping. Existing multi-pane layouts retain golden/Fibonacci proportions and one reading column; do not add an independent grid.

## Typography

Use `AstrText`/`AstrType` and their CSS roles. A step carries size, leading and tracking together. Component-label Satoshi overrides follow `website/AGENTS.md` and `astr_roles.dart`; ordinary body remains Inter. Do not infer “all text below step 2 must be Inter” for existing Satoshi component labels. Existing legitimate weights are Satoshi 500/700 and Inter 400/600; a generic two-weight ceiling is inapplicable.

| Role | Exact source token / font and weight | Size; leading; tracking |
|------|--------------------------------------|-------------------------|
| Startup wordmark | `AstrText.display(4)`; Satoshi 700; CSS heading face and step s4 tuple | 42; 1.236; −0.0182em |
| GPS dialog heading | Shared dialog heading role using `AstrText.display(2)`; Satoshi 700; s2 tuple | 26; 1.382; −0.0069em |
| Explanatory body / startup status | `AstrText.body`; Inter 400; s0 tuple | 16; 1.618; 0em |
| Existing component values/status title | `AstrText.heading`; Satoshi 500; s0 tuple | 16; 1.618; 0em |
| Button/component label | `AstrText.labelMd`; Satoshi 500; sNeg1 tuple | 13; 1.786; 0.0024em |
| Supplementary existing captions | `AstrText.labelSm`; Satoshi 500; sNeg2 tuple | 10; 2; 0.0043em |

These are the phase's relevant roles, not a new limit on the system's nine steps (10, 13, 16, 20, 26, 33, 42, 53, 68). Important recovery instructions use body, not micro/caption text. Headings introducing prose are at least two steps above it. The existing dialog currently uses s1 over body s0; refine the shared dialog heading and source-backed examples to s2 as part of this phase rather than copying that hierarchy mismatch or overriding it in the GPS screen. Existing component-value labels need not become large prose headings.

No independently set line-height/tracking, font fallback substitution or viewport type. Support 200% text scaling, long place names, localized wrapping and reading measure 76 characters. Status labels wrap naturally; never animate character-by-character or truncate the sole recovery instruction. Do not commit fetched Satoshi files.

## Color

All colours are existing stops at existing Pogson opacity steps. `globals.css` and its recorded hash are immutable. Use semantic/component roles where they exist; no raw hex/rgb/Colors.*, invented colour, alpha or gradient. Dark surfaces dominate structurally; do not force an arbitrary 60/30/10 screen-area calculation onto Astr.

| Role | Exact CSS / Dart source | Reserved use |
|------|-------------------------|--------------|
| Ground | `--color-deep-space-950` / `AstrColors.deepSpace[950]` | Existing screen/startup ground |
| Ink/glass fill | `--c-ink`, `--fill` / `AstrRoles.ink`, `.fill` | Existing plain-glass dialog/toast/status surfaces; sheen, f1 edge, inset highlight only |
| Primary text | `--c-text` / `AstrRoles.text` (Space Grey 50) | Wordmark, headings, essential instructions, normal values |
| Secondary text | `--c-muted` / `AstrRoles.muted` (Space Grey 300) | Supplementary factual explanation; check composited contrast |
| Accent | `--c-accent` / `AstrRoles.accent` (Deep Space 200) | Ring/star loading marks, selected/focus state and existing default deep-space action tone |
| Errors | `--c-error` / `AstrRoles.error` (Oxygen Airglow 400) | Actual errors with text/mark, never ordinary stale/offline maintenance |
| Skeleton | `--c-text` at `--mag-5` or `--mag-4` / `AstrRoles.text` with `Mag.m5` or `.m4` | Pending value blocks only; no numeric/data meaning |

**Ordinary blue spinner:** use Deep Space 200 via accent. This is a deliberate owner-authorized change from the existing text-colour-only spinner, not permission for a raw blue or a tone named “blue.” Update `website/content/components/spinner.mdx`, React, CSS, canonical Flutter and app mirror together. Keep small status text in the text/muted roles; never recolour small text to accent. A text label/semantics makes loading understandable under Red Mode.

**Startup gradient:** use the already documented `gradient-extinction` / `AstrGradients.extinction` utility, with the existing Deep Space 300 base over Deep Space 950, top-to-bottom. Preserve its built-in profile/stops and same-colour transparent tail. No new gradient utility, arbitrary stops, image sky scene, card glow or extra decorative halo. The gradient is a background, not a scientific prediction or loading bar. Actual brand icon pixels remain unchanged.

**Opacity:** use only `--mag-0` through `--mag-10` / `Mag.m0` through `.m10` and the defined transparent endpoint. Skeleton pulse alternates m5/m4 at low emphasis; respect this ladder in frame values rather than authoring a hand-picked alpha. Startup fade uses existing ladder steps down/up to the transparent endpoint. Static reduced-motion states use fixed tokens. No opacity reduction may make essential text unreadable.

Cards, dialogs, panels and graphs are plain glass, without outer glow. Existing button/tile/toggle pressed glow remains. No aurora/airglow decoration in docs chrome. No hue-only success/error/loading semantics.

## Surface and Interaction Contract

### S1 — Startup and real work

- Shared screen/startup composition: deep-space ground plus the permitted gradient, centred actual logo, Astr wordmark, star spinner and separate real-work status. Do not rotate/recolour the brand logo; only the separate star rotates.
- Use the actual app-icon asset: Flutter launcher config points to `assets/favicon/Icon.png`; website brand uses `website/public/astr-icon.png`. Verify these represent the intended current mark before adoption, preserving the source art. Other legacy logo assets exist; do not choose by filename or invent artwork.
- Remove startup/loading Lotties from the active routes and remove any fixed three-loop startup gate. Audit the configured native startup image/splash too so a legacy Lottie/second competing startup is not left in the user-visible sequence; preserve platform launch constraints without claiming live status before Flutter is running.
- Logo/name fade together for 300 ms, using the existing feedback-motion duration convention, without delaying readiness. Rotate the separate star continuously on a 1-second linear cycle, matching existing spinner timing. Stop/freeze all rotation/fades under reduced motion and show the final static brand immediately. No spring, bounce, background drift or fake percent progress.
- Show a message only while its real initialization/acquisition work runs. If concurrent work exists, choose one truthful active stage, not a timed carousel. Exit as soon as the app is usable; optional services can complete afterward. Do not wait for the fade to finish, impose a minimum splash time or use an immediately set initialized flag as readiness evidence.
- Critical initialization failure replaces the busy status with actionable shared status feedback on the same background; it does not leave an endless spinner. Optional service failure opens usable app sections and is disclosed locally. Missing location reaches bounded manual/last-known fallback; no silent default place.

### S2 — GPS-off dialog and fallback

- Reuse/refine the shared plain-glass dialog. Title/body come from the copy table. Two actions only: glass **Ignore** then filled deep-space **Understood**. No destructive tone, third settings action or invented settings deep-link requirement.
- Explicit Ignore persists across restarts until explicit current-location retry. Automatic resume/acquisition must not clear it. Understood arms a ten-minute foreground reminder while location services remain off. Recheck service state on due time/return; one overdue reminder maximum, no queued stack, no background notification. Enabling services removes the pending condition.
- Cancellation/backdrop/Escape/back is not explicit Ignore. Preserve a distinct dismissed outcome or equivalent caller action wiring; never interpret the existing dialog helper's false-for-any-dismissal as durable opt-out. Dismissal may close the prompt without changing durable preferences; schedule the next eligible reminder no sooner than ten minutes to avoid immediate reappearance. This is a technical safety default, not a third visible action.
- One modal at a time. Restore focus to the triggering control; if automatic startup/resume had none, return focus to the location recovery region. If another prompt or picker is open when reminder is due, defer this single reminder until that interaction ends and recheck applicability; do not interrupt it or reset the observer.
- Permission denial and acquisition timeout use their accurate local recovery copy, not the GPS-off wording. Permission prompts suspend the ten-second acquisition timeout. Show manual search immediately and a last-known choice only if one exists, with its real age when available. Manual/fallback selection invalidates late fixes.

### S3 — Shared place/date and changed-input loading

- Change the shared place/date label immediately across Home, Forecast and object details. In the same visible transition, remove affected old values/graphs/verdicts and show shared loading placeholders; no old cloud percentage, zone-derived guidance or old observer result under the new label.
- Keep independent content (e.g. object identity) visible. Placeholder footprint preserves the expected cell; do not blank the whole screen. For cloud cover, show empty neutral track plus loading mark/placeholder, not a zero-percent value or a fading old percentage.
- Reveal independently valid results as ready. Dependent verdicts remain loading/unavailable until required valid inputs exist. Generation checks prevent rapid A → B → C replies or date changes from repainting obsolete output.
- Skeleton pulse is a quiet 1-second cycle using the existing loader timing convention and ladder opacity values; no shimmer/sweeping gradient. Reduced motion uses fixed m5 placeholders plus a stable accessible loading label. Do not announce every animation tick or clear/reinsert all surrounding content on every response.

### S4 — Routine refresh and data limitations

- Valid existing same-selection values remain visible while refresh runs silently. No routine stale badge, Updating label, refresh toast, spinning location caption or general “some data unavailable” banner.
- Internal provenance and all envelope distinctions survive. When validity no longer supports the displayed guidance, remove that dependent verdict and explain the limitation beside it. Quiet refresh is never permission to present an invalid number confidently.
- Keep available facts normal, locally explain missing guidance, and preserve the selected place/date through unsupported weather coverage. Do not invent a pristine zone, clear sky, moonless night or confirmed catalogue miss. Confirmed polar/no-night outcomes remain distinct from failures under the existing science contract.
- Recover automatically when appropriate with deduplication/backoff; Retry is an additional explicit action for recoverable failures, not a new request on every tap/render. While retry is in flight, the shared button is disabled with accessible busy state; it does not flicker the whole screen or promise a successful result. Unsupported coverage has no futile Retry.
- If previous-location content is retained during failed current-fix recovery, keep its actual place/date and last-known age materially visible; never apply the newly selected/current-location label to it. This disclosure is the explicit exception to hiding routine refresh metadata.

### S5 — Toast refinement

- Use the existing shared toast and page; no parallel notification card. Keep the documented factual copy, one-at-a-time replacement, above-nav/safe-inset placement, manual dismissal and expiry (info three seconds; error five seconds; existing explicit override remains).
- Toasts do not carry mandatory instructions that disappear before action, GPS recovery decisions, repeated background refresh status or automatic-success noise. Use the dialog/local status for decisions and recoverable unavailable guidance.
- Preserve accessible named error mark, polite announcement and text wrapping. Web inline preview and Flutter overlay placement differences remain explicitly documented and functional. Toast replacement/expiry cannot leave stale overlay handles.

## Copywriting Contract

| Element / condition | Exact copy / action rule |
|---------------------|--------------------------|
| GPS-off title | Location services are off |
| GPS-off body | Turn on location services in your device settings to use your current location. You can also choose a place manually. |
| GPS dialog actions | Ignore / Understood; explicit user-selected labels, not generic OK/Cancel replacements |
| Manual fallback CTA | Choose location |
| Last-known choice | Use last-known location; accompanying actual place and recorded age when available |
| No current fix / first launch | Choose a location to see your sky. |
| Permission denied | Location access is off for Astr. Choose a place manually, or allow access in your device settings. |
| Acquisition timeout | Couldn’t find your location. Choose a place manually or try again. |
| Explicit current-location retry CTA | Use current location |
| Real startup acquisition | Finding your location — only while acquisition runs |
| Real startup data loading | Loading sky data — only while actual required data initializes |
| Other real startup work | Preparing Astr — only while another real initialization step runs; never an artificial waiting stage |
| Startup critical failure | Astr couldn’t start. Try again. — action Retry, only when retry can recover the actual initialization failure |
| Changed-input loading | Loading; accessible contextual label such as Loading cloud cover; no old value or fake zero |
| Weather expired/unavailable for time | Weather unavailable for this time — Retry only for recoverable failure |
| Unsupported weather coverage | Weather unavailable for this place/time — no futile retry; preserve selected context |
| Missing dependent guidance | Observing guidance is unavailable without weather data. — only beside that guidance, not globally |
| Recoverable local retrieval error | Couldn’t load this information. Try again. — action Retry; replace with domain-specific factual wording where the existing component already names it |
| Known missing zone input | Light-pollution information is unavailable for this place. — withhold dependent guidance; never substitute Zone 1 |
| Confirmed no astronomical night | Preserve the existing documented polar/no-night wording appropriate to the actual outcome; do not label a calculation failure as no night |
| Routine refresh / recovered result | No copy, badge, popup or toast |
| Destructive confirmation | None introduced by this phase; existing delete confirmations retain their named action and documented semantics |

Short factual language; British spelling where applicable. Do not show technical words such as corrupt, generation or stale as routine interface labels. Do not claim connection to NASA or any provider without an actual operation. Last-known/previous-context disclosures remain truthful and plainly visible where needed.

## Accessibility and Shared Interaction States

All pressables retain default, hover, pressed, focus-visible and disabled. Existing pressed scale is 0.97 with glow; reduced motion removes lift/squeeze while retaining non-motion feedback. Focus uses the documented f2 tone outline; disabled uses magnitude-two opacity. Every compact control has at least f55 hit target. The system's standard button heights remain f55/f34, not generic platform measurements.

Use modal title/description association, contained keyboard focus, focus restoration and screen-reader order matching visual action order. Local status uses polite announcements and busy semantics scoped to the affected region, not a continuously chattering global live region. Loading marks are noninteractive. Hide decorative duplicate logo text from accessibility when the adjacent Astr wordmark already supplies the name. Use labels/marks so Red Mode loses no meaning. Test 200% text, narrow portrait, landscape/short height, keyboard and screen reader; restructure/scroll instead of shrinking fixed sizes or clipping actions.

## Documentation and Verification Contract

Each change has source-backed React and Flutter code tabs, live playground states and the four-column role/CSS token/Dart token/app-usage table. Update spinner/dialog/toast/status and affected cloud/readout/sky-state pages in the same step as their implementations. Startup and skeleton extensions must have documented live examples, all loading/failure/reduced-motion states and registration through `playground.tsx`, `src/mdx-components.tsx`, `src/lib/docs-nav.ts`, page route, component overview and check-docs page/label lists when a new page is needed.

Explicit reconciliation targets: spinner currently says no colour variants and draws text colour; dialog currently uses s1 title over s0 prose and collapses all dismissals to false; status/data pages currently recommend stale ages even for routine refresh. Amend those contracts/shared implementations consistently with the owner's final choices. Do not add screen-only exceptions, mutate the colour hash or loosen checks to conceal drift.

Sync manifest source copies using `node scripts/sync-source.mjs`; never hand-edit excerpts. Canonical Flutter sources and `lib/core/design/` must remain byte-identical. Keep pre-existing edits, and app/website commits separate. Never stage .planning or root CLAUDE.md. `commit_docs` is false.

Implementation verification (not run by this contract authoring task): changed Flutter files analyzed with widget/provider/repository tests; observer race/control-clock and five-minute lifecycle boundaries; permission-prompt pause; ten-minute reminder, background overdue coalescing, persistent Ignore/retry, actual service recovery; stale-label absence during valid refresh and old-value absence across selection changes; progressive independent results, failed/unsupported weather, polar/no-night; startup readiness versus optional failure, reduced motion and no Lottie route; semantic/focus/large-text behavior. Website order: `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod`. Use separate build output/workspace if an owner dev server is active. Review screenshots at desktop and narrow widths plus changed Flutter surfaces, in normal and Red Mode and reduced motion. A build is not visual acceptance; unrun checks stay open. Phase 20 hardware qualification remains open.

During verify-work, implement in-scope design improvements directly with docs/code/checks in the same session, as the owner directed; no separate design fix-planning or re-verification cycle.

## Registry Safety

| Registry | Blocks used | Safety gate |
|----------|-------------|-------------|
| None | Existing first-party Astr components only | Not applicable; no third-party registry or block adopted |

## Checker Sign-Off

- [x] Dimension 1 Copywriting: PASS
- [x] Dimension 2 Visuals: PASS
- [x] Dimension 3 Color: PASS
- [x] Dimension 4 Typography: PASS
- [x] Dimension 5 Spacing: PASS
- [x] Dimension 6 Registry Safety: PASS
- [x] Dimension 7 Inventory Provenance: PASS

**Approval:** Independent gsd-ui-checker returned APPROVED, all seven dimensions PASS, with no recommendations or blockers. The post-verification state probe below is complete. This approves the design contract only; implementation and visual/device acceptance remain unrun.

## UI Considerations

The owner confirmed the proposed surface coverage and explicit state rules by instructing “continue.” The compiled `.agents/gsd-core/bin/lib/ui-consideration-probe.cjs` engine was rerun with authored unions of detected and confirmed added kinds. These are contract requirements, not claims of implementation passing. Empty/error copy remains in Copywriting Contract.

| Surface | Confirmed element kinds |
|---------|-------------------------|
| S1 | media, static-content, interactive-control |
| S2 | list-collection, interactive-control, static-content |
| S3 | form, list-collection, static-content, nav, interactive-control |
| S4 | list-collection, interactive-control, static-content |
| S5 | list-collection, nav, static-content, interactive-control |

**Coverage:** 38 applicable, 38 resolved with explicit requirements, zero unresolved, zero unclassified, zero backstop-only rows.

| ID | State | Explicit requirement |
|----|-------|----------------------|
| S1 | empty | Missing location reaches bounded manual/last-known fallback; absence of optional data never invents a default place or sky verdict. Bundled logo and font availability are verified before acceptance. |
| S1 | loading | During real initialization show the S1 brand composition, separate star spinner and a truthful active-stage message from Copywriting Contract; no fixed loops or artificial waiting. |
| S1 | error | A blocking initialization failure replaces the busy state with actionable status; optional failures open usable app sections and are explained locally. Use the relevant Copywriting Contract row. |
| S1 | populated | When the app is usable, transition immediately into its actual resolved or fallback context; never delay for animation completion. |
| S1 | overflow | Keep startup within safe insets; allow vertical scrolling on constrained height instead of clipping the brand, status or recovery controls. |
| S1 | long-text | Startup messages wrap within the existing reading measure at 200% text scaling; do not truncate the only failure instruction or shrink type. |
| S2 | empty | Without a last-known fix, offer manual search and omit the absent last-known choice. Do not manufacture a location or age. |
| S2 | loading | Current-location acquisition observes the ten-second budget excluding permission prompts; manual search stays available and pending work cannot overwrite an explicit choice. |
| S2 | error | GPS disabled, permission denial and timeout select their distinct Copywriting Contract rows and recovery paths; never display GPS-off advice for an unrelated data failure. |
| S2 | populated | The single GPS-off dialog uses the documented title/body and exactly Ignore then Understood; a valid last-known option shows its actual place and recorded age when available. |
| S2 | partial | An available last-known fix with unknown age is still labelled last-known; show age only when known. Retained content always keeps its actual place/date. |
| S2 | overflow | Use f21 safe inset and f377 maximum measure; scroll dialog content within safe height and stack actions when labels do not fit. Do not reduce type or hit targets. |
| S2 | zero-one-many | No applicable condition means no dialog; one condition shows one dialog; repeated overdue triggers coalesce to one reminder, deferred behind an existing prompt or picker. |
| S2 | long-text | Wrap location names, instructions and action labels at the selected text scale; recovery instructions remain complete and focus order follows the visual action order. |
| S3 | empty | When a new selection has no usable results yet, show placeholders only for dependent regions and retain independent identity/content; never substitute zero or the previous selection. |
| S3 | loading | Update place/date labels and replace affected old values in the same visible transition; show shared skeleton/pulse or spinner with a static reduced-motion equivalent. |
| S3 | error | A failed request ends the affected pending state with local unavailable guidance using the relevant Copywriting Contract row; preserve independently valid results. |
| S3 | populated | Render each independently valid result when ready for the current generation; dependent verdicts wait for all required valid inputs. |
| S3 | partial | Keep ready facts visible beside affected loading/unavailable regions; never convert partial inputs into a complete observing verdict. |
| S3 | overflow | Keep each placeholder inside its intended cell; preserve existing documented list/graph scrolling and responsive arrangement without horizontal overflow or arbitrary widths. |
| S3 | zero-one-many | At zero ready results show affected placeholders; one result appears independently; multiple completed regions preserve existing component spacing and reading order without a whole-screen reset. |
| S3 | long-text | New place/date labels and status text wrap or reflow using existing typography/layout rules; never mislabel or truncate the sole context identifier. |
| S4 | empty | Unsupported or missing inputs retain selected place/date and supported astronomy; withhold only dependent guidance and reference the matching Copywriting Contract row. |
| S4 | loading | Routine refresh keeps usable same-selection values quietly; no stale badge or Updating notice. An explicit in-flight Retry exposes local busy semantics and disables duplicate submission. |
| S4 | error | When validity cannot support guidance, remove that verdict and show the local factual explanation; offer Retry only for recoverable failures and retain provider backoff. |
| S4 | populated | Normal values remain readable without maintenance labels; recovered results appear quietly with no success popup or toast. |
| S4 | partial | Show available facts normally, explaining limitations beside affected guidance only; preserve envelope/provenance distinctions internally and never manufacture pristine conditions or confirmed absence. |
| S4 | overflow | Unavailable text and controls use the containing shared component measure, wrap/reflow and existing scroll behavior; do not overlay or clip useful values. |
| S4 | zero-one-many | With zero limitations show no notice; one limitation stays by its guidance; multiple limitations remain local rather than becoming an overall partial-data banner. |
| S4 | long-text | Long domain-specific explanations and retained previous-context place/date remain legible at large text; use the established reading measure without shrinking or hiding the sole explanation. |
| S5 | empty | No actual toast message means no toast or empty notification shell; routine refresh and automatic recovery success produce no toast. |
| S5 | loading | A toast never represents long-running loading or mandatory recovery instructions; those use scoped placeholders, local status or the GPS dialog. |
| S5 | error | Actual error toasts use the existing named error mark plus factual text and documented expiry; required decisions remain in persistent appropriate surfaces. |
| S5 | populated | One factual shared toast occupies its documented safe above-navigation position, announces politely and supports manual dismissal and documented info/error expiry. |
| S5 | partial | A toast communicates only the actual known event; partial domain data is handled locally under S4 rather than collapsed into a confident summary toast. |
| S5 | overflow | Toast text wraps within the f377 maximum and safe insets, preserving the documented padding and clear navigation; web inline preview versus Flutter overlay remains documented. |
| S5 | zero-one-many | Zero messages show nothing; one shows one toast; subsequent messages replace the active toast rather than stacking, leaving no stale overlay handle. |
| S5 | long-text | Wrap factual toast text and its accessible name; use persistent local status/dialog if the instruction requires time or action, instead of shrinking text or hiding required instructions. |
