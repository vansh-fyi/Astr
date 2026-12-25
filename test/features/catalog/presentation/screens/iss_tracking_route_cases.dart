// The ISS on the Objects details route (Phase 17, ISS-01 to ISS-04; D-03, D-07 to
// D-10; .planning 17-UI-SPEC.md).
//
// These cases run from iss_objects_route_test.dart, the one test file of the ISS
// route: they are defined here so that file keeps its own groups apart from
// the doubles of these.
//
// Part one drives the real route, ObjectDetailScreen, over the production
// provider graph (the recents store over real Hive boxes, the orbit repository,
// the observing service and the projection) with only the sources replaced: the
// transport, the clocks, the verified site, the place and the forecast. The orbit
// is the made-up 51.6 degree set of test/fixtures/ephemeris/iss_visibility.json
// whose passes were computed independently with CSPICE and ERFA, so the values on
// screen are checked against that control and not against the code.
//
// Part two gives the same route fixed projections, to reach states that need a
// pass of a certain shape (clipped, unchecked, zero passes, local midnight, a
// clock change). No class element-age limit is measured, so most computed cases
// run under the test-only age window; the shipped service (its provisional
// station limit, the owner's decision of 2026-12-25) and an explicit empty
// injection are checked beside them. No provider or Astr endpoint is contacted.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_graph.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/providers/iss_observer_site_provider.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart' show kIssNoradNumber, kIssObjectId;
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/data/services/iss_pass_visibility.dart';
import 'package:astr/features/catalog/data/services/satellite_observing.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/services/i_catalogue_observing.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_artifacts_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_observing_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_recents_provider.dart';
import 'package:astr/features/catalog/presentation/providers/iss_tracking_provider.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:astr/features/catalog/presentation/screens/object_detail_screen.dart';
import 'package:astr/features/catalog/presentation/widgets/iss_tracking_section.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/sky_map/iss_sky_track.dart';
import 'package:astr/features/sky_map/sky_geometry.dart';
import 'package:astr/features/sky_map/sky_map_painter.dart';
import 'package:astr/features/sky_map/sky_map_screen.dart';
import 'package:astr/hive/hive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

// --- The independent control ------------------------------------------------

final Map<String, dynamic> _fixture =
    jsonDecode(File('test/fixtures/ephemeris/iss_visibility.json').readAsStringSync()) as Map<String, dynamic>;
final Map<String, dynamic> _control = (_fixture['reference'] as List<dynamic>)
    .cast<Map<String, dynamic>>()
    .firstWhere((Map<String, dynamic> c) => c['key'] == 'synthetic-greenwich');
final Map<String, dynamic> _observer = _control['observer'] as Map<String, dynamic>;
final List<Map<String, dynamic>> _expected = (_control['expected'] as List<dynamic>).cast<Map<String, dynamic>>();

double _number(Object? value) => (value! as num).toDouble();
DateTime _time(Object? value) => DateTime.parse(value! as String);

final DateTime _start = _time((_control['window'] as Map<String, dynamic>)['fromUtc']);
const Duration _testAge = Duration(days: 3);

/// The observing service the route is mounted over: the test-only age window,
/// the explicit empty injection (nothing can be computed), or none, which is
/// the app as shipped with its provisional station limit.
enum _Satellite { testWindow, emptyInjection, shipped }

/// `HH:mm` of an ISO UTC instant, which is the Greenwich clock in December.
String _clockOf(Object? iso) => (iso! as String).substring(11, 16);

String _gp() {
  final Map<String, String> row = <String, String>{
    'OBJECT_NAME': 'ISS (ZARYA)',
    'OBJECT_ID': '1998-067A',
    'EPOCH': '2026-12-19T00:00:00.000000',
    'MEAN_MOTION': '15.50000000',
    'ECCENTRICITY': '.00050000',
    'INCLINATION': '51.6000',
    'RA_OF_ASC_NODE': '120.0000',
    'ARG_OF_PERICENTER': '60.0000',
    'MEAN_ANOMALY': '0.0000',
    'EPHEMERIS_TYPE': '0',
    'NORAD_CAT_ID': '25544',
    'BSTAR': '.10000000E-3',
  };
  return '${row.keys.join(',')}\r\n${row.values.join(',')}\r\n';
}

// --- Doubles ---------------------------------------------------------------

class _Clock {
  _Clock(this.time);

  DateTime time;

  DateTime call() => time;
}

class _FakeTransport implements IOrbitProviderTransport {
  final List<Object> answers = <Object>[];
  final List<Uri> asked = <Uri>[];

  @override
  bool get isSupported => true;

  @override
  Future<OrbitHttpResponse> get(Uri uri,
      {required String userAgent, required Duration timeout, required int maxBytes}) async {
    asked.add(uri);
    if (answers.isEmpty) fail('unexpected request to ${uri.host}');
    final Object answer = answers.removeAt(0);
    if (answer is OrbitTransportFault) throw OrbitTransportException(answer);
    return answer as OrbitHttpResponse;
  }

  void body(String text) => answers.add(OrbitHttpResponse(200, body: utf8.encode(text)));
}

final SpkType2 _kernel = SpkType2.view(ByteData.sublistView(File(BundledKernel.asset).readAsBytesSync()));

class _CountingSun extends JplObservingEphemeris {
  _CountingSun() : super(loadKernel: () async => _kernel);

  int asked = 0;

