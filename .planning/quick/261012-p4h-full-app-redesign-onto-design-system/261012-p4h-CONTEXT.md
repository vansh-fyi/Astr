# Quick Task 261012-p4h: Full app redesign onto the Astr design system - Context

**Gathered:** 2026-10-12
**Status:** Ready for planning

<domain>
## Task Boundary

Redesign every screen of the Flutter app onto the Astr design system defined in `website/`
(golden-ratio / Fibonacci proportion, the 66 colour stops + Pogson opacity ladder, type steps,
glass material, documented components). Only the homepage partially follows it today; Forecast,
Catalog (+ object detail), Profile (+ locations, add location, ToS), Splash, sheets, graphs and
shared widgets still use the old design. Delete the old design system entirely: this branch must
contain no instance of it. No hard-coded values; all spacing on the Fibonacci scale.

Owner's words (verbatim, abridged): "/website is the holy grail and absolute truth for proportions,
colors, spacing ... read all those and understand everything ... before jumping into components.
... First you look at the website, you see what components are already in, you use those
components; if something is missing you make a component, add it to the components, and just list
which new components you made using the existing foundational rules, and add them to the app.
After the app is devoid of old junk, has no hard coded values and follows the design system
faithfully, then we will add the components back to the documentation. ... there should not be
any uneven spacing; all spacing follows a Fibonacci type of sequence ... do a complete redesign of
this app and delete everything that was old."
</domain>

<decisions>
## Implementation Decisions

### Ordering (owner override of website/AGENTS.md step order)
- App first, docs later. New components are built in the Flutter design system now; their MDX
  pages / playgrounds / React versions are a LATER, separate pass. Out of scope for this task.
- Every other website/AGENTS.md rule still applies to the Flutter code (prime rules 1-8, tokens
  only, all states, reuse first, sizes, naming `Astr*`, tones named by colour).

### Where new components live
- Write each new widget in `website/content/flutter/astr_*.dart` AND mirror it byte for byte to
  `lib/core/design/` so the mirror stays exact. No MDX pages yet.
- Keep a running list of every new component (name, file, purpose, variants/states, tokens used)
  in `261012-p4h-NEW-COMPONENTS.md` for the docs pass.

### Old design removal
- Delete `lib/core/design/app_colors.dart`, `app_spacing.dart`, `app_typography.dart`, old
  `lib/app/theme/app_theme.dart` styling (keep only a minimal ThemeData built from Astr tokens if
  MaterialApp needs one), `lib/core/widgets/glass_panel.dart` / `glass_toast.dart` /
  `cosmic_loader.dart` if replaced, dashboard legacy widgets made obsolete, `graph_theme.dart`, etc.
- Zero `Colors.*` (except `Colors.transparent` only if no token alternative — prefer none),
  zero `Color(0x`, zero numeric fontSize/EdgeInsets/SizedBox/BorderRadius in lib/ outside the
  token files.
- Red Mode overlay must be preserved (core constraint) — restyle with tokens, keep behaviour.

### Git
- WIP was checkpointed as 5e2f6f1 before this task. Execute sequentially on the main tree
  (no worktrees). Atomic commit per task. Off-scale design values snapped to the nearest step
  must be named in the commit message (AGENTS.md rule).

### Claude's Discretion
- Plan decomposition, component granularity, which legacy widgets to merge vs delete.
</decisions>

<canonical_refs>
## Canonical References
- website/AGENTS.md (strict rules — read in full)
- website/src/app/globals.css, website/src/app/scale.css, website/src/components/app/app-ui.css
- website/content/*.mdx (introduction, spacing, layout, typography, opacity-ladder, colour-stops,
  gradients, components, graphs, sky-states, offline) and website/content/components/*.mdx
- website/content/flutter/astr_*.dart (Flutter source of truth; lib/core/design mirrors it)
- docs/next-steps.md, docs/runtime-contracts.md, docs/session-handoff.md (owner's plan; do not
  invest in components marked "Replace")
- website/scripts/check-docs.mjs (`npm run check` in website/ is a stop sign)
</canonical_refs>
