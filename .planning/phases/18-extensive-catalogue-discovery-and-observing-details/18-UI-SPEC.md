---
phase: "18"
slug: "extensive-catalogue-discovery-and-observing-details"
status: approved
reviewed_at: "2026-12-25"
shadcn_initialized: false
preset: none
created: "2026-12-25"
---

# Phase 18 — UI Design Contract

> **READ THIS FIRST (added 2026-12-27, after the owner's hands-on UAT).** The owner reworked the Objects screen and the object-detail page by hand on the simulator. The section **"Post-UAT amendments (owner-directed)"** at the end of this file **supersedes every earlier section that it contradicts** (the scope line, per-source status pills, "Search online" rows, the Recents-and-Popular empty state, the Mag pill, the two Brightness pills, the satellite pages). Where this file and the amendments disagree, the amendments win. Do not "restore" anything described below that the amendments removed.


This contract covers CAT-03, CAT-04 and CAT-08: catalogue search in Objects, the Sky Map hand-over row, and the progressive object detail page with naked-eye guidance. It binds to `18-CONTEXT.md` D-01 to D-17, `docs/catalogue-spec.md` s5 and s9, `website/AGENTS.md`, and the Phase 17 contract (the `--:--` plus one (i) pill rule, Retry as the small replay icon, ISS section left unchanged).

Source of each decision: **CONTEXT** = locked by the owner in 18-CONTEXT.md; **STANDING** = owner's standing rule or an existing component page; **DEFAULT** = chosen here from the design system (Claude's discretion, labelled so the planner can challenge it); **PROPOSAL** = a number or wording that is not measured.

---

## Design System

| Property | Value |
|----------|-------|
| Tool | none (Flutter; shadcn and Tailwind do not apply) |
| Preset | not applicable. The Astr first-party design system, defined on the website and mirrored into `lib/core/design/` |
| Component library | `Astr*` Flutter components (`astr_list`, `astr_feedback`, `astr_glass`, `astr_screen`, `astr_widgets`, `astr_graph`, `astr_roles`), documented as `App*` on `website/content/components/*.mdx` |
| Icon library | Tabler (`tabler_icons_plus`), as in the existing Objects and Sky Map screens |
| Font | Satoshi for labels, values and headings (500 for labels and values, 700 from type step 2 up); Inter 400 for body prose, through `AstrText` |

Pipeline (website/AGENTS.md, no exceptions): component page and roles on the website, then the Flutter component in `website/content/flutter/astr_*.dart` mirrored byte for byte into `lib/core/design/`, then the screen. A screen never draws its own group, state, label style or colour. The new pieces below are therefore specified as documented components first. Red Mode overlay must keep working: no meaning rests on hue; every state has words, a mark or a position.

---

## Component Inventory

Enumerated by `rg --files website/content/components -g '*.mdx' | wc -l` — 35 components — astr-website@0.1.0 — 2026-12-25.

Non-exhaustive: a list of known-good components, not a closed allowlist. Flutter names were read from `grep -nE "^(abstract |final )?class " lib/core/design/*.dart` on the same date. The executor may use any other component the design system exports, and must check the component pages before drawing anything.

### Existing components this phase uses unchanged

| Component | Flutter (import path under `lib/core/design/`) | Use in this phase |
|-----------|-----------------------------------------------|-------------------|
| Screen, header, section header | `AstrScreen`, `AstrScreenHeader`, `AstrSectionHeader` (`astr_screen.dart`) | Objects and detail screens. Group headings use `AstrSectionHeader(label, trailing:, wrap: true)` |
| Text field | `AstrGlassTextField` (`astr_glass.dart`) | The search field (clearable, search icon, Tabler `x` clear) |
| List row | `AstrListRow` (`astr_list.dart`) | Every result row, Recents and Popular row, "Search online" row, "Did you mean" row, namespace-choice row, Sky Map footer row |
| Disclosure row | `AstrDisclosureRow` (`astr_list.dart`) | Not used for results. Reserved for the detail page's provenance if a planner needs it |
| Readout, readout grid | `AstrReadout`, `AstrReadoutGrid` (`astr_list.dart`) | Identity facts and Position values, with the Loading, Unavailable and Stale `AstrDataState` variants |
| Event times | `AstrEventTimes` (`astr_widgets.dart`) | Rise and set on detail (existing contract, existing Retry) |
| Pill, spinner | `AstrPill` (info and quiet form), `AstrSpinner` (`astr_widgets.dart`) | The one explaining pill per region; loading |
| Busy action (Retry) | `AstrBusyAction` (`astr_widgets.dart`) | Retry as the small replay icon beside a pill; labelled form only for a status body |
| Status | `AstrStatus` (`astr_feedback.dart`) | Whole-screen empty, offline and lookup-failed bodies only (never inside a group) |
| Glass card, button | `AstrGlassCard`, `AstrGlassButton` (`astr_glass.dart`) | Guidance card material; "Show on Sky Map" action |
| Sheet | `AstrSheet`, `showAstrSheet` (`astr_feedback.dart`) | Sky Map search sheet (existing) gains one row |
| Press, focus, hit target | `AstrPressable`, `AstrFocusRing`, `AstrHitTarget` (`astr_glass.dart`) | Inherited by the rows above; no custom pressables |
| Object graph | `VisibilityGraphWidget` (existing, `astr_graph.dart` primitives) | Detail page graph, unchanged |

### New or extended components (document on the website first, then mirror)

