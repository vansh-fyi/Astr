// The ISS observing site (Phase 17, D-05, D-06). The height budget, the geoid
// grid rule and the reference sites were predeclared in
// docs/iss-elevation-qualification.md before any comparison.
//
// The reference heights are GNSS station coordinates and one NOAA survey mark,
// independent of the elevation model; the undulations beside them were
// evaluated with PROJ on the 2.5 minute EGM2008 grid. The orbit is synthetic
// and only resembles the station's.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/providers/astronomy_observer_site_provider.dart';
import 'package:astr/core/providers/iss_observer_site_provider.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/catalog/data/services/satellite_observing.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/services/i_catalogue_observing.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_timezone.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/data/datasources/open_meteo_weather_service.dart';
import 'package:astr/features/dashboard/data/models/weather_cache_entry.dart';
import 'package:astr/features/dashboard/data/repositories/cached_weather_repository.dart';
import 'package:astr/features/dashboard/data/repositories/weather_repository_impl.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:timezone/data/latest.dart' as tz_data;

const String _referencePath = 'test/fixtures/ephemeris/iss_elevation_reference.json';

// Predeclared limits (section 2 of the document).
const double _budgetMetres = 100;
const double _gridLimitMetres = 10;
const double _rangeKm = 0.1;
const double _directionDegrees = 0.02;
const Duration _passTime = Duration(seconds: 1);
const double _qualifyingPeakDegrees = 10;

final Map<String, dynamic> _reference = jsonDecode(File(_referencePath).readAsStringSync()) as Map<String, dynamic>;
final List<Map<String, dynamic>> _sites = (_reference['sites'] as List<dynamic>).cast<Map<String, dynamic>>();

Map<String, dynamic> _station(String code) => _sites.firstWhere((Map<String, dynamic> s) => s['site'] == code);
double _number(Map<String, dynamic> m, String key) => (m[key] as num).toDouble();

Uint8List _assetBytes() => File(Egm2008Grid.asset).readAsBytesSync();
final Egm2008Grid _grid = Egm2008Grid.fromBytes(ByteData.sublistView(_assetBytes()));

final DateTime _now = DateTime.utc(2026, 12, 20, 18);

DataEnvelope<WeatherForecast> _forecast(
  double? elevation, {
  required double latitude,
  required double longitude,
  String provider = 'open-meteo',
  int schema = 1,
  bool provenance = true,
}) =>
    DataEnvelope<WeatherForecast>(
      availability: Availability.available,
      payload: WeatherForecast(
          hours: const <HourlyForecast>[], grid: WeatherGrid(latitude: latitude, longitude: longitude, elevationM: elevation)),
      provenance: provenance ? Provenance(provider: provider, schemaVersion: schema, fetchedAt: _now) : null,
    );

IssObserverSite _qualify(Map<String, dynamic> s, {double? elevation}) => qualifyIssObserverSite(
      latitude: _number(s, 'latitude'),
      longitude: _number(s, 'longitude'),
      timeZoneId: 'UTC',
      forecast: _forecast(elevation ?? _number(s, 'openMeteoElevationMetres'),
          latitude: _number(s, 'gridLatitude'), longitude: _number(s, 'gridLongitude')),
      geoid: _grid,
    );

double _height(IssObserverSite site) => (site as IssSiteQualified).site.verifiedHeight!.metres;
IssSiteRefusal _refusal(IssObserverSite site) => (site as IssSiteUnavailable).refusal;

final ObjectId _id = ObjectId.parse('1FXT000000001');
const Provenance _identity = Provenance(provider: 'fixture', schemaVersion: 1);
final DateTime _epoch = DateTime.utc(2026, 12, 20);

SatelliteOrbitInput _orbit() => SatelliteOrbitInput(
      objectId: _id,
      source: 'celestrak-gp',
      solutionId: 'synthetic',
      schemaVersion: 1,
      epoch: _epoch,
      fetchedAt: _epoch,
      elements: const SatelliteMeanElements(
        meanMotionRevolutionsPerDay: 15.5,
        eccentricity: 0.0005,
        inclinationDegrees: 51.64,
        ascendingNodeDegrees: 100,
        argumentOfPericenterDegrees: 40,
        meanAnomalyDegrees: 0,
        bstar: 0.0001,
      ),
    );

