---
phase: "11"
slug: astronomy-contract-completion
status: approved
reviewed_at: "2026-12-02"
shadcn_initialized: false
preset: none
created: "2026-12-02"
---

# Phase 11 · Astronomy UI design contract

This phase makes astronomy results readable where they already appear. It covers Home's Conditions and Moon cards, the Atmospherics and celestial detail sheets, the object detail event rows and visibility graph, and affected event values in Objects and astronomy facts in Forecast. Apply Phase 11 decisions D-01 through D-04, D-07 and D-10 through D-14 alongside the Phase 10 shared-observer and current-input rules. The design authority is `website/AGENTS.md` and the component pages and role sources it names.

## Design System

| Property | Value |
| --- | --- |
| Tool | Astr's repository-owned design system |
| Preset | Astr component roles, with the dark appearance and existing Red Mode |
| Component library | Shared Flutter components in `website/content/flutter/`, mirrored to `lib/core/design/`. Corresponding React/TypeScript components in `website/src/components/app/`. |
| Icon library | Use existing component marks and graph forms. A calculation failure uses the Status exclamation mark with a readable title. |
| Font | Satoshi for component text and headings. Inter for body prose. |

## Component Inventory

Enumerated by `rg -l '^export function App(TimeCell|ConditionsCard|MoonCard|Status|BusyAction|ObjectGraph|GraphFrame|Spinner)\(' website/src/components/app | xargs rg --no-filename '^export function App(TimeCell|ConditionsCard|MoonCard|Status|BusyAction|ObjectGraph|GraphFrame|Spinner)\(' | wc -l` — 8 components — astr-website@0.1.0 — 2026-12-02.

This is the local package version from `website/package.json` and the count of the selected exports. The inventory is non-exhaustive. Check related component pages when a caller uses a different shared composition.

| Web / Flutter | Source under `website/` | Use |
| --- | --- | --- |
| AppTimeCell, AppConditionsCard, AppMoonCard / AstrTimeCell, AstrConditionsCard, AstrMoonCard | `src/components/app/app-widgets.tsx` and `content/flutter/astr_widgets.dart` | Independent event values and absence text in shared time cells. Leave supported card facts in their existing roles. |
| AppStatus / AstrStatus | `src/components/app/app-feedback.tsx` and `content/flutter/astr_feedback.dart` | Loading or an unavailable, empty or error region. Use the state appropriate to the result. |
| AppBusyAction / AstrBusyAction | `src/components/app/app-feedback.tsx` and `content/flutter/astr_widgets.dart` | One local Retry for a recoverable failure, with existing busy semantics. |
| AppObjectGraph, AppGraphFrame / AstrGraphFrame and the existing visibility graph composition | `src/components/app/app-object-graph.tsx`, `src/components/app/app-graph-chrome.tsx` and `content/flutter/astr_graph.dart` | Keep the current plot, axes, legend, tooltip and status placement. The app consumer is `lib/features/catalog/presentation/widgets/visibility_graph_widget.dart`. |
| AppSpinner / AstrSpinner | `src/components/app/app-foundations.tsx` and `content/flutter/astr_widgets.dart` | Shared in-app loading feedback. |

## Spacing Scale

Use the existing Fibonacci scale in `website/src/app/scale.css` and `website/content/flutter/astr_spacing.dart`. The relevant scale is f1, f2, f3, f5, f8, f13, f21, f34, f55, f89 and f144. The repository rule governs these values.

| Role | Tokens and layout |
| --- | --- |
| Event cell | Minimum f55 height, f13 radius and f5 vertical padding. Keep the Conditions card's f13 spacing and adopted row gaps. Text wraps and the cell grows vertically. |
| Status | f21 padding, f8 gap, up to f377 measure. A status inside a graph frame may increase the frame height to fit text. Keep the plotted graph height and layout. |
| Retry | Shared compact button at f34 drawn height with an f55 app hit area. Retain the Status busy action's f89 minimum width and label wrapping. |
| Graph | Preserve documented plot radius and spacing. Use the existing 2 or 3 stroke steps and 3, 5 or 8 marker steps. Keep f8 horizontal padding in graph label pills. |

