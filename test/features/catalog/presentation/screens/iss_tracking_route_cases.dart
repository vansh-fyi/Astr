import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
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
import 'package:astr/features/catalog/data/services/satellite_observing.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_artifacts_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_observing_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_recents_provider.dart';
import 'package:astr/features/catalog/presentation/providers/iss_tracking_provider.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:astr/features/catalog/presentation/screens/object_detail_screen.dart';
import 'package:astr/features/catalog/presentation/widgets/iss_tracking_section.dart';
import 'package:astr/features/catalog/presentation/widgets/visibility_graph_painter.dart';
import 'package:astr/features/catalog/presentation/widgets/visibility_graph_widget.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/hive/hive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
final Map<String, dynamic> _observer = _control['observer'] as Map<String, dynamic>;

double _number(Object? value) => (value! as num).toDouble();
DateTime _time(Object? value) => DateTime.parse(value! as String);

final DateTime _start = _time((_control['window'] as Map<String, dynamic>)['fromUtc']);
const Duration _testAge = Duration(days: 3);

/// The observing service the route is mounted over: the test-only age window,
/// the explicit empty injection (nothing can be computed), or none, which is
/// the app as shipped with its provisional station limit.
enum _Satellite { testWindow, emptyInjection, shipped }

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
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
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

  group('the ISS detail through the production providers', () {
    testWidgets('records the visit and plots the overnight visibility graph below rise and set', (WidgetTester tester) async {
      await mount(tester);
      transport.body(_gp());
      await ready(tester);
      expect(visitKnownWhenStarted, isTrue);
      expect(transport.asked, hasLength(1));
      expect(find.text('NORAD $kIssNoradNumber'), findsOneWidget);
      final IssPositionReading position = (read().position! as IssAvailable<IssPositionReading>).value;
      expect(inCell('Altitude', IssWords.degrees(position.altitudeDegrees)), findsOneWidget);

      final Finder plot = find.byWidgetPredicate((Widget widget) =>
          widget is CustomPaint && widget.painter is VisibilityGraphPainter);
      await settle(tester, () => plot.evaluate().isNotEmpty, reason: 'the overnight visibility plot');
      final VisibilityGraphPainter painter = tester.widget<CustomPaint>(plot).painter! as VisibilityGraphPainter;
      final night = painter.data.night!;
      expect(painter.startTime, night.start);
      expect(painter.endTime, night.end);
      expect(painter.data.objectCurve.any((point) => point.value.isFinite), isTrue);
      expect(painter.data.optimalWindows, isEmpty);
      expect(tester.getTopLeft(find.byType(AstrEventTimes)).dy,
          lessThan(tester.getTopLeft(find.byType(VisibilityGraphWidget)).dy));

      for (final String hidden in <String>[
        'Next likely visible pass', 'Upcoming passes', 'Tracking temporarily unavailable',
        'Station manoeuvres can shift pass times.', 'Orbit epoch', 'Fetched',
      ]) {
        expect(find.text(hidden), findsNothing);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('live position ticks without downloading another orbit', (WidgetTester tester) async {
      await mount(tester);
      transport.body(_gp());
      await ready(tester);
      final IssPositionReading before = (read().position! as IssAvailable<IssPositionReading>).value;
      observerClock.time = _start.add(const Duration(minutes: 1));
      await tick(tester);
      final IssPositionReading after = (read().position! as IssAvailable<IssPositionReading>).value;
      expect(after.altitudeDegrees, isNot(before.altitudeDegrees));
      expect(inCell('Distance from you', IssWords.kilometres(after.rangeKm)), findsOneWidget);
      expect(transport.asked, hasLength(1));
    });

    testWidgets('a missing orbit leaves quiet placeholders', (WidgetTester tester) async {
      await mount(tester, satellite: _Satellite.emptyInjection);
      await ready(tester);
      expect(find.text('International Space Station'), findsOneWidget);
      expect(inCell('Altitude', '--:--'), findsOneWidget);
      expect(find.text('Tracking temporarily unavailable'), findsNothing);
      expect(find.text('Orbit accuracy not yet verified'), findsNothing);
      expect(find.byType(VisibilityGraphWidget), findsOneWidget);
      expect(transport.asked, isEmpty);
    });

    testWidgets('the detail fits at 320 points with 200 percent text', (WidgetTester tester) async {
      await mount(tester, size: const Size(320, 9000), scaler: const TextScaler.linear(2));
      transport.body(_gp());
      await ready(tester);
      expect(find.byType(VisibilityGraphWidget), findsOneWidget);
      expect(tester.takeException(), isNull);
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
}