final SatelliteObserving _observing = SatelliteObserving.withElementAge(
    <SatelliteOrbitClass, Duration>{SatelliteOrbitClass.nearEarth: const Duration(days: 30)});

AstronomyObserverSite _at(Map<String, dynamic> s, double heightMetres) => AstronomyObserverSite(
      latitudeDegrees: _number(s, 'latitude'),
      longitudeDegrees: _number(s, 'longitude'),
      timeZoneId: 'UTC',
      verifiedHeight: VerifiedEllipsoidalHeight(metres: heightMetres, source: 'reference'),
    );

Future<List<GeometricPass>> _passes(AstronomyObserverSite site) async {
  final CatalogueObservation<List<GeometricPass>> answer = await _observing.geometricPasses(
    CatalogueObservationRequest(
        objectId: _id, site: site, instant: _epoch, until: _epoch.add(const Duration(days: 3)), orbit: _orbit()),
    _orbit(),
    identity: _identity,
  );
  return answer.computation!;
}

Future<CelestialPosition> _position(AstronomyObserverSite site, DateTime at) async {
  final CatalogueObservation<CelestialPosition> answer = await _observing.position(
    CatalogueObservationRequest(objectId: _id, site: site, instant: at, orbit: _orbit()),
    _orbit(),
    name: 'synthetic',
    identity: _identity,
  );
  return answer.computation!;
}

double _separation(CelestialPosition a, CelestialPosition b) {
  List<double> unit(CelestialPosition p) {
    final double alt = p.altitude * math.pi / 180;
    final double az = p.azimuth * math.pi / 180;
    return <double>[math.cos(alt) * math.cos(az), math.cos(alt) * math.sin(az), math.sin(alt)];
  }

  final List<double> u = unit(a);
  final List<double> v = unit(b);
  final double chord = math.sqrt(<int>[0, 1, 2].fold<double>(0, (double s, int i) => s + math.pow(u[i] - v[i], 2)));
  return 2 * math.asin(math.min(1, chord / 2)) * 180 / math.pi;
}

/// Holds two heights at one site to the limits of section 2, over every pass
/// that peaks at ten degrees or higher.
Future<void> _holdsToBudget(Map<String, dynamic> s, double reference, double other) async {
  final String where = '${s['site']} $other against $reference';
  final AstronomyObserverSite a = _at(s, reference);
  final AstronomyObserverSite b = _at(s, other);
  bool high(GeometricPass p) => p.peakAltitudeDegrees >= _qualifyingPeakDegrees;
  final List<GeometricPass> expected = (await _passes(a)).where(high).toList();
  final List<GeometricPass> actual = (await _passes(b)).where(high).toList();
  expect(expected, isNotEmpty, reason: where);
  expect(actual, hasLength(expected.length), reason: where);
  for (int i = 0; i < expected.length; i++) {
    final GeometricPass e = expected[i];
    final GeometricPass f = actual[i];
    for (final (DateTime, DateTime) pair in <(DateTime, DateTime)>[
      (e.riseUtc!, f.riseUtc!),
      (e.peakUtc, f.peakUtc),
      (e.setUtc!, f.setUtc!),
    ]) {
      expect(pair.$1.difference(pair.$2).abs(), lessThanOrEqualTo(_passTime), reason: where);
    }
    expect((e.peakAltitudeDegrees - f.peakAltitudeDegrees).abs(), lessThanOrEqualTo(_directionDegrees), reason: where);
    for (final DateTime at in <DateTime>[e.riseUtc!, e.peakUtc, e.setUtc!]) {
      final CelestialPosition p = await _position(a, at);
      final CelestialPosition q = await _position(b, at);
      expect(_separation(p, q), lessThanOrEqualTo(_directionDegrees), reason: where);
      expect((p.distance - q.distance).abs() * 149597870.7, lessThanOrEqualTo(_rangeKm + 1e-6), reason: where);
    }
  }
}

class _Context extends AstrContextNotifier {
  _Context(this.initial);
  final AstrContext initial;
  @override
  Future<AstrContext> build() async => initial;
  void select(AstrContext next) => state = AsyncData<AstrContext>(next);
}

/// The parsed-response shape of the weather datasource, without a Dio call.
class _Service extends OpenMeteoWeatherService {
  _Service() : super(Dio());

  final List<GeoLocation> requests = <GeoLocation>[];
  final Map<GeoLocation, double?> elevations = <GeoLocation, double?>{};

