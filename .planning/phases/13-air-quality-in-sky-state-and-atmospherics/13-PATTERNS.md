# Phase 13: Air quality in sky state and Atmospherics - Pattern Map

**Mapped:** 2026-12-08
**Files analyzed:** 41 (new and modified)
**Analogs found:** 38 / 41 (3 partial, no true gap)

Authority note: existing app files are STRUCTURAL analogs only (layering, naming, provider and repository shape). Where a UI analog's styling conflicts with the website design system, that is called out. Every path below is git-tracked (`git ls-files` checked) unless marked NEW. Exception: `docs/air-quality-sky-state-plan.md` exists on disk but is currently UNTRACKED (a plan edit there is a first-commit of the file, not a diff).

## File Classification

### Data layer (Dart)

| New/Modified File | Role | Data Flow | Closest Analog | Match |
|---|---|---|---|---|
| NEW `lib/features/dashboard/data/datasources/open_meteo_air_quality_service.dart` | datasource | request-response | `lib/features/dashboard/data/datasources/open_meteo_weather_service.dart` | exact |
| NEW `lib/features/dashboard/data/repositories/air_quality_repository_impl.dart` | repository (source) | request-response | `lib/features/dashboard/data/repositories/weather_repository_impl.dart` (`fetchForecast`, `_reason`) | exact |
| NEW `lib/features/dashboard/data/repositories/cached_air_quality_repository.dart` | repository (cache) | CRUD + refresh | `lib/features/dashboard/data/repositories/cached_weather_repository.dart` | exact (copy shape, reuse its static helpers) |
| NEW `lib/features/dashboard/domain/repositories/i_air_quality_source.dart` | interface | request-response | `lib/features/dashboard/domain/repositories/i_weather_source.dart` | exact |
| NEW `lib/features/dashboard/domain/entities/air_quality_forecast.dart` | model | transform | `lib/features/dashboard/domain/entities/weather_forecast.dart` (grid, Equatable); per-field nullability differs from `hourly_forecast.dart` | role-match |
| NEW `lib/features/dashboard/domain/logic/us_aqi_category.dart` | utility (pure) | transform | `lib/features/dashboard/domain/logic/sky_verdict.dart` (pure `abstract final class`) | role-match |
| MOD `lib/core/config/api_config.dart` | config | n/a | itself (`_directWeatherBaseUrl`) | exact |
| MOD `lib/hive/hive.dart` | config | n/a | itself (`openBox<WeatherCacheEntry>('weatherCache')`) | exact |
| NEW `lib/features/dashboard/presentation/providers/air_quality_provider.dart` | provider | request-response | `lib/features/dashboard/presentation/providers/weather_provider.dart` | exact |
| MOD `lib/features/dashboard/presentation/providers/input_recovery_provider.dart` (optional, OQ8) | provider | event-driven | itself | planner discretion |

### Model (three languages)

| File | Role | Data Flow | Closest Analog | Match |
|---|---|---|---|---|
| MOD `scripts/astr_sky.py` | utility | transform | itself (`extinction_k_v`, `hour_quality`, `why`) | exact |
| MOD `lib/core/utils/astr_sky_model.dart` | utility | transform | itself (`extinctionKV`, `hourQuality`) | exact |
| MOD `website/src/lib/astr-sky.ts` | utility | transform | itself | exact |
| MOD `test/fixtures/astr_sky_model.vectors.json` | test fixture | n/a | itself (`extinction_k_v` block) | exact |
| MOD `scripts/test_astr_sky.py` | test | transform | itself | exact |
| MOD `test/core/utils/astr_sky_model_test.dart` | test | transform | itself | exact |
| MOD `website/src/lib/sky-vectors.ts` | test (build-time) | transform | itself | exact |
| MOD `lib/features/dashboard/domain/logic/sky_verdict.dart` | domain logic | transform | itself | exact |
| MOD `lib/features/dashboard/presentation/providers/sky_verdict_provider.dart` | provider | request-response | itself | exact |
| MOD `lib/features/dashboard/presentation/providers/home_facts_provider.dart` (if it reads the verdict) | provider | request-response | itself | check at plan time |
| MOD `lib/features/dashboard/presentation/widgets/home_sky_hero.dart` | component | request-response | itself (`causeLabel`) | exact |

### UI pipeline (website, then Flutter mirror, then screen)

