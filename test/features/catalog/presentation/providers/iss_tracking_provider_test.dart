// The ISS projection through the real provider graph (Phase 17, ISS-02 to
// ISS-04; D-03, D-06, D-08, D-13): the production composition of the observing
// service, the orbit repository and the owned cache over real Hive boxes, with
// a fake transport, fake clocks and a controllable site, place and forecast.
//
// The orbit is the made-up 51.6 degree set of
// test/fixtures/ephemeris/iss_visibility.json, whose passes and viewing
// intervals were computed by scripts/ephemeris/generate_iss_visibility_reference.py
// with CSPICE and ERFA. It shares no code with the app, so it is an independent
// control of the provider's output. No class element-age limit is measured;
// most computed cases run inside a test-only age window. The group "the shipped
// graph" runs with no override of the satellite service and checks the one
// provisional station limit (owner waiver, 2026-12-25); an explicit empty
// injection checks the unavailable state. Nothing here opens a connection.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/providers/iss_observer_site_provider.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_recents_store.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart' show kIssObjectId;
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/data/services/iss_pass_visibility.dart';
import 'package:astr/features/catalog/data/services/satellite_observing.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/services/i_catalogue_observing.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_artifacts_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_observing_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_recents_provider.dart';
import 'package:astr/features/catalog/presentation/providers/iss_tracking_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/hive/hive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

// --- The independent control ------------------------------------------------

final Map<String, dynamic> _fixture =
    jsonDecode(File('test/fixtures/ephemeris/iss_visibility.json').readAsStringSync()) as Map<String, dynamic>;
final Map<String, dynamic> _control = (_fixture['reference'] as List<dynamic>)
    .cast<Map<String, dynamic>>()
    .firstWhere((Map<String, dynamic> c) => c['key'] == 'synthetic-greenwich');
final Map<String, dynamic> _tolerance = _fixture['tolerance'] as Map<String, dynamic>;
final Map<String, dynamic> _elements = _control['elements'] as Map<String, dynamic>;
final Map<String, dynamic> _observer = _control['observer'] as Map<String, dynamic>;
final List<Map<String, dynamic>> _expected = (_control['expected'] as List<dynamic>).cast<Map<String, dynamic>>();

double _number(Object? value) => (value! as num).toDouble();
DateTime _time(Object? value) => DateTime.parse(value! as String);

final DateTime _epoch = _time(_elements['epochUtc']);
final DateTime _start = _time((_control['window'] as Map<String, dynamic>)['fromUtc']);
const Duration _testAge = Duration(days: 3);

/// The control's element set in CelesTrak's CSV shape.
String _gp({String epoch = '2026-12-19T00:00:00.000000', String meanAnomaly = '0.0000'}) {
  final Map<String, String> row = <String, String>{
    'OBJECT_NAME': 'ISS (ZARYA)',
    'OBJECT_ID': '1998-067A',
    'EPOCH': epoch,
    'MEAN_MOTION': '15.50000000',
    'ECCENTRICITY': '.00050000',
    'INCLINATION': '51.6000',
    'RA_OF_ASC_NODE': '120.0000',
    'ARG_OF_PERICENTER': '60.0000',
    'MEAN_ANOMALY': meanAnomaly,
    'EPHEMERIS_TYPE': '0',
    'NORAD_CAT_ID': '25544',
    'BSTAR': '.10000000E-3',
  };
  return '${row.keys.join(',')}\r\n${row.values.join(',')}\r\n';
}

final Uri _gpUri = Uri.https('celestrak.org', '/NORAD/elements/gp.php', <String, String>{'CATNR': '25544', 'FORMAT': 'CSV'});

// --- Doubles ---------------------------------------------------------------

/// The observing service under test.
enum _Satellite { testWindow, emptyInjection, shipped }

class _Clock {
  _Clock(this.time);

  DateTime time;

  DateTime call() => time;

  void advance(Duration by) => time = time.add(by);
}

/// Answers from a queue. An unexpected request fails the test.
class _FakeTransport implements IOrbitProviderTransport {
  final List<Object> answers = <Object>[];
  final List<Uri> asked = <Uri>[];

  /// While set, answers wait for it.
  Completer<void>? gate;

  @override
  bool get isSupported => true;

  @override
  Future<OrbitHttpResponse> get(Uri uri,
      {required String userAgent, required Duration timeout, required int maxBytes}) async {
    asked.add(uri);
    await (gate?.future ?? Future<void>.value());
    if (answers.isEmpty) fail('unexpected request to ${uri.host}');
    final Object answer = answers.removeAt(0);
    if (answer is OrbitTransportFault) throw OrbitTransportException(answer);
    return answer as OrbitHttpResponse;
  }

  void body(String text) => answers.add(OrbitHttpResponse(200, body: utf8.encode(text)));

  void status(int code) => answers.add(OrbitHttpResponse(code));
}

final SpkType2 _kernel = SpkType2.view(ByteData.sublistView(File(BundledKernel.asset).readAsBytesSync()));

/// The Sun the app uses, counted, and optionally held.
class _CountingSun extends JplObservingEphemeris {
  _CountingSun() : super(loadKernel: () async => _kernel);

  int asked = 0;
  Completer<void>? gate;

  @override
  Future<AstronomyOutcome<AstronomySunSighting Function(DateTime)>> sunOver({
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) async {
    asked++;
    await gate?.future;
    return super.sunOver(start: start, end: end, site: site);
  }
}

class _Context extends AstrContextNotifier {
  _Context(this.initial);

  final AstrContext initial;