  @override
  Future<AstronomyOutcome<AstronomySunSighting Function(DateTime)>> sunOver({
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) async {
    asked++;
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

IssSiteQualified _qualified({double? latitude}) => IssSiteQualified(
      site: AstronomyObserverSite(
        latitudeDegrees: latitude ?? _number(_observer['latitude']),
        longitudeDegrees: _number(_observer['longitude']),
        timeZoneId: 'Europe/London',
        verifiedHeight: const VerifiedEllipsoidalHeight(metres: 65.8, source: 'reference site'),
      ),
      orthometricMetres: 65.8,
      undulationMetres: 0,
      elevationFetchedAt: null,
    );

AstrContext _context({bool live = true, DateTime? at}) => AstrContext(
      selectedDate: at ?? _start,
      location: GeoLocation(latitude: _number(_observer['latitude']), longitude: _number(_observer['longitude'])),
      origin: SelectionOrigin.manual,
      isCurrentTime: live,
    );

/// A detail notifier that holds the station.
class _Detail extends StateNotifier<ObjectDetailState> implements ObjectDetailNotifier {
  _Detail() : super(const ObjectDetailState(object: _station));

  @override
  Future<void> loadObject() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const CelestialObject _station = CelestialObject(
  id: kIssObjectId,
  name: 'International Space Station',
  type: CelestialType.satellite,
  iconPath: '',
);

/// A projection held fixed, for the states that need a particular pass.
class _Fixed extends StateNotifier<IssTracking> implements IssTrackingController {
  // ignore: use_super_parameters
  _Fixed(IssTracking initial) : super(initial);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// --- Synthetic passes ---------------------------------------------------------

GeometricPass _geometric({
  required DateTime peak,
  DateTime? rise,
  DateTime? set,
  double altitude = 48,
  double? riseAz = 225,
  double peakAz = 135,
  double? setAz = 45,
}) =>
    GeometricPass(
      riseUtc: rise,
      riseAzimuthDegrees: rise == null ? null : riseAz,
      peakUtc: peak,
      peakAltitudeDegrees: altitude,
      peakAzimuthDegrees: peakAz,
      setUtc: set,
      setAzimuthDegrees: set == null ? null : setAz,
    );

IssViewingInterval _interval({DateTime? start, required DateTime peak, DateTime? end, double altitude = 48}) =>
    IssViewingInterval(
      startUtc: start,
      startAzimuthDegrees: start == null ? null : 225,
      peakUtc: peak,
      peakAltitudeDegrees: altitude,
      peakAzimuthDegrees: 135,
      endUtc: end,
      endAzimuthDegrees: end == null ? null : 45,
    );

IssTrackedPass _tracked(GeometricPass geometric, IssVisibility visibility,
        {IssCloudCover cloud = const IssCloudUnknown()}) =>
    IssTrackedPass(id: geometric.peakUtc.microsecondsSinceEpoch, pass: IssPass(geometric: geometric, visibility: visibility), cloud: cloud);

const String _solution = 'synthetic-solution';

IssTracking _state({
  required List<IssTrackedPass> passes,
  DateTime? at,
  bool live = true,
  IssResult<IssPositionReading>? position,
  DateTime? until,
  IssOrbitDetails? orbit,
}) {
  final DateTime instant = at ?? _start;
  return IssTracking(
    key: null,
    isLoading: false,
    isLive: live,
    instantUtc: instant,
    orbit: orbit,
    position: position ??
        IssAvailable<IssPositionReading>(IssPositionReading(
            instantUtc: instant, altitudeDegrees: 31.4, azimuthDegrees: 212.2, rangeKm: 1234.6, solutionId: _solution)),
    predictions: IssAvailable<IssPredictionWindow>(IssPredictionWindow(
      fromUtc: instant,
      untilUtc: until ?? instant.add(const Duration(days: 3)),
      horizon: SatelliteHorizon.elementAge,
      passes: passes,
      solutionId: _solution,
    )),
  );
}

void defineIssTrackingRouteTests() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(tzdata.initializeTimeZones);

  final ObjectId iss = ObjectId.parse(kIssObjectId);

  late Directory directory;
  late _FakeTransport transport;
  late _Clock orbitClock;
  late _Clock observerClock;
  late _CountingSun sun;
  late StreamController<void> ticks;
  late StreamController<void> weatherChanges;
  late ProviderContainer container;
  late bool visitKnownWhenStarted;

  /// Mounts the real route over the production graph. [satellite] says which
  /// observing service reads the orbit.
  Future<void> mount(
    WidgetTester tester, {
    _Satellite satellite = _Satellite.testWindow,
    AstrContext? context,
    CurrentInput<IssObserverSite>? site,
    bool withMap = false,
    Size size = const Size(500, 4200),
    TextScaler scaler = TextScaler.noScaling,
    List<Override> extra = const <Override>[],
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    transport = _FakeTransport();
    orbitClock = _Clock(DateTime.utc(2026, 12, 19, 0, 20));
    observerClock = _Clock(_start);
    sun = _CountingSun();
    ticks = StreamController<void>.broadcast();
    weatherChanges = StreamController<void>.broadcast();
    visitKnownWhenStarted = false;
    await tester.runAsync(() async {
      directory = await Directory.systemTemp.createTemp('astr-iss-route-test-');
      Hive.init(directory.path);
      await openCatalogueOwnedBoxes();
      await openOrbitProviderPolicyBox();
    });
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
      _siteHolder.overrideWith((Ref ref) => site ?? CurrentInput<IssObserverSite>.ready(null, _qualified())),
      issObserverSiteProvider.overrideWith((Ref ref) => ref.watch(_siteHolder)),
      // The projection is created after the visit is recorded: its ownership is the visit's.
      issTickerProvider.overrideWithValue(() {
        visitKnownWhenStarted = container.read(catalogueRecentsStoreProvider)?.tokenFor(iss) != null;
        return ticks.stream;
      }),
      weatherRevisionProvider.overrideWith((Ref ref) => weatherChanges.stream),
      issCloudForecastProvider.overrideWithValue(
          (GeoLocation place) async => const DataEnvelope<WeatherForecast>.failed(FailureReason.providerUnavailable)),
      objectDetailNotifierProvider(kIssObjectId).overrideWith((Ref ref) => _Detail()),
      ...extra,
    ]);
    await tester.runAsync(() => container.read(astrContextProvider.future));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      unawaited(ticks.close());
      unawaited(weatherChanges.close());
      // Dispose in the test's own zone, where the providers began, and let the
      // continuations of the cache's writes and subscriptions run before the
      // boxes are closed: they only run while the test pumps.
      container.dispose();
      for (int i = 0; i < 40; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.runAsync(() async {
        // The timeout is a guard: the close has been seen to wait on a stream that nobody cancels.
        await Hive.close().timeout(const Duration(seconds: 3), onTimeout: () {});
        await directory.delete(recursive: true);
      });
    });
    final GoRouter? router = withMap
        ? GoRouter(routes: <RouteBase>[
            GoRoute(path: '/', builder: (_, __) => const ObjectDetailScreen(objectId: kIssObjectId)),
            GoRoute(
              path: '/sky-map',
              builder: (_, GoRouterState state) => SkyMapScreen(
                showIss: state.uri.queryParameters['iss'] == '1',
                passId: int.tryParse(state.uri.queryParameters['pass'] ?? ''),
              ),
            ),
          ])
        : null;
    if (router != null) addTearDown(router.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: router != null
          ? MaterialApp.router(routerConfig: router)
          : MaterialApp(
              builder: (BuildContext context, Widget? child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(disableAnimations: true, textScaler: scaler), child: child!),
              home: const ObjectDetailScreen(objectId: kIssObjectId),
            ),
    ));
  }

  IssTracking read() => container.read(issTrackingProvider(iss));

  Future<void> settle(WidgetTester tester, bool Function() done, {String reason = 'condition'}) async {
    for (int i = 0; i < 3000; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump();
      if (done()) return;
    }
    fail('timed out waiting for $reason');
  }

  Future<void> ready(WidgetTester tester) async {
    await settle(tester, () => container.exists(issTrackingProvider(iss)) && !read().isLoading, reason: 'a settled projection');
    await tester.pump();
  }

  Future<void> tick(WidgetTester tester) async {
    ticks.add(null);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await tester.pump();
  }

  /// The readout cell named [label].
  Finder cell(String label) => find.byWidgetPredicate((Widget w) => w is AstrReadout && w.label == label);

  Finder inCell(String label, String text) => find.descendant(of: cell(label), matching: find.text(text));

  /// The pressable row of a disclosure.
  Finder rowOf(Finder disclosure) => find.descendant(of: disclosure, matching: find.byType(AstrListRow));

  Finder pill(String text) => find.widgetWithText(AstrPill, text);

  /// Whether the primary focus sits inside the widget found by [finder].
  bool focusIn(Finder finder) {
    final BuildContext? focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null) return false;
    final Set<Element> targets = finder.evaluate().toSet();
    bool found = false;
    focused.visitAncestorElements((Element e) {
      if (targets.contains(e)) {
        found = true;
        return false;
      }
      return true;
    });
    return found || targets.contains(focused);
  }