| File | Role | Data Flow | Closest Analog | Match |
|---|---|---|---|---|
| MOD `website/content/components/{pill,cloud-bar,conditions-card,readout,list-row,sky-hero,sky-state}.mdx` (UI-SPEC says `sky-states.mdx` for the haze cause; the tracked component page is `sky-state.mdx`, and `website/content/sky-states.mdx` is the science page: confirm which at plan time) | doc | n/a | `website/content/components/cloud-bar.mdx` (sections preview, variants, implementation, api, tokens) | exact |
| MOD `website/src/components/app/app-widgets.tsx` (+ `app-foundations.tsx` for `AppPill`) | component (React) | request-response | `AppCloudBar` in the same file (lines 19-190) | exact |
| MOD `website/src/components/app/app-ui.css` | style | n/a | `.app-cloudbar*` selectors | exact |
| MOD `website/src/components/app/component-playgrounds.tsx` | playground | n/a | the `cloud-bar` entry | exact |
| MOD `website/content/source/manifest.json`, `website/scripts/check-docs.mjs` | config | n/a | existing `AstrCloudBar` entries | exact |
| MOD `website/content/flutter/astr_widgets.dart`, `astr_list.dart` | component | n/a | `AstrCloudBar`, `AstrPill`, `AstrReadout` | exact |
| MOD `lib/core/design/astr_widgets.dart`, `astr_list.dart` | component (byte mirror) | n/a | same as above (must be byte identical) | exact |
| MOD `lib/features/dashboard/presentation/widgets/conditions_card.dart` | component | request-response | itself | exact |
| MOD `lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart` | component | request-response | itself (readout builders, `AstrReadoutGrid`) | exact |

### Docs

| File | Closest Analog |
|---|---|
| MOD `website/content/{sky-science,sky-brightness,weather-clouds,sky-states}.mdx`, `docs/astr_sky_synthesis.md`, `docs/air-quality-sky-state-plan.md` (untracked), `docs/runtime-contracts.md`, `docs/next-steps.md`, `NOTICE` | the existing sections in each; no code analog |

### Tests

| New test | Closest Analog |
|---|---|
| NEW `test/features/dashboard/data/datasources/open_meteo_air_quality_service_test.dart` | `test/features/dashboard/data/datasources/open_meteo_weather_service_test.dart` |
| NEW `test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart` | `test/features/dashboard/data/repositories/cached_weather_repository_test.dart` |
| NEW `test/features/dashboard/data/repositories/air_quality_repository_impl_test.dart` | `test/features/dashboard/data/repositories/weather_source_envelope_test.dart` |
| NEW `test/features/dashboard/presentation/providers/air_quality_provider_test.dart` | `test/features/dashboard/presentation/providers/weather_provider_test.dart` |
| NEW `test/features/dashboard/domain/logic/us_aqi_category_test.dart` | `test/features/dashboard/domain/logic/sky_verdict_test.dart` |
| NEW `test/fixtures/air_quality/*.json` | `test/fixtures/astr_sky_model.vectors.json` (fixture location/style); no response-fixture analog |
| MOD `test/features/dashboard/domain/logic/sky_verdict_test.dart`, `.../providers/sky_verdict_provider_test.dart` | themselves |
| MOD `test/core/design/astr_widgets_test.dart`, `astr_list_test.dart`, `red_mode_components_test.dart` | themselves |
| MOD `test/features/dashboard/presentation/widgets/{conditions_card,atmospherics_sheet,home_sky_hero}_test.dart` | themselves |

## Pattern Assignments

### `open_meteo_air_quality_service.dart` (datasource, request-response)

**Analog:** `lib/features/dashboard/data/datasources/open_meteo_weather_service.dart`

**Imports and constructor** (lines 1-8): relative imports, `Dio` injected.
```dart
import 'package:dio/dio.dart';
import '../../../../core/config/api_config.dart';
import '../../../../features/context/domain/entities/geo_location.dart';
class OpenMeteoWeatherService {
  OpenMeteoWeatherService(this._dio);
  final Dio _dio;
```

**Request** (lines 35-47): copy, change URL to `ApiConfig.airQualityBaseUrl` + `/air-quality`, `hourly: 'us_aqi,aerosol_optical_depth'`, add `'domains': 'cams_global'`. Keep `forecast_days: 4, past_days: 3, timezone: auto, timeformat: unixtime`, 10 s timeouts.

**Grid identity guard** (lines 48-58): copy verbatim, message `'Air-quality response has no grid identity'`. (No elevation needed for validity; keeping `elevation` is optional.)

**Timestamp validation** (lines 81-87): `stamp is! int || stamp <= previous` throws `FormatException`. Add `stamp % 3600 != 0` (RESEARCH validation rules).