## Typography

Use the three existing steps below for the event and Status text that changes in this phase. These roles use one weight, Satoshi 500, with the leading and tracking from the token source.

| Role | Token step and size | Weight | Line height |
| --- | --- | --- | --- |
| Cell label, short status detail | `s-2`, 10 | Satoshi 500 | 2 |
| Event value | `s-1`, 13 | Satoshi 500 | 1.786 |
| Status heading | `s0`, 16 | Satoshi 500 | 1.618 |

Keep section headings, graph labels, the Retry label and documentation prose on their existing roles in `website/content/flutter/astr_roles.dart` and `website/src/components/app/app-ui.css`. Use full labels at 200% text size and allow wrapping in the cell, status and Retry label. Keep time order and reading order.

## Color

Use shared CSS and Dart roles. Astr defines surface use by role and material.

| Role | Existing value | Use |
| --- | --- | --- |
| Dominant | Deep Space 950 | Page ground. |
| Secondary | Space Grey 950 and the existing glass roles | Card and plot surfaces with documented hairlines and opacity steps. |
| Accent | Deep Space 200 | Existing button focus and selection treatments, default graph tone and ordinary loading indicator. |
| Text | Space Grey 50 through 300 via shared roles | Event values, labels and status text. Check text after opacity composition. |
| Error | Existing Oxygen Airglow error role | Status failure mark and factual text. There is no destructive action in scope. |

Accent reserved for the component uses above and existing named graph layers. Keep graph layers identifiable through line forms, marker positions and labels in Red Mode. Keep the card and graph materials free of new decoration.

## Copywriting Contract

| Element | Copy | When and where |
| --- | --- | --- |
| Event time cell | Place-local time using `observerTime` | Show each confirmed event under its existing label. Only the selected place's local civil date determines “today”. |
| Confirmed per-event absence | **No rise today** / **No set today** for today. **No rise on this date** / **No set on this date** for other dates. | Show in the affected event cell after a supported calculation confirms absence. Keep a confirmed crossing in a sibling cell. |
| Confirmed whole-day above/below | **Stays above the horizon** / **Stays below the horizon** | Show in the event row when the supported whole civil day establishes the condition at the standard event horizon. Keep the event labels readable. A mere touch creates no rise or set marker. |
| Loading | Use the existing spinner and surface loading wording, such as **Reading the night** or **Calculating visibility**. | Replace old values only in regions affected by newly selected inputs. Associate loading with the relevant event or graph region for assistive technology. |
| Unsupported date | **Date not supported** | Show beside the affected astronomy result, including unsupported whole-day or whole-night requests. Keep the selected date, weather and independently supported facts. An unsupported date has no Retry. |
| Height required | **Verified observer height required** | Place beside the result withheld for lack of qualified height. Keep independent facts visible. Keep a qualified WGS84 0 m fallback in provenance and science documentation. |
| Calculation failure | **Rise and set unavailable**, **Night unavailable**, **Visibility unavailable**, or **Moon phase unavailable** as appropriate to the operation. Use the specific event label with **Unavailable** when only that event slot has failed or is indeterminate. | State the affected calculation locally. Readable detail may say “The graph could not be calculated for this place and night.” Use the Status error state for a failed region and retain any available sibling values. |
| Primary recovery action | **Retry** | Show next to a recoverable calculation failure. Keep the limitation and label in place while the action is disabled and announced as **In progress**. A recovered result replaces the status quietly. |
| Night-dependent empty state | **No night on this date** with “The Sun does not set here on this date, so there is no night to plot.” | Use the existing polar-day state for a supported no-night outcome. Home's existing **No astronomical night** retains its own applicable darkness meaning. |
| Computed empty visibility graph | **No visibility data for this night** | Show the existing Object visibility graph empty state when a successful calculation returns an empty curve for a supported observing night. This state has no Retry. |
| Missing catalogue coordinates | **Visibility not calculated** with the existing sky-position explanation | Retain the existing unsupported-object state where it applies. |
| Destructive confirmation | None | This phase has no destructive action. |

