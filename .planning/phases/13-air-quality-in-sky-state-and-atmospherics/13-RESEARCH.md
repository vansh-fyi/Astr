# Phase 13: Air quality in sky state and Atmospherics - Research

**Researched:** 2026-12-08
**Domain:** Open-Meteo/CAMS air-quality data integration (Dart/Flutter data layer), an aerosol extension of the Krisciunas-Schaefer sky model (Python/Dart/TypeScript references), and a website-first AQI badge/readout (React/TypeScript + Flutter mirror)
**Confidence:** MEDIUM overall. HIGH for the API facts (probed live this session) and the in-repo integration points (files read this session). MEDIUM for the model derivation (algebra and numerics are verified here; the physical constants and the validity range of the moonlight fit at high extinction are not).

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- **D-01:** Show **US AQI** (Open-Meteo `us_aqi`, 0-500) and name it explicitly in the badge, the Atmospherics readout and the docs. No per-region switching and no European AQI in this phase. Resolves the "which standard" choice in `docs/air-quality-sky-state-plan.md`. Reversibility: costly (standard name, category bands and colours appear in website component docs, Flutter mirror, tests and cached field names; switching needs all of them and a cache migration).
- **D-02:** The cloud-bar badge **always shows the value** with the standard named, e.g. "US AQI 42", with a category tint. It does not hide when air is good. The cloud percentage and track keep their original meaning and layout.
- **D-03:** Badge states are independent of cloud state: loading (skeleton pill), data, stale (labelled), unavailable. Unavailable follows the owner rule: the cell shows `--` and one (i) pill below explains in short plain copy. Support narrow layouts, large text, screen readers and red mode (existing pill/text/state components and tokens only, no one-off UI).
- **D-04:** When AOD550 is missing, **compute with a disclosed default**: use the documented assumed AOD (the synthesis doc's proposal is 0.05), mark the sky-state result **partial**, and say so in Atmospherics and wherever the verdict is shown. Missing AOD is never silently clean air and never zero. The default value stays a proposal until the validation in D-09 accepts it.
- **D-05:** Missing AQI and missing AOD are independent states. A missing AQI hides only the badge/readout (shown as unavailable); a missing AOD changes only the sky state's partial disclosure.
- **D-06:** AOD550 enters the model through **both extinction and scattered moonlight**: raising `k_V` (dimming stars) and feeding the same `k` into the Krisciunas-Schaefer moonlight term, so moon-up nights respond. The baseline atmosphere must be fixed explicitly so attenuation is never counted twice (the current `SkyVerdictCalculator` calls `extinctionKV` without AOD, leaving it at 0). Thresholds, cause rules (for example when haze becomes the displayed limiting cause) and any empirical mapping remain proposals until documented and validated.
- **D-07:** **AQI is display-only.** It is shown as a number with its named standard and category and never enters the sky-state model: no AQI-to-optical-depth mapping, no zone multiplier, no derived metric. Only AOD550 drives transparency, sky state and the best window. Owner decision 2026-12-08. Reversibility: reversible.
- **D-08:** Air quality is a **separate source and repository** returning the common envelope, beside weather, keyed by place, covering the same today +/-2 local days window as weather. One deduplicated request per place and hour, provider backoff, bounded storage, generation/ownership-safe late writes, UTC-instant alignment honouring the selected timezone and manual date. Validate units, timestamps, bounds and grid identity; never substitute zero for missing pollution.
- **D-08a:** A cached hour is usable **only when it covers the selected hour**. A failed refresh keeps it, labelled stale with its freshness time. Hours outside the cache show `--` plus the (i) pill and never borrow a nearby hour. Never show a previous place's AQI under a new place. Retention beyond the window is for the researcher to set from CAMS cadence and Open-Meteo/CAMS terms.
- **D-09:** The aerosol model is adopted only when it passes a **published reference check plus regression cases**: a cited extinction/AOD reference (for example the IAC Roque de los Muchachos check already in the synthesis doc), plus clear/hazy and moon-up/moon-down vectors kept consistent across the Python, Dart and TypeScript implementations. Unverified constants stay labelled unverified. Measured sky data (SQM/station) is not required by this phase, though the researcher may cite it.
- **D-10:** The owner first asked for research toward an AQI-linked metric, then decided (2026-12-08) to **keep AQI as a plain number and not fudge it into the model**. Research scope is limited to AOD550: the derivation and citations for how AOD enters extinction and moonlight (D-06) are published on the website sky-science docs (`website/content/sky-science.mdx`, `sky-brightness.mdx`, `weather-clouds.mdx` as appropriate) and mirrored into `docs/astr_sky_synthesis.md` and `docs/air-quality-sky-state-plan.md`. The docs should state that AQI is a health index shown for information and is not used in the sky calculation.

### Claude's Discretion
Retention period and cache budget (within D-08/D-08a and provider terms), Open-Meteo attribution wording, category colour mapping within existing tokens, repository/provider naming within conventions (`I` prefix, `Either<Failure, T>`/`DataEnvelope`), Atmospherics readout layout using existing shared components, and fixture selection for regression vectors.

### Deferred Ideas (OUT OF SCOPE)
- European AQI or per-region AQI switching, a possible later phase.
- Measured sky-brightness (SQM/station) validation of the aerosol model, as an optional strengthening beyond D-09.
- Twilight sky-colour prediction and ISS remain separate (unchanged from the owner clarification).
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| AIR-01 | Open-Meteo air-quality data for the shared selected place and instant, validated hourly AQI/AOD fields, units, grid identity and provenance; AQI standard named | "Open-Meteo API facts" (request contract, units `USAQI` and empty-string AOD, grid snapping, domain pin), "Validation rules" |
| AIR-02 | Deduplicated, bounded requests with backoff, scientifically applicable retention, stale offline recovery, generation-safe writes; missing AQI and AOD independent | "Cache, retention and refresh", "Architecture Patterns" (per-field hour model, epoch ownership, shared static backoff helpers) |
| AIR-03 | Documented, validated AOD550 model across moon-up/moon-down, baseline zone unchanged, AQI not optical depth | "Aerosol model (proposal)", sensitivity tables, candidate reference vectors, baseline/double-counting analysis |
| AIR-04 | Accessible AQI badge in the cloud-cover bar with independent loading/stale/unavailable states; cloud meaning unchanged | "UI integration", component pipeline, existing `AstrPill`/`AstrDataState`/`AstrReadout` |
| AIR-05 | Atmospherics shows AQI value, standard/category, valid time, source/freshness and aerosol explanation; missing aerosol disclosed as partial | "UI integration", partial-disclosure gap in the hero (finding P8) |
</phase_requirements>

## Summary

The data side is a small, well-understood extension of the weather pattern; the science side is where the real decisions sit. Live probes of the public Open-Meteo air-quality API this session established four facts that change the plan. (1) `domains=cams_europe` returns **no aerosol optical depth at all** (all 120 hours null at London), while `domains=cams_global` returns both fields with no nulls over a `past_days=3, forecast_days=4` window in three time zones; the default `domains=auto` returns AQI that matches the Europe-domain range and AOD that matches the global-domain range, so it mixes two models per response. The response does not say which model produced a value, so the request must pin `domains=cams_global` for a single, attributable provenance. (2) The `aerosol_optical_depth` unit string is the empty string and the `us_aqi` unit is `USAQI`; a unit validator that expects a non-empty AOD unit would reject every response. (3) The returned coordinates snap to a 0.1 degree grid in every probe, and the response carries no model or grid-ID field, so grid identity is the returned latitude/longitude plus the pinned domain. (4) Beyond the forecast edge, values become `null` independently per field, which maps directly onto D-05.

On the science, today's `SkyVerdictCalculator` uses `k_V` only inside the moonlight term (`extinctionKV(elevationM: ...)` with AOD 0); **starlight extinction does not enter `NELM_eff` or `usable` at all**, so D-06's "dimming stars" half does not exist yet and must be added, not merely threaded. The recommended derivation: keep `SQM_eff` as the physical sky brightness (an SQM meter does not read dimmer because of extinction), subtract the aerosol excess over a fixed reference atmosphere from the limiting magnitude (`loss = 1.0857 * max(AOD - AOD_ref, 0)` at the zenith, `AOD_ref = 0.05`), and express that loss for the state ladder as a "transparency-equivalent" total ratio by inverting the existing NELM relation. This reuses the zone ladder, `why`, `usable` and `utility` unchanged. Moonlight takes the real `k_V` (AOD included) with the baseline moved from AOD 0 to AOD_ref, which raises existing moon-up `b_moon` by about 33 percent at a high full moon (45.2 to 60.6 natural units at 70 degrees); this is a visible, documented baseline shift, not a bug. The excess-over-reference formulation is what prevents double counting: the zone definition says "clear night with a standard atmosphere", and the NELM fit is empirical over real observers, so absolute AOD would count the baseline aerosol twice. The 0.05 default is defensible as a **clean-air reference**, not as a typical value, and the IAC check supports the formula only at AOD 0.03.

**Primary recommendation:** Build `OpenMeteoAirQualityService` + `CachedAirQualityRepository` as a sibling of the weather pair (own Hive box reusing `WeatherCacheEntry`, per-field nullable hours, `domains=cams_global`, shared static backoff helpers), add the aerosol term to the Python/Dart/TypeScript sky references with new shared vectors first, then thread `aod550` per hour through `SkyHourInput` with a "defaulted hours" disclosure that Home and Atmospherics both show, and document everything website-first (cloud-bar page extension and one shared `AstrAqiBadge`) before any screen change.

## Architectural Responsibility Map

| Capability | Primary Tier | Secondary Tier | Rationale |
|------------|-------------|----------------|-----------|
| Fetch AQI/AOD hours, validate, cache, backoff | Data layer (`lib/features/dashboard/data`) | Domain interface (`IAirQualitySource`) | Same ownership as weather; datasource throws, repository wraps in `DataEnvelope`/`FailureReason` (CLAUDE.md error-handling rule) |
| Eligibility/window decision (which hours may be used) | Presentation providers (`CurrentInput<T>` keyed by `ObserverInputKey`) | Domain helper (like `WeatherGuidanceEligibility`) | Contract in runtime-contracts: keyed projection, never a second state vocabulary |
| Aerosol physics (loss, equivalent ratio, k with AOD) | Domain/core model (`lib/core/utils/astr_sky_model.dart`) with Python + TypeScript twins | `SkyVerdictCalculator` (pure) | Pure functions with shared vectors; no I/O |
| Partial/defaulted-AOD disclosure | Domain (`SkyVerdict` carries the facts) | Presentation (hero, Atmospherics) | The calculator knows which hours were defaulted; screens only word it |
| AQI badge and AQI readout | Shared design system (website doc, then `lib/core/design`) | Screen composition (`ConditionsCard`, `AtmosphericsSheet`) | Owner pipeline: website component page, app design system, then screen |
| Attribution and licence text | NOTICE + website sky-science "Data and licences" + in-app link beside data | SHIP-02 verification | Open-Meteo CC BY 4.0 requires a link next to displayed data |
| AQI category/colour | Design system tokens | — | Existing tones only; meaning never by hue alone (red mode) |

## Project Constraints (from CLAUDE.md)

- Flutter/Dart, Riverpod (`flutter_riverpod`, `riverpod_annotation`), GoRouter, Open-Meteo for weather: no stack change. Zone data on Cloudflare Worker: **do not call it or any production endpoint of this project from research or tests** (owner constraint).
- Repository methods return `Future<Either<Failure, T>>` or `DataEnvelope`; datasource layer throws raw exceptions, repository wraps in typed `Failure`/`FailureReason`. `AsyncValue.guard()` for async notifier builds.
- Naming: `I` prefix interfaces (`IAirQualitySource`), `_impl` suffix for implementations, `Fake*`/`Mock*` test doubles, `t` prefix for fixtures, private constants `_k...`, test files mirror source paths and end `_test.dart`.
- Strict analysis (`strict-casts`, `strict-inference`, `strict-raw-types`); single quotes; `prefer_final_locals`; doc comments `///` on public API; spec IDs in comments (`// AIR-03`).
- Codegen: `riverpod_generator`, `freezed`, `hive_ce_generator`, `json_serializable` via `dart run build_runner build`. Prefer plain `Provider`/`FutureProvider` as the surrounding dashboard providers do (verified: `weather_provider.dart` and `sky_verdict_provider.dart` use plain providers), and reuse `WeatherCacheEntry` so no new Hive adapter or typeId is needed.
- GSD enforcement: work enters through GSD commands; app and website changes are separate scoped commits; never stage `.planning` or root `CLAUDE.md` (REQUIREMENTS DoD item 9).
- `website/AGENTS.md` prime rules: every colour is one of the 66 stops, every length is a Fibonacci token, every font size a type step, use the documented component, meaning never by hue alone (red night-vision overlay), tones named by colour name, code on a page is read from the source file (never pasted), `npm run check` is a stop sign, report real results (a step not run is reported as not run).
- Owner memory: makeover rules are the authority (docs/website over existing code); new components go website docs, then app design system, then screen; unavailable values show `--` in the cell plus one (i) info pill below in short plain copy; retry is a tiny icon beside the pill and shows exactly the Loading variant until it settles; check cost before production calls.
- Project skills: none found (`.claude/skills` etc. absent). `docs/next-steps.md` marks `DarknessCalculator`, `QualitativeConditionService`, `prime_view_calculator` as **Replace**: do not invest in them (see finding P9).

## Standard Stack

### Core
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| `dio` | ^5.8.0+1 (already in `pubspec.yaml`) | HTTP for the air-quality datasource | Same client as `OpenMeteoWeatherService`; `dioProvider` exists in `weather_repository_impl.dart` [VERIFIED: CLAUDE.md stack list; weather_repository_impl.dart:26-32 via grep] |
| `hive_ce` | ^2.11.1 (existing) | Bounded local cache box | `initHive()` already opens `weatherCache` as `Box<WeatherCacheEntry>`; a second box of the same entry type needs no adapter [VERIFIED: lib/hive/hive.dart:17] |
| `fpdart` | ^1.1.0 (existing) | `Either<Failure, T>` at repository boundaries | Project convention |
| `flutter_riverpod` | ^2.6.1 (existing) | Keyed providers (`CurrentInput<T>`, `settledForKey`) | Project convention |
| `flutter_test`, `mocktail`/`mockito` | existing | Dart tests | Existing test infrastructure |
| Python `unittest` | stdlib (Python 3.14.6 present) | `scripts/test_astr_sky.py` reference tests | Existing |
| React 19.2.8 / Next 16.3.5 / TypeScript 5 | per `website/package.json` | Website component + TS sky port | Existing (read `website/node_modules/next/dist/docs/` before touching Next APIs, per `website/AGENTS.md`) |

### Supporting
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| `AstrPill` (`info:`, `compact:`, `quiet:`) | in `astr_widgets.dart` | Badge body and the (i) explanation pill | AQI badge, unavailable statement [VERIFIED: website/content/flutter/astr_widgets.dart:601-640] |
| `AstrDataState` (`data, stale, loading, unavailable`) | in `astr_widgets.dart` | Badge/readout state vocabulary | Reuse as-is [VERIFIED: astr_widgets.dart:18 `enum AstrDataState { data, stale, loading, unavailable }`] |
| `AstrReadout` (`badge`, `detail`, `state`) | `astr_list.dart` | Atmospherics AQI readout cell | Readout with value, category, freshness [VERIFIED: astr_list.dart:402-450] |
| `AstrSpinner`, `AstrStatus`, `AstrBusyAction` | `astr_widgets.dart`, `astr_feedback.dart` | Loading and Retry | Retry shows exactly the Loading variant (owner decision 2026-12-04, runtime-contracts) |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| `domains=cams_global` pin | `domains=auto` (default) | `auto` gives 0.1 degree AQI over Europe but mixes models per variable and the response never names the model; AOD is absent from `cams_europe`. Provenance and "grid identity" become ambiguous. Pin global; revisit only if the owner wants Europe-resolution AQI (open question OQ1). |
| New `AirQualityCacheEntry` Hive type | Reuse `WeatherCacheEntry` in a new box `airQualityCache` | Reuse avoids a typeId, adapter and build_runner step; the entry is a generic keyed JSON blob (`jsonData`, `fetchedAt`, `cacheKey`). |
| Store hours in the weather entry | Separate repository/box | Locked by D-08 (separate source/repository); also lets AQ fail independently of weather. |
| Extract a shared "keyed refresh" base class from `CachedWeatherRepository` | Copy the proven pattern into the new class and call its `static` helpers | Refactoring working weather code mid-makeover adds risk; reuse `CachedWeatherRepository.retryWait`, `isTransportFailure`, `transportRetrySeconds` (all `static`, verified) instead. |

**Installation:** none. No new packages are installed by this phase (Dart, Python and website dependencies are all existing).

**Version verification:** not applicable (no new packages). Runtime versions present: Flutter 3.35.1, Dart 3.9.0, Node v25.8.2, npm 11.11.1, Python 3.14.6 [VERIFIED: shell probes this session].

## Package Legitimacy Audit

No external packages are recommended or installed by this phase, so the Package Legitimacy Gate is not applicable.

| Package | Registry | Age | Downloads | Source Repo | Verdict | Disposition |
|---------|----------|-----|-----------|-------------|---------|-------------|
| (none) | — | — | — | — | — | — |

**Packages removed due to [SLOP] verdict:** none
**Packages flagged as suspicious [SUS]:** none

## Open-Meteo API facts (request contract)

All rows below were observed against `https://air-quality-api.open-meteo.com/v1/air-quality` on 2026-12-08 with a handful of small public calls (no project endpoint was called), or taken from the cited Open-Meteo pages.

| Item | Finding | Tag |
|------|---------|-----|
| Endpoint | `https://air-quality-api.open-meteo.com/v1/air-quality` (a different host from weather's `api.open-meteo.com/v1`; add `_directAirQualityBaseUrl` to `ApiConfig`; keep `useProxy` false) | [VERIFIED: live probe; ApiConfig read this session, `_directWeatherBaseUrl = 'https://api.open-meteo.com/v1'`] |
| Variables | `us_aqi`: "consolidated us_aqi returns the maximum of all individual indices"; `aerosol_optical_depth`: "Aerosol optical depth at 550 nm of the entire atmosphere to indicate haze" (dimensionless) | [CITED: open-meteo.com/en/docs/air-quality-api] |
| Units in response | `"hourly_units":{"time":"iso8601","us_aqi":"USAQI","aerosol_optical_depth":""}`; with `timeformat=unixtime` the time unit reads `"unixtime"`. **The AOD unit is the empty string.** | [VERIFIED: live probe] |
| Request used by the probes | `hourly=us_aqi,aerosol_optical_depth&past_days=3&forecast_days=4&timezone=auto&timeformat=unixtime&domains=cams_global` returned HTTP 200 with 168 hourly rows, step 3600 s, zero nulls in London, Auckland (UTC+13) and Honolulu (UTC-10) | [VERIFIED: live probe] |
| `domains=cams_europe` | London: HTTP 200, `us_aqi` populated (23-79), **`aerosol_optical_depth` null in all 120 hours**. Canary Islands: HTTP 400 `{"reason":"No data is available for this location","error":true}` | [VERIFIED: live probe] |
| `domains=auto` (default) | London: AQI range 23-79 (equals Europe-domain range), AOD range 0.05-0.30 (equals global-domain range): per-variable mixing of two models. The response never reports the model. | [VERIFIED: live probe; the "mixing" is an inference from the equal ranges] |
| `domains=cams_global` vs Europe AQI at London | AQI range 22-105 (global) vs 23-79 (Europe): the 45 km global AQI is coarser and spikier | [VERIFIED: live probe] |
| Grid identity | Returned coordinates snap to 0.1 degree in every probe (51.53,-0.17 returned 51.5,-0.19999886; 28.76,-17.89 returned 28.800003,-17.899994; -77.85,166.67 returned -77.8,166.70001). The response also carries `elevation` (Open-Meteo DEM, e.g. 2204.0 m at the Canary probe) and `utc_offset_seconds`/`timezone`. No model or grid-ID field exists. | [VERIFIED: live probe] |
| Docs-stated models | CAMS Europe 0.1 degree (~11 km), 4 days, updated every 24 h; CAMS Global 0.4 degree (~45 km), 5 days, updated every 12 h | [CITED: open-meteo.com/en/docs/air-quality-api] |
| Native time step | The owner's own `website/content/weather-clouds.mdx` says "haze and Saharan dust, 0.4 degree grid, every 3 hours globally"; hourly values are presumably interpolated by Open-Meteo | [CITED: website/content/weather-clouds.mdx:118]; interpolation [ASSUMED] |
| Coverage edge | With `past_days=3&forecast_days=5` on `auto`, hours from index 181 of 192 onward were null (`us_aqi` 10 nulls, AOD 11 nulls): values go null **independently per field** past the forecast edge. `forecast_days=4` stays inside coverage. | [VERIFIED: live probe] |
| Parameter limits | `past_days` 0-92, `forecast_days` 0-7 (default 5), `cell_selection` nearest/land(default)/sea, any IANA `timezone` or `auto` | [CITED: open-meteo.com/en/docs/air-quality-api] |
| US AQI definition | Computed per pollutant (O3, PM2.5, PM10, CO, SO2, NO2); PM uses a rolling 24 h average, CO 8 h, so an hourly value is not an instantaneous reading | [CITED: open-meteo.com/en/docs/air-quality-api] |
| US AQI categories | Good 0-50, Moderate 51-100, Unhealthy for Sensitive Groups 101-150, Unhealthy 151-200, Very Unhealthy 201-300, Hazardous 301+ (official colours green, yellow, orange, red, purple, maroon). AirNow's page itself states "301 and higher"; the 0-500 scale cap is Open-Meteo/EPA convention | [CITED: airnow.gov/aqi/aqi-basics/] |
| Errors | Invalid variable returns HTTP 400 with `{"error":true,"reason":"..."}`; treat a 400 as `unsupportedRequest` (no Retry), 429 as `rateLimited`, 5xx as `providerUnavailable`, anything unparsable as `malformedResponse` | [VERIFIED: live probe for 400 bodies]; 429/5xx mapping follows the weather pattern |
| Terms | Free API: CC BY 4.0, non-commercial only; limits 600 per minute, 5,000 per hour, fewer than 10,000 calls per day | [CITED: open-meteo.com/en/terms] |
| Attribution | Air-quality docs: "All users of Open-Meteo data must provide a clear attribution to CAMS ENSEMBLE data provider as well as a reference to Open-Meteo." Licence page: "You must include a link next to any location Open-Meteo data are displayed." | [CITED: open-meteo.com/en/docs/air-quality-api; open-meteo.com/en/licence] |

### Request the repository should send (recommendation)

`hourly=us_aqi,aerosol_optical_depth`, `domains=cams_global`, `past_days=3`, `forecast_days=4`, `timezone=auto`, `timeformat=unixtime`. This mirrors the weather request (guard days around the `weatherWindow` of local midnight minus 2 days to local midnight plus 3 days) and a single request per place covers the full 5-local-day window in all three probed zones. [VERIFIED: probes; mirrors `getHourlyForecast` in open_meteo_weather_service.dart]

### Validation rules (AIR-01)

Mirror the weather service's validator and keep every field independent:

- HTTP 200 and a JSON map; `latitude`/`longitude` finite and within +/-90 / +/-180 (no grid identity means `FormatException('Air-quality response has no grid identity')`).
- `hourly_units['us_aqi'] == 'USAQI'` and `hourly_units['aerosol_optical_depth']` is the empty string; any other unit string rejects the field (never silently reinterpret units). A missing `hourly_units` entry rejects the field.
- `hourly.time` is a strictly increasing list of `int` unix seconds, each exactly on an hour (`% 3600 == 0`), every array the same length.
- `us_aqi`: finite `num`, 0 to 500 inclusive, rounded to `int`. `aerosol_optical_depth`: finite `num`, `>= 0`, and an upper plausibility bound (proposal 5.0, [ASSUMED]); out-of-range or non-finite becomes `null` for that field only.
- An hour with both fields null is a gap and is dropped; an hour with one field keeps it. **Never** substitute 0 for either (D-08, D-05).
- Provenance: `provider: 'open-meteo-air-quality'`, `modelVersion: 'cams_global'` (the pinned domain), `upstreamId: '<lat>:<lon>'` of the returned grid, `fetchedAt` in UTC, `coveredFrom/Until` from the retained hours.

## Cache, retention and refresh (AIR-02, D-08a)

| Decision | Recommendation | Basis |
|----------|----------------|-------|
| Storage | New Hive box `airQualityCache` opened in `initHive()`, entries `WeatherCacheEntry` with key `aq_v1_hours_<locationKey>` and a metadata key; payload JSON `{provider, schema, model, fetchedAt, grid{lat,lon}, hours[{time, aqi, aod}]}` with nullable `aqi`/`aod` | `initHive` is a **required** bootstrap step, so a failing extra `openBox` blocks startup: keep it to one line beside `weatherCache` [VERIFIED: hive.dart:14-18; runtime-contracts bootstrap table] |
| Which places are retained | Read the weather repository's `eligibleLocations` (selected plus two recent extras, six elapsed days) instead of duplicating visit bookkeeping; prune the AQ box when weather prunes | One owner of "which places are retained"; `eligibleLocations` verified at cached_weather_repository.dart:90-98 |
| Hours retained | Exactly the `weatherWindow` (local midnight of today minus 2 days up to local midnight of today plus 3 days). Nothing beyond it. | D-08; forecast hours older than the window cannot be selected (date picker is limited to +/-10 days but weather coverage, and so guidance, is +/-2), and CAMS runs supersede older forecasts every 12 h, so there is no scientific value in keeping older hours |
| Storage bound | About 120 hours x ~60 bytes of JSON, roughly 7 KB per place, at most 3 places plus metadata, under 25 KB total | Arithmetic from the payload shape above |
| Refresh due (maintenance, never shown) | 3 hours after the last successful fetch, on open/resume and the foreground tick | [ASSUMED]: CAMS Global publishes every 12 h and Open-Meteo documents 12 h/24 h update frequency, so refreshing more often than a few hours fetches nothing new. This also keeps traffic far under the 600/min, 5,000/h, 10,000/day limits |
| Stale label (shown) | Availability `stale` and the freshness time shown when the last successful fetch is 12 hours or more old (one global update cycle) | [ASSUMED] proposal for owner confirmation. Like weather (`agePolicy: unresolved`), staleness is a **label only**: a covered, valid hour stays usable for the model and the badge through a failed refresh (D-08a) |
| Backoff | Reuse `CachedWeatherRepository.transportRetrySeconds` (3, 5, 8, 13, 21 s), the 2/4/8/16/32 min provider-side ladder, `retryWait` and `isTransportFailure`, one in-flight future per place, explicit Retry skips only a transport wait | Verified `static` members, cached_weather_repository.dart:68-80; runtime-contracts "Reconnect recovery" |
| Late-write ownership | Per-place epoch map bumped on prune/eviction plus an eligibility check after every `await` and again inside the serialised write (the `current()` closure pattern at cached_weather_repository.dart:260-300); never merge hours across different `grid.id` | Verified pattern; satisfies SC1 "safe late-write ownership" |
| Offline launch | Decode the cached entry synchronously in the constructor path like `_restore()`; corrupt entries are isolated and deleted individually, never fatal | Weather precedent |
| Automatic transport recovery | Optional: let `InputRecoveryController` also call the AQ repository's `refreshLocation` on a transport failure. Out of the minimum scope; planner discretion | `InputRecoveryController` currently covers weather and zone only |

## Aerosol model (proposal, to be adopted only after D-09 validation)

### What exists today (verified)

`extinctionKV({double aod550 = 0, double elevationM = 0}) => _rayleighKSeaLevel * pressureRatio(elevationM) + _ozoneK + _tauToK * math.max(aod550, 0);` (astr_sky_model.dart:124-125) with `_rayleighKSeaLevel = 0.1057`, `_ozoneK = 0.016`, `_tauToK = 1.0857`. The calculator line is `final double kV = AstrSkyModel.extinctionKV(elevationM: elevationM ?? 0);` (sky_verdict.dart:93). `kV` is used **only** as the `kV:` argument to `moonRatio`. `hourQuality(dark, cloud, rArt, bMoon)` (astr_sky_model.dart:197-217) computes `sqm = sqmEffective(rArt, bMoon: bMoon)`, `nelm = AstrZoneScale.nelmFromSqm(sqm)`, `usable = dark && cloud <= cloudUsableMax && nelm >= nelmUsableMin`; nothing in it knows about extinction. `NELM_eff = 7.93 - 5 log10(10^(4.316 - SQM_eff/5) + 1)` [VERIFIED: astr_zone.py `nelm_from_sqm`]. Consequence: today **a hazy new-moon night is scored identically to a clear one**; the "dimming stars" half of D-06 must be new code.

### Derivation

1. **AOD to extinction (citation).** `k_aer = 2.5 log10(e) * tau = 1.0857 * tau` (an optical depth converted to magnitudes per airmass; AOD550 is taken as the V-band value because V is centred near 550 nm). The IAC page states "the AOD is often used as equivalent to the extinction" and that Mie scattering by aerosols is the most variable component under clear skies [CITED: iac.es atmospheric-extinction-and-aerosol-optical-depth]. The Rayleigh (0.1057 = 1.0857 x 0.0973) and ozone (0.016) constants remain individually unverified [ASSUMED] as already labelled "(unverified)" in the synthesis doc.
2. **Whole-formula check (D-09).** `extinctionKV(aod550: 0.03, elevationM: 2400)` = 0.12746 against the IAC measured median V-band night-time extinction of **0.130 mag/airmass** at Roque de los Muchachos [CITED: IAC; value 0.12746 VERIFIED by running `scripts/astr_sky.py`, and already a vector: `"aod550": 0.03, "elevation_m": 2400, "k": 0.12746201269814655` in `test/fixtures/astr_sky_model.vectors.json`]. This supports the formula **only at AOD about 0.03**. It says nothing about hazy conditions; do not claim a hazy-sky validation. IAC adds that photometric time (73%) corresponds to extinction below 0.153.
3. **Stars: transparency loss.** A star seen at airmass `X` is dimmed by `k X` magnitudes, so the limiting magnitude falls by the same amount. The model's sky-quality position is the zenith (synthesis doc section 4: "For the sky-quality verdict the position is the zenith"), so `X = 1`. Only the **excess over the reference atmosphere** is charged:

   `loss_aer = 1.0857 * max(AOD - AOD_ref, 0)` mag, `NELM_aer = NELM(SQM_eff) - loss_aer`, with `AOD_ref = 0.05` (a proposal).

   Why excess and not absolute: the zone is defined "at the zenith, on a clear night with a standard atmosphere and no moon" (docs/astr_zone_scale.md:16-17) and the Unihedron/AAVSO NELM fit is empirical over real observers under whatever atmospheres they had. Charging the full `1.0857 * AOD` would count the reference aerosol a second time. Whether to clamp at 0 (haze can only cost) or let AOD below the reference give a small gain is a proposal; clamped is recommended (at most 0.03 mag at the cleanest sites seen, so the choice is cosmetic).
4. **Sky brightness is not dimmed.** `SQM_eff` stays the physical zenith sky brightness (an SQM does not read fainter because of stellar extinction). Aerosol loss therefore enters at the NELM level, and for the zone-ladder state through a "transparency-equivalent" total ratio. Invert the NELM relation:
   `SQM_from_NELM(n) = 5 * (4.316 - log10(10^((7.93 - n)/5) - 1))` (round-trips to 1e-4 at SQM 22.0, 21.5, 20.5, 19.0, 18.0, verified), then `r_eq = ratio_from_sqm(SQM_from_NELM(NELM_aer))` and use `r_eq` in place of `r + b_moon` for `skyState`, `why` and the state means, while `usable`, `utility` use `NELM_aer`. This is a bookkeeping device: it states "the stars you can see are as if the sky were this much brighter", and the docs must say it is not light.
5. **Moonlight: real `k`.** The Krisciunas-Schaefer `B_moon = f(rho) I* 10^(-0.4 k X(Z_m)) (1 - 10^(-0.4 k X(Z)))` already takes `k`; pass `extinctionKV(aod550: aod, elevationM: elev)` with the real AOD. With the default AOD equal to the reference, the missing-data path and the clean-air path use the same `k`.
6. **Baseline fixed explicitly (answer to the double-counting question).** Two baseline moves are needed and both must be stated in the docs: (a) moonlight `k` moves from "AOD 0" (today) to "real AOD, default AOD_ref" (this raises existing moon-up results, see sensitivity); (b) the stellar term is excess over `AOD_ref`. Moonlight and stellar extinction are separate physical paths (light reaching the sky from the moon vs light from a star reaching the eye), so using `k` in both is not double counting; absolute AOD in the stellar term would be.

### Sensitivity (computed this session with `scripts/astr_sky.py`, zenith sky, sea level)

`k_V`: AOD 0 gives 0.1217, AOD 0.05 gives 0.1760, AOD 0.30 gives 0.4474.

| Moon altitude, phase | b_moon at AOD 0 / 0.05 / 0.15 / 0.30 / 0.60 / 1.0 |
|---|---|
| 70 deg, full | 45.2 / 60.6 / 83.9 / 104.8 / 115.0 / 99.1 |
| 40 deg, full | 20.1 / 26.3 / 34.8 / 40.7 / 39.0 / 28.0 |
| 40 deg, half (alpha 90) | 1.83 / 2.39 / 3.17 / 3.70 / 3.55 / 2.55 |
| 20 deg, full | 12.6 / 15.7 / 18.7 / 18.7 / 13.1 / 6.2 |
| 10 deg, full | 9.8 / 11.5 / 12.1 / 10.0 / 4.8 / 1.4 |

Reading: moderate haze brightens a high-moon sky (more air to scatter), while for a low moon heavy haze removes more moonlight than it scatters, so `b_moon` is **non-monotonic in AOD** (peak near AOD 0.3 to 0.6 for a high moon). This follows from the formula's two exponentials (for the zenith with the moon high, `d/dtau [e^-tau (1 - e^-tau)] = 0` at `tau = ln 2`, i.e. `k` about 0.75) and is physically plausible but is exactly where the empirical fit is least trustworthy: the fit used 33 V-band measurements at the 2800 m level of Mauna Kea and agrees with data at the 8 to 23 percent level "if not near full Moon" [CITED: specsim docs and arXiv 1310.7030 summary of the paper]. The `k` range of those 33 points could not be read from the scanned paper in this session [ASSUMED unknown]. Recommendation: **document the non-monotonicity, add a vector for it, and state a validity guard (proposal): treat `AOD > 0.5` as outside tested territory and flag the result in the explanation**, rather than clamping silently.

Stellar-loss and state response (excess over 0.05; moon down unless stated; `c = 0.1`):

| Site | AOD 0.05 | 0.15 | 0.30 | 0.60 |
|---|---|---|---|---|
| Zone 1 (r 0.1), moon down | MilkyWay, loss 0 | MilkyWay, 0.11 mag | MilkyWay, 0.27 mag | StarrySkies, 0.60 mag |
| Zone 3 (r 0.9), moon down | MilkyWay | StarrySkies, 0.11 | StarrySkies, 0.27 | StarrySkies, 0.60 |
| Zone 5 (r 3), moon down | StarrySkies | StarrySkies | StarrySkies | PlanetsVisible |
| Zone 1, half moon 40 deg | StarrySkies | StarrySkies | PlanetsVisible | PlanetsVisible |
| Zone 1, full moon 40 deg (k real) | FewStars, NELM 4.30 | NELM 3.95 | NELM 3.65 | NELM 3.37, **unusable** (<3.5) |

Haze reaches the 0.25 mag "worth naming" cut (`lossNoticeableMag`) at AOD about 0.28. Proposed cause rule (a proposal until validated): add primary cause `haze` after `cloud` and before `moon`/`light` when `loss_aer >= 0.25` and `loss_aer > moon_loss` and `> light_loss`, with the loss reported like `light_loss`/`moon_loss`.

### How the default and missing AOD behave

`AOD_default = AOD_ref = 0.05`: the stellar term is exactly 0 and moonlight uses the baseline `k`, so a missing-AOD verdict equals the "clear reference air" verdict, never "cleaner than clean". It is **an optimistic bound for hazy places, not a typical value**: in the probes the minimum AOD was 0.05 at London, 0.03 at McMurdo and 0.10 at the Canary probe, and Canary Dec 2026 values ran 0.10 to 0.38. So "0.05" is defensible as a documented clean-air reference only; the verdict must say partial (D-04) and the docs must not call 0.05 typical. The planner should carry a decision on whether to keep 0.05 as the default or choose a more typical value (open question OQ3).

### Elevated-site pitfall (needs a documented limit, not a correction)

CAMS `aerosol_optical_depth` is the optical depth of "the entire atmosphere". At a mountain site most aerosol lies below the observer, so column AOD overstates the aerosol above the site: the Canary probe (Open-Meteo elevation 2204 m) returned AOD 0.10 to 0.38 while the IAC median at the 2400 m observatory implies about 0.03, and IAC notes only about 20 percent of dust outbreaks reach the observatories and November to May intrusions rarely do [CITED: IAC]. No altitude scaling is adopted (an exponential scale-height correction is a known approach, [ASSUMED], but unvalidated); disclose the limit in the explanation text and docs.

### Candidate reference vectors (D-09)

Add to `test/fixtures/astr_sky_model.vectors.json` (new keys; existing keys untouched) and to all three ports. Numbers below were computed this session from the current Python reference plus the proposed formulas and must be regenerated by the planner's reference run, not copied:

- `aerosol_loss_mag`: AOD 0.03 -> 0; 0.05 -> 0; 0.10 -> 0.054285; 0.30 -> 0.27142; 1.0 -> 1.03142 (tolerance 1e-9).
- `sqm_from_nelm` round trip: NELM(22.0) 6.625 -> 22.0; NELM(19.0) 4.772 -> 19.0.
- `extinction_k_v` extra cases (existing four stay): AOD 0.05/0 m -> 0.175985; AOD 0.30/0 m -> 0.44741.
- Hour-level cases (zone, moon, AOD -> expected `nelm_aer`, state): Zone 3, moon down, AOD 0.05 -> MilkyWay; AOD 0.15 -> StarrySkies (transparency-equivalent ratio 1.284); Zone 1, full moon 40 deg, AOD 0.60 -> unusable (NELM_aer 3.37); Zone 1, half moon 40 deg, AOD 0.30 -> PlanetsVisible.
- Moon sensitivity row: the 10 deg full-moon row above (non-monotone) as a regression that fails if someone "fixes" it by clamping.
- Reference check: keep the IAC vector as the cited whole-formula check and label it "clear-sky only".

## Architecture Patterns

### System Architecture Diagram

```
Selected place + time (astrContextProvider, ObserverInputKey)
        |                                              |
        v                                              v
 weatherForecastProvider (existing)          airQualityForecastProvider (new)
        |                                              |
        |                       CachedAirQualityRepository (new)
        |                          |  cache hit? -> envelope (stale label if >=12 h)
        |                          |  due/missing -> one in-flight fetch per place
        |                          v
        |                  OpenMeteoAirQualityService (new, dio)
        |                    GET air-quality-api.open-meteo.com ... domains=cams_global
        |                    validate: units, hourly marks, bounds, per-field nulls
        |                          |
        |            (late write? epoch + eligibility check) -> Hive 'airQualityCache'
        v                                              v
 skyVerdictResultProvider -------- per-hour aod550 (null => default 0.05, counted) ------+
        |   SkyVerdictCalculator.compute(hours incl. aod550)                              |
        |   AstrSkyModel: k_V(aod) -> moonRatio ; loss_aer -> NELM_aer / r_eq             |
        v                                                                                 |
 SkyVerdict (state, cause incl. haze, window, now, aerosolBasis{defaultedHours})          |
        |                                                                                 |
   +----+------------------------------+                                                  |
   v                                   v                                                  v
 HomeSkyHero (+ partial note)     AtmosphericsSheet explanation        airQualityInputStateProvider
                                                                          (CurrentInput<AirQualityHour>)
                                                                                 |
                                         +---------------------------------------+
                                         v                                       v
                          ConditionsCard -> AstrCloudBar(aqi: badge)    AtmosphericsSheet AQI AstrReadout
```

### Recommended Project Structure
```
lib/core/config/api_config.dart                      # + airQualityBaseUrl
lib/core/utils/astr_sky_model.dart                   # + aerosolLossMag, sqmFromNelm, aerosol-aware hourQuality
lib/hive/hive.dart                                   # + openBox<WeatherCacheEntry>('airQualityCache')
lib/features/dashboard/domain/entities/air_quality_forecast.dart      # AirQualityHour(time, usAqi?, aod550?), AirQualityGrid, AirQualityForecast
lib/features/dashboard/domain/repositories/i_air_quality_source.dart  # IAirQualitySource.fetchForecast
lib/features/dashboard/domain/logic/us_aqi_category.dart              # category from the CITED bands (pure, tested)
lib/features/dashboard/data/datasources/open_meteo_air_quality_service.dart
lib/features/dashboard/data/repositories/air_quality_repository_impl.dart   # IAirQualitySource over the service
lib/features/dashboard/data/repositories/cached_air_quality_repository.dart
lib/features/dashboard/presentation/providers/air_quality_provider.dart     # providers + CurrentInput projection
scripts/astr_sky.py, website/src/lib/astr-sky.ts      # aerosol twins
test/fixtures/astr_sky_model.vectors.json             # new keys
test/fixtures/air_quality/*.json                      # recorded response shapes (global ok, europe aod-null, 400)
website/content/components/cloud-bar.mdx (+ app-widgets.tsx, app-ui.css, content/flutter/astr_widgets.dart mirror)
```

### Pattern 1: per-field nullable hour (D-05)
**What:** Unlike `HourlyForecast`, which drops an hour if any field is missing (open_meteo_weather_service.dart: `if (values.length != fields.length) continue;`), the air-quality hour keeps each field independently.
```dart
// Source: derived from open_meteo_weather_service.dart validation pattern (read this session)
class AirQualityHour extends Equatable {
  const AirQualityHour({required this.time, this.usAqi, this.aod550});
  final DateTime time;     // UTC hour start
  final int? usAqi;        // 0..500, null when absent or invalid
  final double? aod550;    // >= 0, null when absent or invalid; never 0 as a stand-in
  @override
  List<Object?> get props => <Object?>[time, usAqi, aod550];
}
```

### Pattern 2: aerosol-aware hour in the model (proposal; Dart shown, Python/TS identical)
```dart
// Proposal for docs/astr_sky_synthesis.md section 5 (all constants are proposals until D-09 passes)
static const double aodReference = 0.05;
static double aerosolLossMag(double aod550) => _tauToK * math.max(aod550 - aodReference, 0);
static double sqmFromNelm(double nelm) =>
    5 * (4.316 - _log10(math.pow(10, (7.93 - nelm) / 5).toDouble() - 1));
```
`hourQuality` takes an optional `aerosolLoss` (default 0, so existing four-element vectors and callers are unchanged), subtracts it from `nelm`, and exposes `rEq` (the transparency-equivalent total ratio) for `skyState`/`why`/`nightState` means. `SkyHourInput` gains `final double? aod550;` and `SkyVerdictCalculator` computes `kV` per hour from `aod550 ?? AstrSkyModel.aodReference`.

### Pattern 3: partial disclosure travels in the verdict
Add to `SkyVerdict` a small value (for example `aerosolDefaultedHours` and `aerosolHours`) so screens do not recompute it. `skyVerdictResultProvider` already maps `elevation == null` to `Availability.partial` (sky_verdict_provider.dart:202); extend that, and do **not** add an `InputLimit` for missing AOD (D-05: missing AOD must not withhold the verdict).

### Pattern 4: AQ eligibility mirrors `WeatherGuidanceEligibility` but never withholds the verdict
A pure `AirQualityEligibility.evaluate(envelope, instants, supported)` returning per-hour `usAqi`/`aod550` and a state for the badge (`data`, `stale`, `loading`, `unavailable`) and a count of defaulted AOD hours for the model. Hours outside `weatherWindow` are `unsupported` (no Retry); a missing hour never borrows a nearby hour (D-08a).

### Anti-Patterns to Avoid
- **Absolute AOD in the stellar term** (counts the reference atmosphere twice).
- **Putting extinction into `SQM_eff`** (an SQM meter would not read dimmer; the graph would be wrong).
- **An `InputLimit`/`GuidanceInput.airQuality` that withholds the verdict** when AOD is missing (violates D-04/D-05). Keep `GuidanceInput` unchanged [VERIFIED: enum is `weather, lightPollution, astronomy, moonPhase`, observer_input_provider.dart:77-87].
- **`domains=auto`** (mixed models, unverifiable provenance).
- **Showing the AQI value or the (i) pill from a previous place** (key every projection with `ObserverInputKey` and `settledForKey`).
- **Any AQI-derived number in the model** (D-07).
- **Refactoring `CachedWeatherRepository`** to share code; reuse its static helpers only.
- **Extending `DarknessCalculator`/`PrimeViewCalculator`** (marked Replace in docs/next-steps.md; see P9).

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Backoff schedule | New delay ladders | `CachedWeatherRepository.retryWait`, `isTransportFailure`, `transportRetrySeconds` | Owner-reviewed Fibonacci cadence, tested |
| Request dedup and late-write safety | Ad hoc flags | Per-place `_requests` future map + epoch map + `current()` check (copy the weather pattern, do not invent a new one) | Proven against place races |
| Keyed, pending-in-same-frame UI state | New state classes | `CurrentInput<T>`, `ObserverInputKey`, `settledForKey` | Project contract (runtime-contracts) |
| Envelope/provenance | New result type | `DataEnvelope<T>`, `Availability`, `FailureReason`, `Provenance` (verified in data_envelope.dart) | Contract |
| Badge body, (i) statement, retry, loading mark | New pill/skeleton widgets | `AstrPill(info: true / compact: true)`, `AstrSpinner`, `AstrBusyAction`, `AstrDataState` | Owner rule: no one-off UI |
| Readout cell | A bespoke Atmospherics row | `AstrReadout(label, value, detail, badge, state)` | Same component the other readouts use |
| AQI computation | Computing AQI from pollutants | Use Open-Meteo's `us_aqi` as delivered | D-07/D-01; display only |
| Cross-language numbers | Retyping vectors in tests | The one JSON file read by Python, Dart and the website build (`assertAstrVectors`) | Existing three-way consistency mechanism |
| Source excerpts on website pages | Pasted code | `ReactExcerpt`/`DartExcerpt`/`SourceExcerpt` plus `content/source/manifest.json` and `npm run sync` | AGENTS.md rule 9 |

**Key insight:** every piece of machinery this phase needs already exists once in the weather path or the sky model; the work is to extend it faithfully, add the aerosol physics that is genuinely missing, and disclose what is assumed.

## Runtime State Inventory

Not a rename/refactor/migration phase in the Step 2.5 sense, but it introduces persisted state and changes a model baseline, so the relevant categories are answered explicitly.

| Category | Items Found | Action Required |
|----------|-------------|------------------|
| Stored data | New box `airQualityCache` (does not exist yet); existing `weatherCache`, `zoneCache` untouched. No stored sky verdicts (verdicts are computed, not persisted) | Code edit only; new schema key `aq_v1_*`. A future standard change (D-01 reversal) would need a cache migration, so the cached field is named `usAqi` and the schema version is recorded |
| Live service config | None; Open-Meteo is keyless. Worker/D1 not involved and must not be called | None |
| OS-registered state | None (background sync only retires old WorkManager work; this phase adds none) | None |
| Secrets/env vars | None (no key) | None |
| Build artifacts / mirrors | `website/content/flutter/*.dart` mirrored byte for byte into `lib/core/design/` (verified identical for `astr_widgets.dart`); `website/content/source/` copies listed in `manifest.json`, refreshed by `npm run sync`; `check-docs.mjs` asserts the vectors and prose constants (lines ~832-838) | Edit website source first, mirror, add new source files to the manifest, run sync and check |

## Common Pitfalls

### P1: AOD silently missing because of the domain
**What goes wrong:** `domains=cams_europe` (or `auto` in Europe) yields null AOD for every hour; the model then runs on the default forever and nobody notices.
**How to avoid:** Pin `cams_global`; add a fixture of the Europe-domain null-AOD response and a test that an all-null AOD column is a partial verdict with disclosure, not a failure.
**Warning signs:** AQI present, AOD null for all hours at a European place.

### P2: Empty-string AOD unit
**What goes wrong:** A validator written as "unit must be non-empty" rejects every real response. **How to avoid:** assert `hourly_units['aerosol_optical_depth'] == ''` exactly and `us_aqi == 'USAQI'`; any other value rejects that field. [VERIFIED: live probe]

### P3: Independent nulls dropped as a whole hour
**What goes wrong:** Copying the weather validator drops an hour when any field is missing, so a good AQI is lost with a missing AOD (breaks D-05). **How to avoid:** per-field parse; drop only hours with both null.

### P4: Baseline shift surprises the tests
**What goes wrong:** Moving moonlight `k` from AOD 0 to AOD_ref changes `b_moon` (45.2 to 60.6 at 70 degrees, full) and can change moon-up states/windows in `test/features/dashboard/domain/logic/sky_verdict_test.dart` (its cases pass `elevationM: 30` and no AOD, lines 24-112). **How to avoid:** regenerate those expectations deliberately and record the shift in the docs changelog; do not tune thresholds to make old expectations pass.

### P5: Double counting attenuation
**What goes wrong:** Charging absolute AOD in the stellar term, or adding aerosol to `SQM_eff`. **How to avoid:** the excess-over-reference rule; a unit test that AOD equal to the reference leaves every hour value identical to the no-aerosol path for the stellar term.

### P6: Non-monotone moon response misread as a bug
**What goes wrong:** Reviewers see `b_moon` fall with heavier haze at low moon altitude and "fix" it. **How to avoid:** document it (derivation above), keep the regression vector, state the validity guard.

### P7: Column AOD at elevated sites
See "Elevated-site pitfall". Disclose; do not correct.

### P8: There is no partial notice on the hero today
`HomeSkyHero` shows a verdict with no availability disclosure (home_sky_hero.dart:120-165 reads `v.state`, `v.cause`, `bestTime` only; `Availability.partial` from a missing elevation is recorded but never shown). D-04 requires the disclosure "wherever the verdict is shown". **How to avoid:** the website sky-hero page must gain a documented partial/assumption note state first (website-first), then `AstrSkyHero` and the Home screen use it. This is real design-system work, not a copy change; plan it as its own task. Note the verdict is also read by `home_screen.dart:61` for the background state.

### P9: Legacy calculators will not see aerosols
The Atmospherics **Darkness** readout and **Prime View** window come from `DarknessCalculator` and `PrimeViewCalculator` (verified: prime_view_provider.dart:87 `PrimeViewCalculator().calculatePrimeView(`; darkness_provider.dart:31-32/95), both marked Replace in docs/next-steps.md and migrated in Phase 19 (UX-01/UX-03). Success criterion 2 is therefore met by the **sky verdict's window and "Best time"**, not by those legacy outputs. Document this limit in the Atmospherics explanation and the runtime contracts, and do not thread AOD into them. A visible disagreement between the Prime View shading and the hero's Best time is possible until Phase 19; list it as a known limit.

### P10: Hue-only AQI meaning
Official AQI colours are green to maroon; the design system forbids new colours and the app runs under a red overlay where hues collapse. **How to avoid:** the number and the category name always carry the meaning (category in the readout, in the badge's semantics label, and in the (i) copy); the tint is supplementary and chosen from existing tones (proposal: aurora-green for Good, sodium-airglow for Moderate and Unhealthy for Sensitive Groups, oxygen-airglow for Unhealthy and above; discretionary per CONTEXT).

### P11: Attribution omitted
CC BY 4.0 and the Open-Meteo licence page require a link next to displayed data; the NOTICE currently credits only weather (NOTICE lines 24-25) and the sky-science table lists air quality as "aerosols (planned), credit CAMS". **How to avoid:** add an air-quality entry to NOTICE, change the sky-science row from planned to in use, and render a "CAMS via Open-Meteo.com" attribution with a link in the Atmospherics readout (wording is a proposal, SHIP-02 verifies).

### P12: Spending the free-tier budget
Limits are 600/min, 5,000/h, under 10,000/day [CITED]. One request per place per refresh (at most three retained places, 3-hour due interval) is orders of magnitude below; tests must never call the live API (runtime-contracts: "Live provider calls do not belong in routine unit tests"). Use recorded fixtures.

### P13: Hero retry semantics
AQ failure must never show a Retry on the hero or hold the verdict; its Retry belongs to the badge/readout pill only, shows exactly the Loading variant while it runs, and calls the AQ repository's explicit refresh.

## Code Examples

### Request (datasource), mirroring the weather service
```dart
// Source: pattern of open_meteo_weather_service.dart (read this session); params verified by live probes
final Response<dynamic> response = await _dio.get<dynamic>(
  '${ApiConfig.airQualityBaseUrl}/air-quality',
  options: Options(receiveTimeout: const Duration(seconds: 10), sendTimeout: const Duration(seconds: 10)),
  queryParameters: <String, dynamic>{
    'latitude': location.latitude,
    'longitude': location.longitude,
    'hourly': 'us_aqi,aerosol_optical_depth',
    'domains': 'cams_global',
    'forecast_days': 4,
    'past_days': 3,
    'timezone': 'auto',
    'timeformat': 'unixtime',
  },
);
```

### Real response shape to record as a fixture (abridged; London, `cams_global`)
```json
{"latitude":51.5,"longitude":-0.19999695,"generationtime_ms":0.3,"utc_offset_seconds":0,
 "timezone":"Europe/London","timezone_abbreviation":"GMT","elevation":47.0,
 "hourly_units":{"time":"unixtime","us_aqi":"USAQI","aerosol_optical_depth":""},
 "hourly":{"time":[1796428800,1796432400],"us_aqi":[34,35],"aerosol_optical_depth":[0.12,0.12]}}
```
(Values here illustrate the shape; record the real file with one fixture-capture call, outside routine tests.)

### Python twin of the proposed aerosol functions
```python
# Proposal; extends scripts/astr_sky.py (constants TAU_TO_K already exists there)
AOD_REFERENCE = 0.05   # proposal: clean-air reference atmosphere, also the missing-data default

def aerosol_loss_mag(aod550):
    """Limiting-magnitude loss at the zenith from aerosol above the reference atmosphere."""
    return TAU_TO_K * max(aod550 - AOD_REFERENCE, 0.0)

def sqm_from_nelm(nelm):
    """Inverse of nelm_from_sqm (Unihedron/AAVSO relation)."""
    return 5.0 * (4.316 - math.log10(10.0 ** ((7.93 - nelm) / 5.0) - 1.0))
```

### Badge usage (documentation target, Flutter)
```dart
// Proposal for the cloud-bar page; AstrDataState is existing vocabulary
AstrCloudBar(value: 45, aqi: AstrAqiBadgeData(standard: 'US AQI', value: 42, category: 'Good', state: AstrDataState.data))
```
The exact parameter shape is a UI-SPEC decision (see Open Questions OQ5).

## UI integration (AIR-04, AIR-05)

- **Pipeline (owner rule):** (1) extend `website/content/components/cloud-bar.mdx` (variants, states, tokens, accessibility) and add the working React component in `src/components/app/app-widgets.tsx` + CSS in `app-ui.css` + the playground entry; (2) Flutter source of truth in `website/content/flutter/astr_widgets.dart`, mirrored byte for byte to `lib/core/design/astr_widgets.dart` (currently identical, verified with `diff -q`); (3) only then `ConditionsCard` and `AtmosphericsSheet`.
- **Reuse:** one shared `AstrAqiBadge` (name proposal) built from `AstrPill`, used by the cloud bar and by the Atmospherics `AstrReadout` (`badge:` already exists); states via `AstrDataState`; unavailable is `--` in the cell with one `AstrPill(info: true)` below; retry is the tiny replay icon beside the pill, drawing exactly the Loading variant while busy (runtime-contracts, owner decision 2026-12-04).
- **Existing cloud-bar facts that constrain layout (verified):** the head row is label plus trailing; the error variant already uses a trailing group and a `compact` form for columns no wider than `AstrLayout.w233`. The AQI badge must not displace the percentage or track; the new sub-element needs its own narrow and large-text behaviour, documented before coding. `AstrCloudBarState` is `data, loading, error` (astr_widgets.dart:21) and describes **cloud** only, so the badge gets its own state, not new members on this enum (D-03 independence).
- **Atmospherics readout content (AIR-05):** value with the named standard ("US AQI 42"), category name, valid time in the observed place's zone (`observerTime`), source and freshness ("CAMS via Open-Meteo", "Updated <age>"), and an explanation line: AQI is a health index shown for information, not used in the sky calculation; aerosol loading affects transparency, summarised with the AOD value, whether it was measured or defaulted, and the elevated-site limit. Missing AOD: "Aerosols unavailable, assumed clean-air reference 0.05" style short copy in the pill.
- **Sheet data wiring:** new `airQualityInputStateProvider` keyed by exactly the inputs the AQ hour depends on (place + UTC hour, model `'air-quality-v1'`), following `weatherInputKeyProvider` (weather_provider.dart:313-325 pattern). It must not wait on weather or astronomy, and weather/astronomy must not wait on it.
- **Copy:** short plain sentences; `--` placeholders; no emoji; US AQI named in full in prose and docs ("US AQI" in the badge).

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| `k_V` fed only into moonlight, AOD fixed at 0 | AOD550 from CAMS drives moonlight `k` and a stellar transparency loss over a fixed reference atmosphere | This phase | Hazy nights are no longer scored as clear; documented baseline shift |
| Health AQI proposed as a possible zone/optical proxy | AQI display-only; AOD550 is the physical driver | Owner decision 2026-12-08 (D-07, D-10) | No AQI-derived metric; docs say so |
| Weather-only guidance eligibility | Independent AQ eligibility that never withholds the verdict | This phase | A third keyed input with its own states |

**Deprecated/outdated:** the website `weather-clouds.mdx` sentence "The app has no transparency measure today" and "which needs a variable the app does not fetch yet" (line 104), the `sky-science.mdx` "aerosols (planned)" row, `docs/next-steps.md` line 57 ("The sky state ignores moon, aerosols and elevation") and the "Current implementation evidence" paragraph of `docs/air-quality-sky-state-plan.md` all need updating when the feature lands.

## Assumptions Log

| # | Claim | Section | Risk if Wrong |
|---|-------|---------|---------------|
| A1 | `AOD_ref = 0.05` is an acceptable clean-air reference and missing-data default (it is the synthesis proposal; probes show real minima 0.03 to 0.10) | Aerosol model | Verdicts for hazy regions with missing AOD read optimistic; mitigated by the partial disclosure |
| A2 | Rayleigh 0.1057 (= 1.0857 x 0.0973) and ozone 0.016 constants are correct | Derivation 1 | Small bias in `k` (the IAC check at AOD 0.03 differs by 0.0025 mag/airmass) |
| A3 | The Krisciunas-Schaefer fit is trustworthy at AOD up to about 0.5 (`k` up to about 0.7); its `k` calibration range was not read | Sensitivity | Moon-up hazy results could be wrong; hence the validity-guard proposal |
| A4 | Open-Meteo hourly CAMS Global values are interpolated from a native 3-hourly step | API facts | Time resolution claims in docs/validity time wording |
| A5 | Refresh due at 3 h and stale label at 12 h are appropriate | Cache | Over/under-fetching or a mislabelled freshness; constants are single-point changes |
| A6 | AOD plausibility upper bound 5.0 | Validation | A genuine extreme smoke event could be rejected |
| A7 | Wording "CAMS via Open-Meteo.com" with a link meets Open-Meteo and Copernicus attribution; the Copernicus standard sentence for global products was not verified | UI/NOTICE | Attribution non-compliance; SHIP-02 re-checks |
| A8 | Open-Meteo's `us_aqi` follows the current EPA breakpoints (the EPA revised PM2.5 breakpoints in 2024; which table Open-Meteo applies was not verified) | API facts | Category could differ from AirNow's current table |
| A9 | Aerosol scale-height correction is the standard remedy for elevated sites | Pitfall | Only affects a deferred improvement |
| A10 | Zenith (`X = 1`) is the right airmass for the stellar loss | Derivation 3 | At lower altitudes the loss is larger (`k X`); the model's quality position is the zenith by spec so this matches section 4 |
| A11 | Tint mapping (aurora-green, sodium-airglow, oxygen-airglow) suits the design system | Pitfall P10 | Cosmetic; UI-SPEC decides |
| A12 | Open-Meteo update latency after a CAMS run is a few hours | Cache | Refresh cadence tuning only |

## Open Questions

1. **OQ1: Pin `cams_global` (recommended) or keep `auto`?**
   - Known: `cams_europe` lacks AOD; `auto` mixes models and hides the model; global AQI is coarser (45 km) and spikier than Europe's (London 22-105 vs 23-79).
   - Unclear: whether the owner values Europe-resolution AQI over single-model provenance.
   - Recommendation: pin `cams_global`; if Europe AQI is wanted later, that is a second request and a schema bump.
2. **OQ2: Stale label threshold and refresh cadence (A5)** need owner confirmation; both are constants.
3. **OQ3: Missing-AOD default.** Keep 0.05 (reference, optimistic for hazy regions) or choose a more typical regional value? D-04 keeps 0.05 a proposal until D-09; a defensible alternative needs a climatology source (not found in this session).
4. **OQ4: Cause rule `haze`** (threshold 0.25 mag, ordering) and the AOD > 0.5 validity guard are proposals; the planner should fix the exact rule in the spec task and record it with vectors.
5. **OQ5: Badge placement and parameter shape inside `AstrCloudBar`** (own row under the track vs in the head) is a UI-SPEC decision (`ui_phase` is enabled; run `/gsd-ui-phase` before planning the component task). Constraint: must not disturb the error group or the `compact` form.
6. **OQ6: Hero partial-disclosure design** (P8) is a new documented state on the sky-hero component; needs the website page first.
7. **OQ7: Legacy Prime View and Darkness** will not include aerosols until Phase 19; confirm the owner accepts documenting this limit rather than a bridge.
8. **OQ8: Automatic transport recovery for AQ** via `InputRecoveryController` is optional; confirm in or out of scope.

## Environment Availability

| Dependency | Required By | Available | Version | Fallback |
|------------|------------|-----------|---------|----------|
| Flutter / Dart | App code and Dart tests | yes | Flutter 3.35.1, Dart 3.9.0 | none needed |
| Python 3 | `scripts/astr_sky.py` and its tests | yes | 3.14.6 | none needed |
| Node / npm | Website build, `npm run sync`, `npm run check`, TS port | yes | Node v25.8.2, npm 11.11.1 | none needed |
| `website/node_modules` | Website builds | yes (present) | per `package-lock.json` | `npm ci` |
| git | Commits (separate app/website commits) | yes | `/opt/homebrew/bin/git` | none |
| Internet (Open-Meteo) | Fixture capture only; **never in routine tests** | yes (probed) | — | recorded fixtures |
| Device/simulator | Visual and accessibility verification (QUAL-03 is a later phase) | not probed | — | screenshots of the website components plus widget tests; record "device not run" honestly |

**Missing dependencies with no fallback:** none found.
**Missing dependencies with fallback:** device-level accessibility checks (record as not run if unavailable).

## Validation Architecture

### Test Framework
| Property | Value |
|----------|-------|
| Framework | `flutter_test` (+ `mocktail`/`mockito`), Python `unittest`, website `npm run check` and TS vector assertions |
| Config file | `pubspec.yaml` (Dart); `scripts/test_astr_sky.py` (Python); `website/scripts/check-docs.mjs` and `website/src/lib/sky-vectors.ts` (`assertAstrVectors`, called while rendering pages so a disagreement fails the build) |
| Quick run command | `python3 scripts/test_astr_sky.py && flutter test --no-pub test/core/utils/astr_sky_model_test.dart test/features/dashboard/domain/logic/sky_verdict_test.dart` |
| Full suite command | `flutter test` (Phase 12 baseline: 1,940 passed, 12 skipped, 0 failed [CITED: docs/session-handoff.md:22]); `cd website && npm run sync && npm run check && npx tsc --noEmit && npm run lint && npm run build` |

### Phase Requirements to Test Map
| Req ID | Behavior | Test Type | Automated Command | File Exists? |
|--------|----------|-----------|-------------------|-------------|
| AIR-01 | Request params, units `USAQI`/`""`, hourly marks, bounds, per-field nulls, grid identity, Europe-null-AOD fixture, 400/429/5xx mapping | unit (datasource, recorded fixtures) | `flutter test --no-pub test/features/dashboard/data/datasources/open_meteo_air_quality_service_test.dart` | no, Wave 0 |
| AIR-01 | US AQI category bands | unit | `flutter test --no-pub test/features/dashboard/domain/logic/us_aqi_category_test.dart` | no, Wave 0 |
| AIR-02 | Dedup one in-flight per place, backoff classes, explicit retry, window pruning, late write after eviction/place change, corrupt entry isolation, offline restore, stale label, no cross-place borrowing | unit (repository, fake clock + fake source) | `flutter test --no-pub test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart` | no, Wave 0 |
| AIR-02 | Keyed projection: new place pending same frame, hour outside window unsupported, missing hour never borrowed | provider test | `flutter test --no-pub test/features/dashboard/presentation/providers/air_quality_provider_test.dart` | no, Wave 0 |
| AIR-03 | Aerosol functions and vectors (loss, inverse NELM, `k_V`, hour cases, non-monotone moon row) in all three languages | unit | `python3 scripts/test_astr_sky.py`; `flutter test --no-pub test/core/utils/astr_sky_model_test.dart`; `cd website && npm run check` | partially (files exist; cases missing) |
| AIR-03 | Verdict with measured vs defaulted AOD, partial flag, moon-up/down, baseline zone unchanged, `haze` cause | unit | `flutter test --no-pub test/features/dashboard/domain/logic/sky_verdict_test.dart` | exists; cases to add and expectations to regenerate |
| AIR-03 | Verdict provider: missing AQ never withholds; AQ outage keeps verdict partial | provider test | `flutter test --no-pub test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart` | exists; cases to add |
| AIR-04 | Badge states (data, stale, loading, unavailable + pill), cloud percentage/track unchanged, semantics label, narrow width and 200% text, red mode | widget test + website playground | `flutter test --no-pub test/core/design/` (badge/cloud bar tests) ; `cd website && npm run check` | no, Wave 0 |
| AIR-05 | Atmospherics readout content (value, standard, category, valid time, freshness, explanation, partial note) and hero partial note | widget test | `flutter test --no-pub test/features/dashboard/presentation/widgets/` | no, Wave 0 |
| AIR-01..05 | Docs/mirror/evidence agreement | script | `cd website && npm run sync && npm run check`; `diff -q website/content/flutter/astr_widgets.dart lib/core/design/astr_widgets.dart` | existing tooling |

### Sampling Rate
- **Per task commit:** the quick run command above plus the one new test file the task touched.
- **Per wave merge:** `flutter test` for `test/core test/features/dashboard`, `python3 scripts/test_astr_sky.py`, `cd website && npm run check`.
- **Phase gate:** full `flutter test`, `flutter analyze` on the changed directories only (a bare repository analyze fails on mirrored sources and `archive/` by design, docs/session-handoff.md:72/99), website sync/check/tsc/lint/both builds, and the visual review of badge/readout screenshots; record any step not run as not run.

### Wave 0 Gaps
- [ ] `test/fixtures/air_quality/` recorded responses: global OK, Europe AOD-all-null, HTTP 400 body, one with independent nulls at the edge.
- [ ] `test/features/dashboard/data/datasources/open_meteo_air_quality_service_test.dart`
- [ ] `test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart`
- [ ] `test/features/dashboard/presentation/providers/air_quality_provider_test.dart`
- [ ] `test/features/dashboard/domain/logic/us_aqi_category_test.dart`
- [ ] New keys in `test/fixtures/astr_sky_model.vectors.json` and the matching assertions in `scripts/test_astr_sky.py`, `test/core/utils/astr_sky_model_test.dart`, `website/src/lib/sky-vectors.ts`
- [ ] Widget tests for the badge and the Atmospherics AQI readout
- [ ] Framework install: none needed

## Security Domain

`security_enforcement` is enabled (ASVS level 1, block on high) in `.planning/config.json`.

### Applicable ASVS Categories

| ASVS Category | Applies | Standard Control |
|---------------|---------|-----------------|
| V2 Authentication | no | Keyless public API |
| V3 Session Management | no | No sessions |
| V4 Access Control | no | No accounts or privileged data |
| V5 Input Validation | yes | Strict validation of the third-party JSON (types, units, hourly marks, array lengths, bounds, list size cap) before use or persistence; never trust `fromJson` casts (existing weather pattern) |
| V6 Cryptography | no | None added; HTTPS to Open-Meteo only (no cleartext fallback) |
| V8 Data Protection / privacy | yes | The request sends the observer's coordinates to a third party exactly as the weather request already does; disclose in the privacy policy (SHIP-01 owns the final text); store only the response hours, no identifiers |
| V12 Files and resources / local storage | yes | Bounded Hive box; corrupt entries isolated, never executed; no sensitive data stored |
| V14 Configuration | yes | No new secrets; do not route through the owner's Worker (`useProxy` stays false) |

### Known Threat Patterns for this stack

| Pattern | STRIDE | Standard Mitigation |
|---------|--------|---------------------|
| Malformed, oversized or hostile JSON from the provider | Tampering, DoS | Type checks, equal array lengths, a hard cap on hours (reject more than about 200), per-field bound checks, try/catch to `malformedResponse` |
| Stale or foreign-place data shown as current | Spoofing, Info disclosure | Place-keyed cache, epoch ownership, `ObserverInputKey` pending-in-same-frame, grid-id check before merging |
| Corrupt local cache | Tampering | Decode with validation; delete only the bad entry; never fatal at startup |
| Rate-limit exhaustion or hammering | DoS | One in-flight per place, backoff ladders, 3-hour due interval |
| Network interception | Tampering/Info disclosure | HTTPS only (platform default); no certificate-check overrides |
| Unverified licence/attribution | Legal (non-STRIDE) | NOTICE entry, in-app link, SHIP-02 re-verification |

## Sources

### Primary (HIGH confidence)
- Live probes of `https://air-quality-api.open-meteo.com/v1/air-quality` on 2026-12-08 (about 12 small public calls: units, grid snapping, domains, nulls, error bodies, coverage windows).
- Files read this session: `lib/core/utils/astr_sky_model.dart`, `lib/features/dashboard/domain/logic/sky_verdict.dart`, `scripts/astr_sky.py`, `lib/features/dashboard/presentation/providers/sky_verdict_provider.dart`, `lib/features/dashboard/data/datasources/open_meteo_weather_service.dart`, `lib/features/dashboard/data/repositories/cached_weather_repository.dart`, `lib/core/data/data_envelope.dart`, `lib/core/config/api_config.dart`, `lib/hive/hive.dart`, `lib/core/providers/observer_input_provider.dart`, `website/content/components/cloud-bar.mdx`, `website/content/flutter/astr_widgets.dart`, `website/content/flutter/astr_list.dart`, `website/src/lib/sky-vectors.ts`, `docs/air-quality-sky-state-plan.md`, `docs/astr_sky_synthesis.md`, `docs/runtime-contracts.md`, `.planning/REQUIREMENTS.md`, `website/AGENTS.md`.
- [Open-Meteo Air Quality API](https://open-meteo.com/en/docs/air-quality-api) (variables, domains, parameters, attribution sentence).
- [Open-Meteo terms](https://open-meteo.com/en/terms) and [licence](https://open-meteo.com/en/licence).
- [IAC atmospheric extinction and AOD](https://iac.es/en/observatorios-de-canarias/sky-quality/sky-quality-parameters/atmospheric-extinction-and-aerosol-optical-depth) (median 0.130 mag/airmass, 73% photometric time below 0.153, AOD used as the extinction proxy, dust reaching the observatories).
- [AirNow AQI basics](https://www.airnow.gov/aqi/aqi-basics/) (category bands).

### Secondary (MEDIUM confidence)
- [specsim `krisciunas_schaefer`](https://specsim.readthedocs.io/en/latest/api/specsim.atmosphere.krisciunas_schaefer.html) (reference value 19.855, "8% - 23% level").
- [Jones et al. 2013, arXiv 1310.7030](https://ar5iv.labs.arxiv.org/html/1310.7030) (33 V-band observations at 2800 m on Mauna Kea; accuracy 8-23% if not near full Moon).
- `docs/twilight-model-research.md` (Kocifaj et al. on AOD and scattering asymmetry; EPA AQI is not optical depth).

### Tertiary (LOW confidence)
- A web search summary that K&S treats aerosol scattering as the most uncertain part (not read in the paper itself; the PDF was a scanned image).
- Rayleigh/ozone constants (search for Hayes-Latham values returned no confirming text).

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH. No new packages; existing client, box type and component set verified in files.
- Architecture: HIGH for data layer and provider wiring (direct mirror of verified code); MEDIUM for UI placement (UI-SPEC pending).
- Aerosol model: MEDIUM. Algebra, inversion and sensitivity are computed and reproducible; physical constants and the fit's high-`k` validity are assumed.
- Pitfalls: HIGH for API and integration pitfalls (observed), MEDIUM for scientific ones.

**Research date:** 2026-12-08
**Valid until:** 2027-01-07 for the in-repo findings (re-read the touched files if Phase 14+ lands first); the Open-Meteo behaviours (domain mixing, empty AOD unit, 0.1 degree snapping) should be re-probed before release because the provider can change them without notice (30 days).
