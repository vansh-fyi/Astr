# Phase 15 — UI review

**Audit date** December 19, 2026  
**Baseline** Six UI pillars, [website design rules](../../../website/AGENTS.md) and the [Status contract](../../../website/content/components/status.mdx). This data-first phase has no UI-SPEC.  
**Screenshots** Inspected existing final-revision captures from the production preview at 1440 and 390 pixels wide, plus 390 pixels wide with the playground's typography tokens doubled. [Contact sheet](../../ui-reviews/phase-15/astr-15-07-review-contact-sheet.png)  
**Interaction captures** The optional GSD capture hook is off. The execution browser walkthrough exercised ten cases at three sizes. This audit independently used the live production preview and headless Chrome to probe keyboard focus and selected-button semantics. [Browser walkthrough](../../ui-reviews/phase-15/astr-15-07-browser.log)

## Pillar scores

| Pillar | Score | Finding |
| --- | --- | --- |
| Copywriting | 3/4 | The rendered states distinguish missing coverage, confirmed absence and eviction. The chooser labels “Saved detail” and “Evicted detail” leave the nature of the retention policy to the card and table. |
| Visuals | 3/4 | The shared glass card separates identity, magnitude, type and provenance. The compact icon-only Retry is less apparent than the full text Retry. |
| Colour | 4/4 | Shared palette roles carry selection and focus. Status titles, recovery text and pressed semantics survive the loss of hue as a signal. |
| Typography | 3/4 | Doubling the type tokens preserves the status and provenance, but the horizontal chooser shows fewer complete labels, and supporting help uses the smallest text role at default size. |
| Spacing | 3/4 | The card and note use token spacing and wrap within the measured width. The fixed narrow-screen Support control overlaps text in the surrounding article. |
| Experience design | 2/4 | Retry reaches Loading and returns, but a keyboard activation loses focus for the remainder of the interaction. |

**Overall 18/24.** The audit found warnings and no task-completion blocker.

## Priority fixes

1. **Warning — Restore keyboard focus after Retry.** At 390 pixels, pressing Space on the focused inline Retry moved focus to `BODY` when the action unmounted. Focus remained on `BODY` after the Retry returned. Restore focus to the returning control when Retry initiated the transition and the user has not moved elsewhere, or move focus temporarily to a meaningful stable target. Keep the shared Loading behavior and mirror the focus contract in the callable Flutter example where applicable.
2. **Warning — Keep all outcomes discoverable at narrow widths.** The 200% captures show one complete choice beside a clipped neighbour in scrolled states. The scrollbar helps, but a touch user who sees the initial choices receives little indication that the row contains ten. Prefer the existing wrapping choice-group mode or the shared scroll affordance with a visible cue. Check the whole group again at 390 pixels and 200% text.
3. **Warning — Article table text can sit under the fixed Support control.** This is a site-shell issue visible in the narrow final captures. It does not overlap the recovery controls in the inspected screenshots. Handle the obstruction in the shared shell and check the table with mobile scrolling.

## Findings and evidence

### Copywriting

React and Flutter match the visible offline, prior release, interruption, verification failure, incompatible-client, low-space, coverage, absence and retention outcomes. Both explain that an evicted object can still be found in search. “Saved detail” can read as an explicit bookmark until the state says it is saved on the device. The table distinguishes retained temporary detail from saved references. [React case and status copy](../../../website/src/components/app/catalogue-status-example.tsx#L42) · [Flutter case copy](../../../website/content/flutter/catalogue_status_example.dart#L37) · [Recovery table](../../../website/content/catalogue-paths.mdx#L325)

### Visuals

Object name and facts lead, with release provenance below the values. The icon-only Retry is named for assistive technology and sits beside its note on wide screens. On narrow and enlarged views it drops below the note. The missing-detail state uses the shared centered Status and named Retry. The retained card's compact icon and the missing-detail text button are existing variants with different discoverability. [React card and action](../../../website/src/components/app/catalogue-status-example.tsx#L109) · [Shared feedback actions](../../../website/src/components/app/app-feedback.tsx#L11) · [Narrow state capture](../../ui-reviews/phase-15/astr-15-07-recovery-narrow.png)

### Colour

The example introduces no literal colour or local palette. The existing choice uses Deep Space and a filled selected shape. On the live DOM the selected choice exposed `aria-pressed=true` and the nine unselected choices exposed `false`. Words distinguish absence, missing coverage and eviction. The Flutter example consumes shared roles. That supports the Red Mode rule against hue-only state. No native Red Mode run or measured post-composite contrast test was performed. [Choice group](../../../website/src/components/app/app-foundations.tsx#L99) · [React state composition](../../../website/src/components/app/catalogue-status-example.tsx#L108) · [Flutter state composition](../../../website/content/flutter/catalogue_status_example.dart#L101)

### Typography

Both implementations rely on heading, identifier/label and readout roles. The browser record measured the provenance note from 10 to 20 pixels while the desktop and narrow widths were unchanged by test setup. The enlarged card and missing-detail body wrap legibly. The run doubled the playground tokens and did not scale the surrounding docs shell or run native Flutter font scaling. [Browser walkthrough](../../ui-reviews/phase-15/astr-15-07-browser.log) · [Enlarged eviction capture](../../ui-reviews/phase-15/astr-15-07-recovery-text-200-evicted.png)

### Spacing

React composes the shared stage, conditions card, grid and wrapping note row. Flutter uses `AstrLayout.w377`, the shared readout grid and `AstrSpace.f13`. The recorded default card's scroll width matched its client width at both tested widths and under the text treatment. The scrolling chooser's clipping is intentional and distinct from card overflow. The narrow-screen Support overlay visibly obscures part of the table at the capture positions. [Card and gap rules](../../../website/src/components/app/app-ui.css#L64) · [Flutter wrapping note row](../../../website/content/flutter/catalogue_status_example.dart#L145) · [Narrow article capture](../../ui-reviews/phase-15/astr-15-07-recovery-narrow-evicted.png)

### Experience design

The status and confirmation branches expose text and only eligible Retry actions. In the browser at 390 pixels I focused the inline Retry, dispatched Space, observed its removal during both readouts' Loading state, and observed its return with the same fixture. `document.activeElement` changed from the Retry button to `BODY` and did not return. This warns against relying on unmounting and remounting alone for focus. React connects inline Retry to the note via `aria-describedby`. Flutter separately exposes the spoken note and Retry in its widget checks, which cover the displayed state and tap but do not exercise a screen reader or focus restoration during busy. Browser verification used Chrome. Other engines, physical assistive technology and native Red Mode remain untested. [React action lifecycle](../../../website/src/components/app/catalogue-status-example.tsx#L100) · [Flutter widget cases](../../../test/features/catalog/presentation/catalogue_status_example_test.dart#L308)

## Files audited

The files linked above define the examples, their shared controls and their evidence. I also consulted the phase context, the seven plans and summaries, and recorded checks. No app or website implementation changed during this audit.