## Surface behaviour

Keep the valid plot and known event values primary in their existing positions. Put the local status beside its affected region as secondary information. When a region has no valid value or plot, the status occupies that region and the surrounding screen hierarchy stays intact.

- **Event time cells and partial event rows.** Conditions, Atmospherics, celestial detail, object detail, and affected Objects list rows keep their respective arrangements. Each value distinguishes a real time, confirmed absence, loading and local unavailability. Each date-qualified absence refers to the date or night the region already represents. Only supported whole-day results can supply whole-day above/below copy. Remove documented placeholder wording that conflates a missing value with confirmed absence. Keep the current focus order and associate each value, status and action with its event or region for screen readers.
- **Visibility and Conditions graphs.** Keep the geometric plot, axes, time display, graph interactions, and valid independent layers when an optional event marker is absent or unavailable. Draw only real event markers whose times belong in the displayed interval. Curve-only and single-marker views retain their layout. The science and graph pages explain why a standard event crossing can occur below 0° geometric altitude. Keep the current graph display and do not add the proposed altitude-only or horizon-strip views to the app. Reserve the graph's full replacement Status for a missing plot. Distinguish pending, unsupported, failed and supported polar-day results from a supported night with a computed empty Object visibility curve.
- **Local status and Retry.** Keep each explanatory status by the affected content. Retain the existing Status treatment, including wrapped detail, named error mark and a busy action where recovery can help. Use the shared button's default, hover, pressed, focus-visible and disabled states. Keep the action keyboard-operable on the web. During retry, preserve independently available content and keep focus predictable as the changed region announces its state. Reduced motion uses the existing static spinner and suppresses the graph pulse. Successful same-key refresh is quiet. Late results for a superseded key never display under a new date or place.
- **Forecast and date selection.** Keep the shared calendar and selected date available, and keep independent weather and astronomy facts in their existing night rows. Unsupported astronomy shows its local explanation beside its value or dependent rating. An unsupported or incomplete night cannot supply a whole-night claim. Nothing about Phase 11 changes the date navigation, weather support rules or Phase 19 rating model.

## Documentation and evidence

Every component created or edited in Phase 11 must follow `website/AGENTS.md`. Before editing, locate the existing component or variant, then retrieve its attributes from the authoritative Astr token and role sources. Use those shared values for spacing, typography, color, radius, states, motion, and interaction. Prefer a documented component or variant. If the existing contract needs an extension, define and document it in the design system before screen adoption.

Record every component change on its component page, including changed attributes, variants, state copy, and interaction or accessibility behavior where applicable. Keep the live playground, source-backed React and Flutter examples, and app mirror aligned with the documented contract.

Start with the Conditions card, Status, Object visibility graph, Conditions graph, and Planets sky pages. Update Moon card and other pages where their documented states change. For each changed state use the existing live playground and real source-backed React/TypeScript and Flutter examples. Demonstrate a supported event, one event with confirmed absence of the other, whole-day above/below, unsupported date, recoverable failure and busy Retry, and a valid curve without an optional marker. Include the polar-day case, the computed empty Object visibility graph without Retry, and height-required text wherever the affected state is documented. Identify which examples use controlled input fixtures.

Update the affected component page and website roles and React source, then the shared Flutter source in `website/content/flutter/`, its byte-identical `lib/core/design/` mirror, then screen callers. Use `website/scripts/sync-source.mjs` for manifest excerpts and align science prose with qualified results. Run the affected Flutter widget tests and analysis, and the website sequence in `website/AGENTS.md`, including the production HTTP check. Inspect desktop and narrow website screenshots and the affected app simulator states. Check wrapped copy at 200%, Red Mode legibility, reduced motion, screen reader state/Retry announcements, and continued keyboard access on the web. Record results actually observed. Phase 20 owns physical-device timing.

## UI Considerations