  /// A place held here answers only when its completer does.
  final Map<GeoLocation, Completer<void>> held = <GeoLocation, Completer<void>>{};
  bool offline = false;
  DateTime now = _now;

  @override
  Future<Map<String, dynamic>> getHourlyForecast(GeoLocation location) async {
    requests.add(location);
    await held[location]?.future;
    if (offline) {
      throw DioException(requestOptions: RequestOptions(), type: DioExceptionType.connectionError);
    }
    final (DateTime start, DateTime end) = weatherWindow(location, now);
    final List<String> times = <String>[
      for (DateTime t = start; t.isBefore(end); t = t.add(const Duration(hours: 1))) t.toIso8601String(),
    ];
    List<double> all(double value) => List<double>.filled(times.length, value);
    return <String, dynamic>{
      'grid': <String, dynamic>{
        'latitude': location.latitude,
        'longitude': location.longitude,
        'elevation': elevations[location],
      },
      'time': times,
      'temperature': all(10),
      'humidity': all(50),
      'cloudCover': all(20),
      'windSpeed': all(5),
      'weatherCode': all(0),
    };
  }
}

GeoLocation _place(Map<String, dynamic> s) =>
    GeoLocation(latitude: _number(s, 'latitude'), longitude: _number(s, 'longitude'));

AstrContext _contextAt(GeoLocation location) =>
    AstrContext(selectedDate: _now, location: location, origin: SelectionOrigin.manual);

