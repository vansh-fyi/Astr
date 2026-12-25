---
phase: "17"
slug: "iss-tracking-in-objects"
status: approved
shadcn_initialized: false
preset: none
created: "2026-12-20"
---

# Phase 17 — UI Design Contract

This contract covers ISS-01 through ISS-04 and the CAT-06 Recents invariant. The Phase 17 discussion decisions D-01 through D-13, `docs/runtime-contracts.md`, and `website/AGENTS.md` govern the design.

## Design System

| Property | Value |
|---|---|
| Tool | Astr, the existing first-party design system |
| Preset | Existing Astr roles and night-vision overlay |
| Component library | Documented website components with matching Flutter mirrors |
| Icon library | Existing Astr `Glyph` vocabulary and corresponding Flutter icons |
| Font | Satoshi headings, values and component labels. Inter body prose through existing text roles. |

## Component Inventory

Enumerated by `rg --files website/content/components -g '*.mdx'` — 35 documented component pages — astr-website@0.1.0 — 2026-12-20.

This table identifies the existing components used by this phase. The documented catalogue remains the source for other components and variants.

| Component | Source and use |
|---|---|
| Screen, screen header and section heading | `AppScreen`, `AppScreenHeader`, `AppSectionHeader` in `website/src/components/app/app-foundations.tsx`. `AstrScreen`, `AstrScreenHeader`, `AstrSectionHeader` in `astr_screen.dart`. Reuse Objects detail navigation and section structure. |
| List row | `AppListRow` in `app-foundations.tsx` and `AstrListRow` in `astr_list.dart`. Use the shared row for a pass summary. Document any needed disclosure semantics, expanded content or layout variant before mirroring it. |
| Readout and readout grid | `AppReadout`, `AppReadoutGrid` in `app-foundations.tsx` and `AstrReadout`, `AstrReadoutGrid` in `astr_list.dart`. Use for next-pass and live-position values and placeholders. |
| Pill and spinner | `AppPill`, `AppSpinner` in `app-foundations.tsx` and `AstrPill`, `AstrSpinner` in `astr_widgets.dart`. Use a single shared reason pill for each affected region or one pill when the same cause affects the entire tracking section. |
| Button, press and focus | `AppButton` in `app-icons.tsx`, `AppHitTarget` in `app-foundations.tsx` and `AstrGlassButton`, `AstrPressable`, `AstrFocusRing`, `AstrHitTarget` in `astr_glass.dart`. Use the quiet outline control for showing or hiding all passes. |

## Spacing Scale

| Astr token | Usage |
|---|---|
| `f8` | Space within a row or between values and their annotations |
| `f13` | Row and readout inset where the shared component takes an inset |
| `f21` | Separation between next pass, live position, pass list and orbit metadata |
| `AstrSize.touchTarget` and `--spacing-f55` | Existing shared minimum touch target for each disclosure and list control |

`website/AGENTS.md` requires the existing Fibonacci scale in both implementations. Its component layouts, fixed type steps and liquid widths take precedence over the generic GSD spacing template. At narrow width or enlarged text, wrap or stack the values in reading order. Keep dates, units, directions, reasons and expanded details available without horizontal scrolling or truncation.

## Typography

| Role | Token | Weight | Leading |
|---|---|---|---|
| Supporting labels and annotations | Step −1, `AstrText.labelMd` | Satoshi 500 | 1.786 |
| Row titles and metric labels where the component uses the heading role | Step 0, `AstrText.heading` | Satoshi 500 | 1.618 |
| Body copy and explanatory sentences | Step 0, `AstrText.body` | Inter 400 | 1.618 |
| Main readout value | Step 1, `AstrText.title` | Satoshi 500 | 1.486 |

Inherited shared shell and component defaults remain governed by their pages. Use the complete type role, including its tracking and leading.

## Color

| Role | Astr token or role | Usage |
|---|---|---|
| Dominant ground (60%) | Space Grey 950 | Existing dark screen and surrounding negative space |
| Secondary surfaces (30%) | Shared Astr Space Grey glass material | Readout and row surfaces, with the documented sheen and fill |
| Accent budget (10%) | Deep Space 200 through existing roles | Focus rings, pressed feedback on the pass disclosure and list scope control, and their selected state if the shared primitive exposes one |
| Text | `AstrRoles.text` and `AstrRoles.muted` | Labels, times, values, directions and state explanations |

The split specifies visual emphasis. Source all colours, stops and opacity from the established components and role tokens. Use plain glass for surfaces. State, selection and focus are apparent from words, shape and position under the red overlay. Phase 17 introduces no destructive actions.

