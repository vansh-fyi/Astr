# Phase 13: Air quality in sky state and Atmospherics - Context

**Gathered:** 2026-12-08
**Status:** Ready for planning

<domain>
## Phase Boundary

Add validated aerosol-aware sky state and an independent AQI presentation for the selected observer. Open-Meteo air-quality data (AQI and AOD550) is fetched for the shared place/time; a documented, independently assessed aerosol model affects transparency, sky state and the usable/best-window assessment in moon-up and moon-down cases; the cloud-cover bar gains a named-standard AQI badge; Atmospherics gains an AQI readout with an aerosol explanation. The baseline light-pollution zone stays fixed. Requirements: AIR-01 to AIR-05.

</domain>

<decisions>
## Implementation Decisions

### AQI standard and badge
- **D-01:** Show **US AQI** (Open-Meteo `us_aqi`, 0-500) and name it explicitly in the badge, the Atmospherics readout and the docs. No per-region switching and no European AQI in this phase. Resolves the "which standard" choice in `docs/air-quality-sky-state-plan.md`. — **Reversibility:** costly — the standard name, category bands and colours appear in the website component docs, Flutter mirror, tests and cached field names; switching needs all of them and a cache migration.
- **D-02:** The cloud-bar badge **always shows the value** with the standard named, e.g. "US AQI 42", with a category tint. It does not hide when air is good. The cloud percentage and track keep their original meaning and layout.
- **D-03:** Badge states are independent of cloud state: loading (skeleton pill), data, stale (labelled), unavailable. Unavailable follows the owner rule: the cell shows `--` and one (i) pill below explains in short plain copy. Support narrow layouts, large text, screen readers and red mode (existing pill/text/state components and tokens only, no one-off UI).