**Where it MUST differ (D-05, P2, P3):** line 94 `if (values.length != fields.length) continue;` drops an hour when ANY field is missing. Do NOT copy it. Parse each field independently, drop only hours where both are null. Unit check is new: `hourly_units['us_aqi'] == 'USAQI'` and `hourly_units['aerosol_optical_depth'] == ''` (empty string, not "non-empty"). Out-of-range value becomes null for that field only (AQI 0-500 rounded to int, AOD finite, `>= 0`, plausibility cap 5.0). Reject lists over about 200 hours (V5).
Output map style (lines 66-75, 97-100): return a `Map<String, dynamic>` with `grid`, `time` as UTC ISO strings, one list per field; use `List<double?>`/`List<int?>` here.

**Test analog** (`open_meteo_weather_service_test.dart` lines 7-39): `Dio` with `InterceptorsWrapper.onRequest` that asserts query params and `handler.resolve(Response(...statusCode: 200, data: data))`. Feed recorded fixtures (`test/fixtures/air_quality/*.json`), never the live API.

---

### `air_quality_repository_impl.dart` (source impl, request-response)

**Analog:** `lib/features/dashboard/data/repositories/weather_repository_impl.dart`

Copy the exception-to-envelope ladder (lines 54-66) and `_reason` (lines 109-119). Implements `IAirQualitySource` only (no `IWeatherRepository` half).
```dart
} on DioException catch (error) {
  return DataEnvelope<WeatherForecast>.failed(_reason(error), message: error.message);
} on FormatException catch (error) {
  return DataEnvelope<WeatherForecast>.failed(FailureReason.malformedResponse, message: error.message);
} on TypeError {
  return const DataEnvelope<WeatherForecast>.failed(FailureReason.malformedResponse);
}
...
DioExceptionType.badResponse => switch (error.response?.statusCode) {
  429 => FailureReason.rateLimited,
  final int code when code >= 500 => FailureReason.providerUnavailable,
  _ => FailureReason.unsupportedRequest,   // 400 from Open-Meteo => no Retry
},
```
Provenance (lines 81-92): `provider: 'open-meteo-air-quality'`, `schemaVersion` const, `upstreamId: cell.id`, `fetchedAt: _now().toUtc()`, `coveredFrom`/`coveredUntil` from first/last hour (+1 h). Record the pinned domain `cams_global` in the schema/model note (RESEARCH). Static `providerId`/`schemaVersion` constants at lines 22-25.

Note: `.cast<double>()` at lines 70-73 is unsafe for nullable fields; use `.cast<num?>()`/`.cast<int?>()` or typed lists from the datasource.

---

### `i_air_quality_source.dart` (interface)

**Analog:** `lib/features/dashboard/domain/repositories/i_weather_source.dart` (whole file, 9 lines)
```dart
abstract interface class IWeatherSource {
  Future<DataEnvelope<WeatherForecast>> fetchForecast(GeoLocation location);
}
```
Mirror as `IAirQualitySource.fetchForecast` returning `DataEnvelope<AirQualityForecast>`.

---

### `air_quality_forecast.dart` (entity)

**Analog:** `lib/features/dashboard/domain/entities/weather_forecast.dart`

Copy `WeatherGrid` (lat, lon, optional elevation, `id => '$latitude:$longitude'`, Equatable `props`) as `AirQualityGrid`; copy the `WeatherForecast(hours, grid)` wrapper as `AirQualityForecast`. `AirQualityHour` per RESEARCH Pattern 1 (`time`, `int? usAqi`, `double? aod550`, Equatable). No `isStale` per hour unless needed; staleness is labelled at forecast level from `fetchedAt`.

---

### `cached_air_quality_repository.dart` (cache repository, CRUD + refresh)

**Analog:** `lib/features/dashboard/data/repositories/cached_weather_repository.dart` (467 lines)

Do NOT refactor the weather class (RESEARCH). Copy the shape; call its statics.

**Reuse as is (static, public):** `CachedWeatherRepository.retryWait`, `isTransportFailure`, `transportRetrySeconds`, `locationKey` (lines 70-84).

**Constructor and fields** (lines 35-61): inner source, `Box<WeatherCacheEntry>` (reuse the type, new box `airQualityCache`, no new Hive adapter or typeId), injected `now`, `_requests`, `_epochs`, `_retryAfter`, `_failures`, `_lastFailure`, serialised `_writes`, `_disposed`, `_changes` broadcast stream. Constants: `_metadataKey = 'aq_v1_locations'`, `_hoursPrefix = 'aq_v1_hours_'`, `refreshInterval = Duration(hours: 3)` and a stale threshold of 12 h (both proposals, single constants, A5).

**Retained places:** do not duplicate visit bookkeeping. Read the weather repository's `eligibleLocations` (lines 88-98) through a constructor-injected callback or share the selected place via `astrContextProvider`, per RESEARCH "Which places are retained". Prune when weather prunes.