## Layout and Interaction

1. **Objects entry.** `ISS`, `International Space Station` and `NORAD 25544` open the same existing details route and canonical object and use one Recents slot across restarts. Show `International Space Station` in the header and `NORAD 25544` as identity metadata. The tracking content comes first below the header and uses the shared observer and instant. Keep the existing back destination and navigation.
2. **Next likely visible pass.** The primary visual anchor is the earliest remaining likely visible pass in the trusted window. Show `Viewing starts` with the site-local viewing start in either time mode whenever the start is known, along with the pass's maximum altitude and the compass direction at viewing start. Inside an active viewing interval, add `Viewing now` in current-time mode or `Viewing at selected time` in manual mode, and show the direction at the shared instant. When the viewing interval is clipped at its start and the start is unknown, show `--:--` with `Viewing already in progress at window start` and omit the start direction. If two viewing intervals occur in one pass, the hero uses the first interval still relevant to the selected instant. Preserve the one geometric row and describe the viewing intervals in its details.
3. **Position.** Display `Altitude`, `Azimuth`, and `Range` as a readout grid, with degrees, compass direction beside azimuth, and kilometres respectively. Use `Live position` in current-time mode and `Position at selected time` with date and time in manual mode. Live values update locally while the detail is visible. The orbit has its own refresh and the manual instant stays pinned. The readouts are available to assistive technology on demand. Avoid automatic announcements on each position tick.
4. **Upcoming passes.** Show `Predictions through {date and time}` for the actual end of the trusted interval using the deterministic minimum of the selected instant plus ten days, measured epoch-age limits and supported calculation coverage. Default to likely visible passes in chronological order. `Show all passes` adds other geometric passes below in their own chronological group labelled `Other passes`. `Show likely visible passes` returns to the default. Render the control only if other rows can be revealed or are shown. Revealing rows does not trigger a network request.
5. **Pass disclosure.** A collapsed row gives the local day and geometric start time, maximum altitude, and start-to-end compass direction, such as `SW to NE`. Show weather and any reason in the row. Expansion exposes local start, peak and end times and the direction at each available event, plus viewing intervals when they differ from geometric times. Format each event at its own UTC instant in the site's IANA zone. Disambiguate repeated local times by their offset and show the new date across local midnight. Preserve clipped bounds with the copy below and omit an unavailable event direction. Use stable pass identities for focus and expansion through same-input updates. When an expanded row is removed by the scope control, keep focus on that control.
6. **Orbit details.** Show `Orbit epoch {UTC date and time}` and `Fetched {UTC date and time}` separately, with the manoeuvre note. A usable saved orbit can populate results through refresh or offline use, for its qualified interval only. When the orbit changes, replace the predictions and position with data from the new orbit as one coherent state. A place, orbit or shared-time selection change invalidates dependent values for the old inputs immediately. Late results cannot overwrite the new selection. Preserve same-key usable data through a quiet refresh.

### Visibility and state rules

- The app returns a likely visible interval when the station is sunlit, geometric Sun altitude is at most −6°, and the pass reaches 10°. Use qualified interval evidence, including cases where illumination changes away from the geometric peak. Keep a below-10° pass in `Other passes` with `Very low`. Keep partly shadowed passes as single geometric rows and label the actual viewing interval separately from the geometric start, peak and end. Show `Visibility unknown` when darkness or illumination could not be evaluated and keep geometric results if those are valid. Keep weather separate from classification.
- Name the two visibility groups in text. A reason describes the actual failed condition or a combination. If sunlit and sufficiently dark intervals never coincide, use `Sunlight and darkness do not overlap`. If a pass is qualified and its cloud evidence is unknown, retain the classification and use `Weather unknown`. Forecast cloud cover is a percentage for the viewing period when available, otherwise the geometric peak for a pass without a viewing period. Use a `Brightness unknown` line for this feature. No magnitude or seeing guarantee is implied.
- A refused calculation keeps the ISS identity and uses `--:--` placeholders for affected measurements and times. Use the shared information pill with the corresponding spoken reason. A shared cause across next pass, position and passes appears once. A measured interval with zero passes is a successful answer, with an end time and the empty copy below. A supported position can coexist with unavailable predictions, and a supported geometric list can coexist with unknown visibility or weather.
- D-01 and D-02 gate publication on independent orbit qualification. D-05 and D-06 gate an observing site's verified height on supported datum and error evidence, for GPS and map-picked places, including same-site saved elevation offline. D-04 has no provider Retry control. Use the provider-stop copy for both the roughly 24-hour 500/503 recovery case and the until-update case. Resolve the policy question from Research before enabling silent live recovery. The UI does not promise a retry time. Existing runtime ownership and validated time bounds govern live and saved data.