### Missing AOD behaviour
- **D-04:** When AOD550 is missing, **compute with a disclosed default**: use the documented assumed AOD (the synthesis doc's proposal is 0.05), mark the sky-state result **partial**, and say so in Atmospherics and wherever the verdict is shown. Missing AOD is never silently clean air and never zero. The default value stays a proposal until the validation in D-09 accepts it.
- **D-05:** Missing AQI and missing AOD are independent states. A missing AQI hides only the badge/readout (shown as unavailable); a missing AOD changes only the sky state's partial disclosure.

### Aerosol model
- **D-06:** AOD550 enters the model through **both extinction and scattered moonlight**: raising `k_V` (dimming stars) and feeding the same `k` into the Krisciunas-Schaefer moonlight term, so moon-up nights respond. The baseline atmosphere must be fixed explicitly so attenuation is never counted twice (the current `SkyVerdictCalculator` calls `extinctionKV` without AOD, leaving it at 0). Thresholds, cause rules (for example when haze becomes the displayed limiting cause) and any empirical mapping remain proposals until documented and validated.
- **D-07:** **AQI is display-only.** It is shown as a number with its named standard and category and never enters the sky-state model: no AQI-to-optical-depth mapping, no zone multiplier, no derived metric. Only AOD550 drives transparency, sky state and the best window. Owner decision 2026-12-08. — **Reversibility:** reversible — adding a mapping later is new work and does not change the display.

### Fetch, cache and refresh
- **D-08:** Air quality is a **separate source and repository** returning the common envelope, beside weather, keyed by place, covering the same today ±2 local days window as weather. One deduplicated request per place and hour, provider backoff, bounded storage, generation/ownership-safe late writes, UTC-instant alignment honouring the selected timezone and manual date. Validate units, timestamps, bounds and grid identity; never substitute zero for missing pollution.
- **D-08a:** A cached hour is usable **only when it covers the selected hour**. A failed refresh keeps it, labelled stale with its freshness time. Hours outside the cache show `--` plus the (i) pill and never borrow a nearby hour. Never show a previous place's AQI under a new place. Retention beyond the window is for the researcher to set from CAMS cadence and Open-Meteo/CAMS terms.

### Validation evidence
- **D-09:** The aerosol model is adopted only when it passes a **published reference check plus regression cases**: a cited extinction/AOD reference (for example the IAC Roque de los Muchachos check already in the synthesis doc), plus clear/hazy and moon-up/moon-down vectors kept consistent across the Python, Dart and TypeScript implementations. Unverified constants stay labelled unverified. Measured sky data (SQM/station) is not required by this phase, though the researcher may cite it.

### Owner decision: no AQI-derived metric (added during discussion)
- **D-10:** The owner first asked for research toward an AQI-linked metric, then decided (2026-12-08) to **keep AQI as a plain number and not fudge it into the model** (see D-07). Research scope is therefore limited to AOD550: the derivation and citations for how AOD enters extinction and moonlight (D-06) are published on the website sky-science docs (`website/content/sky-science.mdx`, `sky-brightness.mdx`, `weather-clouds.mdx` as appropriate) and mirrored into `docs/astr_sky_synthesis.md` and `docs/air-quality-sky-state-plan.md`. The docs should state that AQI is a health index shown for information and is not used in the sky calculation.

### Claude's Discretion
- Retention period and cache budget (within D-08/D-08a and provider terms), Open-Meteo attribution wording, category colour mapping within existing tokens, repository/provider naming within conventions (`I` prefix, `Either<Failure, T>`/`DataEnvelope`), Atmospherics readout layout using existing shared components, and fixture selection for regression vectors.

</decisions>

<canonical_refs>
## Canonical References

**Downstream agents MUST read these before planning or implementing.**

### Requirements and plan
- `.planning/ROADMAP.md` (Phase 13) - goal, five success criteria, documentation and code scope, step acceptance
- `.planning/REQUIREMENTS.md` - AIR-01 to AIR-05
- `docs/air-quality-sky-state-plan.md` - owner clarification (2026-10-30), work sequence, choices to settle
- `docs/astr_sky_synthesis.md` §3-§7 - inputs, Krisciunas-Schaefer moonlight, extinction `k_V`, darkness, usable/best-window proposals
- `docs/runtime-contracts.md` - common data envelope, `ObserverInputKey`/`CurrentInput<T>`, weather eligibility, Atmospherics sheet inputs, forecast rows
- `docs/twilight-model-research.md` - research findings referenced by the plan

### Website (website-first component and science docs)
- `website/content/sky-science.mdx`, `website/content/sky-brightness.mdx`, `website/content/weather-clouds.mdx`, `website/content/sky-states.mdx` - science and cloud-bar/state pages to extend
- `website/content/components/` and `website/content/flutter/` - component contracts and Flutter mirrors (cloud bar, pills, state components)

### External
- [Open-Meteo Air Quality API](https://open-meteo.com/en/docs/air-quality-api) - variables, units, CAMS domains, terms
- [IAC atmospheric extinction and AOD](https://iac.es/en/observatorios-de-canarias/sky-quality/sky-quality-parameters/atmospheric-extinction-and-aerosol-optical-depth) - existing whole-formula check
- Krisciunas & Schaefer (1991), PASP 103, 1033 - moonlight model already in use

### Prior phase context
- `.planning/phases/11-astronomy-contract-completion/11-CONTEXT.md`, `.planning/phases/12-catalogue-source-feasibility-and-repository-contracts/12-CONTEXT.md` - conventions for provenance, typed outcomes, unsupported-date handling

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- `lib/core/utils/astr_sky_model.dart`: `extinctionKV({aod550, elevationM})` already accepts AOD; `pressureRatio`, moonlight term.
- `lib/features/dashboard/domain/logic/sky_verdict.dart` (`SkyVerdictCalculator`): line ~93 calls `extinctionKV(elevationM: ...)` without AOD; the integration point.
- `lib/features/dashboard/presentation/widgets/conditions_card.dart` and `lib/core/design/astr_widgets.dart`: cloud bar with `AstrCloudBarState` (data/error/loading) and `onCloudRetry`; extend with an optional AQI badge.
- `lib/features/dashboard/data/datasources/open_meteo_weather_service.dart`, `data/repositories/cached_weather_repository.dart`, `weather_repository_impl.dart`: pattern for a parallel air-quality service/repository/cache.
- `lib/features/dashboard/presentation/providers/sky_verdict_provider.dart`, `home_facts_provider.dart`: where air quality joins the shared place/time inputs.

### Established Patterns
- Typed envelopes and keyed providers (`ObserverInputKey`, `CurrentInput<T>`, `weatherInputStateProvider`); unknown values are null, never synthetic zero.
- Unavailable values show `--` plus one (i) pill; partial results disclose the limit.
- Website docs first, then the shared Flutter component, then the screen; Python/Dart/TypeScript scientific implementations and reference vectors stay in step.

### Integration Points
- Sky-state inputs (verdict, usable hours, best window) in Home, Forecast and Atmospherics; Atmospherics sheet readouts.
- Tests: `test/core/utils/astr_sky_model_test.dart`, `test/features/dashboard/domain/logic/sky_verdict_test.dart`.

</code_context>

<specifics>
## Specific Ideas

- Badge text format like "US AQI 42" with a category tint.
- Owner wants the sky-science docs to make the AOD derivation and citations legible to any visitor, and to say plainly that AQI is display-only.

</specifics>

<deferred>
## Deferred Ideas

- European AQI or per-region AQI switching, a possible later phase.
- Measured sky-brightness (SQM/station) validation of the aerosol model, as an optional strengthening beyond D-09.
- Twilight sky-colour prediction and ISS remain separate (unchanged from the owner clarification).

</deferred>

---

*Phase: 13-Air quality in sky state and Atmospherics*
*Context gathered: 2026-12-08*
