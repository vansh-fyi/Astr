// What this tests: the one shared visibility result of an Objects row and the
// detail page (Phase 18 plan 12, CAT-08; D-12, D-15 to D-17; T-18-12).
//
// The real catalogueVisibilityProvider assemblers and the real pure scorer run
// over the real shared sky (skySamplesResultProvider). Only the qualified
// ephemeris, the weather and the observer clock are fakes, and every payload is
// made up: nothing opens a connection and no provider or Worker is contacted.
// The fakes count how often the geometry and the forecast are asked, so the
// tests can show that a clock tick reprojects and never recalculates.
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/engine/ephemeris/fixed_sky_astrometry.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/utils/astr_sky_model.dart' show SkyHour;
import 'package:astr/core/utils/astr_zone_scale.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/data/legacy/legacy_id_table.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart'
    show CatalogRepositoryImpl;
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart'
    show ObjectFamily;
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:astr/features/catalog/domain/services/catalogue_visibility.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_repository_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_visibility_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_elevation.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/air_quality_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/domain/logic/solar_flux_input.dart';
import 'package:astr/features/dashboard/presentation/providers/air_quality_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/space_weather_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' show Either;
import 'package:astr/core/error/failure.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../../dashboard/presentation/providers/sky_verdict_provider_test.dart'
    show FixedContext, FixedVisibility, PhaseEngine, TypedSky, tProvenance;

const GeoLocation _place = GeoLocation(latitude: 51.5, longitude: 0);

/// The scripted night is 18:00 to 06:00 UTC on 2026-10-11, dark from 20:00 to 04:00 UTC; the place is
/// London, one hour ahead of UTC on that date.
final DateTime _nightStart = DateTime.utc(2026, 10, 11, 18);

/// An instant of the scripted autumn: October 2026, [day] at [hour]:[minute] UTC.
DateTime visibilityUtc(int day, int hour, [int minute = 0]) => DateTime.utc(2026, 10, day, hour, minute);

DateTime _utc(int day, int hour, [int minute = 0]) =>
    DateTime.utc(2026, 10, day, hour, minute);

final ObjectId _siriusId =
    LegacyIdTable.genesis.canonicalFor(AliasNamespace.legacySeed, 'sirius')!;
final ObjectId _marsId =
    LegacyIdTable.genesis.canonicalFor(AliasNamespace.legacySeed, 'mars')!;

const CelestialObject _sirius = CelestialObject(
    id: 'sirius',
    name: 'Sirius',
    type: CelestialType.star,
    iconPath: '',
    magnitude: -1.46,
    ra: 101.287,
    dec: -16.716);
const CelestialObject _mars = CelestialObject(
    id: 'mars',
    name: 'Mars',
    type: CelestialType.planet,
    iconPath: '',
    magnitude: 0.5,
    ephemerisId: 4);
const CelestialObject _unknown = CelestialObject(
    id: 'sirius',
    name: 'Sirius',
    type: CelestialType.star,
    iconPath: '',
    ra: 101.287,
    dec: -16.716);
const CelestialObject _andromeda = CelestialObject(
    id: 'm31',
    name: 'Andromeda Galaxy',
    type: CelestialType.galaxy,
    iconPath: '',
    magnitude: 3.4,
    ra: 10.68,
    dec: 41.27);
const CelestialObject _orion = CelestialObject(
    id: 'orion',
    name: 'Orion',
    type: CelestialType.constellation,
    iconPath: '',
    ra: 83,
    dec: 0);
const CelestialObject _moonOfMars = CelestialObject(
    id: 'phobos',
    name: 'Phobos',
    type: CelestialType.satellite,
    iconPath: '',
    magnitude: 11);
const CelestialObject _sun = CelestialObject(
    id: 'sun',
    name: 'Sun',
    type: CelestialType.planet,
    iconPath: '',
    magnitude: -26.7,
    ephemerisId: 0);

/// The altitude profile of the scripted target: 50 degrees from 22:00 to 24:00 UTC and -10 outside it, so a
/// 15 minute step crosses 10 degrees at 21:50 and 23:55 and 30 degrees at 21:55 and 23:50. The strong
/// window is 21:55 to 23:50 UTC (22:55 to 00:50 local).
double _profile(DateTime t) {
  final int minutes = t.difference(_nightStart).inMinutes;
  final int at = minutes - 4 * 60;
  return at >= 0 && at < 120 ? 50 : -10;
}

AstronomyTrajectory _curve(
        DateTime start, DateTime end, double Function(DateTime) altitude) =>
    AstronomyTrajectory(
      startUtc: start,
      endUtc: end,
      step: const Duration(minutes: 15),
      samples: <AstronomyAltitudeSample>[
        for (DateTime t = start;
            !t.isAfter(end);
            t = t.add(const Duration(minutes: 15)))
          (utc: t, altitudeDegrees: altitude(t)),
      ],
    );