| Component | Kind | What it is | Composed from |
|-----------|------|------------|---------------|
| `AppSearchGroup` / `AstrSearchGroup` | New | One result group: heading, a list of rows (no result count), and exactly one status line (pill with optional Retry icon) under the heading. Props: `label`, `rows`, `status` (`AstrSearchGroupStatus`: none, searching, timedOut, offline, rateLimited, unsupported, unavailable, partial, truncated, confirmedMiss, paused), `statusText`, `spokenStatus`, `onRetry`, `retryBusy`. Owns the group's semantics (a labelled region) | `AstrSectionHeader`, `AstrListRow`, `AstrPill(info: true, quiet: true)`, `AstrBusyAction(icon:)` |
| `AppScopeLine` / `AstrScopeLine` | New (thin) | The one line under the field naming what was searched, plus the optional one pill when the whole search is partial, offline or truncated | `AstrText.labelMd` in `AstrRoles.muted`, `AstrPill(info: true, quiet: true)` |
| `AppGuidanceCard` / `AstrGuidanceCard` | New | The naked-eye verdict: leading mark, verdict (step 1), one reason line, one info pill when anything is unknown. States: loading, verdict, unknown brightness, unavailable. Plain glass, no glow | `AstrGlassCard`, `AstrText.title`, `AstrText.labelMd`, `AstrPill`, `AstrSpinner` |
| Text field extension | Extend | `onSubmitted` and `textInputAction` (search action) on `AstrGlassTextField`; the spec needs "or on submit" and a keyboard Search action. Add to `text-field.mdx` API table, both tabs, and its widget test first | existing `AstrGlassTextField` |

No other new component. Where an existing component almost fits, extend it with a prop on the website first; do not draw a one-off.

---

## Spacing Scale

Astr's scale is the Fibonacci token set, not the generic 8-point template (website/AGENTS.md prime rule 2; Fibonacci values take precedence over the GSD template). No literal numeric `EdgeInsets` or `SizedBox`.

| Token | Value | Usage in this phase |
|-------|-------|---------------------|
| `AstrSpace.f3` | 3 | Hairline gap inside a pill (component-owned) |
| `AstrSpace.f5` | 5 | Gap between an info mark and its words (component-owned) |
| `AstrSpace.f8` | 8 | Between rows in a group; between a group's last row and its status line; between field, scope line and first group |
| `AstrSpace.f13` | 13 | Inset inside the guidance card; between the reason line and its pill |
| `AstrSpace.f21` | 21 | Screen side margin (as in Objects today); between groups; between detail sections |
| `AstrSpace.f34` | 34 | Compact control height (Retry tile, small button) |
| `AstrSpace.f55` | 55 | Minimum touch target of every row, field and Retry hit area (`AstrSize.touchTarget`) |
| `AstrSpace.f144` | 144 | Detail page identity image edge (existing) |

Exceptions: none. Result rows are `AstrListRow` at its own height; rows are never shorter than 55 in hit area. At narrow width and 200 percent text, titles, subtitles, pills and aliases wrap and rows grow in height; nothing scrolls horizontally and nothing is clipped. Layout is liquid, sizes are fixed at 16 pixels per unit.

---

## Typography

Only the existing `AstrText` roles; each takes size, leading and tracking from one `AstrType` step. Exactly two weights are used: 500 (Satoshi labels and values) and 400 (Inter body); step 2 and up headings are 700 and not used on these screens except the existing screen header.