## Copywriting Contract

| Element or state | Exact copy and placement |
|---|---|
| Header and primary section | `International Space Station`, `NORAD 25544`, `Next likely visible pass` |
| Live and manual section | `Live position` / `Position at selected time`. `Altitude`, `Azimuth`, `Range`. |
| Primary control and inverse | `Show all passes` / `Show likely visible passes` |
| Disclosure action | `Show pass details for {local date and time}` / `Hide pass details for {local date and time}` as the accessible name. Use a shared disclosure indicator and expose its expanded state. |
| Pass facts | `Pass starts`, `Peak`, `Pass ends`, `Maximum altitude`, `Viewing starts`, `Viewing ends`, `Direction` |
| Active viewing interval | `Viewing now` in current-time mode or `Viewing at selected time` in manual mode. Keep the known site-local `Viewing starts` time in both modes. If the start was clipped, show `--:--` with `Viewing already in progress at window start`. |
| Trust horizon | `Predictions through {local date and time}` |
| Loading | `--:--` placeholders, one shared spinner and one reason pill `Loading ISS data` in the affected region. A same-key refresh with usable values preserves the current readouts. |
| Qualified interval, zero geometric passes | `No passes in this prediction window` and the coverage line. |
| Only other passes | `No likely visible pass in this prediction window`. Keep the coverage line and `Show all passes`. |
| Failed visibility classification | `Visibility unknown`. If it affects the next-pass summary, use `--:--` with `Visibility could not be checked`. Keep a qualified geometric list available. |
| Reasons for other passes | `Very low`, `ISS in Earth’s shadow`, `Sky too bright`, `Sunlight and darkness do not overlap`, or `Visibility unknown` as appropriate. |
| Weather and brightness | `Forecast cloud cover {percent}%` or `Weather unknown`. `Brightness unknown` once in the pass section. |
| Clipped pass | `In progress at window start` or `Continues beyond predictions`. Display `--:--` for an unavailable crossing and expose the reason to assistive technology. |
| Missing verified height | `--:--` with one pill `Verified elevation needed`. Spoken detail `ISS position and passes need verified ground elevation for this place`. |
| Unsupported selected instant or date | `--:--` with `Date not supported`. Spoken detail `Choose a supported date to calculate ISS position and passes`. Reveal a known coverage limit through the same reason or coverage line. |
| Provisional limit in force (the station, owner decision 2026-12-25) | One quiet info pill under the next pass, once per build: `Provisional orbit accuracy \u00b7 Times are approximate`. Spoken: `Provisional orbit accuracy. Pass times are approximate. The orbit date is under Orbit details.` Never in a loading, refused or out-of-window state, never repeated under the position or the pass list. The orbit epoch, fetch time and manoeuvre note stay under Orbit details. |
| Missing, rejected or unqualified orbit | `--:--` with the applicable `Orbit data unavailable`, `Orbit data invalid` or `Orbit accuracy not yet verified`. A connection hint belongs only to a recoverable online miss. |
| Saved orbit past its validity | `--:--` with `Orbit data too old`. Keep the actual epoch and fetch time if available. |
| Offline | `Offline · Saved orbit` with eligible results. `--:--` with `Offline · No saved orbit` when the cache has no usable input. Spoken detail for a miss `Connect to get orbit data`. |
| Provider stopped or unavailable | `Orbit updates paused` with saved eligible values, or `--:--` with `Orbit updates paused` when values are unavailable. The words stay `Orbit updates paused` for a long-lived stop too: no update delivers a resume under the app's CelesTrak policy, so no sentence promises one. |
| Calculation failure | `--:--` with `ISS calculation unavailable`. Preserve independently valid sections. Expose the shared observer and time controls so the person can choose another supported place or date if the cause is input-specific. |
| Provenance and manoeuvres | `Orbit epoch {UTC date and time}`, `Fetched {UTC date and time}`, `Station manoeuvres can shift pass times.` |
| Destructive confirmation | No destructive action in the tracking panel. |

## Accessibility and Design Evidence