/// The scripted boundary: the Sun and Moon of the shared night, and the targets of the catalogue. It counts
/// every geometry it is asked for, and holds an answer for a site until released.
class VisibilityTargets extends TypedSky
    implements IFixedSkyObservingEphemeris {
  double Function(DateTime) altitude = _profile;
  int fixedSkyCalls = 0;

  /// How many geometries each catalogue record was asked for, by its source ID (for example `HIP 32349`).
  final Map<String, int> fixedSkyBySource = <String, int>{};
  int fixedCalls = 0;
  int bodyCalls = 0;
  final List<AstronomyObserverSite> sitesAsked = <AstronomyObserverSite>[];
  Completer<void>? holdNext;
  AstronomyOutcome<AstronomyTrajectory>? fixedSkyOutcome;

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> fixedSkyTrajectory({
    required FixedSkyInput input,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) async {
    fixedSkyCalls++;
    fixedSkyBySource[input.sourceId] =
        (fixedSkyBySource[input.sourceId] ?? 0) + 1;
    sitesAsked.add(site);
    final Completer<void>? held = holdNext;
    holdNext = null;
    if (held != null) await held.future;
    return fixedSkyOutcome ??
        AstronomyComputed<AstronomyTrajectory>(
            _curve(start, end, altitude), tProvenance);
  }

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> fixedTrajectory({
    required double ra,
    required double dec,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) async {
    fixedCalls++;
    return AstronomyComputed<AstronomyTrajectory>(
        _curve(start, end, altitude), tProvenance);
  }

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> altitudeTrajectory({
    required CelestialBody body,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) {
    if (body == CelestialBody.sun || body == CelestialBody.moon) {
      return super
          .altitudeTrajectory(body: body, start: start, end: end, site: site);
    }
    bodyCalls++;
    return Future<AstronomyOutcome<AstronomyTrajectory>>.value(
        AstronomyComputed<AstronomyTrajectory>(
            _curve(start, end, altitude), tProvenance));
  }
}

/// Counts what the weather is asked for.
class VisibilityWeather {
  int reads = 0;
  double cloud = 5;
  int hours = 14;
  Availability availability = Availability.available;
  DateTime? savedAt;

  DataEnvelope<WeatherForecast> envelope() => DataEnvelope<WeatherForecast>(
        availability: availability,
        payload: WeatherForecast(
          grid: const WeatherGrid(latitude: 51.5, longitude: 0, elevationM: 30),
          hours: <HourlyForecast>[
            for (int i = 0; i < hours; i++)
              HourlyForecast(
                time: DateTime.utc(2026, 10, 11, 17).add(Duration(hours: i)),
                cloudCover: cloud,
                temperatureC: 10,
                humidity: 50,
                windSpeedKph: 5,
                seeingScore: 5,
                seeingLabel: 'Good',
                lastUpdated: savedAt,
              ),
          ],
        ),
        provenance: const Provenance(provider: 'open-meteo', schemaVersion: 1),
      );
}

/// The catalogue repository the pages read: the objects a test names, and the bundled seed for the rest.
class VisibilityRepository implements ICatalogRepository {
  VisibilityRepository(this.objects, {this.fallback});
  final Map<String, CelestialObject> objects;

  /// Answers every id the test does not name; null means a miss.
  final ICatalogRepository? fallback;
  final List<String> asked = <String>[];

  @override
  Future<DataEnvelope<CelestialObject>> getObjectData(String id) async {
    asked.add(id);
    final CelestialObject? found = objects[id];
    if (found != null) {
      return DataEnvelope<CelestialObject>(
          availability: Availability.available, payload: found);
    }
    final ICatalogRepository? other = fallback;
    if (other != null) return other.getObjectData(id);
    return const DataEnvelope<CelestialObject>(
        availability: Availability.missingCoverage);
  }

  @override
  Future<Either<Failure, List<CelestialObject>>> getAllObjects() =>
      fallback?.getAllObjects() ?? (throw UnimplementedError());
  @override
  Future<Either<Failure, CelestialObject>> getObjectById(String id) =>
      fallback?.getObjectById(id) ?? (throw UnimplementedError());
  @override
  Future<Either<Failure, List<CelestialObject>>> getObjectsByType(
          CelestialType type) =>
      fallback?.getObjectsByType(type) ?? (throw UnimplementedError());
}

/// The bundled seed, asked by canonical identity the way the installed repository asks it: the canonical ID
/// is mapped to the seed's slug by the ID ledger.
class _SeedBridge extends CatalogRepositoryImpl {
  @override
  Future<DataEnvelope<CelestialObject>> getObjectData(String id) {
    final ObjectId? canonical = ObjectId.tryParse(id);
    final String? slug =
        canonical == null ? null : LegacyIdTable.genesis.seedSlugFor(canonical);
    return super.getObjectData(slug ?? id);
  }
}

/// A container over the real assemblers with the three fakes of this plan.
final class VisibilityRig {
  VisibilityRig({
    VisibilityTargets? targets,
    VisibilityWeather? weather,
    DateTime? clock,
    GeoLocation place = _place,
    bool isCurrentTime = true,
    DateTime? selected,
    CatalogueVisibilityScheduler? scheduler,
    Map<String, CelestialObject>? objects,
    bool fakeRepository = true,
    bool routeFallback = false,
    List<Override> extra = const <Override>[],
  })  : targets = targets ?? VisibilityTargets(),
        weather = weather ?? VisibilityWeather(),
        now = clock ?? _utc(11, 20, 30),
        repository = VisibilityRepository(
            objects ??
                <String, CelestialObject>{'sirius': _sirius, 'mars': _mars},
            fallback: routeFallback ? _SeedBridge() : null) {
    final DateTime start = selected ?? now;
    context = FixedContext(AstrContext(
        selectedDate: start, location: place, isCurrentTime: isCurrentTime));
    final LightPollution dark = LightPollution(
        visibilityIndex: 1,
        artificialRatio: AstrZoneScale.legacyRatioFromRadiance(0.05),
        radiance: 0.05,
        mpsas: 21.9,
        source: LightPollutionSource.precise,
        zone: '1');
    container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(() => context),
      observerElevationProvider.overrideWith((Ref ref) async =>
          const DataEnvelope<ObserverElevation>(
              availability: Availability.available,
              payload: ObserverElevation(
                  metres: 30,
                  source: ElevationSource.weatherGrid,
                  provenance:
                      Provenance(provider: 'open-meteo', schemaVersion: 1)))),
      visibilityProvider.overrideWith((Ref ref) => FixedVisibility(
          VisibilityState(
              lightPollution: dark,
              availability: Availability.available,
              location: place))),
      weatherForecastProvider.overrideWith((Ref ref) async {
        this.weather.reads++;
        return this.weather.envelope();
      }),
      weatherSupportedWindowProvider.overrideWithValue((GeoLocation _) =>
          (DateTime.utc(2026, 10, 9), DateTime.utc(2026, 10, 14))),
      observerClockProvider.overrideWithValue(() => now),
      airQualityForecastProvider
          .overrideWith((Ref ref) async => DataEnvelope<AirQualityForecast>(
                availability: Availability.available,
                payload: AirQualityForecast(
                  grid: const AirQualityGrid(
                      latitude: 51.5, longitude: 0, elevationM: 30),
                  hours: <AirQualityHour>[
                    for (int i = 0; i < 14; i++)
                      AirQualityHour(
                          time: DateTime.utc(2026, 10, 11, 17)
                              .add(Duration(hours: i)),
                          usAqi: 40,
                          aod550: 0.1),
                  ],
                ),
                provenance:
                    const Provenance(provider: 'open-meteo', schemaVersion: 1),
              )),
      solarFluxInputProvider
          .overrideWith((Ref ref) async => SolarFluxInput.reference),
      qualifiedObservingEphemerisProvider.overrideWithValue(this.targets),
      astroEngineProvider.overrideWithValue(PhaseEngine()),
      qualifiedAstroEngineProvider.overrideWithValue(PhaseEngine()),
      if (fakeRepository)
        catalogRepositoryProvider.overrideWithValue(repository),
      if (scheduler != null)
        catalogueVisibilitySchedulerProvider.overrideWithValue(scheduler),
      ...extra,
    ]);
  }

  final VisibilityTargets targets;
  final VisibilityWeather weather;
  final VisibilityRepository repository;
  DateTime now;
  late final FixedContext context;
  late final ProviderContainer container;

  CatalogueVisibilityScheduler get scheduler =>
      container.read(catalogueVisibilitySchedulerProvider);

  /// Keeps the providers of [request] alive, as a built row or page does.
  void watch(CatalogueVisibilityRequest request) {
    container.listen(catalogueVisibilityProvider(request), (_, __) {});
  }

  /// Moves the observer's instant, as the minute tick of the shared context does, without waiting.
  void move(DateTime to,
      {GeoLocation? place, bool? isCurrentTime, DateTime? clock}) {
    final AstrContext current = context.state.requireValue;
    now = clock ?? to;
    context.select(AstrContext(
        selectedDate: to,
        location: place ?? current.location,
        isCurrentTime: isCurrentTime ?? current.isCurrentTime));
  }

  /// [move], then lets every pending future settle.
  Future<void> tick(DateTime to,
      {GeoLocation? place, bool? isCurrentTime, DateTime? clock}) async {
    move(to, place: place, isCurrentTime: isCurrentTime, clock: clock);
    await settle();
  }

  Future<void> settle() async {
    for (int i = 0; i < 40; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  CatalogueVisibilityRead read(CatalogueVisibilityRequest request) =>
      container.read(catalogueVisibilityProvider(request));

  CatalogueVisibilityRequest request(CelestialObject object, ObjectId? id,
          {bool priority = false}) =>
      CatalogueVisibilityRequest(
          CatalogueVisibilitySubject(object: object, id: id),
          priority: priority);

  Future<void> start() async {
    await container.read(astrContextProvider.future);
    await container.read(observerElevationProvider.future);
    await settle();
  }

  void dispose() => container.dispose();
}

void main() {
  setUpAll(tz_data.initializeTimeZones);

  late VisibilityRig rig;
  tearDown(() => rig.dispose());

  Future<VisibilityRig> make({
    VisibilityTargets? targets,
    VisibilityWeather? weather,
    DateTime? clock,
    GeoLocation place = _place,
    bool isCurrentTime = true,
    DateTime? selected,
    CatalogueVisibilityScheduler? scheduler,
    Map<String, CelestialObject>? objects,
  }) async {
    rig = VisibilityRig(
        targets: targets,
        weather: weather,
        clock: clock,
        place: place,
        isCurrentTime: isCurrentTime,
        selected: selected,
        scheduler: scheduler,
        objects: objects);
    await rig.start();
    return rig;
  }

  group(
      'one scientific snapshot gives from, until and ended as the observer clock crosses the window',
      () {
    test(
        'a tick reprojects the cached intervals and never asks for geometry or weather again',
        () async {
      await make();
      final CatalogueVisibilityRequest detail =
          rig.request(_sirius, _siriusId, priority: true);
      final CatalogueVisibilityRequest rowRequest =
          rig.request(_sirius, _siriusId);
      rig.watch(detail);
      rig.watch(rowRequest);
      final ProviderSubscription<CatalogueVisibilityTag?> rowTag = rig.container
          .listen(
              catalogueRowTagProvider(
                  const CatalogueRowRef('sirius', ObjectFamily.star)),
              (_, __) {});
      await rig.settle();

      // Before the window: from. 20:30 UTC is 21:30 local.
      CatalogueVisibilityRead read = rig.read(detail);
      expect(read.phase, CatalogueVisibilityPhase.settled);
      expect(read.visibility!.status, CatalogueVisibilityStatus.rated);
      expect(read.visibility!.tier, CatalogueVisibilityTier.excellent);
      expect(read.clock!.kind, CatalogueVisibilityClockKind.from);
      expect(read.tag,
          const CatalogueVisibilityTag('Excellent', window: 'from 22:55'));
      expect(read.guidance!.kind, CatalogueGuidanceKind.rated);
      expect(read.guidance!.verdict, 'Best at 22:55');
      expect(read.guidance!.mark, CatalogueGuidanceMark.clock);
      expect(rig.read(rowRequest).tag, read.tag,
          reason: 'a row and the detail page read one result');
      expect(rig.targets.fixedSkyCalls, 1,
          reason: 'one geometry assembly for the row and the detail together');
      expect(rig.weather.reads, 1);
      final int started = rig.scheduler.started;
      final int nights = rig.targets.nightCalls;

      // Inside the window: until. 22:30 UTC is 23:30 local; the window ends at 00:50 local.
      await rig.tick(_utc(11, 22, 30));
      read = rig.read(detail);
      expect(read.visibility!.status, CatalogueVisibilityStatus.rated);
      expect(read.clock!.kind, CatalogueVisibilityClockKind.until);
      expect(read.clock!.hour, 0);
      expect(read.clock!.minute, 50);
      expect(
          read.tag,
          const CatalogueVisibilityTag('Excellent',
              window: 'until 00:50 tomorrow'));
      expect(read.guidance!.verdict, 'Visible now');
      expect(read.guidance!.mark, CatalogueGuidanceMark.eye);
      expect(rig.read(rowRequest).tag, read.tag);

      // Beyond it: ended. 00:30 UTC is 01:30 local; the window ended at 00:50 local.
      await rig.tick(_utc(12, 0, 30));
      read = rig.read(detail);
      expect(read.visibility!.status, CatalogueVisibilityStatus.ended);
      expect(read.tag,
          const CatalogueVisibilityTag('Ended', window: 'ended 00:55'));
      expect(read.guidance!.kind, CatalogueGuidanceKind.noWindow);
      expect(read.guidance!.verdict, 'Ended at 00:55');
      expect(rig.read(rowRequest).tag, read.tag);
      expect(rowTag.read(), read.tag);

      expect(rig.targets.fixedSkyCalls, 1,
          reason: 'no new geometry across the three ticks');
      expect(rig.weather.reads, 1,
          reason: 'no new forecast read across the three ticks');
      expect(rig.scheduler.started, started,
          reason: 'the scientific key never changed');
      expect(rig.targets.nightCalls, nights);
    });

    test(
        'a selected time reads the same snapshot and says its date, never now or tonight',
        () async {
      await make(isCurrentTime: false, selected: _utc(11, 22, 30));
      final CatalogueVisibilityRequest request =
          rig.request(_sirius, _siriusId);
      rig.watch(request);
      await rig.settle();
      CatalogueVisibilityRead read = rig.read(request);
      expect(read.guidance!.verdict, 'Visible at 23:30',
          reason: 'a selected time on the current date');
      expect(read.guidance!.reason, contains("that night's"),
          reason: 'tonight belongs to the live time of the current date only');
      // A selected date other than today.
      await rig.tick(_utc(11, 20, 30),
          isCurrentTime: false, clock: _utc(9, 12));
      read = rig.read(request);
      expect(read.guidance!.verdict, 'Best on Sun 11 Oct at 22:55');
      expect(read.guidance!.reason, isNot(contains('tonight')));
      expect(read.guidance!.reason, contains("that night's"));
    });
  });

  group('the cases the surfaces must tell apart', () {
    test('no window at all is Not visible, and the card says why', () async {
      await make(targets: VisibilityTargets()..altitude = (DateTime t) => -20);
      final CatalogueVisibilityRequest request =
          rig.request(_sirius, _siriusId);
      rig.watch(request);
      await rig.settle();
      final CatalogueVisibilityRead read = rig.read(request);
      expect(read.visibility!.status, CatalogueVisibilityStatus.notVisible);
      expect(read.tag, const CatalogueVisibilityTag('Not visible'));
      expect(read.guidance!.kind, CatalogueGuidanceKind.noWindow);
      expect(read.guidance!.verdict, 'Not observable tonight');
      expect(read.guidance!.reason, 'Stays below the horizon from here.');
    });

    test(
        'a window that clouds close is Too cloudy, and is not the same as Not visible',
        () async {
      await make(weather: VisibilityWeather()..cloud = 95);
      final CatalogueVisibilityRequest request =
          rig.request(_sirius, _siriusId);
      rig.watch(request);
      await rig.settle();
      final CatalogueVisibilityRead read = rig.read(request);
      expect(read.visibility!.status, CatalogueVisibilityStatus.tooCloudy);
      expect(read.tag, const CatalogueVisibilityTag('Too cloudy'));
      expect(read.guidance!.kind, CatalogueGuidanceKind.cloudOnly);
      expect(read.guidance!.verdict, 'Too cloudy');
      expect(read.guidance!.reason, contains('Forecast cloud covers'));
    });

    test(
        'an unknown brightness is quiet on a row and position only on the card, with no verdict invented',
        () async {
      await make(objects: <String, CelestialObject>{'sirius': _unknown});
      final CatalogueVisibilityRequest request =
          rig.request(_unknown, _siriusId);
      rig.watch(request);
      await rig.settle();
      final CatalogueVisibilityRead read = rig.read(request);
      expect(read.tag,
          const CatalogueVisibilityTag('Brightness unknown', quiet: true));
      expect(read.guidance!.kind, CatalogueGuidanceKind.unknownBrightness);
      expect(read.guidance!.verdict, isNull);
      expect(rig.targets.fixedSkyCalls, 0,
          reason: 'no geometry is asked for a brightness that does not exist');
    });

    test(
        'a forecast that misses the night keeps the clear-sky answer and says clouds are not included',
        () async {
      await make(weather: VisibilityWeather()..hours = 6);
      final CatalogueVisibilityRequest request =
          rig.request(_sirius, _siriusId);
      rig.watch(request);
      await rig.settle();
      final CatalogueVisibilityRead read = rig.read(request);
      expect(read.visibility!.status, CatalogueVisibilityStatus.rated);
      expect(read.visibility!.cloudIncluded, isFalse);
      expect(read.tag!.note, 'Clouds not included');
      expect(read.guidance!.note,
          'Cloud forecast unavailable · Clouds not included');
      expect(read.guidance!.retry, CatalogueGuidanceRetry.sky);
    });

    test(
        'a saved forecast is disclosed in the one pill only when it is stale, with its age',
        () async {
      final VisibilityWeather weather = VisibilityWeather()
        ..availability = Availability.stale
        ..savedAt = _utc(11, 17, 30);
      await make(weather: weather);
      final CatalogueVisibilityRequest request =
          rig.request(_sirius, _siriusId);
      rig.watch(request);
      await rig.settle();
      final CatalogueVisibilityRead read = rig.read(request);
      expect(read.visibility!.status, CatalogueVisibilityStatus.rated);
      // 17:30 saved, 20:30 now.
      expect(read.guidance!.note,
          'Cloud forecast saved 3 h ago · Clouds may have changed');
      expect(read.tag!.note, 'Cloud forecast saved 3 h ago');
      // A fresh forecast says nothing.
      await make();
      final CatalogueVisibilityRequest fresh = rig.request(_sirius, _siriusId);
      rig.watch(fresh);
      await rig.settle();
      expect(rig.read(fresh).guidance!.note, isNull);
      expect(rig.read(fresh).tag!.note, isNull);
    });

    test(
        'a forecast that ages from fresh to stale with no refresh gains its saved-copy disclosure without a new geometry (CR-01)',
        () async {
      // Saved at 17:30, read at 20:30 on a fresh envelope: no disclosure yet.
      final VisibilityWeather weather = VisibilityWeather()
        ..savedAt = _utc(11, 17, 30);
      await make(weather: weather);
      final CatalogueVisibilityRequest request =
          rig.request(_sirius, _siriusId);
      rig.watch(request);
      await rig.settle();
      expect(rig.read(request).guidance!.note, isNull);
      expect(rig.read(request).tag!.note, isNull);
      expect(rig.targets.fixedSkyCalls, 1);
      final int started = rig.scheduler.started;

      // The refetch fails: the same hours and the same saved time come back marked stale.
      weather.availability = Availability.stale;
      rig.container.invalidate(weatherForecastProvider);
      await rig.settle();

      final CatalogueVisibilityRead read = rig.read(request);
      expect(read.visibility!.status, CatalogueVisibilityStatus.rated);
      expect(read.guidance!.note,
          'Cloud forecast saved 3 h ago · Clouds may have changed');
      expect(read.tag!.note, 'Cloud forecast saved 3 h ago');
      expect(rig.targets.fixedSkyCalls, 1,
          reason: 'staleness changes a disclosure, not the geometry');
      expect(rig.scheduler.started, started,
          reason: 'the settled copy was reused, not calculated again');
    });

    test(
        'the cause words keep an old orbit, an unknown brightness and a comparison that cannot be made apart',
        () {
      expect(catalogueUnavailableWords(CatalogueVisibilityCause.staleOrbit),
          'Orbit data too old');
      expect(
          catalogueUnavailableWords(CatalogueVisibilityCause.unknownBrightness),
          'Brightness unknown');
      expect(
          catalogueUnavailableWords(
              CatalogueVisibilityCause.incompatibleBrightness),
          "Brightness can't be compared · No naked-eye verdict");
      expect(
          catalogueUnavailableWords(CatalogueVisibilityCause.calculationFailed),
          'Guidance calculation unavailable');
      expect(
          catalogueUnavailableWords(
              CatalogueVisibilityCause.unsupportedPosition),
          'Position not supported');
      expect(catalogueAgoWords(const Duration(minutes: 5)), '5 min');
      expect(catalogueAgoWords(const Duration(hours: 3)), '3 h');
      expect(catalogueAgoWords(const Duration(days: 3)), '3 days');
    });

    test(
        'a deep-sky object gets no naked-eye verdict from an integrated brightness, and asks for no geometry',
        () async {
      await make(objects: <String, CelestialObject>{'m31': _andromeda});
      final CatalogueVisibilityRequest request =
          rig.request(_andromeda, ObjectId.parse('1FXT000000003'));
      rig.watch(request);
      await rig.settle();
      final CatalogueVisibilityRead read = rig.read(request);
      expect(read.visibility!.cause,
          CatalogueVisibilityCause.incompatibleBrightness);
      expect(read.tag!.quiet, isTrue);
      expect(read.guidance!.note,
          "Brightness can't be compared · No naked-eye verdict");
      expect(rig.targets.fixedCalls + rig.targets.fixedSkyCalls, 0);
    });

    test(
        'a planet reaches the qualified service by its canonical identity, never a name',
        () async {
      await make();
      final CatalogueVisibilityRequest request = rig.request(_mars, _marsId);
      rig.watch(request);
      await rig.settle();
      expect(rig.targets.bodyCalls, 1);
      expect(rig.read(request).phase, CatalogueVisibilityPhase.settled);
      // Without a canonical identity nothing is computed from the name.
      final CatalogueVisibilityRequest nameless = rig.request(_mars, null);
      rig.watch(nameless);
      await rig.settle();
      expect(rig.targets.bodyCalls, 1);
      expect(rig.read(nameless).visibility!.cause,
          CatalogueVisibilityCause.unsupportedPosition);
    });

    test(
        'the Sun, a moon of another planet and a constellation are not scored: nothing is drawn and nothing is asked',
        () async {
      await make();
      for (final CelestialObject object in <CelestialObject>[
        _sun,
        _moonOfMars,
        _orion
      ]) {
        final CatalogueVisibilityRequest request = rig.request(object, null);
        rig.watch(request);
        await rig.settle();
        final CatalogueVisibilityRead read = rig.read(request);
        expect(read.phase, CatalogueVisibilityPhase.unsupported,
            reason: object.name);
        expect(read.tag, isNull, reason: object.name);
      }
      expect(
          rig.targets.bodyCalls +
              rig.targets.fixedCalls +
              rig.targets.fixedSkyCalls,
          0);
    });

    test(
        'a failed geometry is a typed calculation failure with a Retry, and is never remembered',
        () async {
      final VisibilityTargets targets = VisibilityTargets()
        ..fixedSkyOutcome = const AstronomyFailure<AstronomyTrajectory>(
            AstronomyFailureKind.calculation,
            recoverable: true);
      await make(targets: targets);
      final CatalogueVisibilityRequest request =
          rig.request(_sirius, _siriusId);
      rig.watch(request);
      await rig.settle();
      final CatalogueVisibilityRead read = rig.read(request);
      expect(
          read.visibility!.cause, CatalogueVisibilityCause.calculationFailed);
      expect(read.guidance!.note, 'Guidance calculation unavailable');
      expect(read.guidance!.retry, CatalogueGuidanceRetry.calculation);
      expect(rig.scheduler.cached, 0,
          reason: 'a failure is asked again, never served from the cache');
    });

    test('a date the engine does not cover keeps its own words', () async {
      final VisibilityTargets targets = VisibilityTargets()
        ..fixedSkyOutcome = const AstronomyDateUnsupported<AstronomyTrajectory>(
            AstronomyCoverageLimit.kernel);
      await make(targets: targets);
      final CatalogueVisibilityRequest request =
          rig.request(_sirius, _siriusId);
      rig.watch(request);
      await rig.settle();
      expect(rig.read(request).guidance!.note, 'Date not supported');
    });
  });

  group('an observer change discards old work and shows the new one', () {
    test('a late answer for the old night is never shown under the new one',
        () async {
      final VisibilityTargets targets = VisibilityTargets();
      final Completer<void> hold = Completer<void>();
      targets.holdNext = hold;
      await make(targets: targets);
      final CatalogueVisibilityRequest request =
          rig.request(_sirius, _siriusId);
      rig.watch(request);
      await rig.settle();
      expect(rig.read(request).phase, CatalogueVisibilityPhase.pending,
          reason: 'identity first, the verdict waits');
      expect(rig.read(request).tag,
          const CatalogueVisibilityTag('Checking visibility', quiet: true));
      expect(targets.fixedSkyCalls, 1);

      // The person chooses the next night while the first is still being calculated.
      await rig.tick(_utc(12, 20, 30));
      await rig.settle();
      expect(targets.fixedSkyCalls, 2,
          reason: 'the new night is a new calculation, started at once');
      final CatalogueVisibilityRead moved = rig.read(request);
      expect(moved.phase, CatalogueVisibilityPhase.settled);
      // The profile is for the first night only, so the second reads as no window.
      expect(moved.visibility!.status, CatalogueVisibilityStatus.notVisible);

      // The old night answers late: nothing from it appears.
      hold.complete();
      await rig.settle();
      final CatalogueVisibilityRead after = rig.read(request);
      expect(after.visibility!.status, CatalogueVisibilityStatus.notVisible);
      expect(after.tag, const CatalogueVisibilityTag('Not visible'));
      expect(rig.scheduler.started, 2);
    });
  });

  group('bounded work (T-18-12)', () {
    CatalogueVisibilityKey key(int i) => debugCatalogueVisibilityKey(
          const ObserverInputKey(latitude: 1, longitude: 2, model: 'm'),
          CatalogueVisibilitySubject(
              object: _sirius, id: ObjectId.parse('1FXT00000000$i')),
          _emptySet,
        );

    CatalogueVisibilityScience science() =>
        CatalogueVisibilityScience.unavailable(
            CatalogueVisibilityCause.noAstronomicalNight,
            nightStart: _nightStart,
            nightEnd: _nightStart.add(const Duration(hours: 12)));

    test('at most four run at once; the rest wait; the detail goes first',
        () async {
      final CatalogueVisibilityScheduler scheduler =
          CatalogueVisibilityScheduler();
      final List<Completer<CatalogueVisibilityScience>> gates =
          List<Completer<CatalogueVisibilityScience>>.generate(
              9, (_) => Completer<CatalogueVisibilityScience>());
      final List<int> order = <int>[];
      final List<Future<CatalogueVisibilityScience?>> results =
          <Future<CatalogueVisibilityScience?>>[
        for (int i = 0; i < 8; i++)
          scheduler.run(key(i),
              priority: false,
              wanted: () => true,
              compute: () {
                order.add(i);
                return gates[i].future;
              }),
      ];
      unawaited(scheduler.run(key(8),
          priority: true,
          wanted: () => true,
          compute: () {
            order.add(8);
            return gates[8].future;
          }));
      await Future<void>.delayed(Duration.zero);
      expect(scheduler.active, 4);
      expect(scheduler.queued, 5);
      expect(order, <int>[0, 1, 2, 3]);
      gates[0].complete(science());
      await Future<void>.delayed(Duration.zero);
      expect(order.last, 8,
          reason:
              'the detail request starts before the rows that were waiting');
      for (final Completer<CatalogueVisibilityScience> g in gates) {
        if (!g.isCompleted) g.complete(science());
      }
      await Future.wait(results);
      expect(scheduler.peakActive, 4);
      expect(scheduler.active, 0);
    });

    test(
        'the same key shares one calculation, and a settled result is served without another',
        () async {
      final CatalogueVisibilityScheduler scheduler =
          CatalogueVisibilityScheduler();
      int runs = 0;
      Future<CatalogueVisibilityScience> compute() async {
        runs++;
        return science();
      }

      final List<CatalogueVisibilityScience?> two =
          await Future.wait(<Future<CatalogueVisibilityScience?>>[
        scheduler.run(key(1),
            priority: false, wanted: () => true, compute: compute),
        scheduler.run(key(1),
            priority: true, wanted: () => true, compute: compute),
      ]);
      expect(runs, 1);
      expect(identical(two[0], two[1]), isTrue);
      await scheduler.run(key(1),
          priority: false, wanted: () => true, compute: compute);
      expect(runs, 1);
      expect(scheduler.started, 1);
    });

    test(
        'work nobody wants any more is dropped before it starts, and the cache stays bounded',
        () async {
      final CatalogueVisibilityScheduler scheduler =
          CatalogueVisibilityScheduler(maxActive: 1, capacity: 3);
      final Completer<CatalogueVisibilityScience> first =
          Completer<CatalogueVisibilityScience>();
      bool wanted = true;
      int ranSecond = 0;
      final Future<CatalogueVisibilityScience?> a = scheduler.run(key(1),
          priority: false, wanted: () => true, compute: () => first.future);
      final Future<CatalogueVisibilityScience?> b = scheduler.run(key(2),
          priority: false,
          wanted: () => wanted,
          compute: () async {
            ranSecond++;
            return science();
          });
      wanted = false;
      first.complete(science());
      await a;
      expect(await b, isNull);
      expect(ranSecond, 0,
          reason: 'a row scrolled away before its turn is never calculated');
      for (int i = 3; i < 8; i++) {
        await scheduler.run(key(i),
            priority: false,
            wanted: () => true,
            compute: () async => science());
      }
      expect(scheduler.cached, 3);
      expect(scheduler.holds(key(7)), isTrue);
      expect(scheduler.holds(key(3)), isFalse);
    });

    test('a late answer for work that stopped being wanted is not delivered',
        () async {
      final CatalogueVisibilityScheduler scheduler =
          CatalogueVisibilityScheduler();
      final Completer<CatalogueVisibilityScience> gate =
          Completer<CatalogueVisibilityScience>();
      bool wanted = true;
      final Future<CatalogueVisibilityScience?> result = scheduler.run(key(1),
          priority: false, wanted: () => wanted, compute: () => gate.future);
      await Future<void>.delayed(Duration.zero);
      wanted = false;
      gate.complete(science());
      expect(await result, isNull);
    });
  });

  group('rows', () {
    test(
        'a row asks only the repository the detail page reads, and draws nothing for families with no model',
        () async {
      await make();
      final ProviderSubscription<CatalogueVisibilityTag?> star = rig.container
          .listen(
              catalogueRowTagProvider(
                  const CatalogueRowRef('sirius', ObjectFamily.star)),
              (_, __) {});
      final ProviderSubscription<CatalogueVisibilityTag?> satellite =
          rig.container.listen(
              catalogueRowTagProvider(const CatalogueRowRef(
                  '1FXT000000002', ObjectFamily.artificialSatellite)),
              (_, __) {});
      final ProviderSubscription<CatalogueVisibilityTag?> small = rig.container
          .listen(
              catalogueRowTagProvider(const CatalogueRowRef(
                  'sbdb:C/2025R3', ObjectFamily.smallBody)),
              (_, __) {});
      final ProviderSubscription<CatalogueVisibilityTag?> online = rig.container
          .listen(
              catalogueRowTagProvider(
                  const CatalogueRowRef('gaia_dr3:1', ObjectFamily.star)),
              (_, __) {});
      await rig.settle();
      expect(star.read()!.label, 'Excellent');
      expect(satellite.read(), isNull);
      expect(small.read(), isNull);
      expect(online.read(), isNull,
          reason:
              'an identity the catalogue holds no object for is identity only');
      expect(rig.repository.asked, <String>['sirius', 'gaia_dr3:1'],
          reason: 'a satellite and a small body never reach the repository');
    });

    test(
        'while the observer is unsettled a row has its identity and a quiet pending tag',
        () async {
      rig =
          VisibilityRig(objects: <String, CelestialObject>{'sirius': _sirius});
      // Not started: the observer has not resolved.
      final ProviderSubscription<CatalogueVisibilityTag?> tag = rig.container
          .listen(
              catalogueRowTagProvider(
                  const CatalogueRowRef('sirius', ObjectFamily.star)),
              (_, __) {});
      expect(tag.read(),
          const CatalogueVisibilityTag('Checking visibility', quiet: true));
    });
  });

  // WR-04: the sky part of the key was a 32-bit hash, so two different skies
  // could share a cached classified verdict. It is a SHA-256 digest now.
  group('the sky part of the key is a digest of the sky (WR-04)', () {
    final RegExp hex64 = RegExp(r'^[0-9a-f]{64}$');

    test('it is 64 lowercase hex characters, the same for equal content', () {
      final Object a = skyFingerprint(_skyOf(<SkySample>[_sampleAt(0)]));
      expect(a, isA<String>());
      expect(hex64.hasMatch('$a'), isTrue, reason: 'a SHA-256 digest in lowercase hex');
      expect(skyFingerprint(_skyOf(<SkySample>[_sampleAt(0)])), a,
          reason: 'equal content gives the same digest');
      expect(skyFingerprint(_emptySet), isNot(a));
    });

    test('each field it covers changes it, and so does adding or removing a sample', () {
      final Object base = skyFingerprint(_skyOf(<SkySample>[_sampleAt(0)]));
      final Map<String, SkySampleSet> changed = <String, SkySampleSet>{
        'model': _skyOf(<SkySample>[_sampleAt(0)], model: 'other-model'),
        'verdict model': _skyOf(<SkySample>[_sampleAt(0)], verdictModel: 'other-verdict'),
        'night start': _skyOf(<SkySample>[_sampleAt(0)], nightStart: _nightStart.add(const Duration(minutes: 1))),
        'night end': _skyOf(<SkySample>[_sampleAt(0)], nightEnd: _nightStart.add(const Duration(hours: 13))),
        'zone ratio': _skyOf(<SkySample>[_sampleAt(0)], zoneRatio: 0.5),
        'moon illumination': _skyOf(<SkySample>[_sampleAt(0)], moon: 0.9),
        'sample time': _skyOf(<SkySample>[_sampleAt(0, time: _nightStart.add(const Duration(hours: 1)))]),
        'sun altitude': _skyOf(<SkySample>[_sampleAt(0, sun: -30)]),
        'limiting magnitude': _skyOf(<SkySample>[_sampleAt(0, nelm: 5.5)]),
        'dark flag': _skyOf(<SkySample>[_sampleAt(0, dark: false)]),
        'cloud percent': _skyOf(<SkySample>[_sampleAt(1)]),
        'cloud saved time': _skyOf(<SkySample>[_sampleAt(0, saved: DateTime.utc(2026, 10, 11, 17))]),
        'cloud omission': _skyOf(<SkySample>[_sampleAt(0, omission: SkyCloudOmission.notCovered)]),
        'an added sample': _skyOf(<SkySample>[_sampleAt(0), _sampleAt(0)]),
        'a removed sample': _skyOf(const <SkySample>[]),
      };
      for (final MapEntry<String, SkySampleSet> e in changed.entries) {
        expect(skyFingerprint(e.value), isNot(base), reason: 'a changed ${e.key} is a different sky');
      }
    });

    test('two skies that the old 32-bit formula could not tell apart get different keys', () {
      // Birthday search over one cloud percent value, with the previous formula held here only.
      final Map<int, double> seen = <int, double>{};
      double? a;
      double? b;
      const int bound = 2000000;
      for (int i = 0; i < bound && a == null; i++) {
        final double percent = i / 20000.0;
        final int legacy = _legacySkyFingerprint(_skyOf(<SkySample>[_sampleAt(percent)]));
        final double? earlier = seen[legacy];
        if (earlier != null) {
          a = earlier;
          b = percent;
        } else {
          seen[legacy] = percent;
        }
      }
      if (a == null || b == null) {
        fail('no collision of the 32-bit formula in $bound values: widen the search, never skip');
      }
      expect(a, isNot(b), reason: 'two different cloud values collide under the old formula');
      final SkySampleSet one = _skyOf(<SkySample>[_sampleAt(a)]);
      final SkySampleSet two = _skyOf(<SkySample>[_sampleAt(b)]);
      expect(_legacySkyFingerprint(one), _legacySkyFingerprint(two), reason: 'the old key could not tell them apart');
      expect(skyFingerprint(one), isNot(skyFingerprint(two)));
      const ObserverInputKey observer = ObserverInputKey(latitude: 1, longitude: 2, model: 'm');
      final CatalogueVisibilitySubject subject = CatalogueVisibilitySubject(object: _sirius, id: _siriusId);
      expect(debugCatalogueVisibilityKey(observer, subject, one), isNot(debugCatalogueVisibilityKey(observer, subject, two)),
          reason: 'a cached verdict can never be handed to the other sky');
    });

    test('two subjects that differ only in the solar-system marker are different keys', () {
      const CelestialObject star = CelestialObject(
          id: 'twin', name: 'Twin', type: CelestialType.star, iconPath: '', magnitude: 1, ra: 10, dec: 20);
      const CelestialObject body = CelestialObject(
          id: 'twin', name: 'Twin', type: CelestialType.star, iconPath: '', magnitude: 1, ra: 10, dec: 20, ephemerisId: 4);
      final CatalogueVisibilitySubject fixed = CatalogueVisibilitySubject(object: star, id: _siriusId);
      final CatalogueVisibilitySubject solar = CatalogueVisibilitySubject(object: body, id: _siriusId);
      expect(fixed.family, CatalogueVisibilityFamily.star);
      expect(solar.family, CatalogueVisibilityFamily.planet, reason: 'the marker decides the family');
      expect(fixed, isNot(solar));
    });
  });
}

/// A sample set on the fixed night, with one field open for a test to change.
SkySampleSet _skyOf(List<SkySample> samples,
        {String model = skySamplesModel,
        String verdictModel = skyVerdictModel,
        DateTime? nightStart,
        DateTime? nightEnd,
        double? zoneRatio = 0.25,
        double? moon = 0.1}) =>
    SkySampleSet(
      model: model,
      verdictModel: verdictModel,
      latitude: 1,
      longitude: 2,
      elevationM: null,
      nightStart: nightStart ?? _nightStart,
      nightEnd: nightEnd ?? _nightStart.add(const Duration(hours: 12)),
      zoneRatio: zoneRatio,
      moonIllumination: moon,
      naturalMean: 1,
      naturalProvenance: SolarFluxProvenance.reference,
      samples: samples,
      aerosolDefaultedHours: 0,
    );

/// One hour of sky with a forecast cloud of [percent] (or none, when [omission] is given).
SkySample _sampleAt(double percent,
    {DateTime? time,
    double sun = -25,
    double nelm = 6.2,
    bool dark = true,
    DateTime? saved,
    SkyCloudOmission? omission}) {
  final SkyHour clear = SkyHour(
      dark: dark,
      cloud: 0,
      rArt: 0.1,
      bMoon: 0.1,
      sqm: 21,
      nelm: nelm,
      usable: true,
      utility: 1,
      aerosolLoss: 0,
      rEq: 0.2);
  return SkySample(
    time: time ?? _nightStart,
    sunAltitude: sun,
    moonAltitude: -10,
    aod550: 0.1,
    aerosolDefaulted: false,
    cloud: omission != null ? SkyCloud.omitted(omission) : SkyCloud.forecast(percent, updatedAt: saved),
    clear: clear,
    forecast: null,
  );
}

/// The 32-bit formula the key used before WR-04, kept only to find a collision.
int _legacySkyFingerprint(SkySampleSet set) => Object.hash(
      set.model,
      set.verdictModel,
      set.nightStart,
      set.nightEnd,
      set.zoneRatio,
      set.moonIllumination,
      Object.hashAll(<Object?>[
        for (final SkySample s in set.samples)
          Object.hash(s.time, s.sunAltitude, s.limitingMagnitude, s.dark, s.cloud.percent, s.cloud.updatedAt, s.cloud.omission),
      ]),
    );

/// A sky set with no samples, enough to build a key from.
final SkySampleSet _emptySet = SkySampleSet(
  model: skySamplesModel,
  verdictModel: skyVerdictModel,
  latitude: 1,
  longitude: 2,
  elevationM: null,
  nightStart: _nightStart,
  nightEnd: _nightStart.add(const Duration(hours: 12)),
  zoneRatio: null,
  moonIllumination: null,
  naturalMean: 1,
  naturalProvenance: SolarFluxProvenance.reference,
  samples: const <SkySample>[],
  aerosolDefaultedHours: 0,
);