| Role | Token and step | Weight | Leading | Used for |
|------|----------------|--------|---------|----------|
| Body | `AstrText.body`, step 0 (16) | Inter 400 | 1.618 | Aliases line, status detail text, guidance reason line |
| Row title, readout value | `AstrText.heading`, step 0 (16) | Satoshi 500 | 1.618 | Result titles, group headings (through `AstrSectionHeader`), Recents and Popular headings |
| Guidance verdict, readout main value | `AstrText.title`, step 1 (20) | Satoshi 500 | 1.486 | "Visible now", "Best at 23:40", "Not observable tonight"; Altitude and Azimuth values |
| Label, scope line | `AstrText.labelMd`, step −1 (13) | Satoshi 500 | 1.786 | Scope line (colour `AstrRoles.muted`), row subtitles, readout labels |
| Pill and tag | `AstrText.micro`, step −2 (10) | Satoshi 500 (pill is the component's own bold) | 2.0 | Provider and brightness pills (component-owned) |

The scope line is the one text that must be read, so it is step −1, never step −2.

---

## Color

Every colour is a stop through `AstrRoles`, `AstrColors` and `Mag`; no hex, no `Colors.*`, no hand alpha.

| Role | Value | Usage |
|------|-------|-------|
| Dominant (60%) | `AstrRoles.ink` (Space Grey 950) | Screen ground and negative space |
| Secondary (30%) | Glass material (`AstrRoles.fill` under the sheen, `AstrRoles.hairStrong` edge) via `AstrGlassCard` and `AstrListRow` | Result rows, guidance card, readouts |
| Accent (10%) | `AstrRoles.accent` (Deep Space 200) | Reserved for: focus ring on the search field and every row; pressed state of rows and the "Show on Sky Map" button; the info pill's stroke through its own component; the search field's active edge |
| Destructive | none | Phase 18 has no destructive action |
| Text | `AstrRoles.text` primary, `AstrRoles.muted` secondary | Titles and values; scope line, subtitles, group status text |
| Error | `AstrRoles.error` through `AstrStatus(kind: error)` only | Whole-body failures where the status mark and words carry the meaning. Provider failures inside a group are quiet info pills, not error colour |

Accent reserved for: focus, pressed and selected feedback on the controls named above, and the pill and focus roles those components own. It is never used for small text, never for a verdict, never to rank results.

Meaning is never by hue alone: verdict, family, provider state and completeness are carried by words plus a Tabler mark or position. No glow on the guidance card, group, or any result (cards are plain glass; only the "Show on Sky Map" button and press feedback glow, through the component). The guidance card uses the default deep space tone only; do not tone a verdict aurora green or oxygen airglow, because red-mode collapses hue and the verdict must read the same.

---

## Layout and Interaction

### 1. Objects screen (replaces `catalog_screen.dart`'s category browse and `_IssLookup`)

`AstrScreen` with a scrolling header. Top to bottom:

1. `AstrScreenHeader(title: 'Objects', subtitle: 'Search the catalogue')`. (The previous "Celestial Objects / Explore the cosmos" copy is dropped; DEFAULT.)
2. Search field `AstrGlassTextField(label: 'Search the catalogue', hintText: 'Name, ID or designation', icon: TablerIcons.search, clearable: true, clearIcon: TablerIcons.x)`. It sits in the `pinned` strip under the header, so the field and the scope line stay at the top while results scroll (the old category chips were pinned there; DEFAULT). The text keyboard uses the Search action; submit fires the online step now (CONTEXT D-04). The old "Find the ISS" field and `_IssLookup` are removed: `ISS`, `International Space Station` and `NORAD 25544` are now ordinary exact matches that return the one ISS row (Phase 17 D-02 behaviour is retained as a result, not as an auto-open; tapping opens the existing route, one Recents slot). Auto-opening on the exact match is removed so the page behaves like every other query (PROPOSAL; the planner confirms the Phase 17 alias test still passes against a tap).
3. Scope line (`AstrScopeLine`), directly under the field. Empty query: not shown. See "Scope line" below.
4. Results area, a single scrolling list in the order below.

No category chips (CONTEXT D-05: "the current category browse is folded into this"). Family structure comes from group headings in both the empty and the searching state.

### 2. Empty query (CONTEXT D-05)

- `AstrSectionHeader('Recents')` then up to 40 rows (the Phase 15 ledger, most recent first). With no Recents, the section is omitted (no placeholder empty card).
- `AstrSectionHeader('Popular')` then Popular rows grouped under the five family headings of D-02, each group in the same `AstrSearchGroup` form with no status line. The Popular set is the bundled core metadata; nothing here touches the network.
- Recents rows and Popular rows are the same row form as results (below). No remove, clear or reorder control in this phase.

### 3. Result row (one form everywhere)

`AstrListRow`:

- `leading`: the existing family image (`object.iconPath`, falling back to the family asset as `ObjectListItem` does today, 34 square) or, when the object has no image, a Tabler family glyph.
- `title`: primary name (`AstrText.heading`).
- `subtitle` (max 2 lines, `AstrText.labelMd`): `{designation} · {family}`; for a match found through an alias add the matched alias first, e.g. `NGC 224 · Galaxy`. Magnitude is shown only if known, as the trailing quiet pill `Mag 3.4`; if unknown, nothing is shown in the row (no `--:--` in a row; the unknown is explained on the detail page).
- Visibility (D-15 to D-17): show one shared `AstrPill` and a local **from** or **until** time where available, below the identity subtitle. Examples are `Good · from 21:40`, `Fair · until 04:02`, `Not visible` and `Too cloudy`. Render identity immediately. Use a quiet text state while guidance is pending or unavailable. For a clear-sky result based on incomplete weather, disclose that clouds are not included. Keep the row's magnitude and chevron, let the visibility line wrap at 200% text, and include the label and time in the spoken row. Show the same outcome and its reason on detail.
- `trailingIcon`: `TablerIcons.chevronRight`.
- `semanticLabel`: `{name}, {family}, {designation}` (plus `magnitude 3.4` when known). The row name never includes only the glyph.
- Tap opens `/catalog/{id}`. The old per-row rise and set line is dropped from rows (it forced a calculation per row and cannot exist for live results); rise and set live on the detail page only. (DEFAULT, because results from live providers have no local events.)
- Press, hover, focus and disabled states come from `AstrListRow`; no custom pressable.

### 4. Typing and results (CONTEXT D-02, D-03, D-04)

- **On every keystroke** the local results update synchronously and never wait on the network: bundled Popular core, the installed index and any already-fetched portions, and the Sky Map active-satellite copy when present (D-08). No debounce, no spinner for local results, no layout animation. Results insert in place; the field never loses focus.
- **After about 600 ms of no typing (PROPOSAL, owner-tunable constant) or on submit**, the online step runs for: (a) a recognised grammar route, to its one provider (D-06); (b) a bounded index-portion fetch for the typed prefix from cleared open-licence sources (D-11). Superseded responses are ignored and an old in-flight request is cancelled; a group never shows a result for text no longer in the field.
- Bare names and bare numbers send nothing to a provider on their own (D-06). See "Search online" and "Choose what N is" below.
- Group order is fixed, so groups do not jump: **Stars, Deep sky, Solar system, Small bodies, Satellites** (CONTEXT D-02; order is not by relevance). A group renders only when it has at least one row or a status line. Within a group rank: exact identity or alias, then prefix, then fuzzy; ties by popularity; at most 50 rows per group within the 50-result and 100 KB budgets (DEFAULT). Ambiguous names such as PANSTARRS stay separate by family and remain a candidate list; never one guess.
- Each group heading is `AstrSectionHeader` with the family name; when the group is truncated it carries the status line below, not a count.
- Merge by stable identity (CONTEXT): one row per object even if Popular, a provider and an index portion all report it; the row shows the identity record's name and the first source in the matched set.

### 5. Scope line (CONTEXT D-03)

One line under the field, `AstrText.labelMd` in `AstrRoles.muted`, wrapping:

| Situation | Scope line |
|-----------|------------|
| Typing, online step not yet run | `Searching Popular objects` |
| Online step ran, all providers answered | `Searched Popular objects and live JPL` (names only the services actually asked; for grammar routes, just that service) |
| Offline | `Popular objects only` |
| Active-satellite copy present | add `active satellites` to the list, e.g. `Searched Popular objects and active satellites` |
| Prefix portion loaded | add `name index` , e.g. `Searched Popular objects and name index` |

If the whole search is partial, truncated or offline, one quiet info pill under the line explains it in the same plain words as the group (below); groups also carry their own status. The scope line is never a claim of completeness: it names a scope, not a result count.

### 6. Group status line (CONTEXT D-02, D-03; `AstrSearchGroup`)

Exactly one quiet `AstrPill(info: true)` directly under the group heading when a status applies. Retry, when allowed, is the small replay icon (`AstrBusyAction(icon: TablerIcons.rotate, label: 'Retry JPL')`) beside the pill, never inside it, never a labelled button. While the retry runs the group shows its own searching state (the Retry is gone and cannot be pressed twice; `AstrBusyAction` has no busy look). A recovered answer replaces the status with no toast.

| State | Pill words | Retry | Spoken (assistive technology) |
|-------|-----------|-------|-------------------------------|
| Searching | `Searching JPL` (service named) | no | `Searching JPL for small bodies` |
| Timed out | `JPL took too long` | yes | `JPL took too long to answer. Retry` |
| Couldn't reach (outage, malformed) | `Couldn't reach JPL` | yes (only if recoverable) | `Couldn't reach JPL. This is not a missing result. Retry` |
| Offline | `Offline` (with local rows: `Offline · Showing saved results`) | no | `Offline. Online results are not available` |
| Rate limited | `JPL is busy · Try again shortly` | no | `JPL is limiting requests. Try again shortly` |
| Provider stopped (CelesTrak non-200 stop) | `Satellite search paused` | no | `Satellite search is paused. No retry time is promised` |
| Unsupported query | `JPL can't search this way · Try a designation` | no | `This provider cannot answer a search like this. Try a designation` |
| Not available (adapter not cleared, D-07) | `Satellite search not available` | no | `Satellite search is not available in this version` |
| Partial | `Partial results · {reason}` | per reason | `Some sources did not answer` |
| Truncated | `Showing the first 50 · Refine your search` | no | `Results were limited to 50. Refine your search` |
| Confirmed miss (complete scope) | `No match in {scope}` | no | `No match in {scope}` |

Rules: an outage, timeout, offline or unavailable state is never worded as a miss and never reads `No match`. `No match` appears only when the group's declared scope was complete and not truncated (a typo-mode scope is never complete). The copy never names a retry time (the Phase 17 provider-stop wording, which promises no update lifts a stop). Plain words, one short line, no jargon like "HTTP" or "429".

### 7. "Search online" rows (CONTEXT D-06)

Shown below the local results when the text is a bare name or a bare number that is not a recognised grammar route, once per family that has an online provider, after the groups, under the section heading `Search online`:

- `AstrListRow(title: 'Search small bodies online', subtitle: 'JPL name search', trailingIcon: TablerIcons.world)`.
- `AstrListRow(title: 'Search satellites online', subtitle: 'CelesTrak SATCAT')`. Shown only when the active-satellite copy is absent; when it is present the Satellites group already answers locally with scope `active satellites` and this row is replaced by a row `Search SATCAT for more satellites` (DEFAULT).
- `AstrListRow(title: 'Search stars online', subtitle: 'Sesame and VizieR')`.
- Tapping sends the typed text to that one provider only; the row is replaced by that family's group with `Searching …`. The rows come back, unchanged, when the text changes.
- A family whose adapter is not cleared (D-07) shows its row with `enabled: false` and subtitle `Not available`, never hidden.
- Pressed, focus and disabled states are the row's own.

### 8. Bare number: "Choose what N is" (CONTEXT D-06, spec s5)

A bare number such as `25544` shows, below any local candidates, `AstrSectionHeader('Choose what 25544 is')` and one row per namespace that accepts a number: `NORAD 25544` (subtitle `Satellite`), `Gaia DR3 25544` (subtitle `Star`), `PGC 25544` (subtitle `Galaxy`). The planner includes only namespaces whose grammar accepts the number. Nothing is chosen by default and the app never assumes Gaia or NORAD. Tapping a row routes that namespaced identifier to its provider.

### 9. "Did you mean" (CONTEXT D-10)

Only when no exact match exists after the local answer and any complete online answer. `AstrSectionHeader('Did you mean')` below all result groups. Rows are the normal result row; the subtitle starts `Suggestion` and, for a digit-changed designation, ends `Changes the number you typed` (e.g. `Suggestion · NGC 2244 · Changes the number you typed`). Nothing opens automatically; the typed text stays in the field; a suggestion is only a tap. An existing exact ID never shows suggestions. The word typo does not appear in user copy.

### 10. Overall empty and outage (not per group)

| Condition | Body |
|-----------|------|
| Query has no local result, online step not yet run, no "Search online" row applies | `AstrStatus(kind: empty, title: 'No match', detail: 'Nothing matched in Popular objects. Try a designation, or search online below.')` plus the `Search online` rows |
| Every family returned a complete confirmed miss | `AstrStatus(kind: empty, title: 'No match', detail: 'Nothing matched in {scope}. Try another spelling or a designation such as M31, NGC 224 or C/2025 R3.')` |
| Offline, local miss | `AstrStatus(kind: offline, title: 'Offline', detail: 'Only Popular objects are searched without a connection. A missing result here is not a confirmed miss.')` |
| Every online group failed and nothing local | the groups' own status lines, and `AstrStatus(kind: unavailable, title: 'Search unavailable', detail: 'Couldn't reach the online catalogues. Popular objects were searched.')` (no Retry on the status; each group has its own) |

`AstrStatus` appears at most once as the whole body. Status inside a group is always the pill line.

### 11. Sky Map hand-over (CONTEXT D-01)

In `SkySearchSheet`, one footer row after the results list and only when the query is non-empty: `AstrListRow(title: 'Search the full catalogue', subtitle: 'Opens Objects with "{typed}"', trailingIcon: TablerIcons.chevronRight)`. It appears whether or not the map's own results are empty. Tapping closes the sheet, pushes `/catalog` with the typed text (a query parameter), and Objects opens with the field prefilled, the keyboard not raised (no auto-focus, so coming back never raises it), and the online step run as if submitted. The Sky Map's own history (10 entries), `SkySearchIndex`, offline-first behaviour and its sheet title are unchanged.

### 12. Object detail (CONTEXT D-09, D-12, D-13)

`AstrScreen` with `AstrScreenHeader(title: name, subtitle: designation, onBack, backIcon: chevronLeft)` (back behaviour, route and Recents visit rules are the existing ones). ISS keeps `IssTrackingSection` first and its Phase 17 states unchanged. Layout order, top to bottom (the page reserves each section's place from the first frame so nothing jumps):

1. **Identity** (shown at once from the identity record; never gated).
   - Family image (existing, 144) centred and `AstrPill(family)` left-aligned.
   - Aliases line, `AstrText.body` wrapped in full: `Also known as M31, NGC 224` (all aliases the identity record holds; the record caps at eight). Omitted when there are none.
   - `AstrReadoutGrid` with: `Family`; `Magnitude` (value to one decimal or `--:--` with state unavailable and the Brightness pill below); `Source` (the source name, e.g. `OpenNGC`, `JPL`). The old `Distance` readout with the invented `Variable` and `N/A` values is removed (invented values; STANDING no placeholder claims).
2. **Guidance** (`AstrSectionHeader('Observing guidance')`, `AstrGuidanceCard`), directly under identity, because the verdict is the answer people came for. It fills in last (D-12) from inputs that arrive in order; until then it is the Loading state.
3. **Position** (`AstrSectionHeader('Position')`; for live time `Position now`, for manual time or another date `Position at selected time`). `AstrReadoutGrid`: `Altitude` (`62°`), `Azimuth` (`184° south`, degrees plus compass word spoken in full). For a family with no position this phase can show, see the table below.
4. **Rise and set** (`AstrEventTimes`, existing contract, existing note, existing small-icon Retry and the timezone offset pill).
5. **Visibility graph** (`VisibilityGraphWidget`, unchanged).

Progressive fill order is identity, position, events, guidance (CONTEXT D-12) but layout order is as above; each of 3, 4 and 2 renders its own Loading state until its input resolves, in the same frame the route opens. Loading uses the Readout Loading variant (a spinner per value cell) with one pill `Loading position`, `Loading rise and set` or `Loading guidance`, as in Phase 17. A failure in one section never hides another. A change of place or date or time discards superseded results at once: sections 2 to 5 return to Loading for the new key while identity stays; a late old reply is dropped. A same-key refresh keeps its usable values without a stale badge or "Updating" label (STANDING: routine refresh is quiet); age or context is disclosed only when it changes what a value means (a saved orbit, a saved weather forecast).

#### Per-family position behaviour

| Family | Position, rise and set | Guidance |
|--------|------------------------|----------|
| Stars, deep sky | Computed by the fixed-sky operations. Values, with rise and set | Verdict if magnitude known, else position and timing only |
| Sun, Moon, planets | Computed. Rise and set per existing contract | Verdict from the model's magnitude |
| Comets, asteroids | Computed within the SBDB solution window; outside it `--:--` with `Orbit data too old` or the existing family reason; no rise and set | Verdict if magnitude is estimated (labelled an estimate); else position only |
| Moons of planets | `--:--` with `Position not supported for moons` | none: `--:--` with the same pill; the parent planet is never substituted |
| ISS | Existing Phase 17 section, unchanged | Not shown; `IssTrackingSection` carries its own brightness line |
| Other satellites (CONTEXT D-09) | Altitude and Azimuth `--:--` with one pill `Orbit accuracy not yet verified`; no passes | none: `--:--` and the same pill (one pill for the whole page, never repeated) |

For other satellites a labelled button follows the pill: `AstrGlassButton(variant: glass, label: 'Show on Sky Map', icon: TablerIcons.map)`, 55 tall, opens the Sky Map centred on the satellite (the map's provisional position). The one pill sits under the Position readouts and Guidance and Rise and set show no second pill: Position and Guidance read `--:--` and the page shows `Orbit accuracy not yet verified` once; the events block shows `--:--` without its own pill for the same cause. The provisional ±1 day limit is not extended to Objects (D-09).

### 13. Guidance card (CONTEXT D-13, D-15 to D-17; `AstrGuidanceCard`)

`AstrGlassCard`, inset `AstrSpace.f13`, `AstrSpace.f13` between lines. Left mark: a Tabler glyph plus the verdict word, never the glyph alone (eye for visible, clock for best at, eye-off for not observable). Verdict is `AstrText.title`; the reason line is `AstrText.body`; one quiet info `AstrPill` under it only when something is unknown.

Verdict and reason (the owner's example, CONTEXT: "Best at 23:40 · Magnitude 3.4 against tonight's limit of about 4.5 here. Peaks at 62° in the south."):

| Case | Verdict | Reason line |
|------|---------|-------------|
| Above horizon and bright enough, at the live time | `Visible now` | `Magnitude 3.4 against tonight's limit of about 4.5 here. At 62° in the south.` |
| Same, at a manually selected time or date | `Visible at 22:00` (selected local time; with another date: `Visible on Sat 3 Jan at 22:00`) | the same facts for that time |
| Not yet or not at this time, but best later in the night | `Best at 23:40` (other date: `Best on Sat 3 Jan at 23:40`) | `Magnitude 3.4 against tonight's limit of about 4.5 here. Peaks at 62° in the south.` |
| Usable clear-sky window ruled out by forecast clouds | `Too cloudy` | Explain that clouds cover the otherwise usable local window. |
| Below the horizon all night | `Not observable tonight` | `Stays below the horizon from here.` |
| Above the horizon but fainter than the limit | `Not observable tonight` | `Magnitude 7.1 is fainter than tonight's limit of about 4.5 here.` |
| No astronomical night at this place and date | `Not observable tonight` | `There is no astronomical night here on this date.` |
| Selected date is not tonight | the same words with `tonight` replaced by the date: `Not observable on Sat 3 Jan` | adapts the same way |