**Dedup + backoff + late-write ownership** (lines 251-334): copy `refreshForecast` structure exactly:
```dart
return _requests.putIfAbsent(id, () async {
  final int epoch = _epochs[id] ?? 0;
  bool current() => _eligible(id) && epoch == (_epochs[id] ?? 0) && !_disposed;
  ...
  final DataEnvelope<...> result = await _inner.fetchForecast(location);
  if (!current()) return expired;
  ...
  await _serial(() async { if (!current()) return; await _write(id, stored); });
  if (!current()) return expired;
```
Merge only when `previous.grid.id == incoming.grid.id` (line 297). Backoff class reset logic (lines 277-282) copies as is.

**Differences that matter:**
- Window prune uses `weatherWindow(location, now)` (lines 152-156); import it from where weather defines it (`observer_timezone.dart` import at line 10 of the repo).
- Validity filter (lines 286-288) becomes per-field range checks; keep an hour that has at least one valid field (D-05). Never write 0 for a missing value.
- `_complete` (lines 227-238) is the all-hours check; for AQ, "usable" is per selected hour (D-08a), so expose `hourAt(instant)` and per-field lookups rather than `Availability.partial` on gaps.
- Stale label: availability `stale` when last fetch is 12 h old or more, but covered hours stay usable (D-08a). Weather applies per-hour `_isStale` (lines 196-200); AQ applies it per fetch.
- `_write`/`_decode` (lines 383-423): JSON `{provider, schema, model:'cams_global', fetchedAt, grid:{lat,lon}, hours:[{time, aqi, aod}]}` with nullable `aqi`/`aod`; decode failure -> delete only that key (lines 139-146), never fatal (lines 189-192).
- `_restore`/`_saveMetadata` (lines 425-463) only if the AQ repo keeps its own visit list; otherwise skip.

**Test analog:** `cached_weather_repository_test.dart` lines 1-50: `Hive.init(tempDir)`, `Hive.registerAdapter(WeatherCacheEntryAdapter())` guarded by `isAdapterRegistered(4)`, `class XMock extends Mock implements IXSource`, injectable `now`, `tz.initializeTimeZones()`, helper `allHours(place)` built from `weatherWindow`. Cases per RESEARCH Wave 0: dedup, backoff classes, explicit retry, prune, late write after eviction/place change, corrupt entry isolation, offline restore, stale label, no cross-place borrowing.

---

### `api_config.dart` (config)

**Analog:** itself, lines 15-22. Add next to `_directWeatherBaseUrl`:
```dart
static const String _directAirQualityBaseUrl = 'https://air-quality-api.open-meteo.com/v1';
static String get airQualityBaseUrl => _directAirQualityBaseUrl;   // useProxy stays false; do not route via the Worker
```
Keep the existing comment style. The current getters branch on `useProxy`; for AQ there is no proxy route, so do not branch.

### `hive.dart` (config)

**Analog:** itself, line 17. One line: `await Hive.openBox<WeatherCacheEntry>('airQualityCache');` beside `weatherCache`. `initHive` is a required bootstrap step; keep it one line.

---

### `air_quality_provider.dart` (provider, request-response)

**Analog:** `lib/features/dashboard/presentation/providers/weather_provider.dart`

**Repository provider with context listener** (lines 26-49): `dioProvider` is reused (do not redeclare; import it). Pattern:
```dart
final Provider<IWeatherRepository> weatherRepositoryProvider = Provider<IWeatherRepository>((Ref ref) {
  final CachedWeatherRepository repository = CachedWeatherRepository(
    innerRepository: WeatherRepositoryImpl(ref.watch(weatherServiceProvider)),
    cacheBox: Hive.box<WeatherCacheEntry>('weatherCache'),
    now: ref.read(observerClockProvider),
  );
  ref.onDispose(repository.dispose);
  ref.listen<AsyncValue<AstrContext>>(astrContextProvider, ... selectLocation ... refreshEligible, fireImmediately: true);
  return repository;
});
```
Plus `weatherRevisionProvider` (line 51, `StreamProvider<void>` on `repository.changes`) and `weatherForecastProvider` (lines 76-80, `ref.watch(weatherRevisionProvider)` then `await ref.watch(astrContextProvider.future)`).

**Keyed projection** (lines 313-358): `airQualityInputKeyProvider` mirrors `weatherInputKeyProvider` exactly (instant truncated to the UTC hour), with `model: 'air-quality-v1'`:
```dart
return ObserverInputKey.fromContext(observer, model: 'weather-hour-v1',
    instant: DateTime.utc(t.year, t.month, t.day, t.hour));
```
Result provider returns `CurrentInput<AirQualityHour>.ready/.failed(key, ...)`, state provider uses `settledForKey(result, key)` and the pending-while-loading guard (lines 349-356) so a Retry draws the Loading variant and a previous place never shows.