  @override
  Future<AstrContext> build() async => initial;

  void select(AstrContext next) => state = AsyncData<AstrContext>(next);
}

final StateProvider<CurrentInput<IssObserverSite>> _siteHolder =
    StateProvider<CurrentInput<IssObserverSite>>((Ref ref) => const CurrentInput<IssObserverSite>.pending(null));

IssSiteQualified _qualified({double? latitude, double height = 65.8}) => IssSiteQualified(
      site: AstronomyObserverSite(
        latitudeDegrees: latitude ?? _number(_observer['latitude']),
        longitudeDegrees: _number(_observer['longitude']),
        timeZoneId: 'Europe/London',
        verifiedHeight: VerifiedEllipsoidalHeight(metres: height, source: 'reference site'),
      ),
      orthometricMetres: height,
      undulationMetres: 0,
      elevationFetchedAt: null,
    );

CurrentInput<IssObserverSite> _ready(IssObserverSite site) => CurrentInput<IssObserverSite>.ready(null, site);

AstrContext _context({bool live = true, DateTime? at, double? latitude}) => AstrContext(
      selectedDate: at ?? _start,
      location: GeoLocation(
        latitude: latitude ?? _number(_observer['latitude']),
        longitude: _number(_observer['longitude']),
      ),
      origin: SelectionOrigin.manual,
      isCurrentTime: live,
    );

/// Hourly cloud for the window, [cloud] giving each hour's value.
DataEnvelope<WeatherForecast> _forecast(double Function(DateTime hour) cloud, {double? latitude}) {
  final DateTime first = DateTime.utc(2026, 12, 18);
  return DataEnvelope<WeatherForecast>(
    availability: Availability.available,
    payload: WeatherForecast(
      hours: <HourlyForecast>[
        for (int i = 0; i < 24 * 7; i++)
          HourlyForecast(
            time: first.add(Duration(hours: i)),
            cloudCover: cloud(first.add(Duration(hours: i))),
            temperatureC: 5,
            humidity: 50,
            windSpeedKph: 5,
            seeingScore: 5,
            seeingLabel: 'ok',
          ),
      ],
      grid: WeatherGrid(latitude: latitude ?? _number(_observer['latitude']), longitude: _number(_observer['longitude'])),
    ),
    provenance: Provenance(provider: 'open-meteo', schemaVersion: 1, fetchedAt: _start),
  );
}

// --- The control, compared -------------------------------------------------

/// [prefix]: [passes] are only the leading ones, the rest ending beyond a
/// shorter window.
void _expectControl(List<IssTrackedPass> passes, {bool prefix = false}) {
  if (prefix) {
    expect(passes, isNotEmpty);
    expect(passes.length, lessThan(_expected.length));
  } else {
    expect(passes, hasLength(_expected.length));
  }
  final double seconds = _number(_tolerance['referenceSeconds']);
  for (int i = 0; i < passes.length; i++) {
    final Map<String, dynamic> want = _expected[i];
    final IssVisibility got = passes[i].pass.visibility;
    final String name = switch (got) {
      IssLikelyVisible() => 'likely',
      IssNotLikelyVisible() => 'notLikely',
      IssVisibilityUnknown() => 'unknown',
    };
    expect(name, want['class'], reason: 'pass $i');
    if (got is IssNotLikelyVisible) {
      expect(got.reasons.map((IssPassReason r) => r.name), want['reasons'], reason: 'pass $i');
    }
    if (got is! IssLikelyVisible) continue;
    final List<Map<String, dynamic>> intervals = (want['intervals'] as List<dynamic>).cast<Map<String, dynamic>>();
    expect(got.intervals, hasLength(intervals.length), reason: 'pass $i');
    for (int j = 0; j < intervals.length; j++) {
      final IssViewingInterval interval = got.intervals[j];
      void at(DateTime? actual, String key) {
        expect(actual, isNotNull, reason: '$key of pass $i');
        expect(actual!.difference(_time(intervals[j][key])).inMicroseconds.abs() / 1e6, lessThanOrEqualTo(seconds),
            reason: '$key of pass $i');
      }

      at(interval.startUtc, 'startUtc');
      at(interval.peakUtc, 'peakUtc');
      at(interval.endUtc, 'endUtc');
      expect((interval.peakAltitudeDegrees - _number(intervals[j]['peakAltitude'])).abs(),
          lessThanOrEqualTo(_number(_tolerance['altitudeDegrees'])),
          reason: 'peak altitude of pass $i');
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(tzdata.initializeTimeZones);

  final ObjectId iss = ObjectId.parse(kIssObjectId);
  final ObjectId other = ObjectId.parse('1FXT000000001');

  late Directory directory;
  late _FakeTransport transport;
  late _Clock orbitClock;
  late _Clock observerClock;
  late _CountingSun sun;
  late StreamController<void> ticks;
  late StreamController<void> weatherChanges;
  late ProviderContainer container;
  final List<GeoLocation> forecastAsks = <GeoLocation>[];
  late DataEnvelope<WeatherForecast> Function(GeoLocation) forecastFor;
  final List<IssTracking> states = <IssTracking>[];
  bool tickerStarted = false;
  late ProviderSubscription<IssTracking> subscription;

  /// Opens the boxes and builds the production providers with only the sources
  /// replaced. [satellite] says which observing service reads the orbit: the
  /// test-only age window, the explicit empty injection, or none (the app as
  /// shipped, with its provisional station limit).
  Future<void> start({
    _Satellite satellite = _Satellite.testWindow,
    AstrContext? context,
    CurrentInput<IssObserverSite>? site,
    ObjectId? visit,
    ObjectId? route,
  }) async {
    Hive.init(directory.path);
    await openCatalogueOwnedBoxes();
    await openOrbitProviderPolicyBox();
    container = ProviderContainer(overrides: <Override>[
      catalogueRootResolverProvider.overrideWithValue(() async => directory),
      orbitProviderTransportProvider.overrideWithValue(transport),
      orbitClockProvider.overrideWithValue(orbitClock.call),
      orbitAppVersionProvider.overrideWithValue(() async => '1.0.0'),
      observerClockProvider.overrideWithValue(observerClock.call),
      if (satellite == _Satellite.testWindow)
        satelliteObservingProvider.overrideWithValue(SatelliteObserving.withElementAge(
            <SatelliteOrbitClass, Duration>{SatelliteOrbitClass.nearEarth: _testAge})),
      if (satellite == _Satellite.emptyInjection)
        satelliteObservingProvider.overrideWithValue(
            SatelliteObserving.withElementAge(const <SatelliteOrbitClass, Duration>{})),
      jplObservingEphemerisProvider.overrideWithValue(sun),
      astrContextProvider.overrideWith(() => _Context(context ?? _context())),
      _siteHolder.overrideWith((Ref ref) => site ?? _ready(_qualified())),
      issObserverSiteProvider.overrideWith((Ref ref) => ref.watch(_siteHolder)),
      issTickerProvider.overrideWithValue(() {
        tickerStarted = true;
        return ticks.stream;
      }),
      weatherRevisionProvider.overrideWith((Ref ref) => weatherChanges.stream),
      issCloudForecastProvider.overrideWithValue((GeoLocation place) async {
        forecastAsks.add(place);
        return forecastFor(place);
      }),
    ]);
    await container.read(astrContextProvider.future);
    if (visit != null) {
      final CatalogueRecentsStore store = container.read(catalogueRecentsStoreProvider)!;
      await store.visit(visit, sequence: store.nextVisitSequence());
    }
    subscription = container.listen<IssTracking>(
      issTrackingProvider(route ?? iss),
      (IssTracking? _, IssTracking next) => states.add(next),
      fireImmediately: true,
    );
  }

  IssTracking read([ObjectId? id]) => container.read(issTrackingProvider(id ?? iss));

  _Context contextOf() => container.read(astrContextProvider.notifier) as _Context;

  Future<void> until(bool Function() done, {String reason = 'condition'}) async {
    for (int i = 0; i < 4000; i++) {
      if (done()) return;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail('timed out waiting for $reason; last state ${read()}');
  }

  Future<IssTracking> ready() async {
    await until(() => !read().isLoading, reason: 'a settled projection');
    return read();
  }

  Future<void> tick([int times = 1]) async {
    for (int i = 0; i < times; i++) {
      ticks.add(null);
      await pumpEventQueue();
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await pumpEventQueue();
  }

  List<IssTrackedPass> passesOf(IssTracking state) =>
      (state.predictions! as IssAvailable<IssPredictionWindow>).value.passes;
  IssPredictionWindow windowOf(IssTracking state) => (state.predictions! as IssAvailable<IssPredictionWindow>).value;
  IssPositionReading positionOf(IssTracking state) => (state.position! as IssAvailable<IssPositionReading>).value;

  Box<String> box(String name) => Hive.box<String>(name);

  Future<void> stop() async {
    subscription.close();
    final CatalogueRecentsStore? store = container.read(catalogueRecentsStoreProvider);
    await store?.flush();
    container.dispose();
    await Hive.close();
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('astr-iss-tracking-test-');
    transport = _FakeTransport();
    orbitClock = _Clock(DateTime.utc(2026, 12, 19, 0, 20));
    observerClock = _Clock(_start);
    sun = _CountingSun();
    ticks = StreamController<void>.broadcast();
    weatherChanges = StreamController<void>.broadcast();
    forecastAsks.clear();
    forecastFor = (GeoLocation place) => const DataEnvelope<WeatherForecast>.failed(FailureReason.providerUnavailable);
    states.clear();
    tickerStarted = false;
  });

  tearDown(() async {
    await stop();
    await ticks.close();
    await weatherChanges.close();
    await directory.delete(recursive: true);
  });

  group('one qualified snapshot through the real provider graph', () {
    test('position and passes come from one owned solution, matching the independent control', () async {
      transport.body(_gp());
      await start(visit: iss);
      final IssTracking state = await ready();

      expect(state.isLive, isTrue);
      final IssOrbitDetails orbit = state.orbit!;
      expect(orbit.epochUtc, _epoch);
      expect(orbit.fetchedAt, orbitClock.time, reason: 'the orbit epoch and the retrieval time are kept apart');
      expect(orbit.epochUtc, isNot(orbit.fetchedAt));
      expect(orbit.reopened, isFalse);
      expect(orbit.notice, IssOrbitNotice.none);

      final IssPredictionWindow window = windowOf(state);
      _expectControl(window.passes);
      expect(window.fromUtc, _start);
      expect(window.untilUtc, _epoch.add(_testAge));
      expect(window.horizon, SatelliteHorizon.elementAge, reason: 'clipped at the earliest actual end');

      final IssPositionReading position = positionOf(state);
      expect(position.instantUtc, _start);
      expect(position.solutionId, orbit.solutionId);
      expect(window.solutionId, orbit.solutionId);
      expect(position.rangeKm, inInclusiveRange(400, 14000));
      expect(position.azimuthDegrees, inInclusiveRange(0, 360));

      // The same solution through the observing boundary directly.
      final SatelliteObserving direct = SatelliteObserving.withElementAge(
          <SatelliteOrbitClass, Duration>{SatelliteOrbitClass.nearEarth: _testAge});
      final SatelliteOrbitInput input = SatelliteOrbitInput(
        objectId: iss,
        source: 'celestrak-gp',
        solutionId: orbit.solutionId,
        schemaVersion: 1,
        epoch: _epoch,
        fetchedAt: orbit.fetchedAt,
        elements: SatelliteMeanElements(
          meanMotionRevolutionsPerDay: _number(_elements['meanMotion']),
          eccentricity: _number(_elements['eccentricity']),
          inclinationDegrees: _number(_elements['inclination']),
          ascendingNodeDegrees: _number(_elements['ascendingNode']),
          argumentOfPericenterDegrees: _number(_elements['argumentOfPericenter']),
          meanAnomalyDegrees: _number(_elements['meanAnomaly']),
          bstar: _number(_elements['bstar']),
        ),
      );
      final CatalogueObservation<CelestialPosition> look = await direct.position(
        CatalogueObservationRequest(
            objectId: iss,
            site: _qualified().site,
            instant: _start,
            orbit: input),
        input,
        name: 'ISS',
        identity: const Provenance(provider: 'test', schemaVersion: 1),
      );
      expect(position.altitudeDegrees, closeTo(look.computation!.altitude, 1e-9));
      expect(position.azimuthDegrees, closeTo(look.computation!.azimuth, 1e-9));
      expect(position.rangeKm, closeTo(look.computation!.distance * 149597870.7, 1e-3));

      expect(transport.asked, <Uri>[_gpUri], reason: 'the only request names the catalogue number, never a place');
      expect(box('catalogueRecentPayloads').keys, hasLength(1), reason: 'a visited object keeps its orbit');
    });

    test('the same projection is made again from the retained solution, offline', () async {
      transport.body(_gp());
      await start(visit: iss);
      final IssTracking first = await ready();
      await stop();

      transport.answers.add(OrbitTransportFault.offline);
      orbitClock.advance(const Duration(minutes: 30));
      states.clear();
      await start(visit: iss);
      final IssTracking again = await ready();
      expect(transport.asked, hasLength(1), reason: 'a saved set under its refresh interval needs no request');
      expect(again.orbit!.reopened, isTrue);
      expect(again.orbit!.fetchedAt, first.orbit!.fetchedAt, reason: 'a saved set keeps the time it was fetched');
      expect(passesOf(again).map((IssTrackedPass p) => p.pass).toList(),
          passesOf(first).map((IssTrackedPass p) => p.pass).toList());
    });

    test('an object that was never visited is computed for the screen and kept nowhere', () async {
      transport.body(_gp());
      await start();
      final IssTracking state = await ready();
      _expectControl(passesOf(state));
      expect(box('catalogueRecentPayloads').keys, isEmpty);
      expect(container.read(catalogueRecentsStoreProvider)!.recents, isEmpty, reason: 'a projection is not a visit');
    });

    test('a visit retired while the provider answers retains and shows nothing for the old owner', () async {
      transport
        ..gate = Completer<void>()
        ..body(_gp());
      await start(visit: iss);
      await until(() => transport.asked.isNotEmpty, reason: 'the request to leave');
      final CatalogueRecentsStore store = container.read(catalogueRecentsStoreProvider)!;
      for (int i = 0; i < 40; i++) {
        final ObjectId filler = ObjectId.parse('1${'0' * 10}${'0123456789ABCDEF'[i ~/ 16]}${'0123456789ABCDEF'[i % 16]}');
        await store.visit(filler, sequence: store.nextVisitSequence());
      }
      expect(store.recents, isNot(contains(iss)));
      transport.gate!.complete();
      final IssTracking state = await ready();

      expect(box('catalogueRecentPayloads').keys, isEmpty, reason: 'an evicted owner keeps no orbit');
      expect(state.orbit, isNotNull);
      for (final IssTracking s in states.where((IssTracking s) => !s.isLoading)) {
        expect(s.orbit!.solutionId, state.orbit!.solutionId);
      }
    });

    test('a visit that settles while the provider answers keeps the orbit under the ownership it holds then', () async {
      transport
        ..gate = Completer<void>()
        ..body(_gp());
      await start();
      await until(() => transport.asked.isNotEmpty, reason: 'the request to leave');
      final CatalogueRecentsStore store = container.read(catalogueRecentsStoreProvider)!;
      await store.visit(iss, sequence: store.nextVisitSequence());
      transport.gate!.complete();
      await ready();
      await until(() => box('catalogueRecentPayloads').keys.isNotEmpty, reason: 'the orbit to be kept');
      expect(box('catalogueRecentPayloads').keys, hasLength(1));
    });

    test('with no limit injected the station refuses and asks the element provider for nothing', () async {
      transport.body(_gp());
      await start(satellite: _Satellite.emptyInjection, visit: iss);
      final IssTracking state = await ready();

      expect(state.position, const IssUnavailable<IssPositionReading>(IssRefusal.orbitUnqualified));
      expect(state.predictions, const IssUnavailable<IssPredictionWindow>(IssRefusal.orbitUnqualified));
      expect(state.orbit, isNull, reason: 'no element set was asked for, so none is described');
      expect(transport.asked, isEmpty, reason: 'nothing can be computed, so no request is made');
      expect(sun.asked, 0, reason: 'no Sun and no pass search for a refused orbit');

      // No clock is started for a station that cannot be computed.
      expect(tickerStarted, isFalse);

      // A recheck tick much later still asks for nothing.
      orbitClock.advance(const Duration(days: 1));
      await tick(2);
      expect(transport.asked, isEmpty);
      expect(read().position, const IssUnavailable<IssPositionReading>(IssRefusal.orbitUnqualified));
    });

    test('a qualified age window does ask for the element set, once', () async {
      transport.body(_gp());
      await start(visit: iss);
      await ready();
      expect(transport.asked, hasLength(1));
    });

    test('any other object asks nothing and computes nothing', () async {
      await start(route: other);
      final IssTracking state = read(other);
      expect(state.isLoading, isFalse);
      expect(state.position, const IssUnavailable<IssPositionReading>(IssRefusal.notTheStation));
      expect(state.predictions, const IssUnavailable<IssPredictionWindow>(IssRefusal.notTheStation));
      expect(transport.asked, isEmpty);
      expect(forecastAsks, isEmpty);
    });
  });

  group('the shipped graph: the provisional station limit (owner waiver, 2026-12-25)', () {
    const Duration day = Duration(days: 1);

    test('opening the station asks CelesTrak once for 25544 in CSV, and computes inside one day', () async {
      transport.body(_gp());
      await start(satellite: _Satellite.shipped, visit: iss);
      final IssTracking state = await ready();

      expect(transport.asked, <Uri>[_gpUri]);
      expect(transport.asked.single.queryParameters, <String, String>{'CATNR': '25544', 'FORMAT': 'CSV'},
          reason: 'nothing but the catalogue number and the format');
      expect(tickerStarted, isTrue, reason: 'the station can be computed, so its clock runs');
      expect(state.position, isA<IssAvailable<IssPositionReading>>());
      expect(state.predictions, isA<IssAvailable<IssPredictionWindow>>());

      final IssOrbitDetails orbit = state.orbit!;
      expect(orbit.provisionalLimit, isTrue);
      expect(orbit.epochUtc, _epoch);
      expect(orbit.fetchedAt, orbitClock.time, reason: 'epoch and retrieval time stay apart');

      final IssPredictionWindow window = windowOf(state);
      expect(window.untilUtc, _epoch.add(day));
      expect(window.horizon, SatelliteHorizon.elementAge);
      expect(positionOf(state).solutionId, orbit.solutionId);
      expect(window.solutionId, orbit.solutionId);

      // The control's passes that end inside the first day, none clipped by it.
      final List<IssTrackedPass> whole = window.passes
          .where((IssTrackedPass p) => p.pass.geometric.setUtc != null && p.pass.geometric.setUtc!.isBefore(window.untilUtc))
          .toList();
      expect(window.passes.length - whole.length, lessThanOrEqualTo(1), reason: 'at most the last pass is clipped');
      _expectControl(whole, prefix: true);
      expect(whole.length, greaterThanOrEqualTo(4));
    });

    test('a change of instant inside the day keeps working, and one beyond it is out of window', () async {
      transport.body(_gp());
      final DateTime inside = _epoch.add(const Duration(hours: 5));
      await start(satellite: _Satellite.shipped, visit: iss, context: _context(live: false, at: inside));
      final IssTracking first = await ready();
      expect(positionOf(first).instantUtc, inside);
      expect(windowOf(first).untilUtc, _epoch.add(day));

      states.clear();
      final DateTime beyond = _epoch.add(day + const Duration(seconds: 1));
      contextOf().select(_context(live: false, at: beyond));
      await pumpEventQueue();
      final IssTracking out = await ready();
      expect(out.position, const IssUnavailable<IssPositionReading>(IssRefusal.orbitTooOld));
      expect(out.predictions, const IssUnavailable<IssPredictionWindow>(IssRefusal.orbitTooOld));
      expect(out.orbit, isNotNull, reason: 'the orbit details are still shown');
      expect(transport.asked, hasLength(1));
    });

    test('a saved set read offline more than a day after its epoch answers out of window, with no pass', () async {
      transport.body(_gp());
      await start(satellite: _Satellite.shipped, visit: iss);
      await ready();
      await stop();

      transport.answers.add(OrbitTransportFault.offline);
      orbitClock.advance(const Duration(hours: 25));
      observerClock.advance(const Duration(hours: 25));
      states.clear();
      await start(
          satellite: _Satellite.shipped, visit: iss, context: _context(at: observerClock.time));
      final IssTracking late = await ready();
      expect(late.position, const IssUnavailable<IssPositionReading>(IssRefusal.orbitTooOld));
      expect(late.predictions, const IssUnavailable<IssPredictionWindow>(IssRefusal.orbitTooOld));
      expect(late.predictions is IssAvailable, isFalse);
    });

    test('a 503 stops the requests for the device, and 25 hours later none is made: the retry stays off', () async {
      transport.status(503);
      await start(satellite: _Satellite.shipped, visit: iss);
      final IssTracking state = await ready();
      expect(transport.asked, hasLength(1));
      expect(state.position, const IssUnavailable<IssPositionReading>(IssRefusal.providerPaused));
      expect(state.predictions, const IssUnavailable<IssPredictionWindow>(IssRefusal.providerPaused));

      orbitClock.advance(const Duration(hours: 25));
      observerClock.advance(const Duration(hours: 25));
      await tick(3);
      expect(transport.asked, hasLength(1), reason: 'no automatic retry after a server error');
      expect(read().position, const IssUnavailable<IssPositionReading>(IssRefusal.providerPaused));
    });

    test('any other object still asks nothing', () async {
      await start(satellite: _Satellite.shipped, route: other);
      expect(read(other).position, const IssUnavailable<IssPositionReading>(IssRefusal.notTheStation));
      expect(transport.asked, isEmpty);
      expect(tickerStarted, isFalse);
    });
  });

  group('keys, clock and ownership', () {
    test('an identical key and instant is idempotent, and adjacent live instants search once', () async {
      transport.body(_gp());
      await start(visit: iss);
      final IssTracking first = await ready();
      final int searched = sun.asked;
      final int emitted = states.length;
      expect(searched, greaterThan(0));

      container.read(issTrackingProvider(iss).notifier)
        ..inputsChanged()
        ..inputsChanged();
      // The shared clock moves by a second and by a minute: the same live window.
      observerClock.advance(const Duration(seconds: 1));
      contextOf().select(_context(at: observerClock.time));
      observerClock.advance(const Duration(minutes: 1));
      contextOf().select(_context(at: observerClock.time));
      await pumpEventQueue();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(sun.asked, searched, reason: 'no second pass search');
      expect(transport.asked, hasLength(1));
      expect(states.length, emitted, reason: 'the projection did not change');
      expect(read(), first);
    });

    test('a live tick moves the station along its own orbit and does nothing else', () async {
      transport.body(_gp());
      await start(visit: iss);
      final IssTracking first = await ready();
      final int searched = sun.asked;
      final IssPositionReading before = positionOf(first);

      observerClock.advance(const Duration(seconds: 30));
      await tick();
      final IssTracking later = read();
      final IssPositionReading after = positionOf(later);
      expect(after.instantUtc, _start.add(const Duration(seconds: 30)));
      expect(after.solutionId, before.solutionId);
      expect(<double>[after.altitudeDegrees, after.azimuthDegrees, after.rangeKm],
          isNot(<double>[before.altitudeDegrees, before.azimuthDegrees, before.rangeKm]));
      expect(later.instantUtc, after.instantUtc);
      expect(later.key, first.key, reason: 'a tick is not a new input key');
      expect(windowOf(later), windowOf(first));
      expect(sun.asked, searched);
      expect(transport.asked, hasLength(1));
    });

    test('a manual instant stays pinned, and a new one replaces the key at once', () async {
      transport.body(_gp());
      final DateTime pinned = _start.add(const Duration(hours: 5));
      await start(visit: iss, context: _context(live: false, at: pinned));
      final IssTracking first = await ready();
      expect(first.isLive, isFalse);
      expect(positionOf(first).instantUtc, pinned);
      expect(windowOf(first).fromUtc, pinned);
      final int searched = sun.asked;

      observerClock.advance(const Duration(hours: 1));
      await tick(3);
      expect(read(), first, reason: 'a manual instant does not follow the clock');
      expect(sun.asked, searched);

      final DateTime next = pinned.add(const Duration(hours: 2));
      states.clear();
      contextOf().select(_context(live: false, at: next));
      await pumpEventQueue();
      expect(states.first.isLoading, isTrue, reason: 'the old instant is invalid at once');
      expect(states.first.position, isNull);
      expect(states.first.predictions, isNull);
      final IssTracking second = await ready();
      expect(positionOf(second).instantUtc, next);
      expect(windowOf(second).fromUtc, next);
      expect(second.key, isNot(first.key));
    });

    test('a live window older than the roll is searched again from the clock', () async {
      transport.body(_gp());
      await start(visit: iss);
      final IssTracking first = await ready();
      final int searched = sun.asked;

      observerClock.advance(const Duration(hours: 7));
      await tick();
      final IssTracking next = await ready();
      expect(windowOf(next).fromUtc, _start.add(const Duration(hours: 7)));
      expect(next.key, isNot(first.key));
      expect(sun.asked, greaterThan(searched));
      expect(transport.asked, hasLength(1), reason: 'the orbit is still inside its refresh interval');
    });

    test('a place change replaces the key at once and a late answer for the old place cannot overwrite it', () async {
      transport.body(_gp());
      sun.gate = Completer<void>();
      await start(visit: iss);
      await until(() => sun.asked > 0, reason: 'the first search to begin');
      final double oldLatitude = _number(_observer['latitude']);
      const double newLatitude = 48.5;

      states.clear();
      container.read(_siteHolder.notifier).state = _ready(_qualified(latitude: newLatitude));
      contextOf().select(_context(latitude: newLatitude));
      await pumpEventQueue();
      expect(read().isLoading, isTrue);
      expect(read().key!.latitude, newLatitude, reason: 'the old key is replaced the moment the place changes');

      sun.gate!.complete();
      final IssTracking settled = await ready();
      expect(settled.key!.latitude, newLatitude);
      for (final IssTracking s in states) {
        expect(s.key?.latitude, isNot(oldLatitude), reason: 'nothing for the old place appears under the new one');
      }
      expect(forecastAsks.map((GeoLocation p) => p.latitude).toSet(), <double>{newLatitude},
          reason: 'weather is asked for the selected site only');
    });

    test('no verified height is a typed unavailable result, and the same site is served again from its own inputs', () async {
      transport.body(_gp());
      await start(visit: iss);
      final IssTracking first = await ready();
      final int searched = sun.asked;

      container.read(_siteHolder.notifier).state =
          _ready(const IssSiteUnavailable(IssSiteRefusal.elevationUnavailable));
      await pumpEventQueue();
      final IssTracking refused = read();
      expect(refused.isLoading, isFalse);
      expect(refused.position, const IssUnavailable<IssPositionReading>(IssRefusal.elevationNeeded));
      expect(refused.predictions, const IssUnavailable<IssPredictionWindow>(IssRefusal.elevationNeeded));
      expect(refused.orbit, first.orbit, reason: 'the orbit details do not depend on the site');

      container.read(_siteHolder.notifier).state = const CurrentInput<IssObserverSite>.pending(null);
      await pumpEventQueue();
      expect(read().isLoading, isTrue);

      container.read(_siteHolder.notifier).state = _ready(_qualified());
      await pumpEventQueue();
      expect(read(), first, reason: 'the same inputs give the same projection');
      expect(sun.asked, searched, reason: 'no search for inputs already computed');

      container.read(_siteHolder.notifier).state = _ready(_qualified(height: 400));
      final IssTracking higher = await ready();
      expect(higher.key, isNot(first.key), reason: 'a different verified height is a different key');
    });

    test('no saved orbit while offline is typed, and the orbit arrives at the next due check', () async {
      transport.answers.add(OrbitTransportFault.offline);
      await start(visit: iss);
      final IssTracking offline = await ready();
      expect(offline.orbit, isNull);
      expect(offline.position, const IssUnavailable<IssPositionReading>(IssRefusal.offlineNoOrbit));
      expect(offline.predictions, const IssUnavailable<IssPredictionWindow>(IssRefusal.offlineNoOrbit));

      transport.body(_gp());
      orbitClock.advance(const Duration(hours: 3));
      await tick();
      final IssTracking online = await until(() => read().predictions is IssAvailable, reason: 'the orbit').then((_) => read());
      expect(online.orbit!.epochUtc, _epoch);
      _expectControl(passesOf(online));
    });

    test('a saved orbit keeps serving while the provider cannot be reached, with typed notices', () async {
      transport.body(_gp());
      await start(visit: iss);
      final IssTracking first = await ready();

      transport.answers.add(OrbitTransportFault.offline);
      orbitClock.advance(const Duration(hours: 3));
      await tick();
      await until(() => read().orbit?.refreshFailure != null, reason: 'the refresh to fail');
      final IssTracking offline = read();
      expect(offline.orbit!.refreshFailure, OrbitFetchFailure.offline);
      expect(offline.orbit!.notice, IssOrbitNotice.offline);
      expect(offline.orbit!.fetchedAt, first.orbit!.fetchedAt, reason: 'freshness is the saved fetch time');
      expect(offline.orbit!.epochUtc, first.orbit!.epochUtc);
      expect(windowOf(offline), windowOf(first), reason: 'nothing recomputed for a failed refresh');
      expect(positionOf(offline).solutionId, positionOf(first).solutionId);

      transport.status(503);
      orbitClock.advance(const Duration(hours: 3));
      await tick();
      await until(() => read().orbit?.notice == IssOrbitNotice.paused, reason: 'the provider stop');
      expect(read().orbit!.refreshFailure, OrbitFetchFailure.providerStopped);
      expect(windowOf(read()), windowOf(first));
      _expectControl(passesOf(read()));
    });

    test('a new eligible element set replaces position and passes together', () async {
      transport.body(_gp());
      await start(visit: iss);
      final IssTracking first = await ready();
      final String oldSolution = first.orbit!.solutionId;
      states.clear();

      transport.body(_gp(epoch: '2026-12-19T06:00:00.000000', meanAnomaly: '90.0000'));
      orbitClock.advance(const Duration(hours: 3));
      await tick();
      await until(() => read().orbit?.solutionId != oldSolution, reason: 'the new element set');
      final IssTracking next = await ready();

      expect(next.orbit!.epochUtc, DateTime.utc(2026, 12, 19, 6));
      expect(next.orbit!.fetchedAt, orbitClock.time, reason: 'epoch and retrieval time move separately');
      expect(windowOf(next).solutionId, next.orbit!.solutionId);
      expect(positionOf(next).solutionId, next.orbit!.solutionId);
      expect(windowOf(next).untilUtc, DateTime.utc(2026, 12, 19, 6).add(_testAge));
      expect(windowOf(next).passes.first.pass.geometric.peakUtc, isNot(passesOf(first).first.pass.geometric.peakUtc));
      for (final IssTracking s in states.where((IssTracking s) => !s.isLoading)) {
        expect(positionOf(s).solutionId, windowOf(s).solutionId, reason: 'no state mixes two element sets');
        expect(s.orbit!.solutionId, windowOf(s).solutionId, reason: 'nor shows the freshness of the other');
      }
      expect(box('catalogueRecentPayloads').keys, hasLength(1), reason: 'the new set replaces the saved one');
    });

    test('GP traffic carries no observer coordinates', () async {
      transport.body(_gp());
      await start(visit: iss);
      await ready();
      for (final Uri uri in transport.asked) {
        expect(uri, _gpUri);
        expect(uri.toString(), isNot(contains('51.4')));
      }
    });
  });

  group('forecast cloud beside the classification (D-13)', () {
    test('missing weather leaves every row and class unchanged', () async {
      transport.body(_gp());
      await start(visit: iss);
      final IssTracking state = await ready();
      await until(() => forecastAsks.isNotEmpty, reason: 'the forecast to be asked');
      await pumpEventQueue();
      _expectControl(passesOf(read()));
      expect(
          passesOf(read()).every((IssTrackedPass p) => p.cloud is IssCloudUnknown), isTrue,
          reason: 'no eligible forecast leaves the cloud unknown on every row');
      expect(passesOf(read()).map((IssTrackedPass p) => p.pass).toList(),
          passesOf(state).map((IssTrackedPass p) => p.pass).toList());
    });

    test('an eligible forecast of the same site gives viewing-period or peak cloud, weather arriving later changes no row',
        () async {
      transport.body(_gp());
      await start(visit: iss);
      final IssTracking before = await ready();
      await until(() => forecastAsks.isNotEmpty, reason: 'the forecast to be asked');
      final int searched = sun.asked;
      final List<int> ids = passesOf(before).map((IssTrackedPass p) => p.id).toList();

      double cloudAt(DateTime hour) => (hour.hour * 4.0 + hour.day) % 100;
      forecastFor = (GeoLocation place) => _forecast(cloudAt);
      weatherChanges.add(null);
      await until(() => passesOf(read()).any((IssTrackedPass p) => p.cloud is IssCloudKnown), reason: 'the cloud');
      final IssTracking after = read();

      expect(passesOf(after).map((IssTrackedPass p) => p.id).toList(), ids, reason: 'same rows, same identities');
      expect(passesOf(after).map((IssTrackedPass p) => p.pass).toList(),
          passesOf(before).map((IssTrackedPass p) => p.pass).toList(),
          reason: 'the classification never reads weather');
      expect(sun.asked, searched, reason: 'a forecast does not search passes again');
      _expectControl(passesOf(after));

      for (final IssTrackedPass tracked in passesOf(after)) {
        final IssVisibility visibility = tracked.pass.visibility;
        final IssCloudCover cloud = tracked.cloud;
        expect(cloud, isA<IssCloudKnown>(), reason: 'every pass of the window has forecast hours');
        cloud as IssCloudKnown;
        if (visibility is IssLikelyVisible) {
          expect(cloud.basis, IssCloudBasis.viewingPeriod);
          double weighted = 0;
          int total = 0;
          for (final IssViewingInterval interval in visibility.intervals) {
            DateTime cursor = interval.startUtc!;
            while (cursor.isBefore(interval.endUtc!)) {
              final DateTime hourEnd = DateTime.utc(cursor.year, cursor.month, cursor.day, cursor.hour + 1);
              final DateTime stop = hourEnd.isBefore(interval.endUtc!) ? hourEnd : interval.endUtc!;
              final int micro = stop.difference(cursor).inMicroseconds;
              weighted += micro * cloudAt(DateTime.utc(cursor.year, cursor.month, cursor.day, cursor.hour));
              total += micro;
              cursor = stop;
            }
          }
          expect(cloud.percent, closeTo(weighted / total, 1e-9));
        } else {
          expect(cloud.basis, IssCloudBasis.peak);
          final DateTime peak = tracked.pass.geometric.peakUtc;
          expect(cloud.percent, cloudAt(DateTime.utc(peak.year, peak.month, peak.day, peak.hour)));
        }
      }
      // One pass reaches across two forecast hours, so its mean is neither.
      final IssTrackedPass across = passesOf(after).firstWhere((IssTrackedPass p) {
        final IssVisibility v = p.pass.visibility;
        return v is IssLikelyVisible && v.intervals.any((IssViewingInterval i) => i.startUtc!.hour != i.endUtc!.hour);
      });
      final IssCloudKnown mixed = across.cloud as IssCloudKnown;
      final IssViewingInterval interval = (across.pass.visibility as IssLikelyVisible).intervals.first;
      expect(mixed.percent, isNot(cloudAt(DateTime.utc(2026, 12, 19, interval.startUtc!.hour))));
      expect(mixed.percent, isNot(cloudAt(DateTime.utc(2026, 12, 19, interval.endUtc!.hour))));
    });

    test('a forecast for another place is never applied, and a gap makes the cloud unknown, not partial', () async {
      transport.body(_gp());
      forecastFor = (GeoLocation place) => _forecast((DateTime hour) => 50);
      await start(visit: iss);
      await ready();
      await until(() => passesOf(read()).any((IssTrackedPass p) => p.cloud is IssCloudKnown), reason: 'the cloud');
      expect(passesOf(read()).every((IssTrackedPass p) => (p.cloud as IssCloudKnown).percent == 50), isTrue);

      // The same hours with hour 07 of the 20th missing. Pass 8 is viewed from
      // 06:59 to 07:08, so its mean would rest on one of its two hours.
      final DataEnvelope<WeatherForecast> gap = _forecast((DateTime hour) => 50);
      final List<HourlyForecast> hours = <HourlyForecast>[
        for (final HourlyForecast h in gap.payload!.hours)
          if (!(h.time.day == 20 && h.time.hour == 7)) h,
      ];
      forecastFor = (GeoLocation place) => DataEnvelope<WeatherForecast>(
          availability: Availability.available,
          payload: WeatherForecast(hours: hours, grid: gap.payload!.grid),
          provenance: gap.provenance);
      weatherChanges.add(null);
      await until(() => passesOf(read()).any((IssTrackedPass p) => p.cloud is IssCloudUnknown), reason: 'the hole');
      final List<IssTrackedPass> passes = passesOf(read());
      final IssViewingInterval across = (passes[8].pass.visibility as IssLikelyVisible).intervals.single;
      expect(<int>[across.startUtc!.hour, across.endUtc!.hour], <int>[6, 7]);
      expect(passes[8].cloud, isA<IssCloudUnknown>(), reason: 'half an interval is not a cloud value');
      expect((passes[7].cloud as IssCloudKnown).percent, 50, reason: 'a pass in covered hours keeps its value');
      _expectControl(passesOf(read()));
    });
  });
}