Numbers: magnitude to one decimal, limit as `about` plus one decimal, altitude to whole degrees followed by `°`, direction as a compass word (north, north-east, …), time in the observed place's local time zone through the shared observer clock. "Tonight" and "now" are used only for the observer's current date and live time mode; they are never used for a selected future date or time (spec s9). Geometric altitude is never worded as a guarantee: no `You will see`, no `Clear`, and altitude is always accompanied by the magnitude comparison, not offered as the reason for `Visible`.

| State | Card |
|-------|------|
| Loading | Verdict cell is `--:--` with `AstrSpinner`; one pill `Loading guidance`. Card height reserved |
| Unknown magnitude (CONTEXT D-13) | Verdict cell is `--:--`; the reason line gives position and timing only (`Peaks at 62° in the south at 23:40.`); one pill `Brightness unknown · No naked-eye verdict` |
| No position (unsupported, refused, orbit not verified, kernel limit) | Verdict `--:--`; no reason line; the family's pill from the Position table (`Orbit accuracy not yet verified`, `Date not supported`, `Needs verified height`, `Position not supported for moons`, `Calculation unavailable`). One pill for the page |
| Sky limit unavailable (no usable zone limiting magnitude for this place) | Verdict `--:--`; position and timing only; pill `Sky brightness unavailable for this place` |
| Cloud forecast missing or stale | Verdict still given from zone and altitude; pill `Cloud forecast unavailable · Clouds not included` (or `Cloud forecast saved {time} ago · Clouds may have changed`) — words say what the verdict ignores. Retry icon only if recoverable |
| Calculation failed (recoverable) | `--:--`; pill `Guidance calculation unavailable`; small replay Retry beside the pill |