**Eligibility** (`WeatherGuidanceEligibility`, lines 115-228): copy the structure (`hourAt`, `evaluate`, unsupported window check via `supported`, `InputLimitation` mapping) into a pure `AirQualityEligibility`, but it must NEVER feed the verdict's `limits` (Anti-Pattern: do not add `GuidanceInput.airQuality`; enum stays `weather, lightPollution, astronomy, moonPhase`). Output per-hour `usAqi`/`aod550` plus a badge state and a defaulted-hour count.

Do NOT make the AQ provider await weather or astronomy, nor the reverse (RESEARCH, UI integration).

**Test analog:** `test/features/dashboard/presentation/providers/weather_provider_test.dart`.

---

### `us_aqi_category.dart` (pure logic)

**Analog:** `lib/features/dashboard/domain/logic/sky_verdict.dart` for the `abstract final class` + static pure function convention (line 74). Bands (UI-SPEC / AirNow): Good 0-50, Moderate 51-100, USG 101-150, Unhealthy 151-200, Very Unhealthy 201-300, Hazardous 301+; boundary tests at 50/51, 100/101, 150/151, 200/201, 300/301. Note the UI-SPEC places `AstrAqiCategory` (with `fromUsAqi`, `label`, `tone`, `standard`) in `astr_widgets.dart`; resolve at plan time whether the domain file is a thin re-export or the design enum is the single owner. One owner of the band table only (D-01: standard name lives in one place, `AstrAqiCategory.standard`).

---

### `astr_sky_model.dart` / `astr_sky.py` / `astr-sky.ts` (model, transform)

**Analog:** the files themselves. Each already has the same symbol set; add the same four items to all three, plus constants. Source of truth for the numbers is `scripts/astr_sky.py` (run it, then write vectors; RESEARCH says regenerate, do not copy).

Existing extinction (Dart `astr_sky_model.dart` lines 115-125; Python `astr_sky.py` line 40-42; TS `astr-sky.ts` line 37):
```dart
static const double _tauToK = 1.0857;
static double extinctionKV({double aod550 = 0, double elevationM = 0}) =>
    _rayleighKSeaLevel * pressureRatio(elevationM) + _ozoneK + _tauToK * math.max(aod550, 0);
```
Add (RESEARCH Patterns 2 and Python twin): `aodReference = 0.05`, `aerosolLossMag(aod550) = _tauToK * max(aod550 - aodReference, 0)`, `sqmFromNelm(nelm)` (inverse of `nelm_from_sqm`), and an optional `aerosolLoss` param on `hourQuality` (default 0 so existing vectors and callers are unchanged), returning a transparency-equivalent ratio. Naming: Python `snake_case`, Dart `camelCase`, TS `camelCase` exported const/functions; constant doc comments carry "(proposal)" or "(unverified)" like `starCountSlope` (line 109-110) and `windowShareMin` (line 102-104).

`hourQuality` today (Dart lines 197-217) computes `sqm` -> `nelm` -> `usable` -> `utility`; `SkyHour` gets the extra field(s) (`rEq`, `nelmAerosol`) in all three languages. Do not put extinction into `sqmEffective` (P5).

`why` gains a `haze` primary cause (cause union in TS line 159 `"cloud" | "moon" | "light" | "none"`); rule is a proposal (OQ4): `loss_aer >= lossNoticeableMag (0.25)` and greater than the moon and light losses; ordering after cloud, before moon/light.

### `astr_sky_model.vectors.json` + three test harnesses

**Analog:** `extinction_k_v` block (`{"tolerance": 1e-9, "cases": [{"aod550", "elevation_m", "k"}]}`). Add NEW keys only (existing keys untouched): `aerosol_loss_mag`, `sqm_from_nelm`, extra `extinction_k_v` cases (AOD 0.05 and 0.30 at 0 m), hour-level aerosol cases, the 10 degree full-moon non-monotone row, and label the IAC 0.03/2400 m case "clear-sky only".

Dart harness (`astr_sky_model_test.dart` lines 12-50): `jsonDecode(File('test/fixtures/astr_sky_model.vectors.json').readAsStringSync())`, helper `n(x)`, `cases(raw)`, and `check(key, fn, out)` driven by `t['tolerance']`. Python harness (`test_astr_sky.py` lines 19-40): `check("extinction_k_v", s.extinction_k_v, ["aod550","elevation_m"], "k")` pattern with `assertAlmostEqual(delta=t)`. TS harness (`sky-vectors.ts` lines 19-40): `assertAstrVectors()` using `close(got, want, tol, what)` and `eq`, called at page render so a disagreement fails the build.

