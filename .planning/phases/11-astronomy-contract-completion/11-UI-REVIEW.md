# Phase 11 — UI Review

**Audited:** 2026-12-04
**Baseline:** 11-UI-SPEC.md (approved 2026-12-02) plus owner standing rules (`--:--` + one info pill, replay-icon Retry, Loading variant for running Retry)
**Screenshots:** not captured (Flutter app, no app dev server; website port 3000 deliberately left untouched). Code-only audit.
**Interaction captures:** off (workflow.ui_interaction_capture is false)

---

## Pillar Scores

| Pillar | Score | Key Finding |
|--------|-------|-------------|
| 1. Copywriting | 2/4 | Same states use three different wordings across surfaces; several spec strings ("Verified observer height required", "Date not supported", "Night unavailable") are replaced by vaguer shorthand |
| 2. Visuals | 3/4 | Conditions/celestial/atmospherics follow `--:--` + pill; visibility graph and Forecast use a different, heavier Retry pattern |
| 3. Color | 3/4 | All colors via `AstrGraphColors`/`Mag` tokens; Red Mode legibility unverified (no captures) |
| 4. Typography | 3/4 | Shared `AstrText` roles only; graph failure detail is loose `Text` outside the Status component |
| 5. Spacing | 3/4 | Only `AstrSpace` tokens; no raw numbers; Forecast inserts an extra aggregate status block above rows |
| 6. Experience Design | 2/4 | Required "In progress" busy announcement does not exist; Forecast Retry is not local; visibility Retry discards the limitation |

**Overall: 16/24**

---

## Top 3 Priority Fixes

1. **Retry busy semantics missing (BLOCKER for E3 contract)** — `AstrBusyAction` (`lib/core/design/astr_widgets.dart:1412`) has no busy/disabled state and the string "In progress" appears nowhere in `lib/`. Screen-reader users get no announcement and duplicate presses are only silently ignored by caller guards. — Add a `busy` prop to the website component first (status.mdx), mirror it, render the documented Loading variant and `Semantics(liveRegion, label: 'In progress')`, disable `onPressed` while busy.
2. **Forecast recovery is a global banner, not local** — `forecast_screen.dart:146-162` collects every retryable limit across all nights into one `AstrStatus` at the top of the list, one Retry re-fires weather, zone and moon together, and `kind` flips to error if any moon limit exists. Violates "keep each explanatory status by the affected content" (E4 error). — Move the limitation to the affected night row as `--:--` + info pill, with the small replay icon beside it, scoped to that input.
3. **Copy inconsistency for the same state** — height-required reads "Verified observer height required" (visibility graph), "Needs verified height" (object list `object_list_item.dart:63`, Atmospherics note `atmospherics_sheet.dart:288`), and "... needs a verified observer height" (Conditions note `conditions_card.dart:219`); unsupported date reads "Date not supported" / "Not supported" / "not supported for this date"; night failure reads "Not available" (`atmospherics_sheet.dart:280`) instead of spec "Night unavailable". — Pick one short form per state (owner pill rule) and document it on the Status/Conditions pages; replace "Not available" with "Night unavailable".

---

## Detailed Findings

### Pillar 1: Copywriting (2/4)
- WARNING `atmospherics_sheet.dart:280` visual pill "Not available" does not name the operation; spec requires "Night unavailable". Only the spoken label is specific.
- WARNING `atmospherics_sheet.dart:286` "Not supported" without object — spec "Date not supported".
- WARNING height-required triple wording (see Fix 3). Spec row: "Verified observer height required".
- WARNING `object_list_item.dart:65,57` "Rise and set unavailable" OK, but `:80` emits "Rise unavailable" per slot (spec: event label + "Unavailable") — fine; however `:55` "No sky position" differs from the spec's "Visibility not calculated" family.
- WARNING `visibility_graph_widget.dart:173` "Cloud forecast loading" is bare text, not the shared loading wording/spinner.
- OK: "No rise today / on this date", "Stays above/below the horizon", "No night on this date" + detail, "No visibility data for this night", "Calculating visibility" match the contract.

### Pillar 2: Visuals (3/4)
- PASS Conditions card, celestial sheet, Atmospherics keep `--:--` cells with one info pill and replay-icon Retry (`celestial_detail_sheet.dart:127`, `atmospherics_sheet.dart:219`) — matches owner rule.
- WARNING `visibility_graph_widget.dart:153-162` uses a labelled f89 button plus a loose sentence under the frame, a third Retry visual; owner rule prefers the small replay icon beside the note.
- WARNING Forecast `forecast_screen.dart:146` big status block above the list contradicts "never a big status block" for a missing value.

### Pillar 3: Color (3/4)
- PASS no `Color(0x..)`, `Colors.*` or raw opacities in audited screens; graph layers use `AstrGraphColors` with `Mag.m2..m6` alphas.
- WARNING Forecast aggregate status escalates to `AstrStatusKind.error` (error role) whenever any moon limit is retryable (`forecast_screen.dart:150`), painting weather/zone notes in the error color.
- Unverified: Red Mode legibility of info pills and markers (no captures).

### Pillar 4: Typography (3/4)
- PASS no `TextStyle(`/`fontSize` in screens; detail uses `AstrText.labelSm` (s-2 Satoshi 500) per spec.
- WARNING `visibility_graph_widget.dart:154` failure detail rendered as free `Text` outside `AstrStatus.detail`, so it skips the Status measure (f377) and wrap rules.

### Pillar 5: Spacing (3/4)
- PASS only `AstrSpace` tokens (f8, f13) in audited files; graph frame grows with text scale (`visibility_graph_widget.dart:118-121`) as E2 overflow requires.
- WARNING Forecast inserts status + f8 gap ahead of night rows, shifting row order/spacing (E4 zero-one-many).

### Pillar 6: Experience Design (2/4)
- BLOCKER no "In progress" busy announcement / disabled state on `AstrBusyAction` (Fix 1). `AstrStatus.actionBusy` exists but per-pill Retry paths do not use it.
- WARNING visibility Retry (`visibility_graph_widget.dart:123`) replaces the whole region with Loading — matches the owner "Loading variant" rule but drops the limitation text the spec says to keep; reconcile in status.mdx.
- WARNING Forecast Retry not local and batches unrelated inputs (Fix 2).
- PASS distinct states for loading / empty / polar-day / unsupported / height / failure in the visibility graph; Retry only for recoverable (`canRetryCalculation`); superseded keys guarded by `ObserverInputKey`.
- Registry audit: no shadcn, no third-party registries — skipped. Flutter design mirror `website/content/flutter` == `lib/core/design` (diff clean).

---

## Files Audited
- lib/features/dashboard/presentation/widgets/conditions_card.dart, conditions_graph.dart, atmospherics_sheet.dart, celestial_detail_sheet.dart, moon_mini_card.dart
- lib/features/catalog/presentation/screens/object_detail_screen.dart
- lib/features/catalog/presentation/widgets/object_list_item.dart, visibility_graph_widget.dart, visibility_graph_painter.dart
- lib/features/forecast/presentation/forecast_screen.dart
- lib/core/design/astr_widgets.dart, astr_feedback.dart, astr_roles.dart