  group('the real route over the production graph', () {
    testWidgets('entering by ISS records the visit, then shows the next pass, position and passes from one snapshot',
        (WidgetTester tester) async {
      await mount(tester);
      transport.body(_gp());
      // Before the visit is recorded and the projection exists, the sections are loading.
      expect(pill('Loading ISS data'), findsOneWidget);
      await ready(tester);

      expect(visitKnownWhenStarted, isTrue, reason: 'the projection is created after the visit is recorded');
      expect(transport.asked, hasLength(1));
      expect(find.text('International Space Station'), findsOneWidget);
      expect(find.text('NORAD $kIssNoradNumber'), findsOneWidget);

      // The next pass is the control's first likely visible interval (pass 0).
      final Map<String, dynamic> first = (_expected[0]['intervals'] as List<dynamic>).first as Map<String, dynamic>;
      expect(find.text('Next likely visible pass'), findsOneWidget);
      expect(inCell('Viewing starts', _clockOf(first['startUtc'])), findsOneWidget);
      expect(inCell('Viewing starts', 'Sat 19 Dec'), findsOneWidget);
      final IssTrackedPass lead = (read().predictions! as IssAvailable<IssPredictionWindow>).value.passes.first;
      expect(lead.pass.geometric.peakAltitudeDegrees, greaterThanOrEqualTo(_number(first['peakAltitude']) - 0.01),
          reason: 'the pass peak is not lower than the control peak of its viewing interval');
      expect(inCell('Maximum altitude', IssWords.degrees(lead.pass.geometric.peakAltitudeDegrees)), findsOneWidget);
      expect(inCell('Direction', 'ESE'), findsOneWidget, reason: 'the compass point of the control azimuth ${first['startAzimuth']}');
      expect(cell('Viewing now'), findsNothing, reason: 'the viewing starts later than the selected instant');

      // The position is the projection's own, in the labelled slots.
      final IssTracking state = read();
      final IssPositionReading p = (state.position! as IssAvailable<IssPositionReading>).value;
      expect(find.text('Live position'), findsOneWidget);
      expect(inCell('Altitude', IssWords.degrees(p.altitudeDegrees)), findsOneWidget);
      expect(inCell('Azimuth', IssWords.degrees(p.azimuthDegrees)), findsOneWidget);
      expect(inCell('Azimuth', IssWords.compass(p.azimuthDegrees)), findsOneWidget);
      expect(inCell('Range', IssWords.kilometres(p.rangeKm)), findsOneWidget);

      // The list is chronological, one row per likely pass, with its own words.
      final List<IssTrackedPass> window = (state.predictions! as IssAvailable<IssPredictionWindow>).value.passes;
      final int likely = _expected.where((Map<String, dynamic> e) => e['class'] == 'likely').length;
      expect(find.byType(AstrDisclosureRow), findsNWidgets(likely));
      expect(window, hasLength(_expected.length));
      expect(find.text('Sat 19 Dec, ${_clockOf(window.first.pass.geometric.riseUtc!.toIso8601String())}'), findsOneWidget);
      expect(find.textContaining('Weather unknown'), findsNWidgets(likely));
      expect(find.text('Brightness unknown'), findsOneWidget, reason: 'once in the pass section');
      expect(find.text('Show all passes'), findsOneWidget);
      expect(find.text('Other passes'), findsNothing);
      expect(find.textContaining('Predictions through'), findsOneWidget);

      // Provenance: the epoch and the fetch are apart, with the manoeuvre note.
      expect(inCell('Orbit epoch', '19 Dec 2026, 00:00 UTC'), findsOneWidget);
      expect(inCell('Fetched', '19 Dec 2026, 00:20 UTC'), findsOneWidget);
      expect(find.text('Station manoeuvres can shift pass times.'), findsOneWidget);

      // No state pill is up for a qualified answer.
      expect(find.text('Loading ISS data'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('with no limit injected the route shows --:-- slots and one plain pill and asks for no orbit',
        (WidgetTester tester) async {
      await mount(tester, satellite: _Satellite.emptyInjection);
      await ready(tester);

      expect(transport.asked, isEmpty, reason: 'nothing can be computed, so the provider is not asked');
      expect(sun.asked, 0);
      expect(find.text('--:--'), findsNWidgets(7), reason: 'three next-pass slots, three position slots, one coverage slot');
      expect(pill('Orbit accuracy not yet verified'), findsOneWidget, reason: 'one pill for a cause shared by every part');
      expect(find.text('Loading ISS data'), findsNothing);
      expect(find.text('Next likely visible pass'), findsOneWidget);
      expect(find.text('Live position'), findsOneWidget);
      expect(find.byType(AstrDisclosureRow), findsNothing);
      expect(find.text('Show all passes'), findsNothing, reason: 'a control without a row to reveal is omitted');
      expect(find.text('Orbit details'), findsNothing);
      expect(find.text('Orbit updates are paused until the app is updated'), findsNothing);
      expect(find.text('Retry'), findsNothing);
      expect(find.text('International Space Station'), findsOneWidget);
      expect(find.textContaining('Provisional'), findsNothing, reason: 'no limit, so nothing is said to be provisional');
    });

    testWidgets('no verified elevation is --:-- with one pill and its spoken detail', (WidgetTester tester) async {
      await mount(tester,
          site: const CurrentInput<IssObserverSite>.ready(null, IssSiteUnavailable(IssSiteRefusal.elevationUnavailable)));
      transport.body(_gp());
      await ready(tester);

      expect(pill('Verified elevation needed'), findsOneWidget);
      expect(find.bySemanticsLabel('ISS position and passes need verified ground elevation for this place'), findsOneWidget);
      expect(find.text('--:--'), findsNWidgets(7));
    });

    testWidgets('offline with no saved orbit is --:-- with its pill and spoken hint', (WidgetTester tester) async {
      await mount(tester);
      transport.answers.add(OrbitTransportFault.offline);
      await ready(tester);

      expect(pill('Offline \u00b7 No saved orbit'), findsOneWidget);
      expect(find.bySemanticsLabel('Offline. No saved orbit. Connect to get orbit data'), findsOneWidget);
      expect(find.text('--:--'), findsNWidgets(7));
      expect(find.text('Orbit details'), findsNothing);
    });

    testWidgets('a manual instant is labelled with its date and time and stays pinned through ticks', (WidgetTester tester) async {
      final DateTime at = DateTime.utc(2026, 12, 19, 5);
      await mount(tester, context: _context(live: false, at: at));
      transport.body(_gp());
      await ready(tester);

      expect(find.text('Position at selected time'), findsOneWidget);
      expect(find.text('Live position'), findsNothing);
      expect(find.text('Sat 19 Dec, 05:00'), findsOneWidget);
      final String altitude = IssWords.degrees((read().position! as IssAvailable<IssPositionReading>).value.altitudeDegrees);
      observerClock.time = at.add(const Duration(minutes: 30));
      await tick(tester);
      expect(inCell('Altitude', altitude), findsOneWidget, reason: 'a manual instant never follows the clock');
    });

    testWidgets('a live tick moves the position and asks for nothing', (WidgetTester tester) async {
      await mount(tester);
      transport.body(_gp());
      await ready(tester);
      final IssPositionReading before = (read().position! as IssAvailable<IssPositionReading>).value;
      final int asked = transport.asked.length;
      final int sunAsked = sun.asked;

      observerClock.time = _start.add(const Duration(minutes: 2));
      await tick(tester);
      await settle(tester, () => (read().position! as IssAvailable<IssPositionReading>).value.instantUtc != before.instantUtc,
          reason: 'the station to move');
      final IssPositionReading after = (read().position! as IssAvailable<IssPositionReading>).value;
      expect(inCell('Range', IssWords.kilometres(after.rangeKm)), findsOneWidget);
      expect(transport.asked, hasLength(asked));
      expect(sun.asked, sunAsked, reason: 'a tick searches for no pass');
      expect(find.byType(AstrDisclosureRow), findsWidgets);
    });

    testWidgets('showing every pass reveals the other group from local rows and never asks for an orbit',
        (WidgetTester tester) async {
      await mount(tester);
      transport.body(_gp());
      await ready(tester);
      final int asked = transport.asked.length;
      final int sunAsked = sun.asked;
      final int likely = _expected.where((Map<String, dynamic> e) => e['class'] == 'likely').length;

      await tester.tap(find.text('Show all passes'));
      await tester.pump();

      expect(find.text('Other passes'), findsOneWidget);
      expect(find.byType(AstrDisclosureRow), findsNWidgets(_expected.length));
      expect(find.textContaining('Sky too bright'), findsWidgets);
      expect(find.textContaining('Very low'), findsWidgets);
      expect(find.text('Show likely visible passes'), findsOneWidget);
      expect(find.text('Show all passes'), findsNothing);
      expect(transport.asked, hasLength(asked));
      expect(sun.asked, sunAsked);

      await tester.tap(find.text('Show likely visible passes'));
      await tester.pump();
      expect(find.byType(AstrDisclosureRow), findsNWidgets(likely));
      expect(find.text('Other passes'), findsNothing);
    });

    testWidgets('a pass opens in place with its own times, and the scope control keeps focus when it removes the open row',
        (WidgetTester tester) async {
      await mount(tester);
      transport.body(_gp());
      await ready(tester);

      await tester.tap(find.text('Show all passes'));
      await tester.pump();
      // Open the last pass, which belongs to the other group.
      final Finder rows = find.byType(AstrDisclosureRow);
      final Finder last = rows.last;
      await tester.tap(rowOf(last));
      await tester.pump();
      expect(find.descendant(of: last, matching: find.text('Pass starts')), findsOneWidget);
      expect(find.descendant(of: last, matching: find.text('Maximum altitude')), findsWidgets);
      expect(find.text('Brightness unknown'), findsOneWidget);

      // Focus the scope control and activate it from the keyboard.
      final Finder scope = find.byKey(const ValueKey<String>('iss-scope-control'));
      Focus.of(tester.element(find.descendant(of: scope, matching: find.text('Show likely visible passes')))).requestFocus();
      await tester.pump();
      expect(focusIn(scope), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(find.text('Other passes'), findsNothing, reason: 'the open row was removed');
      expect(find.text('Show all passes'), findsOneWidget);
      expect(focusIn(scope), isTrue, reason: 'focus stays on the scope control');
    });

    testWidgets('a place change is pending before its answer, and the answer replaces the old place', (WidgetTester tester) async {
      await mount(tester);
      transport.body(_gp());
      await ready(tester);
      expect(find.text('Loading ISS data'), findsNothing);
      final ObserverInputKey? before = read().key;
      final List<IssTracking> seen = <IssTracking>[];
      final ProviderSubscription<IssTracking> subscription =
          container.listen<IssTracking>(issTrackingProvider(iss), (IssTracking? _, IssTracking next) => seen.add(next));

      container.read(_siteHolder.notifier).state = CurrentInput<IssObserverSite>.ready(null, _qualified(latitude: 40));
      (container.read(astrContextProvider.notifier) as _Context).select(AstrContext(
        selectedDate: _start,
        location: const GeoLocation(latitude: 40, longitude: -0.0015),
        origin: SelectionOrigin.manual,
      ));
      await ready(tester);
      subscription.close();

      // The first thing that came out was pending, with no row of the old place.
      expect(seen.first.isLoading, isTrue, reason: 'nothing of the old place stays on show');
      expect(seen.first.predictions, isNull);
      expect(seen.first.position, isNull);
      expect(seen.where((IssTracking s) => !s.isLoading && s.key == before), isEmpty);
      expect(read().key, isNot(before));
      expect(find.text('Loading ISS data'), findsNothing);
      expect(find.byType(AstrSpinner), findsNothing);
      expect(find.byType(AstrDisclosureRow), findsWidgets);
      expect(transport.asked, hasLength(1), reason: 'the orbit is not asked for again for a new place');
    });

    testWidgets('the station route at 320 wide with 200 percent text cuts no word and overflows nothing', (WidgetTester tester) async {
      await mount(tester, size: const Size(320, 9000), scaler: const TextScaler.linear(2));
      transport.body(_gp());
      await ready(tester);
      await tester.tap(rowOf(find.byType(AstrDisclosureRow).first));
      await tester.pump();

      expect(tester.takeException(), isNull, reason: 'no overflow at 320 wide and 200 percent text');
      expect(find.text('Next likely visible pass'), findsOneWidget);
      expect(find.text('Station manoeuvres can shift pass times.'), findsOneWidget);
      expect(find.text('Pass starts'), findsOneWidget);
      expect(find.text('Show all passes'), findsOneWidget);
    });
  });

  group('the provisional limit on the route as shipped (owner waiver, 2026-12-25)', () {
    const String words = 'Provisional orbit accuracy \u00b7 Times are approximate';
    const String spoken =
        'Provisional orbit accuracy. Pass times are approximate. The orbit date is under Orbit details.';

    Finder provisional() => find.textContaining('Provisional');

    void expectNoUpdatePromise() {
      expect(find.text('Retry'), findsNothing);
      expect(find.textContaining('until the app is updated'), findsNothing);
      expect(find.textContaining('paused until'), findsNothing);
    }

    testWidgets('pass preview follows the held solution, scrubs locally and returns to the live ISS',
        (WidgetTester tester) async {
      await mount(tester, satellite: _Satellite.shipped, withMap: true);
      transport.body(_gp());
      await ready(tester);
      final IssTracking state = read();
      final IssPredictionWindow window = (state.predictions! as IssAvailable<IssPredictionWindow>).value;
      final IssTrackedPass pass = window.passes.first;
      expect(window.sample!(window.fromUtc.subtract(const Duration(seconds: 1))), isNull);
      expect(window.sample!(window.untilUtc.add(const Duration(seconds: 1))), isNull);
      final IssSkySession session = IssSkySession(passId: pass.id)..update(state);
      expect(session.previewing, isTrue);
      expect(session.position!.altitudeDegrees, closeTo(pass.pass.geometric.peakAltitudeDegrees, 0.05));
      expect(session.position!.solutionId, window.solutionId);
      final DateTime peak = session.position!.instantUtc;
      final IssTracking midPass = IssTracking(
        key: state.key,
        isLoading: false,
        isLive: true,
        instantUtc: peak,
        position: IssAvailable<IssPositionReading>(session.position!),
        predictions: state.predictions,
      );
      final IssSkySession live = IssSkySession()..update(midPass);
      expect(live.previewing, isFalse);
      expect(live.track!.id, pass.id);
      live.scrub(0);
      expect(live.previewing, isTrue);
      expect(live.position!.instantUtc, live.track!.samples.first.instantUtc);
      live.exitPreview();
      expect(live.position!.instantUtc, peak);
      final IssSkySession stale = IssSkySession(passId: -1)..update(state);
      expect(stale.previewUnavailable, isTrue);
      expect(stale.previewing, isFalse);
      session.update(const IssTracking.pending());
      expect(session.position, isNull);
      expect(session.track, isNull);
      expect(session.previewing, isFalse);
      final Finder row = find.byType(AstrDisclosureRow).first;
      await tester.tap(rowOf(row));
      await tester.pump();
      expect(find.text('Preview on Sky Map'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.ensureVisible(find.text('Preview on Sky Map'));
      await tester.tap(find.text('Preview on Sky Map'));
      tester.view.physicalSize = const Size(390, 844);
      const MethodChannel channel = MethodChannel('astr/sky_orientation');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (MethodCall _) async => null);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await settle(tester, () => find.byType(AstrPassGraph).evaluate().isNotEmpty, reason: 'ISS preview');
      await tester.pump();
      final SkyMapPainter painter = tester.widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((CustomPaint p) => p.painter).whereType<SkyMapPainter>().single;
      expect(painter.map.stationSelected, isTrue);
      expect(painter.map.station!.instantUtc, peak);
      expect(painter.hitsStation(tester.getCenter(find.byType(SkyMapScreen))), isTrue);
      final SkyProjection view = painter.map.projection!;
      final IssSkyTrack track = painter.map.passTrack!;
      Offset? pointAt(int i) {
        final IssPositionReading step = track.samples[i];
        return view.project(painter.map.frame!.horizontalDirection(step.altitudeDegrees, step.azimuthDegrees));
      }

      final int label = painter.map.passLabels.keys.firstWhere((int i) {
        final Offset? point = pointAt(i);
        return point != null && (point - view.center).distance > 40 && (Offset.zero & view.size).contains(point);
      });
      await tester.tapAt(pointAt(label)!);
      await tester.pump();
      expect(painter.map.station!.instantUtc, track.samples[label].instantUtc);
      final SkyCamera phone = SkyCamera.level(SkyVector.north);
      painter.map.updatePose(phone, accurate: true);
      await tester.pump();
      await tester.tap(find.text('Aim phone'));
      await tester.pump();
      expect(painter.map.following, isTrue);
      final Rect graph = tester.getRect(find.byType(AstrPassGraph));
      await tester.tapAt(Offset(graph.left + 2, graph.center.dy));
      await tester.pump();
      expect(painter.map.station!.instantUtc, pass.pass.geometric.riseUtc ?? window.fromUtc);
      expect(painter.map.camera, same(phone));
      expect(read().instantUtc, state.instantUtc);
      await tester.tap(find.text('Now'));
      await tester.pump();
      expect(find.byType(AstrPassGraph), findsNothing);
      expect(painter.map.station!.instantUtc, state.instantUtc);
      await tester.tap(find.bySemanticsLabel('Show ISS').first);
      await tester.pump();
      expect(painter.map.station, isNull);
      expect(painter.map.passTrack, isNull);
      expect(transport.asked, hasLength(1));
      expect(tester.takeException(), isNull);
      await tester.tap(find.bySemanticsLabel('Back to previous screen').first);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('one quiet pill under the next pass, with the orbit date, fetch time and manoeuvre note',
        (WidgetTester tester) async {
      await mount(tester, satellite: _Satellite.shipped);
      transport.body(_gp());
      expect(provisional(), findsNothing, reason: 'nothing is said while loading');
      await ready(tester);

      expect(read().orbit!.provisionalLimit, isTrue);
      expect(pill(words), findsOneWidget);
      expect(provisional(), findsOneWidget, reason: 'told once, never repeated under the position or the pass list');
      expect(find.bySemanticsLabel(spoken), findsOneWidget);
      // Under the next pass, above the live position.
      expect(tester.getTopLeft(pill(words)).dy, lessThan(tester.getTopLeft(find.text('Live position')).dy));
      expect(tester.getTopLeft(pill(words)).dy, greaterThan(tester.getTopLeft(find.text('Next likely visible pass')).dy));

      expect(find.text('Next likely visible pass'), findsOneWidget);
      expect(find.text('--:--'), findsNothing);
      expect(inCell('Orbit epoch', '19 Dec 2026, 00:00 UTC'), findsOneWidget);
      expect(inCell('Fetched', '19 Dec 2026, 00:20 UTC'), findsOneWidget);
      expect(find.text('Station manoeuvres can shift pass times.'), findsOneWidget);
      expect(find.text('Orbit accuracy not yet verified'), findsNothing);
      expectNoUpdatePromise();
      expect(tester.takeException(), isNull);
    });

    testWidgets('the injected class limit shows the same values and no provisional pill', (WidgetTester tester) async {
      await mount(tester);
      transport.body(_gp());
      await ready(tester);

      expect(read().orbit!.provisionalLimit, isFalse);
      expect(find.text('Next likely visible pass'), findsOneWidget);
      expect(find.text('--:--'), findsNothing);
      expect(provisional(), findsNothing, reason: 'the pill follows the kind of limit, not the date');
      expect(find.text('Station manoeuvres can shift pass times.'), findsOneWidget);
    });

    testWidgets('a time beyond the day is out of window, with --:-- and no provisional pill', (WidgetTester tester) async {
      await mount(tester,
          satellite: _Satellite.shipped,
          context: _context(live: false, at: DateTime.utc(2026, 12, 20, 0, 0, 1)));
      transport.body(_gp());
      await ready(tester);

      expect(find.text('--:--'), findsNWidgets(7));
      expect(pill('Orbit data too old'), findsOneWidget);
      expect(provisional(), findsNothing);
      expect(find.byType(AstrDisclosureRow), findsNothing);
      expect(find.text('Station manoeuvres can shift pass times.'), findsOneWidget, reason: 'the orbit is still described');
      expectNoUpdatePromise();
    });

    testWidgets('a refused state says nothing is provisional', (WidgetTester tester) async {
      await mount(tester,
          satellite: _Satellite.shipped,
          site: const CurrentInput<IssObserverSite>.ready(null, IssSiteUnavailable(IssSiteRefusal.elevationUnavailable)));
      transport.body(_gp());
      await ready(tester);

      expect(pill('Verified elevation needed'), findsOneWidget);
      expect(provisional(), findsNothing);
    });

    testWidgets('a provider stop keeps the plain notice, with no promise of an update', (WidgetTester tester) async {
      await mount(tester, satellite: _Satellite.shipped);
      transport.answers.add(const OrbitHttpResponse(503));
      await ready(tester);

      expect(pill('Orbit updates paused'), findsOneWidget);
      expect(provisional(), findsNothing);
      expect(find.text('--:--'), findsNWidgets(7));
      expectNoUpdatePromise();
    });

    for (final ({String name, Size size, TextScaler scaler}) one in <({String name, Size size, TextScaler scaler})>[
      (name: '390 wide', size: const Size(390, 5200), scaler: TextScaler.noScaling),
      (name: '1200 wide', size: const Size(1200, 4200), scaler: TextScaler.noScaling),
      (name: '390 wide at 150 percent text', size: const Size(390, 7600), scaler: const TextScaler.linear(1.5)),
    ]) {
      testWidgets('the provisional state at ${one.name} overflows nothing', (WidgetTester tester) async {
        await mount(tester, satellite: _Satellite.shipped, size: one.size, scaler: one.scaler);
        transport.body(_gp());
        await ready(tester);
        await tester.tap(rowOf(find.byType(AstrDisclosureRow).first));
        await tester.pump();

        expect(tester.takeException(), isNull, reason: 'no overflow or exception');
        expect(pill(words), findsOneWidget);
        expect(provisional(), findsOneWidget);
        expect(find.text('Station manoeuvres can shift pass times.'), findsOneWidget);
      });
    }
  });

  group('the screen of another object', () {
    testWidgets('does not create the projection or draw the tracking', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(500, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final ProviderContainer other = ProviderContainer(overrides: <Override>[
        astrContextProvider.overrideWith(() => _Context(_context())),
        objectDetailNotifierProvider('mars').overrideWith((Ref ref) => _FixedMars()),
      ]);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        other.dispose();
      });
      await tester.runAsync(() => other.read(astrContextProvider.future));
      await tester.pumpWidget(UncontrolledProviderScope(
        container: other,
        child: const MaterialApp(home: ObjectDetailScreen(objectId: 'mars')),
      ));
      await tester.pump();
      expect(find.text('Next likely visible pass'), findsNothing);
      expect(find.text('Live position'), findsNothing);
      expect(other.exists(issTrackingProvider(iss)), isFalse);
      expect(find.text('NORAD $kIssNoradNumber'), findsNothing);
      expect(find.text('Mars'), findsWidgets);
    });
  });

  group('states of the projection on the same route', () {
    Future<void> showFixed(
      WidgetTester tester,
      IssTracking state, {
      Size size = const Size(500, 4200),
      TextScaler scaler = TextScaler.noScaling,
      GeoLocation place = const GeoLocation(latitude: 51.4779, longitude: -0.0015),
      _Fixed? holder,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final _Fixed fixed = holder ?? _Fixed(state);
      final ProviderContainer fixedContainer = ProviderContainer(overrides: <Override>[
        astrContextProvider.overrideWith(() => _Context(AstrContext(
              selectedDate: state.instantUtc ?? _start,
              location: place,
              origin: SelectionOrigin.manual,
              isCurrentTime: state.isLive,
            ))),
        objectDetailNotifierProvider(kIssObjectId).overrideWith((Ref ref) => _Detail()),
        issTrackingProvider(iss).overrideWith((Ref ref) => fixed),
      ]);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        fixedContainer.dispose();
      });
      await tester.runAsync(() => fixedContainer.read(astrContextProvider.future));
      await tester.pumpWidget(UncontrolledProviderScope(
        container: fixedContainer,
        child: MaterialApp(
          builder: (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true, textScaler: scaler), child: child!),
          home: const ObjectDetailScreen(objectId: kIssObjectId),
        ),
      ));
      // The visit is recorded, then the projection is read.
      for (int i = 0; i < 40 && find.text('Loading ISS data').evaluate().isNotEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump();
      }
    }

    final DateTime peak = DateTime.utc(2026, 12, 19, 18, 10);

    testWidgets('loading uses the Loading variant with one pill, and keeps the identity', (WidgetTester tester) async {
      await showFixed(tester, const IssTracking.pending());
      expect(pill('Loading ISS data'), findsOneWidget);
      expect(find.byType(AstrSpinner), findsNWidgets(7));
      expect(find.text('--:--'), findsNothing);
      expect(find.text('International Space Station'), findsOneWidget);
      expect(find.text('NORAD 25544'), findsOneWidget);
    });

    testWidgets('a qualified window with no pass says so once, with its horizon, and shows no scope control', (WidgetTester tester) async {
      await showFixed(tester, _state(passes: const <IssTrackedPass>[]));
      expect(find.text('No passes in this prediction window'), findsOneWidget);
      expect(find.textContaining('Predictions through'), findsOneWidget);
      expect(find.text('Show all passes'), findsNothing);
      expect(find.byType(AstrDisclosureRow), findsNothing);
      expect(inCell('Altitude', '31\u00b0'), findsOneWidget, reason: 'a valid position stays on show');
    });

    testWidgets('only other passes: the empty copy for likely visible and a scope control that reveals them',
        (WidgetTester tester) async {
      final GeometricPass g = _geometric(peak: peak, rise: peak.subtract(const Duration(minutes: 3)), set: peak.add(const Duration(minutes: 3)));
      await showFixed(
          tester,
          _state(passes: <IssTrackedPass>[
            _tracked(g, const IssNotLikelyVisible(<IssPassReason>[IssPassReason.veryLow, IssPassReason.inEarthShadow])),
          ]));
      expect(find.text('No likely visible pass in this prediction window'), findsOneWidget);
      expect(find.byType(AstrDisclosureRow), findsNothing);
      expect(find.text('Show all passes'), findsOneWidget);

      await tester.tap(find.text('Show all passes'));
      await tester.pump();
      expect(find.text('Other passes'), findsOneWidget);
      expect(find.byType(AstrDisclosureRow), findsOneWidget);
      expect(find.textContaining('Very low'), findsOneWidget);
      expect(find.textContaining('ISS in Earth\u2019s shadow'), findsOneWidget);
    });

    testWidgets('an unchecked classification is its own state, never "no pass", and keeps the geometric row', (WidgetTester tester) async {
      final GeometricPass g = _geometric(peak: peak, rise: peak.subtract(const Duration(minutes: 3)), set: peak.add(const Duration(minutes: 3)));
      await showFixed(tester, _state(passes: <IssTrackedPass>[_tracked(g, const IssVisibilityUnknown())]));
      expect(pill('Visibility could not be checked'), findsOneWidget);
      expect(find.text('No passes in this prediction window'), findsNothing);
      expect(find.text('No likely visible pass in this prediction window'), findsNothing);
      expect(find.text('--:--'), findsNWidgets(3));
      await tester.tap(find.text('Show all passes'));
      await tester.pump();
      expect(find.textContaining('Visibility unknown'), findsOneWidget);
      expect(inCell('Altitude', '31\u00b0'), findsOneWidget);
    });

    testWidgets('an interval in progress says Viewing now live and Viewing at selected time when pinned', (WidgetTester tester) async {
      final DateTime start = _start.subtract(const Duration(minutes: 1));
      final GeometricPass g = _geometric(peak: _start.add(const Duration(minutes: 2)), rise: start, set: _start.add(const Duration(minutes: 5)));
      final IssViewingInterval interval = _interval(start: start, peak: g.peakUtc, end: g.setUtc);
      for (final bool live in <bool>[true, false]) {
        await showFixed(tester, _state(live: live, passes: <IssTrackedPass>[_tracked(g, IssLikelyVisible(<IssViewingInterval>[interval]))]));
        expect(cell(live ? 'Viewing now' : 'Viewing at selected time'), findsOneWidget);
        expect(cell(live ? 'Viewing at selected time' : 'Viewing now'), findsNothing);
        expect(inCell('Viewing starts', '23:59'), findsOneWidget, reason: 'the known start is kept in both modes');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a viewing interval clipped at its start keeps --:-- and its reason and invents no direction', (WidgetTester tester) async {
      final GeometricPass g = _geometric(peak: _start.add(const Duration(minutes: 2)), set: _start.add(const Duration(minutes: 5)));
      final IssViewingInterval interval = _interval(peak: g.peakUtc, end: g.setUtc);
      final SemanticsHandle handle = tester.ensureSemantics();
      await showFixed(tester, _state(passes: <IssTrackedPass>[_tracked(g, IssLikelyVisible(<IssViewingInterval>[interval]))]));
      expect(inCell('Viewing starts', '--:--'), findsOneWidget);
      expect(pill('Viewing already in progress at window start'), findsOneWidget);
      expect(cell('Direction'), findsNothing, reason: 'there is no known start direction');
      expect(find.textContaining('Ends NE'), findsOneWidget, reason: 'the row says only what is known of its direction');
      expect(cell('Viewing now'), findsOneWidget);
      // The row: titled by its unknown start, named by its peak, in progress at the window start.
      expect(find.text('--:--'), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('Show pass details for Sat 19 Dec, 00:02')), findsOneWidget);
      await tester.tap(rowOf(find.byType(AstrDisclosureRow)));
      await tester.pump();
      expect(find.text('In progress at window start'), findsWidgets);
      expect(inCell('Pass starts', '--:--'), findsOneWidget);
      expect(inCell('Pass ends', '00:05'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a pass that continues beyond the predictions reads --:-- for its end', (WidgetTester tester) async {
      final DateTime end = _start.add(const Duration(days: 3));
      final GeometricPass g = _geometric(peak: end.subtract(const Duration(minutes: 1)), rise: end.subtract(const Duration(minutes: 4)));
      await showFixed(
          tester,
          _state(passes: <IssTrackedPass>[
            _tracked(g, IssLikelyVisible(<IssViewingInterval>[_interval(start: g.riseUtc, peak: g.peakUtc)])),
          ]));
      await tester.tap(rowOf(find.byType(AstrDisclosureRow)));
      await tester.pump();
      expect(inCell('Pass ends', '--:--'), findsOneWidget);
      expect(find.text('Continues beyond predictions'), findsWidgets);
      expect(inCell('Viewing ends', '--:--'), findsOneWidget);
    });

    testWidgets('cloud is its own line: a percentage, or Weather unknown, never a reason to drop the pass', (WidgetTester tester) async {
      final GeometricPass a = _geometric(peak: peak, rise: peak.subtract(const Duration(minutes: 3)), set: peak.add(const Duration(minutes: 3)));
      final GeometricPass b = _geometric(peak: peak.add(const Duration(hours: 1)), rise: peak.add(const Duration(minutes: 57)), set: peak.add(const Duration(minutes: 63)));
      await showFixed(
          tester,
          _state(passes: <IssTrackedPass>[
            _tracked(a, IssLikelyVisible(<IssViewingInterval>[_interval(start: a.riseUtc, peak: a.peakUtc, end: a.setUtc)]),
                cloud: const IssCloudKnown(22.4, IssCloudBasis.viewingPeriod)),
            _tracked(b, IssLikelyVisible(<IssViewingInterval>[_interval(start: b.riseUtc, peak: b.peakUtc, end: b.setUtc)])),
          ]));
      expect(find.text('Maximum altitude 48\u00b0 \u00b7 SW to NE \u00b7 Forecast cloud cover 22%'), findsOneWidget,
          reason: 'the words and order of the pass examples on the List row page');
      expect(find.text('Maximum altitude 48\u00b0 \u00b7 SW to NE \u00b7 Weather unknown'), findsOneWidget);
      expect(find.textContaining('Weather unknown'), findsOneWidget);
      expect(find.byType(AstrDisclosureRow), findsNWidgets(2));
      expect(find.text('Brightness unknown'), findsOneWidget);
    });

    testWidgets('a pass across local midnight shows the new date for the later times', (WidgetTester tester) async {
      final DateTime rise = DateTime.utc(2026, 12, 19, 23, 55);
      final GeometricPass g = _geometric(peak: DateTime.utc(2026, 12, 19, 23, 59), rise: rise, set: DateTime.utc(2026, 12, 20, 0, 3));
      await showFixed(
          tester,
          _state(
              at: DateTime.utc(2026, 12, 19, 23),
              passes: <IssTrackedPass>[
                _tracked(g, IssLikelyVisible(<IssViewingInterval>[_interval(start: rise, peak: g.peakUtc, end: g.setUtc)])),
              ]));
      expect(find.text('Sat 19 Dec, 23:55'), findsOneWidget);
      await tester.tap(rowOf(find.byType(AstrDisclosureRow)));
      await tester.pump();
      expect(inCell('Pass starts', '23:55'), findsWidgets);
      expect(inCell('Pass ends', 'Sun 20 Dec, 00:03'), findsWidgets);
    });

    testWidgets('a repeated clock time when the clocks go back is told apart by its offset', (WidgetTester tester) async {
      // London, 25 October 2026: 01:00 UTC is when 02:00 BST becomes 01:00 GMT.
      final DateTime rise = DateTime.utc(2026, 10, 25, 0, 30);
      final DateTime peakAt = DateTime.utc(2026, 10, 25, 1, 10);
      final DateTime set = DateTime.utc(2026, 10, 25, 1, 40);
      final GeometricPass g = _geometric(peak: peakAt, rise: rise, set: set);
      await showFixed(
          tester,
          _state(
              at: DateTime.utc(2026, 10, 24, 22),
              passes: <IssTrackedPass>[
                _tracked(g, IssLikelyVisible(<IssViewingInterval>[_interval(start: rise, peak: peakAt, end: set)])),
              ]),
          place: const GeoLocation(latitude: 51.5, longitude: -0.1));
      expect(find.text('Sun 25 Oct, 01:30 UTC+1'), findsOneWidget, reason: '01:30 happens twice that night');
      await tester.tap(rowOf(find.byType(AstrDisclosureRow)));
      await tester.pump();
      expect(inCell('Peak', '01:10 UTC+0'), findsWidgets, reason: 'after the change the offset differs from the window start');
      expect(inCell('Pass ends', '01:40 UTC+0'), findsWidgets);
    });

    testWidgets('an open pass stays open through a same-input refresh', (WidgetTester tester) async {
      final GeometricPass g = _geometric(peak: peak, rise: peak.subtract(const Duration(minutes: 3)), set: peak.add(const Duration(minutes: 3)));
      final List<IssTrackedPass> passes = <IssTrackedPass>[
        _tracked(g, IssLikelyVisible(<IssViewingInterval>[_interval(start: g.riseUtc, peak: g.peakUtc, end: g.setUtc)])),
      ];
      final _Fixed holder = _Fixed(_state(passes: passes));
      await showFixed(tester, _state(passes: passes), holder: holder);
      await tester.tap(rowOf(find.byType(AstrDisclosureRow)));
      await tester.pump();
      expect(find.text('Pass starts'), findsOneWidget);

      holder.state = _state(passes: passes, at: _start.add(const Duration(seconds: 1)));
      await tester.pump();
      expect(find.text('Pass starts'), findsOneWidget, reason: 'the same pass, the same details');
    });

    testWidgets('each state of the contract reaches the screen with its words', (WidgetTester tester) async {
      Future<void> shows(IssRefusal refusal, String text) async {
        await showFixed(tester, IssTracking.refused(refusal, instantUtc: _start));
        expect(pill(text), findsOneWidget, reason: '$refusal');
        expect(find.text('--:--'), findsNWidgets(7), reason: '$refusal');
        expect(find.text('Retry'), findsNothing, reason: 'the provider has no Retry control');
        await tester.pumpWidget(const SizedBox());
      }

      await shows(IssRefusal.dateUnsupported, 'Date not supported');
      await shows(IssRefusal.orbitUnavailable, 'Orbit data unavailable');
      await shows(IssRefusal.orbitInvalid, 'Orbit data invalid');
      await shows(IssRefusal.orbitUnqualified, 'Orbit accuracy not yet verified');
      await shows(IssRefusal.orbitTooOld, 'Orbit data too old');
      await shows(IssRefusal.providerPaused, 'Orbit updates paused');
      await shows(IssRefusal.calculationUnavailable, 'ISS calculation unavailable');
    });

    testWidgets('a saved orbit with a refresh notice shows eligible values with the notice, and the too-old orbit keeps its epoch and fetch time',
        (WidgetTester tester) async {
      final GeometricPass g = _geometric(peak: peak, rise: peak.subtract(const Duration(minutes: 3)), set: peak.add(const Duration(minutes: 3)));
      final IssOrbitDetails offline = IssOrbitDetails(
          solutionId: _solution,
          epochUtc: DateTime.utc(2026, 12, 18, 12),
          fetchedAt: DateTime.utc(2026, 12, 18, 13),
          reopened: true,
          refreshFailure: OrbitFetchFailure.offline);
      await showFixed(
          tester,
          _state(orbit: offline, passes: <IssTrackedPass>[
            _tracked(g, IssLikelyVisible(<IssViewingInterval>[_interval(start: g.riseUtc, peak: g.peakUtc, end: g.setUtc)])),
          ]));
      expect(pill('Offline \u00b7 Saved orbit'), findsOneWidget);
      expect(inCell('Orbit epoch', '18 Dec 2026, 12:00 UTC'), findsOneWidget);
      expect(inCell('Fetched', '18 Dec 2026, 13:00 UTC'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      final IssOrbitDetails paused = offline.withRefresh(OrbitFetchFailure.providerStopped, null);
      await showFixed(
          tester,
          _state(orbit: paused, passes: const <IssTrackedPass>[]));
      expect(pill('Orbit updates paused'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      await showFixed(
          tester,
          IssTracking.refused(IssRefusal.orbitTooOld, orbit: offline, instantUtc: _start));
      expect(pill('Orbit data too old'), findsOneWidget);
      expect(inCell('Orbit epoch', '18 Dec 2026, 12:00 UTC'), findsOneWidget);
      expect(find.text('Offline \u00b7 Saved orbit'), findsNothing);
    });

    testWidgets('position values are spoken in full and the live position is not a live region', (WidgetTester tester) async {
      await showFixed(tester, _state(passes: const <IssTrackedPass>[]));
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pump();
      expect(find.bySemanticsLabel(RegExp('31 degrees')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('212 degrees')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('south-south-west')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('1,235 kilometres')), findsOneWidget);
      final SemanticsNode altitude = tester.getSemantics(cell('Altitude'));
      expect(altitude.flagsCollection.isLiveRegion, isFalse, reason: 'the position ticks are quiet');
      handle.dispose();
    });
  });

  group('words and local times', () {
    test('compass points, degrees and kilometres', () {
      expect(IssWords.compass(0), 'N');
      expect(IssWords.compass(359), 'N');
      expect(IssWords.compass(11.2), 'N');
      expect(IssWords.compass(11.3), 'NNE');
      expect(IssWords.compass(225), 'SW');
      expect(IssWords.compassSpoken(225), 'south-west');
      expect(IssWords.compass(-20), 'NNW');
      expect(IssWords.degrees(48.4), '48\u00b0');
      expect(IssWords.degrees(-12.6), '\u221213\u00b0');
      expect(IssWords.degreesSpoken(-12.6), 'minus 13 degrees');
      expect(IssWords.kilometres(1234.6), '1,235 km');
      expect(IssWords.kilometres(412), '412 km');
      expect(IssWords.kilometresSpoken(2000), '2,000 kilometres');
      expect(IssWords.utc(DateTime.utc(2026, 12, 9, 7, 5)), '9 Dec 2026, 07:05 UTC');
    });

    test('a direction is read from what is known', () {
      expect(IssWords.direction(start: 225, peak: 135, end: 45), 'SW to NE');
      expect(IssWords.direction(peak: 135, end: 45), 'Ends NE');
      expect(IssWords.directionSpoken(peak: 135, end: 45), 'ends north-east');
      expect(IssWords.direction(start: 225, peak: 135), 'Starts SW');
      expect(IssWords.direction(peak: 135), isNull);
    });

    test('a clock time is told apart by offset only when it matters', () {
      const GeoLocation london = GeoLocation(latitude: 51.5, longitude: -0.1);
      final IssLocalTime time = IssLocalTime(london, reference: DateTime.utc(2026, 10, 24, 22));
      expect(time.baseLabel, 'UTC+1');
      expect(time.clock(DateTime.utc(2026, 10, 24, 23, 15)), '00:15', reason: 'same offset as the window start, not repeated');
      expect(time.clock(DateTime.utc(2026, 10, 25, 0, 30)), '01:30 UTC+1');
      expect(time.clock(DateTime.utc(2026, 10, 25, 1, 30)), '01:30 UTC+0');
      expect(time.isAmbiguous(DateTime.utc(2026, 10, 25, 1, 30)), isTrue);
      expect(time.isAmbiguous(DateTime.utc(2026, 10, 25, 3, 30)), isFalse);
      expect(time.event(DateTime.utc(2026, 10, 25, 4), relativeTo: DateTime.utc(2026, 10, 24, 22)), 'Sun 25 Oct, 04:00 UTC+0');
      expect(time.dayClockSpoken(DateTime.utc(2026, 10, 25, 0, 30)), 'Sunday 25 October at 01:30 UTC+1');
    });
  });

  group('which pass leads', () {
    final DateTime now = DateTime.utc(2026, 12, 19, 18);
    IssTrackedPass pass(int minutes, IssVisibility visibility, {bool ended = false}) {
      final DateTime peakAt = now.add(Duration(minutes: minutes));
      final GeometricPass g = _geometric(peak: peakAt, rise: peakAt.subtract(const Duration(minutes: 3)), set: peakAt.add(const Duration(minutes: 3)));
      return _tracked(g, visibility);
    }

    IssLikelyVisible visible(IssTrackedPass p) => IssLikelyVisible(<IssViewingInterval>[
          _interval(start: p.pass.geometric.riseUtc, peak: p.pass.geometric.peakUtc, end: p.pass.geometric.setUtc),
        ]);

    test('the earliest remaining likely visible interval leads, and a finished pass does not', () {
      final IssTrackedPass finished = pass(-30, const IssNotLikelyVisible(<IssPassReason>[IssPassReason.veryLow]));
      final IssTrackedPass other = pass(10, const IssNotLikelyVisible(<IssPassReason>[IssPassReason.skyTooBright]));
      final IssTrackedPass a = pass(95, const IssVisibilityUnknown());
      final IssTrackedPass bare = pass(190, const IssNotLikelyVisible(<IssPassReason>[]));
      final IssTrackedPass lit = pass(280, const IssNotLikelyVisible(<IssPassReason>[]));
      final IssTrackedPass first = _tracked(lit.pass.geometric, visible(lit));
      final IssNextPass next = issNextPass(<IssTrackedPass>[finished, other, bare, first], now);
      expect(next, isA<IssNextPassFound>());
      expect((next as IssNextPassFound).pass, first);
      expect(next.active, isFalse);
      // An unchecked pass before it could be the earlier one.
      expect(issNextPass(<IssTrackedPass>[finished, other, a, first], now), isA<IssNextPassUnchecked>());
      // An unchecked pass after a likely visible one does not matter.
      expect(issNextPass(<IssTrackedPass>[first, a], now), isA<IssNextPassFound>());
      expect((issNextPass(<IssTrackedPass>[finished, other], now) as IssNextPassNone).remaining, 1);
      expect((issNextPass(<IssTrackedPass>[finished], now) as IssNextPassNone).remaining, 0);
    });

    test('the first interval still relevant to the instant is the one that leads', () {
      final DateTime peakAt = now.add(const Duration(minutes: 20));
      final GeometricPass g = _geometric(peak: peakAt, rise: now.subtract(const Duration(minutes: 5)), set: now.add(const Duration(minutes: 40)));
      final IssViewingInterval over = _interval(start: now.subtract(const Duration(minutes: 5)), peak: now.subtract(const Duration(minutes: 2)), end: now.subtract(const Duration(minutes: 1)));
      final IssViewingInterval later = _interval(start: now.add(const Duration(minutes: 15)), peak: peakAt, end: now.add(const Duration(minutes: 25)));
      final IssNextPass next = issNextPass(<IssTrackedPass>[_tracked(g, IssLikelyVisible(<IssViewingInterval>[over, later]))], now);
      expect((next as IssNextPassFound).interval, later);
      expect(next.active, isFalse);
      final IssNextPass during = issNextPass(<IssTrackedPass>[_tracked(g, IssLikelyVisible(<IssViewingInterval>[over, later]))], now.add(const Duration(minutes: 20)));
      expect((during as IssNextPassFound).active, isTrue);
    });
  });
}

class _FixedMars extends StateNotifier<ObjectDetailState> implements ObjectDetailNotifier {
  _FixedMars()
      : super(const ObjectDetailState(
            object: CelestialObject(id: 'mars', name: 'Mars', type: CelestialType.planet, iconPath: '', ephemerisId: 4)));

  @override
  Future<void> loadObject() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