### `sky_verdict.dart` (domain logic)

**Analog:** itself. Integration point is line 93:
```dart
final double kV = AstrSkyModel.extinctionKV(elevationM: elevationM ?? 0);
```
Replace with a per-hour `kV` computed from `h.aod550 ?? AstrSkyModel.aodReference` inside the list comprehension (lines 96-111); `SkyHourInput` (lines 9-28) gains `final double? aod550;` (nullable, "null when the forecast has no value" doc style as `cloudPercent`, line 26). `SkyVerdict` (lines 32-67) gains the partial disclosure facts (`aerosolHours` and `aerosolDefaultedHours`), with doc comments, and the `const SkyVerdict(...)` construction at `sky_verdict_provider.dart` line 78 must be updated. The `why` call (lines 124-128) gets the aerosol loss. Do not use `SkyVerdictGap` for missing AOD (D-04/D-05: it must not withhold). Expect moon-up expectations in `sky_verdict_test.dart` to shift (baseline AOD 0 -> 0.05, P4): regenerate deliberately, record in docs.

### `sky_verdict_provider.dart` (provider)

**Analog:** itself. Add the AQ input as a non-blocking read after weather (line 97). Pattern for building inputs (lines 164-178): `byHour` map keyed by `millisecondsSinceEpoch`, `cloudPercent: byHour[...]?.cloudCover`. Add `aod550: aodByHour[...]`. Availability (line 202):
```dart
availability: stale ? Availability.stale : elevation == null ? Availability.partial : Availability.available,
```
extend `partial` when any AOD hour was defaulted. The AQ read must tolerate failure/pending (an AQ outage never returns `CurrentInput.failed`); it must also invalidate when the AQ revision stream fires. Add the AQ key into the verdict key only if the verdict must be recomputed on AQ change; if so bump `model: 'sky-verdict-v2'` (line 37).

### `home_sky_hero.dart` (component)

**Analog:** itself, `causeLabel` lines 37-42: add `'haze' => 'Limited by haze'`. Hero `notes` are supplied at the build site (lines ~120-147) from the verdict's disclosure facts. Copy: `Haze unavailable, assuming clear air` / `Haze unavailable for some hours, assuming clear air`.

---

### Design system: `AstrPill` tone, `AstrCloudBar` AQI foot, `AstrReadout` placeholder, `AstrListRow` subtitleMaxLines, `AstrSkyHero` notes

**Authority:** UI-SPEC "Component Contracts". Pipeline is fixed: website mdx and React, then `website/content/flutter/astr_*.dart`, then byte-identical copy to `lib/core/design/`, then screens. Verify with `diff -q website/content/flutter/astr_widgets.dart lib/core/design/astr_widgets.dart` (and `astr_list.dart`). Both sides are git-tracked (the UI-SPEC "local and unversioned" remark about `lib/core/design` is not what `git ls-files` shows; edits are committed in the app repo, and the app and website commits stay separate).

**Structural analogs (excerpts):**

`AstrPill` (`astr_widgets.dart` lines 601-649): add `final AstrTone? tone;`. Today colour is hard-wired:
```dart
final TextStyle style = AstrText.micro.copyWith(fontWeight: FontWeight.w700, color: quiet ? AstrRoles.muted : AstrRoles.accentInk);
final BorderSide side = BorderSide(color: quiet ? AstrRoles.hairStrong : AstrRoles.accent, ...);
... color: quiet ? AstrRoles.track : AstrRoles.accent.withValues(alpha: Mag.m4),
```
Toned rule (UI-SPEC): stroke = tone 400, fill = tone 400 at `Mag.m4`, text = tone palette 50; `quiet` wins; `tone == null` keeps this exact look. Tones come from the existing tone tokens (`AstrTone`/palettes in `astr_colors.dart`), named by colour name. Existing `spoken:` supplies the full reading ("US AQI 42, Good").

`AstrCloudBar` (lines 251-360): add `final AstrCloudAqi? aqi;` and draw the foot after the track inside the same `Column` (after line 355, before the closing `]`), `SizedBox(height: AstrSpace.f8)` then the foot. The head (`_AstrCloudHead`/`_AstrCompactCloudHead`), the `AstrCloudBarState` enum (line 21; do NOT extend it) and the cloud error group stay untouched. Foot layout from UI-SPEC: `Wrap(spacing: AstrSpace.f8, runSpacing: AstrSpace.f5)` for the badge; loading = quiet `AstrPill('US AQI')` + `AstrSpinner`, merged semantics `US AQI loading`; unavailable = `AstrPill('US AQI --', quiet: true, spoken: 'US AQI unavailable')`; note row = `Flexible(AstrPill(note, quiet: true, info: true))` + Retry. Retry tile pattern: reuse `_AstrCloudRetry`/`AstrGlassTile(icon: TablerIcons.rotate, label: 'Retry', size: AstrTileSize.sm)` as the compact cloud head already does (lines 362+). Retry shows exactly the Loading variant while busy (`retryBusy`).