- Follow the shared focus and press contracts for all interactive elements. The reading and tab order is header, next pass, position, pass list, scope control at the end of the default group, then other passes and orbit details. Make each summary a single focusable disclosure. Its name includes the date and time and exposes its expansion state. Use the shared minimum hit target and respect reduced motion. Expand in place and preserve keyboard and screen-reader position on collapse.
- Speak degrees, kilometres, and compass directions in full. Include site timezone context for pass times. Make placeholder intent available in the accessible description. Use role or state announcements for an actual change to loading, unavailable or revealed rows, with quiet local position ticks.
- Document each changed component and state on its website component page with tokens, working React and Flutter examples, and both code tabs. Mirror any changed Flutter design components from `website/content/flutter/` to `lib/core/design/` byte for byte before using them in the app. Update `website/content/planets-sky.mdx` with the visibility contract and actual qualification status. Use pinned synthetic state examples while live qualification remains open.
- Execution evidence includes same-route alias/Recents, live versus pinned time, overlapping visibility and shadow transitions, zero passes versus refusal, unavailable weather, offline eligible/expired data, and observer/time race cases. Record Flutter analysis, targeted tests, website verification and actual screenshots at narrow and desktop widths. Review large text, focus, red overlay and reduced motion in the implemented views.


## UI Considerations

The GSD probe classified eight surfaces and raised 38 applicable considerations. The grouped rows below resolve them against the interaction and copy contracts.

| Category | Element(s) | Status | Resolution / Reason |
|---|---|---|---|
| loading, error | Objects navigation, next pass, position and pass list | ✅ covered | The existing route and ISS identity stay available during loading and failure. Each affected region uses the matching Copywriting Contract state. One pill explains a shared cause, and a same-input refresh preserves eligible values. |
| overflow, long-text | Objects header | ✅ covered | The title and NORAD metadata remain readable when narrow or enlarged, with the existing back control available. |
| empty, zero-one-many | Next-pass summary | ✅ covered | The summary shows one earliest remaining eligible viewing interval. If a qualified window has no eligible pass, it uses the corresponding empty copy, and an unchecked classification uses the separate unavailable state. |
| populated, partial | Next-pass summary | ✅ covered | The summary shows the known site-local viewing start and maximum altitude. Within the interval it shows the mode-specific status, and for an unknown clipped start it keeps the placeholder and reason without a fabricated direction. |
| populated, partial | Position readouts | ✅ covered | Altitude, azimuth with compass direction, and range occupy stable labelled slots. Valid position data remains visible when predictions, visibility or weather are unavailable. |
| empty, zero-one-many | Position readouts | ✅ covered | Missing, loading and refused position results keep three labelled placeholder slots and show the applicable reason. One valid position fills those same slots. |
| overflow, long-text | Next pass and position readouts | ✅ covered | Readouts wrap or stack in reading order with the full site-local times, labels, units and directions at narrow widths and enlarged text. |
| empty, zero-one-many | Upcoming passes | ✅ covered | A qualified zero shows the documented empty copy and horizon. A single pass uses the same row structure as many passes. The default group can be empty while other geometric passes remain available through the scope control. |
| populated, partial | Upcoming passes | ✅ covered | Likely visible and other geometric passes each appear chronologically with local time, altitude and direction. Clipped bounds, unknown weather and unknown visibility use their documented annotations and preserve qualified results. |
| loading, error | Scope control and disclosure | ✅ covered | During pending or refused data, controls without eligible rows are omitted. Same-input refresh preserves controls and expanded details belonging to usable rows. Expanding a pass or changing scope uses available local rows without requesting an orbit. |
| overflow, long-text | Pass list, scope control and disclosure | ✅ covered | Pass details, timestamps, reasons and accessible names remain complete at narrow widths and enlarged text without horizontal scrolling. Expanding and collapsing preserves focus, including when the scope control removes an expanded row. |
| overflow, long-text | Orbit details and status feedback | ✅ covered | The two UTC provenance fields, manoeuvre note and applicable status reason remain distinct and readable. Long reasons wrap and the full meaning is available to assistive technology. |

## Registry Safety

| Registry | Blocks used | Safety gate |
|---|---|---|
| First-party Astr source | Existing components and documented variants | No third-party registry or installation applies. |

## Checker Sign-Off

- [x] Dimension 1 Copywriting: PASS
- [x] Dimension 2 Visuals: PASS
- [x] Dimension 3 Color: PASS
- [x] Dimension 4 Typography: PASS
- [x] Dimension 5 Spacing: PASS
- [x] Dimension 6 Registry Safety: PASS
- [x] Dimension 7 Inventory Provenance: PASS

**Approved by the independent UI-SPEC checker on 2026-12-20.**