The threshold between magnitude and limit (Claude's discretion in CONTEXT) is stated on the science page (`website/content/planets-sky.mdx`) and unit-tested against reference cases; the card never shows a threshold number the page does not state. "Visible" claims are about the naked eye only. The section heading is exactly `Observing guidance` and the reason line always leads with the magnitude comparison, so the claim is tied to its evidence. No text promises an outcome.

### 14. Interaction, keyboard, assistive technology and motion

- **Field:** label `Search the catalogue`; the Search keyboard action submits; Clear empties the field, cancels in-flight online requests and returns to Recents and Popular; no confirmation. Hardware keyboard and screen reader order: field, scope line, results top to bottom, then the `Search online` rows, then `Did you mean`.
- **Rows:** one focus stop per row with the single `semanticLabel`. The `Search online` row announces `{family} online search, button`. Disabled rows say `Not available`.
- **Announcements:** after the online step completes or fails, announce the group result once, politely (for example `Small bodies: 3 results`, `Small bodies: Couldn't reach JPL`); never announce per keystroke and never when only local results updated. A group's labelled region lets a screen-reader user jump by group. Spoken group state text is the third column of the group status table, so the pill's words survive the red overlay.
- **Narrow layout:** at the narrowest width and 200 percent text the field, scope line, rows, pills and aliases wrap; the Retry hit area stays 55; groups stay single-column. No horizontal scroll.
- **Motion:** no entrance animation on results or groups (insertion would shift the list under a moving finger). Press squeeze, glow and focus are the existing component behaviours; reduced motion removes lift and squeeze and keeps the glow (the components already do this). No new curves or durations.
- **Red mode:** nothing here relies on hue; verified through the existing overlay in design review.

---

## Copywriting Contract

| Element | Copy |
|---------|------|
| Primary CTA (the search action, on the field) | Keyboard action `Search`; field label `Search the catalogue`; hint `Name, ID or designation` |
| Secondary actions | `Search small bodies online`, `Search satellites online`, `Search stars online`, `Search SATCAT for more satellites`, `Show on Sky Map`, Sky Map footer `Search the full catalogue` |
| Scope line | `Searching Popular objects` / `Searched Popular objects and live JPL` / `Popular objects only` / with `active satellites` or `name index` added |
| Section headings | `Recents`, `Popular`, `Stars`, `Deep sky`, `Solar system`, `Small bodies`, `Satellites`, `Search online`, `Choose what {N} is`, `Did you mean`, `Observing guidance`, `Position` / `Position now` / `Position at selected time`, `Rise and set` |
| Empty state heading | `No match` |
| Empty state body | `Nothing matched in {scope}. Try another spelling or a designation such as M31, NGC 224 or C/2025 R3.` With only local scope: `Nothing matched in Popular objects. Try a designation, or search online below.` |
| Offline state | heading `Offline`; body `Only Popular objects are searched without a connection. A missing result here is not a confirmed miss.`; group pill `Offline` |
| Error state (outage in a group) | `Couldn't reach {service}` with the small Retry icon beside it; no sentence says the object does not exist |
| Error state (whole search) | heading `Search unavailable`; body `Couldn't reach the online catalogues. Popular objects were searched.` |
| Provider states | per the group status table in "Layout and Interaction", 6 |
| Truncation | `Showing the first 50 · Refine your search` |
| Suggestions | `Suggestion · {designation}`; digit changes add `Changes the number you typed` |
| Namespace choice | `Choose what 25544 is`, rows `NORAD 25544`, `Gaia DR3 25544`, `PGC 25544` |
| Detail identity | `Also known as M31, NGC 224`; readouts `Family`, `Magnitude`, `Source` |
| Unknown or unavailable values | `--:--` (cells always), with exactly one `AstrPill(info)` per region and short plain copy: `Brightness unknown`, `Orbit accuracy not yet verified`, `Date not supported`, `Needs verified height`, `Position not supported for moons`, `Loading guidance`, `Calculation unavailable` |
| Guidance verdicts | `Visible now`, `Visible at {time}`, `Best at {time}`, `Not observable tonight`; date forms replace `tonight` and `now` with the selected date |
| Destructive confirmation | none. Phase 18 has no destructive action (Recents cannot be cleared here; Clear on the field only empties the typed text) |

Tone: short, factual, no marketing language, British spelling, no "Oops", no HTTP codes. Provider names stay as the services are known (JPL, CelesTrak SATCAT, Sesame, VizieR).

---

## UI Considerations

Applicable state considerations resolved: 36 covered, 4 backstop, 3 unresolved.

| Category | Element(s) | Status | Resolution / Reason |
|----------|------------|--------|---------------------|
| empty | Search results, whole search | ✅ covered | `No match` heading and body from the Copywriting Contract; confirmed only inside the declared scope |
| empty | Recents section | ✅ covered | Section omitted when the ledger is empty; Popular still shows |
| empty | Group with no rows but a status | ✅ covered | Heading plus the one status pill; no empty card |
| loading | Group searching, guidance, position, events | ✅ covered | `Searching {service}` pill; Readout Loading variant (`--:--` with spinner per cell) and one `Loading …` pill on detail; space reserved from the first frame |
| loading | Local results | ✅ covered | Local results never load: they update per keystroke, with no spinner |
| error | Provider outage, timeout, rate limit, paused, unsupported, not available | ✅ covered | Group status table; never worded as a miss; Retry only where recoverable, as the small icon |
| error | Guidance and position calculation failures | ✅ covered | `--:--` plus one pill; Retry icon only when recoverable; independent sections keep their values |
| error | Lookup of the object itself fails on detail | ✅ covered | Existing `_lookupStatus` `AstrStatus` bodies kept (not found, not installed, unreadable, unavailable) |
| populated | Result row with and without magnitude, alias match, long names | ✅ covered | Single row form; magnitude pill only when known; matched alias shown in the subtitle |
| partial | Group with partial or truncated results | ✅ covered | `Partial results · {reason}` and `Showing the first 50 · Refine your search` pills; rows kept |
| partial | Mixed local and remote results for one identity | ✅ covered | Merged by stable identity into one row; never by name or position alone |
| zero-one-many | 0, 1, many rows in a group; 40 Recents | ✅ covered | Same row form; one row has no special case; Recents capped at 40 |
| overflow | 50 rows in a group, 40 Recents | ✅ covered | Single scrolling list; rows are not virtualised away from keyboard order; budget stays within 50 results and 100 KB (proposal) |
| long-text | Long designations, comet fragments (`C/2025 R3-B`), eight aliases, scope line | ✅ covered | Rows, aliases, scope line and pills wrap; subtitle two lines then wrap on the detail page; nothing is truncated with an ellipsis that hides a distinguishing suffix |
| long-text | Narrow width and 200 percent text | ✅ covered | Single column, wrap, Retry hit area 55, no horizontal scroll |
| stale | Saved orbit, saved weather behind guidance | ✅ covered | Disclosed only when it changes the meaning, in the one pill (`Cloud forecast saved {time} ago`, `Orbit data too old`) |
| offline | Search and detail | ✅ covered | `Offline` is a distinct state from `Couldn't reach`; Popular still answers |
| race | Fast typing, superseded responses, place or date change on detail | ✅ covered | Old responses are ignored; sections for the old key return to Loading at once |
| ambiguity | Bare name (`panstarrs`), bare number (`25544`) | ✅ covered | Candidate list per family; namespace choice; nothing automatic |
| suggestion | Typo (`andromda`), digit-changed designation | ✅ covered | `Did you mean` rows only after exact fails; typed text stays; tap required |
| accessibility | Keyboard, screen reader, red mode | ✅ covered | Interaction and accessibility section; words and marks, not hue |
| first-open | Hand-over from Sky Map | ✅ covered | Prefilled field, no raised keyboard, online step as if submitted |
| unknown photometry | Guidance without magnitude | ✅ covered | `--:--` verdict, position and timing only, `Brightness unknown` pill; no verdict is invented |
| non-ISS satellites | Detail page | ✅ covered | Identity only, `Orbit accuracy not yet verified`, `Show on Sky Map` |
| ISS | Detail page | ✅ covered | `IssTrackingSection` unchanged; duplicate Position and Guidance sections are not drawn |
| visual regression | Search screen at narrow and desktop-equivalent width, red overlay | 🧪 backstop | Screenshot review at the narrowest width and with the overlay on, recorded in the plan summary |
| visual regression | Guidance card all six states at 200 percent text | 🧪 backstop | Golden or screenshot evidence |
| screen reader | Group announcements, region order | 🧪 backstop | Manual TalkBack and VoiceOver run, recorded as manual evidence (device qualification belongs to Phase 20) |
| performance | List with 50 rows per group while typing | 🧪 backstop | Frame timing on the lowest supported device is Phase 20; budgets stay unmeasured proposals |
| copy limit | The pill words for a bare-number namespace on a typed `NGC 99999` (out of range) | ⚠ unresolved | The planner decides whether out-of-range numbers hide a namespace row or show it disabled with `Not a valid NGC number`; CONTEXT is silent |
| ranking | Order of rows inside a group across popularity vs exactness | ⚠ unresolved | Left to the planner within the stated rule; unit-test it |
| guidance threshold | Magnitude versus limit margin that turns `Visible` into `Not observable` | ⚠ unresolved | Left to the planner (CONTEXT, Claude's discretion); must be stated on the science page and unit-tested |

---

## Documentation and Evidence

- Website first. Add `search-group.mdx`, `scope-line.mdx` and `guidance-card.mdx` under `website/content/components/` (Preview, Variants playground, Implementation with one `CodeTabs` React and Flutter, API reference, Design tokens, Timing), register them in `src/mdx-components.tsx`, the page route, `docs-nav.ts`, `check-docs.mjs` and the Components overview, and add playgrounds. Extend `text-field.mdx` with `onSubmitted` and `textInputAction`. Update the "app uses today" column on every changed page. `website/content/catalogue-paths.mdx` and `planets-sky.mdx` get the lookup and guidance contract.
- Document the row visibility states on the shared list row and pill pages. If a new shared slot is needed, document and mirror the extension before using it. Verify the row and detail together against the CAT-08 cases in CONTEXT.
- Mirror `website/content/flutter/astr_*.dart` into `lib/core/design/` byte for byte before any screen uses a new component. Commit app and website changes separately.
- The coverage table in `docs/catalogue-spec.md` (CONTEXT D-14) lists each family and search mode (exact, name, alias, prefix, typo) as built, gated on owner clearance or open; the group status table above is the UI-side counterpart and must match runtime behaviour.
- Verification, as in website/AGENTS.md: `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod`, and for Flutter `flutter analyze` plus widget tests for every new and changed component. Report actual results; unrun steps are reported as not run. Take screenshots at the narrowest and a desktop width for each new component, with the red overlay on once.

---

## Registry Safety

| Registry | Blocks Used | Safety Gate |
|----------|-------------|-------------|
| shadcn official | none (no shadcn; Flutter) | not applicable |
| Third-party registries | none | not applicable. No third-party UI blocks; new components are first-party and follow the website pipeline |

---

## Checker Sign-Off

- [ ] Dimension 1 Copywriting: PASS
- [ ] Dimension 2 Visuals: PASS
- [ ] Dimension 3 Color: PASS
- [ ] Dimension 4 Typography: PASS
- [ ] Dimension 5 Spacing: PASS
- [ ] Dimension 6 Registry Safety: PASS
- [ ] Dimension 7 Inventory Provenance: PASS

**Approval:** pending

---

## Post-UAT amendments (owner-directed)

Date: 2026-12-27. Source of every item: **the owner, by hand, looking at the running app**. They are decisions, not suggestions. They sit on top of the design system and use only its components and tokens (see "Guardrails" below).

### Objects screen

| Area | Decision |
| --- | --- |
| Header | Title **Celestial Objects**, subtitle **Explore the cosmos**. |
| Search field | Label "Search the catalogue". While focused it shows the Clear tile even when empty; pressing Clear on an empty field drops the focus (same as pressing outside it). A press outside the field drops focus and the keyboard. |
| Category tabs | Planets, Satellites, Stars, Constellations, Galaxies, Nebulae, Clusters, directly under the field. **Hidden while the field is focused or holds text.** |
| Empty field, not focused | The list of the chosen category. One row component for every object (see Rows). |
| Empty field, focused | The Recents list, newest first, **with no "Recents" heading**. No category tabs. If there are no Recents, the category list stays. |
| Typed text | Local results at once; after the 600 ms pause every family's service is asked **in the background** (names go to all three; a designation to its one service). There are **no "Search online" rows and no choice of service**. See Search states. |
| Backdrop | While the field is focused or holds text the list sits on a gradient that starts and ends on the page ground (`spaceGrey` 950) through `deepSpace` 900 and 800, so it has no edge. (A documented exception, see the component ledger.) |
| Rows | One card for every object the catalogue holds: its **picture** (or the family placeholder), name, and the rise and set line, with the **verdict label at the end** (Excellent, Good, Fair, Poor, Very poor, Not visible, Too cloudy, Ended). No "Mag" pill, no UTC offset, no verdict under the name. A comet or other identity with no catalogue object uses the same card with its kind under the name. **"Brightness can't be compared" is never drawn on a row.** |
| Row marks | **Search results show the family glyph; Recents and the category lists show the picture.** The two must stay distinguishable at a glance. Pictures come from the family placeholder table (`catalogueFamilyPlaceholder`), never from an icon. |
| Verdict tones | Excellent `aurora-green`; Good `deep-space`; Fair `sodium-airglow`; Poor and Very poor `oxygen-airglow`; Too cloudy, Not visible and Ended `space-grey`; states with no verdict are quiet and untinted. The words carry the meaning (red mode). |

### Search states (replaces the scope line, per-group status pills and per-group Retry)

Show only: the Astr mark spinner (centred in the free space between the field and the top edge of the nav bar) while nothing has arrived; then rows grouped under the family name; then **"No results found"** when nothing matched. A search that could not be asked at all shows one short line ("No connection" or "Couldn't search right now"), because an outage must never read as a miss. "Did you mean" rows and the "Choose what 25544 is" choice for a bare number stay. Nothing else: no "Searched Popular objects and live JPL", no "Partial results", no "Sesame is busy", no truncation notice, no Retry.

### Object-detail page

| Area | Decision |
| --- | --- |
| Identity | Picture, family tag, and "Also known as" line, **all centred**. No Source cell, no Family card on a satellite. A small body says **Comet**, **Asteroid** or **Interstellar object**, never "Small body". |
| Cards | Labels stay **inside** their cards (label above the card was tried and rejected). Family, Brightness, Altitude, Azimuth and Range labels are one type step up and stay muted. Altitude and Azimuth (and every satellite cell) are centred. |
| Brightness | The card is called **Brightness**, not Magnitude. With a known value it carries the **verdict pill** (same words and tint as the list row) in its head. With no value it shows `--:--` and the design system's **info button** in its head; tapping it shows the toast "Brightness unknown · No naked-eye verdict". There is no "Brightness unknown" pill anywhere. |
| Altitude and Azimuth lines | A line under the Altitude number in plain words (Below the horizon, Low in the sky, Mid-sky, High in the sky, Almost overhead); under Azimuth the **full compass name with its letters**: North-North-East (NNE). The Sky Map's compact panels keep the short letters. |
| Headings | "Position" and "Position now" are centred and one step up (`AstrSectionHeader.prominent`). The "Observing guidance" heading is **removed**. |
| Sky Map button | "Show on Sky Map" sits below the Family and Brightness cards and above the guidance. It appears **only for what the Map can show** (`skyMapHolds`) or a satellite with a NORAD number; never for a comet or asteroid. |
| Rise and set | No UTC offset pill under Rises and Sets. |
| Small bodies | A comet or asteroid found by search computes its position from JPL: first the device's own two-body model, and when that refuses (orbit too far from its epoch) JPL Horizons. See `docs/catalogue-spec.md`. |
| Satellites | **One page for every satellite, the ISS included**: picture, tag, aka, the Sky Map button, then Position now (Altitude, Azimuth, Range), then, only where there is data (the ISS), Next likely visible pass, Upcoming passes, Other passes and Orbit details. No Family card, no naked-eye verdict, no Rises and Sets, no visibility graph. |

### Guardrails for any agent touching this UI

1. **The owner is hands-on and exacting about design. Do exactly what was asked, no more.** A request about one card is not a request about its neighbours. When unsure, ask in one line.
2. **Use the component that exists, with the options it has.** Never draw a second version of a card, pill, header, field or gradient. If something needs an option, **stop and follow the pipeline**: website page and roles, then `website/content/flutter/astr_*.dart`, mirrored byte for byte into `lib/core/design/`, then the screen. Then run `flutter test test/core/design/token_mirror_test.dart` and `cd website && npm run check`; if the check says the source copies differ, run `npm run sync`. Never edit a check, a hash or a stop.
3. **No literal colours, sizes or fonts.** Stops, Fibonacci lengths, type steps and `Mag` opacities only. Tones by name.
4. **Never invent copy** for a state. Reuse the words in this file, in the component ledger and in `docs/catalogue-spec.md`.
5. **Look at it running.** A UI change is not done until you have seen it on the simulator, in the state it is for (loading, empty, unavailable, loaded). Report a step you did not run as not run.
6. **Do not "tidy" owner-chosen decisions** listed above: the wording, the order, what is hidden when, what is centred. They were chosen on purpose.
7. **Do not delete or restructure the shared components' existing behaviour** to suit one screen. Add an option with a default that changes nothing.

### Satellite page, final form (owner-approved 2026-12-27)

Supersedes the "Position now" description above for non-station satellites. Order: identity (no Family card), Show on Sky Map, Position readouts (Altitude, Azimuth, Range), the ground-track card (`AstrGuidanceCard`: "Passing over the <ocean>", or "Above 12.34° N, 56.78° E" outside the seven bundled ocean outlines), the Visibility graph, then ISS passes and orbit details for the station only. No orbit-status or refresh message is shown; a position that cannot be had reads `--:--` with the usual single pill. Do not restyle this page; the owner finished it by hand.