Styling conflict to flag: the existing bar's inline "Retry" for the non-compact error (`_AstrCloudRetry`) is text-style in the website note; the AQI foot uses the icon tile per owner memory ("tiny Retry icon beside the pill"). Follow the UI-SPEC and owner memory, not the non-compact error form.

`AstrReadout` (`astr_list.dart` lines 402-450): add `final String? placeholder;`. Today unavailable draws the word "Unavailable" plus detail as reason (lines 398-400). With `placeholder` set: draw it in the value slot, keep the head badge, no detail/meter/bars; default (null) path unchanged so VISIBILITY, DARKNESS, HUMIDITY, TEMP do not change. Conflict flag: the current "Unavailable" word contradicts the owner rule (`--` in cells); the UI-SPEC makes `--` opt-in this phase and lists the global change as an owner open item.

`AstrListRow` (`astr_list.dart` line 136): add `subtitleMaxLines` (default 2, null = unlimited).
`AstrSkyHero` (`astr_widgets.dart` line 1446): `notes` also draw in the data state, `AstrText.labelSm`, centred, spaced f8.

**Website React twin analog:** `AppCloudBar` (`app-widgets.tsx` lines 19-190, `AppCloudBarNarrow` line 186 for the narrow preview); `AppPill` imported from `app-foundations` (line 6) takes `text`, `quiet`, `info`, `spoken`, `id`; add `tone`. CSS in `app-ui.css` using tokens only (the `.app-cloudbar*` selectors; website/AGENTS.md rules: 66 colour stops, Fibonacci lengths, type steps, no raw pixel or hex).

**Website docs analog:** `website/content/components/cloud-bar.mdx`: `DocSection` ids `preview`, `variants` (`<Playground name="cloud-bar" />`), `implementation` (`CodeTabs labels={["React","Flutter"]}` with `DartExcerpt file="content/flutter/astr_widgets.dart" symbols={[...]}`, `ReactExcerpt`, `CssExcerpt`), `api` (`DocTable`), `tokens`. Code on the page is read from the source file via excerpts (never pasted); add new symbols (`AstrCloudAqi`, `AstrAqiCategory`) to the excerpt lists and to `content/source/manifest.json`, then run `node scripts/sync-source.mjs` and `check-docs.mjs` page and label lists. Previews required by UI-SPEC: data Good 42, data Unhealthy 162, stale, loading, unavailable with Retry, unsupported, narrow at `f233`.

**Design widget tests analog:** `test/core/design/astr_widgets_test.dart`, `astr_list_test.dart`, `red_mode_components_test.dart` (semantics and red-mode assertions), plus a 200 percent text and `AstrLayout.w233` widget test per UI-SPEC.

---

### `conditions_card.dart` (screen composition)

**Analog:** itself, lines 76-92: it builds `AstrConditionsCard(cloud:, cloudState:, cloudMessage:, onCloudRetry:)` from `weatherInputStateProvider`'s `CurrentInput` (`.hasValue/.hasError/.value/.retryable`) and `ref.read(weatherProvider.notifier).refresh()`. Add `aqi: _aqi(ref.watch(airQualityInputStateProvider))` building an `AstrCloudAqi` with state/value/note/onRetry/retryBusy, with Retry calling the AQ repository's explicit refresh (`refreshLocation(..., explicit: true)`) and only when the failure is recoverable (mirror line 85 `weather.hasError && weather.retryable`). Keep this independent of the cloud state.

### `atmospherics_sheet.dart` (screen composition)