The owner confirmed these surfaces and approved explicit acceptance criteria. The compiled GSD UI probe verified their coverage. Use the Copywriting Contract for display strings.

| ID | Surface | Confirmed element kinds |
| --- | --- | --- |
| E1 | Event time cells and partial event rows | list-collection, static-content |
| E2 | Visibility and Conditions graphs | media, interactive-control, static-content |
| E3 | Local status and Retry | interactive-control, static-content |
| E4 | Forecast and date selection | list-collection, nav, interactive-control, static-content |

**Coverage** 26 applicable states. All are resolved with explicit requirements.

| ID | State | Explicit requirement |
| --- | --- | --- |
| E1 | empty | Use the confirmed absence state only when a supported computation establishes absence for the event slot. |
| E1 | loading | On a place or date change, clear superseded event values and use the shared pending state in each affected region. |
| E1 | error | Keep a failure, unsupported date and height requirement distinct from confirmed absence. Use the corresponding Copywriting Contract row and local recovery rules. |
| E1 | populated | Show known rise and set times under their existing event labels in the observing place’s time zone. |
| E1 | partial | A known event time remains visible beside an absent, pending or unavailable sibling event. |
| E1 | overflow | Allow event cells to grow vertically within their existing layout while keeping shared spacing and labels readable. |
| E1 | zero-one-many | Use the same event layout with zero, one or both known times. Whole-day above or below text requires a confirmed full civil day. |
| E1 | long-text | At 200% text size, event labels and date-specific availability text wrap without losing the event identity or outcome. |
| E2 | empty | Distinguish a supported no-night outcome from a computed empty Object visibility curve using their respective copy rows. Both states have no Retry. |
| E2 | loading | The graph uses its shared pending treatment while the required plot loads. A pending optional layer leaves a valid plot visible. |
| E2 | error | Display the applicable local status for an unsupported or failed plot. Expose Retry only for recoverable failure. |
| E2 | populated | Keep the geometric plot and draw real event markers only when their event times belong to the displayed interval. |
| E2 | overflow | Keep the existing plotted graph height and axes layout. When status replaces a missing plot, give wrapped content enough height. |
| E2 | long-text | Graph status text wraps at 200% and leaves controls readable and available within the shared frame. |
| E3 | loading | While a local Retry is in flight, retain its label and affected status, disable duplicate activation, and announce the busy state. |
| E3 | error | Use one local Retry per recoverable calculation failure and keep independently valid regions visible. |
| E3 | overflow | Keep status details and the Retry target within the documented shared component measure and allow height to grow. |
| E3 | long-text | The status title, recovery detail and Retry label remain readable at 200% in their existing roles. |
| E4 | empty | When astronomy is unsupported for a selected night, retain the date and show the affected operation’s local status. |
| E4 | loading | During a change of date, current-input pending states replace only superseded facts and date navigation stays available. |
| E4 | error | Keep date navigation and independent night data available when an astronomy result fails. Match the local explanation and recovery to the cause. |
| E4 | populated | Display supported night facts in their existing Forecast rows for the selected date. |
| E4 | partial | Preserve independently supported weather and astronomy facts. Whole-night claims require full input coverage. |
| E4 | overflow | Keep existing Forecast scrolling and allow local status text to reflow inside the night rows. |
| E4 | zero-one-many | Preserve night row order and spacing when zero, one or multiple independent facts become available. |
| E4 | long-text | At 200% text size, Forecast date labels and local availability text remain readable in chronological order. |

## Registry Safety

| Registry | Blocks used | Safety gate |
| --- | --- | --- |
| None | Existing repository components only | No registry or preset installation applies to the existing Astr system. |

## Checker Sign-Off

- [x] Dimension 1 Copywriting
- [x] Dimension 2 Visuals
- [x] Dimension 3 Color
- [x] Dimension 4 Typography
- [x] Dimension 5 Spacing
- [x] Dimension 6 Registry Safety
- [x] Dimension 7 Inventory Provenance

**Approval** 2026-12-02. Independent review passed all seven dimensions.