Future<CurrentInput<IssObserverSite>> _settled(ProviderContainer container) async {
  await container.read(astrContextProvider.future);
  await container.read(issObserverSiteResultProvider.future);
  await pumpEventQueue();
  await container.read(issObserverSiteResultProvider.future);
  return container.read(issObserverSiteProvider);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(tz_data.initializeTimeZones);

  group('geoid grid', () {
    test('the app bundles the qualified grid', () async {
      expect(Egm2008Grid.fromBytes(await rootBundle.load(Egm2008Grid.asset)).undulationMetres(90, 0),
          closeTo(14.9, 0.1));
    });

    test('any other bytes are refused', () {
      final Uint8List short = _assetBytes().sublist(2);
      final Uint8List changed = _assetBytes()..[1000] ^= 1;
      for (final Uint8List bytes in <Uint8List>[short, changed, Uint8List(0)]) {
        expect(() => Egm2008Grid.fromBytes(ByteData.sublistView(bytes)), throwsFormatException);
      }
    });

    test('is continuous across the antimeridian and bounded at the poles', () {
      expect(_grid.undulationMetres(12.3, 180), _grid.undulationMetres(12.3, -180));
      expect(_grid.undulationMetres(-90, 37), closeTo(-30.15, 0.1));
      expect(() => _grid.undulationMetres(91, 0), throwsArgumentError);
      expect(() => _grid.undulationMetres(0, double.nan), throwsArgumentError);
    });

    test('agrees with PROJ on the 2.5 minute grid at every reference site', () {
      for (final Map<String, dynamic> s in _sites) {
        expect(_grid.undulationMetres(_number(s, 'latitude'), _number(s, 'longitude')),
            closeTo(_number(s, 'projUndulationMetres'), _gridLimitMetres), reason: '${s['site']}');
      }
    });
  });

  group('reference sites', () {
    test('cover the predeclared categories', () {
      expect(_sites.map((Map<String, dynamic> s) => s['category']), <String>[
        'flat', 'high', 'urban', 'steep', 'coastal', 'negative ellipsoidal height', 'below sea level', //
      ]);
      expect(_reference['budgetMetres'], _budgetMetres);
    });

    for (final Map<String, dynamic> s in _sites) {
      test('${s['site']} (${s['category']}) is within the budget', () {
        final IssSiteQualified site = _qualify(s) as IssSiteQualified;
        final double reference = _number(s, 'referenceEllipsoidalMetres');
        expect(_height(site), closeTo(reference, _budgetMetres));
        expect(site.orthometricMetres, _number(s, 'openMeteoElevationMetres'));
        expect(_height(site), site.orthometricMetres + site.undulationMetres);
        if (site.undulationMetres.abs() > 20) {
          expect((_height(site) - reference).abs(), lessThan((site.orthometricMetres - reference).abs()));
        }
      });

      test('${s['site']} passes and position hold to the limits', () async {
        final double reference = _number(s, 'referenceEllipsoidalMetres');
        await _holdsToBudget(s, reference, _height(_qualify(s)));
      });
    }

    test('the whole 100 m budget holds to the limits, above and below', () async {
      for (final Map<String, dynamic> s in _sites) {
        final double reference = _number(s, 'referenceEllipsoidalMetres');
        await _holdsToBudget(s, reference, reference + _budgetMetres);
        await _holdsToBudget(s, reference, reference - _budgetMetres);
      }
    });
  });

  group('refusals', () {
    final Map<String, dynamic> s = _station('MAS100ESP');
    IssObserverSite qualify(DataEnvelope<WeatherForecast> forecast, {double? latitude, double? longitude}) =>
        qualifyIssObserverSite(
          latitude: latitude ?? _number(s, 'latitude'),
          longitude: longitude ?? _number(s, 'longitude'),
          timeZoneId: 'UTC',
          forecast: forecast,
          geoid: _grid,
        );
    DataEnvelope<WeatherForecast> here(double? elevation,
            {String provider = 'open-meteo', int schema = 1, bool provenance = true, double north = 0}) =>
        _forecast(elevation,
            latitude: _number(s, 'latitude') + north,
            longitude: _number(s, 'longitude'),
            provider: provider,
            schema: schema,
            provenance: provenance);

    test('no elevation is unavailable with the weather reason, never sea level', () {
      expect(qualify(const DataEnvelope<WeatherForecast>.failed(FailureReason.offline)),
          const IssSiteUnavailable(IssSiteRefusal.elevationUnavailable, reason: FailureReason.offline));
      expect(_refusal(qualify(here(null))), IssSiteRefusal.elevationUnavailable);
    });

    test('another provider, schema or place is not qualified', () {
      for (final DataEnvelope<WeatherForecast> forecast in <DataEnvelope<WeatherForecast>>[
        here(154, provider: 'another'),
        here(154, schema: 2),
        here(154, provenance: false),
        here(154, north: 0.6),
      ]) {
        expect(_refusal(qualify(forecast)), IssSiteRefusal.elevationUnqualified);
      }
    });

    test('the weather schema the evidence was read against is the current one', () {
      expect(issQualifiedWeatherSchema, WeatherRepositoryImpl.schemaVersion);
    });

    test('a grid cell across the antimeridian is still near', () {
      final IssObserverSite site = qualifyIssObserverSite(
        latitude: -17,
        longitude: 179.98,
        timeZoneId: 'UTC',
        forecast: _forecast(5, latitude: -17, longitude: -179.95),
        geoid: _grid,
      );
      expect(site, isA<IssSiteQualified>());
    });

    test('an elevation or height outside the ground range is refused', () {
      for (final double elevation in <double>[double.nan, double.infinity, -501, 9001]) {
        expect(_refusal(qualify(here(elevation))), IssSiteRefusal.elevationOutOfRange, reason: '$elevation');
      }
      // South of India the geoid is about 100 m down: -550 m is then too low.
      final IssObserverSite low = qualifyIssObserverSite(
        latitude: 5,
        longitude: 79,
        timeZoneId: 'UTC',
        forecast: _forecast(-500, latitude: 5, longitude: 79),
        geoid: _grid,
      );
      expect(_refusal(low), IssSiteRefusal.elevationOutOfRange);
    });
  });

  group('through the weather the app holds', () {
    final Map<String, dynamic> s = _station('MAS100ESP');
    late Directory directory;
    late _Service service;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('iss_site_');
      Hive.init(directory.path);
      if (!Hive.isAdapterRegistered(4)) Hive.registerAdapter(WeatherCacheEntryAdapter());
      await Hive.openBox<WeatherCacheEntry>('weatherCache');
      service = _Service()..elevations[_place(s)] = _number(s, 'openMeteoElevationMetres');
    });

    tearDown(() async {
      await Hive.close();
      await directory.delete(recursive: true);
    });

    ProviderContainer open(_Context context) {
      final ProviderContainer container = ProviderContainer(overrides: <Override>[
        astrContextProvider.overrideWith(() => context),
        weatherServiceProvider.overrideWithValue(service),
        observerClockProvider.overrideWithValue(() => service.now),
      ]);
      addTearDown(container.dispose);
      container.listen(issObserverSiteProvider, (CurrentInput<IssObserverSite>? _, CurrentInput<IssObserverSite> __) {});
      return container;
    }

    test('one forecast request gives the selected place its height', () async {
      final ProviderContainer container = open(_Context(_contextAt(_place(s))));
      final CurrentInput<IssObserverSite> input = await _settled(container);
      final IssSiteQualified site = input.value! as IssSiteQualified;
      expect(_height(site), closeTo(_number(s, 'referenceEllipsoidalMetres'), _budgetMetres));
      expect(site.site.latitudeDegrees, _number(s, 'latitude'));
      expect(site.site.timeZoneId, _contextAt(_place(s)).timezone);
      expect(site.elevationFetchedAt, _now);
      expect(service.requests, <GeoLocation>[_place(s)]);
    });

    Box<WeatherCacheEntry> box() => Hive.box<WeatherCacheEntry>('weatherCache');
    String key(GeoLocation p) => 'weather_v3_hours_${CachedWeatherRepository.locationKey(p)}';

    /// Opens the place online, then closes the app.
    Future<void> visit(GeoLocation place) async {
      final ProviderContainer container = open(_Context(_contextAt(place)));
      await _settled(container);
      await pumpEventQueue();
      container.dispose();
    }

    /// Reopens the app [after] the first visit with no connection.
    Future<IssObserverSite> offlineAt(GeoLocation place, Duration after) async {
      service
        ..offline = true
        ..now = _now.add(after);
      final ProviderContainer container = open(_Context(_contextAt(place)));
      return (await _settled(container)).value!;
    }

    WeatherCacheEntry withJson(WeatherCacheEntry entry, String json) => WeatherCacheEntry(
        h3Index: entry.h3Index, date: entry.date, fetchedAt: entry.fetchedAt, cacheKey: entry.cacheKey, jsonData: json);

    Future<void> rewrite(GeoLocation place, void Function(Map<String, dynamic> data) change) async {
      final WeatherCacheEntry entry = box().get(key(place))!;
      final Map<String, dynamic> data = jsonDecode(entry.jsonData) as Map<String, dynamic>;
      change(data);
      await box().put(key(place), withJson(entry, jsonEncode(data)));
    }

    const GeoLocation other = GeoLocation(latitude: 51.5, longitude: 0);
    const GeoLocation third = GeoLocation(latitude: 28.6, longitude: 77.2);
    const GeoLocation fourth = GeoLocation(latitude: -33.9, longitude: 151.2);

    test('the elevation outlives its weather hours and a restart, offline', () async {
      await visit(_place(s));
      final IssSiteQualified site = await offlineAt(_place(s), const Duration(days: 40)) as IssSiteQualified;
      expect(_height(site), closeTo(_number(s, 'referenceEllipsoidalMetres'), _budgetMetres));
      expect(site.elevationFetchedAt, _now);
      final Map<String, dynamic> data = jsonDecode(box().get(key(_place(s)))!.jsonData) as Map<String, dynamic>;
      expect(data['hours'], isEmpty, reason: 'every weather hour had expired');
    });

    test('a recent place keeps its elevation for six days', () async {
      service.elevations[other] = 20;
      await visit(_place(s));
      service.now = _now.add(const Duration(days: 1));
      await visit(other);
      expect(await offlineAt(_place(s), const Duration(days: 5)), isA<IssSiteQualified>());
    });

    test('a place left more than six days ago is forgotten once another is opened', () async {
      service.elevations[other] = 20;
      await visit(_place(s));
      service.now = _now.add(const Duration(days: 1));
      await visit(other);
      // Opening another place after the six days is what drops the first one.
      await offlineAt(other, const Duration(days: 8));
      expect(await offlineAt(_place(s), const Duration(days: 8, hours: 1)),
          const IssSiteUnavailable(IssSiteRefusal.elevationUnavailable, reason: FailureReason.offline));
    });

    test('only the selected place and two recent ones keep an elevation', () async {
      for (final GeoLocation place in <GeoLocation>[other, third, fourth]) {
        service.elevations[place] = 20;
      }
      await visit(_place(s));
      for (final GeoLocation place in <GeoLocation>[other, third, fourth]) {
        service.now = service.now.add(const Duration(minutes: 1));
        await visit(place);
      }
      expect(_refusal(await offlineAt(_place(s), const Duration(hours: 1))), IssSiteRefusal.elevationUnavailable);
    });

    test('a weather-only row stays readable and gives no height', () async {
      await visit(_place(s));
      await rewrite(_place(s), (Map<String, dynamic> data) => (data['grid'] as Map<String, dynamic>).remove('elevation'));
      expect(_refusal(await offlineAt(_place(s), const Duration(hours: 1))), IssSiteRefusal.elevationUnavailable);
      final Map<String, dynamic> data = jsonDecode(box().get(key(_place(s)))!.jsonData) as Map<String, dynamic>;
      expect(data['hours'], isNotEmpty);
    });

    test('an unqualified row gives no height', () async {
      await visit(_place(s));
      await rewrite(_place(s), (Map<String, dynamic> data) => data['schema'] = 2);
      expect(_refusal(await offlineAt(_place(s), const Duration(hours: 1))), IssSiteRefusal.elevationUnqualified);
    });

    test('a damaged row gives no height', () async {
      await visit(_place(s));
      await box().put(key(_place(s)), withJson(box().get(key(_place(s)))!, '{"grid":'));
      expect(_refusal(await offlineAt(_place(s), const Duration(hours: 1))), IssSiteRefusal.elevationUnavailable);
    });

    test('a GPS fix and a map pick of one place are the same site', () async {
      final _Context context = _Context(_contextAt(_place(s)));
      final ProviderContainer container = open(context);
      final IssObserverSite picked = (await _settled(container)).value!;
      context.select(AstrContext(selectedDate: _now.add(const Duration(hours: 5)), location: _place(s)));
      expect(container.read(issObserverSiteProvider).value, picked, reason: 'no reload for origin or time');
      expect((await _settled(container)).value, picked);
      expect(service.requests, hasLength(1));
    });

    test('another fix a few metres away is another place', () async {
      await visit(_place(s));
      final GeoLocation moved =
          GeoLocation(latitude: _number(s, 'latitude') + 0.0001, longitude: _number(s, 'longitude'));
      expect(_refusal(await offlineAt(moved, const Duration(hours: 1))), IssSiteRefusal.elevationUnavailable);
    });

    test('a late answer for the place left behind never reaches the new one', () async {
      service.elevations[other] = 20;
      service.held[_place(s)] = Completer<void>();
      final _Context context = _Context(_contextAt(_place(s)));
      final ProviderContainer container = open(context);
      await container.read(astrContextProvider.future);
      await pumpEventQueue();
      expect(container.read(issObserverSiteProvider).isLoading, isTrue);

      context.select(_contextAt(other));
      final IssSiteQualified second = (await _settled(container)).value! as IssSiteQualified;
      expect(second.orthometricMetres, 20);

      service.held[_place(s)]!.complete();
      await pumpEventQueue();
      final CurrentInput<IssObserverSite> after = await _settled(container);
      expect(after.key!.latitude, other.latitude);
      expect(after.value, second);
    });

    test('another place is pending at once, never with the last height', () async {
      service.elevations[other] = 20;
      final _Context context = _Context(_contextAt(_place(s)));
      final ProviderContainer container = open(context);
      await _settled(container);
      context.select(_contextAt(other));
      expect(container.read(issObserverSiteProvider).value, isNull);
      expect(container.read(issObserverSiteProvider).isLoading, isTrue);
      await _settled(container);
    });

    test('other astronomy keeps its own height', () async {
      final ProviderContainer container = open(_Context(_contextAt(_place(s))));
      expect((await _settled(container)).value, isA<IssSiteQualified>());
      expect(container.read(astronomyObserverSiteProvider)!.verifiedHeight, isNull);
    });

    test('a damaged grid refuses the site', () async {
      final ProviderContainer container = ProviderContainer(overrides: <Override>[
        astrContextProvider.overrideWith(() => _Context(_contextAt(_place(s)))),
        weatherServiceProvider.overrideWithValue(service),
        observerClockProvider.overrideWithValue(() => _now),
        egm2008GridProvider.overrideWith((Ref ref) async => throw const FormatException('damaged')),
      ]);
      addTearDown(container.dispose);
      container.listen(issObserverSiteProvider, (CurrentInput<IssObserverSite>? _, CurrentInput<IssObserverSite> __) {});
      expect((await _settled(container)).value, const IssSiteUnavailable(IssSiteRefusal.conversionUnavailable));
    });
  });
}