**Analog:** itself. It is a `ConsumerWidget` (line 55) that watches keyed inputs (`weatherInputStateProvider` line 69, `weatherHoursStateProvider` line 70) and builds `AstrReadout`s (helper `weatherReadout` line 141; DARKNESS lines 150-165 with `loading` -> `state: AstrDataState.loading`; VISIBILITY lines 169-178 with `unavailable`). Add AIR QUALITY and HAZE readouts after the existing four in the `AstrReadoutGrid` (line 234) using the same loading/data/unavailable branching, then the statement pill, explanation `AstrListRow`, and source `AstrListRow` (copy and layout in UI-SPEC "Atmospherics Sheet Composition"). Existing weather `AstrStatus` (lines 242-257) is unchanged. The legacy Darkness readout and Prime View do not see aerosols until Phase 19 (P9): document, do not thread AOD into `DarknessCalculator`/`PrimeViewCalculator`. Source row opens `https://open-meteo.com/` through the existing `url_launcher`. Time formatting uses `observerTime` (observed place's zone), per `cached_weather_repository.dart` line 378 usage. The `0.05` shown comes from `AstrSkyModel.aodReference`, never a literal.

## Shared Patterns

### Typed outcome and envelope
**Source:** `lib/core/data/data_envelope.dart` (`DataEnvelope`, `Availability`, `FailureReason`, `Provenance`); usage in `cached_weather_repository.dart` lines 166-178, 336-347.
**Apply to:** all AQ data-layer files. Datasource throws, repository wraps (CLAUDE.md error-handling rule). `DataEnvelope<T>.failed(reason, message:)` for failures; `copyWith(reason:, message:)` when serving retained data after a failed refresh.

### Missing is null, never zero
**Source:** `open_meteo_weather_service.dart` line 93 comment ("Missing weather is a gap, never a zero-cloud observation") and `weather_forecast.dart` line 11 (unknown elevation stays null).
**Apply to:** datasource, entity, cache decode, provider, calculator, widgets (`--`).

### Keyed, same-frame-pending inputs
**Source:** `ObserverInputKey`, `CurrentInput<T>`, `settledForKey` in `lib/core/providers/observer_input_provider.dart`; used at `weather_provider.dart` lines 313-358 and `sky_verdict_provider.dart` lines 33-38, 207-215.
**Apply to:** `air_quality_provider.dart`, `conditions_card.dart`, `atmospherics_sheet.dart`.

### Backoff and in-flight dedup
**Source:** `CachedWeatherRepository.retryWait/isTransportFailure/transportRetrySeconds` (lines 70-81) and `refreshForecast` (lines 251-334).
**Apply to:** `cached_air_quality_repository.dart` only (call the statics; copy the epoch/`current()` pattern).

### Unavailable value rule
**Source:** owner memory plus UI-SPEC: the cell shows `--` and one quiet `AstrPill(info: true, quiet: true)` explains; Retry is the tiny `AstrGlassTile` icon and shows exactly the Loading variant while busy; unsupported dates get no Retry.
**Apply to:** cloud AQI foot, AIR QUALITY and HAZE readouts. Styling caution: the current `AstrReadout` "Unavailable" word and the non-compact cloud error text are existing-app styling that conflicts with the owner rule; follow the owner rule via the opt-in `placeholder`.

### Three-language scientific parity
**Source:** `astr_sky.py`, `astr_sky_model.dart`, `astr-sky.ts`, vectors JSON, three harnesses (above).
**Apply to:** every model change; new vectors land first, then implementations.

### Website-first pipeline and gates
**Source:** `website/AGENTS.md` prime rules; `diff -q` mirror check; `npm run sync && npm run check`; `flutter analyze` on changed directories only (bare repo analyze fails by design per `docs/session-handoff.md`). Never stage `.planning` or root `CLAUDE.md`. Record steps not run as not run.

### Test conventions
`test/` mirrors `lib/`; `sut`/`t`-prefixed fixtures; `mocktail` `class XMock extends Mock implements IX`; recorded fixtures in `test/fixtures/air_quality/` (global OK, Europe all-null AOD, HTTP 400 body, independent-null edge); never the live API.

## No Analog Found / Partial

| File | Role | Reason |
|---|---|---|
| `test/fixtures/air_quality/*.json` | recorded provider responses | No recorded HTTP-response fixture exists (tests inline their bodies, `open_meteo_weather_service_test.dart` lines 8-17). Use RESEARCH's response shape; capture once outside routine tests. |
| `AstrCloudAqi` value class / foot layout | design component | No existing component has an independent second state group inside a bar; closest is the cloud bar error group plus `AstrPill` info. Follow UI-SPEC contract. |
| Per-hour partial-AOD disclosure in `SkyVerdict` | domain | Only precedent is `Availability.partial` for missing elevation (`sky_verdict_provider.dart` line 202), which the hero never shows (P8). New website state first (`sky-hero.mdx`). |

## Metadata

**Analog search scope:** `lib/features/dashboard/{data,domain,presentation}`, `lib/core/{utils,design,config,data,providers}`, `lib/hive`, `scripts/`, `test/`, `website/{content,src}`, `docs/`.
**Files read:** weather service, weather repository impl, cached weather repository, sky verdict, sky verdict provider, weather provider (targeted ranges), sky model (lines 95-230), widgets (cloud bar, pill), readout, conditions card, atmospherics sheet (targeted), test headers, vectors JSON keys.
**Pattern extraction date:** 2026-12-08
