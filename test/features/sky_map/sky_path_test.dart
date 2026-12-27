import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/design/astr_calendar.dart';
import 'package:astr/core/design/astr_graph.dart';
import 'package:astr/core/providers/iss_observer_site_provider.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/data/jpl_astro_engine.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/catalog/data/repositories/celestrak_orbit_client.dart';
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/data/repositories/orbit_solution_repository.dart';
import 'package:astr/features/catalog/data/repositories/sbdb_orbit_client.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_observing_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/sky_map/sky_geometry.dart';
import 'package:astr/features/sky_map/sky_map_painter.dart';
import 'package:astr/features/sky_map/sky_map_screen.dart';
import 'package:astr/features/sky_map/sky_path.dart';
import 'package:astr/features/sky_map/sky_satellites.dart';
import 'package:astr/features/sky_map/sky_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:timezone/data/latest_all.dart' as data;
import 'package:timezone/timezone.dart' as tz;

final DateTime _now = DateTime.utc(2026, 12, 8, 16, 30);
const AstronomyObserverSite _site = AstronomyObserverSite(
    latitudeDegrees: 20, longitudeDegrees: 75, timeZoneId: 'Asia/Kolkata');

// Synthetic orbits distributed in longitude so that several are above
// the test site's horizon. The two marker kinds use the same calculation.
Uint8List _feed() => utf8.encode(<String>[
      'OBJECT_NAME,OBJECT_ID,NORAD_CAT_ID,EPOCH,MEAN_MOTION,ECCENTRICITY,INCLINATION,RA_OF_ASC_NODE,ARG_OF_PERICENTER,MEAN_ANOMALY,BSTAR,EPHEMERIS_TYPE',
      for (int i = 0; i < 24; i++)
        'TEST ${i + 1},2099-001A,${i == 0 ? 25544 : 90000 + i},2026-12-08T16:30:00,2.1,.001,2,10,20,${i * 15},0,0',
    ].join('\n'));

class _Feed implements IOrbitProviderTransport, IProviderPolicyStore {
  @override
  bool get isSupported => true;
  int requests = 0;
  DateTime clock = _now;
  String? policy = jsonEncode(<String, Object>{
    'v': 1,
    'sent': <String, String>{'gp:active': _now.toIso8601String()},
  });
  @override
  Future<String?> read() async => policy;
  @override
  Future<void> write(String value) async => policy = value;
  @override
  Future<OrbitHttpResponse> get(Uri uri,
      {required String userAgent,
      required Duration timeout,
      required int maxBytes}) async {
    requests++;
    return OrbitHttpResponse(200, body: _feed());
  }

  OrbitProviderClients clients() {
    final OrbitProviderAccess access = OrbitProviderAccess.from(
        sourceApproved: true,
        userAgent: OrbitProviderAccess.userAgentFor('1.0.0'));
    return OrbitProviderClients(
        sbdb: SbdbOrbitClient(transport: this, access: access),
        celestrak: CelestrakOrbitClient(
            transport: this, access: access, store: this, now: () => clock));
  }
}

class _Observer extends AstrContextNotifier {
  @override
  Future<AstrContext> build() async => AstrContext(
        selectedDate: _now,
        location:
            const GeoLocation(latitude: 20, longitude: 75, name: 'Deccan'),
      );

  void move() => state = AsyncData<AstrContext>(state.requireValue
      .copyWith(location: const GeoLocation(latitude: 19, longitude: 74)));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(data.initializeTimeZones);
  final JplAstroEngine engine = JplAstroEngine();

  test('only major satellite identities use the diagonal marker', () {
    expect(majorSatelliteIds, containsAll(<String>['25544', '48274', '20580']));
    expect(majorSatelliteIds, isNot(contains('90001')));
  });

  test('ISS and other marker paths are the same noon-to-noon trace, clipped to two days around epoch',
      () async {
    final List<CelestrakSolution> orbits =
        CelestrakParser.active(_feed(), fetchedAt: _now).toList();
    for (final CelestrakSolution o in orbits.take(2)) {
      final SkyPathTarget target = SkyPathTarget.satellite(o);
      expect(target.name, o == orbits.first ? 'ISS' : 'TEST 2');
      final SkyPath path = SkyPath.satellite(target, _site, _now)!;
      expect(path.samples, hasLength(289), reason: 'noon to noon in five-minute steps, as for every object');
      expect(path.interval, SkyPath.step);
      expect(path.samples.first.utc.isAfter(_now), isFalse);
      expect(path.samples.last.utc.isBefore(_now), isFalse);
      for (final SkyPathSample p in path.samples) {
        expect(p.utc.difference(o.epochUtc).abs() <= const Duration(days: 2), isTrue);
      }
      // A night whose positions are all beyond the supported two days is not drawn.
      expect(SkyPath.satellite(target, _site, o.epochUtc.add(const Duration(days: 4))), isNull);
      // A night half inside the limit is clipped to what is supported.
      final SkyPath? edge = SkyPath.satellite(target, _site, o.epochUtc.add(const Duration(days: 2)).subtract(const Duration(hours: 1)));
      expect(edge, isNotNull);
      expect(edge!.samples.length, lessThan(289));
    }
    final Completer<SatellitePositions> result =
        Completer<SatellitePositions>();
    final SkySatellites layer = SkySatellites(result.complete,
        () => result.completeError(StateError('no positions')));
    addTearDown(layer.dispose);
    layer.update((site: _site, utc: _now));
    await layer.start(_feed());
    final SatellitePositions positions =
        await result.future.timeout(const Duration(seconds: 10));
    expect(positions.markers.length, greaterThan(1));
    expect(positions.markers.any((SatelliteMarker m) => m.look.altitude < 0), isTrue);
  });

  test('the local night spans midnight and both clock changes', () {
    final tz.Location zone = tz.getLocation('America/New_York');
    for (final (int month, int day, int length) in <(int, int, int)>[
      (3, 8, 23),
      (11, 1, 25)
    ]) {
      final (DateTime start, DateTime end) =
          SkyPath.window(zone, DateTime.utc(2026, month, day, 9));
      expect(end.difference(start).inHours, length);
      expect(tz.TZDateTime.from(start, zone).hour, 12);
      expect(tz.TZDateTime.from(end, zone).hour, 12);
      expect(tz.TZDateTime.from(end, zone).day, day);
    }
  });

  test(
      'fixed sky directions round trip at every time, including below the horizon',
      () async {
    final SkyVector star = SkyVector.radec(100 * degrees, -15 * degrees);
    final SkyPath path = (await SkyPath.calculate(
        target: SkyPathTarget.fixed('Star', star),
        site: _site,
        anchor: _now,
        engine: engine,
        cancelled: () => false))!;
    expect(path.samples, hasLength(289));
    expect(path.current(_now), 120);
    expect(path.current(path.samples.last.utc), isNull);
    expect(path.altitudes.any((double a) => a < 0), isTrue);
    expect(path.altitudes.any((double a) => a > 0), isTrue);
    for (final SkyPathSample p in path.samples) {
      final SkyFrame frame = SkyFrame.at(p.utc, 20, 75)!;
      expect(frame.toSky(p.horizontal).dot(star), closeTo(1, 1e-10));
    }
  });

  test('every solar-system path agrees with a fresh qualified calculation',
      () async {
    for (final CelestialBody body in CelestialBody.values) {
      final SkyPathTarget target = SkyPathTarget.moving(body.displayName, body);
      final SkyPath? path = await SkyPath.calculate(
          target: target,
          site: _site,
          anchor: _now,
          engine: engine,
          cancelled: () => false);
      expect(path, isNotNull, reason: body.name);
      expect(target.canAim, body != CelestialBody.sun);
      final SkyPathSample p = path!.samples[path.nearest(_now)];
      final CelestialPosition position =
          (await engine.getPositionForSite(body: body, site: _site, time: _now))
              .getOrElse((_) => throw StateError(body.name));
      expect(p.altitude, closeTo(position.altitude, 1e-8));
      expect(p.azimuth, closeTo(position.azimuth, 1e-8));
    }
  });

  test('cancelled work and unsupported dates never supply partial paths',
      () async {
    for (final DateTime date in <DateTime>[_now, DateTime.utc(2030)]) {
      expect(
          await SkyPath.calculate(
              target: const SkyPathTarget.moving('Moon', CelestialBody.moon),
              site: _site,
              anchor: date,
              engine: engine,
              cancelled: () => date == _now),
          isNull);
    }
  });

  testWidgets(
      'search, preview, move through midnight, aim, restore live time and change site',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const MethodChannel channel = MethodChannel('astr/sky_orientation');
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall _) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    // The Map's own history is kept in the prefs box; the hand-over to Objects must leave it as it is.
    final Directory folder = Directory.systemTemp.createTempSync('sky-hand-');
    await tester.runAsync(() async {
      Hive.init(folder.path);
      await Hive.openBox<String>('prefs');
    });
    final _Feed feed = _Feed();
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      orbitClockProvider.overrideWithValue(() => feed.clock),
      astrContextProvider.overrideWith(_Observer.new),
      observerClockProvider.overrideWithValue(() => _now),
      orbitProviderClientsProvider
          .overrideWith((Ref ref) async => feed.clients()),
      issObserverSiteProvider.overrideWithValue(
          const CurrentInput<IssObserverSite>.ready(
              null, IssSiteUnavailable(IssSiteRefusal.elevationUnavailable))),
    ]);
    addTearDown(container.dispose);
    await tester.runAsync(() => container.read(astrContextProvider.future));
    final GoRouter router = GoRouter(routes: <RouteBase>[
      GoRoute(
          path: '/',
          builder: (BuildContext context, GoRouterState state) =>
              const SkyMapScreen()),
      GoRoute(
          path: '/catalog',
          builder: (BuildContext context, GoRouterState state) => Text(
              'Objects ${state.uri.queryParameters['q']} ${state.uri.queryParameters['h']}')),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router)));
    Future<void> waitFor(Finder finder) async {
      for (int i = 0; i < 120 && finder.evaluate().isEmpty; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 8)));
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(finder, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
    }

    final Finder sky = find.byWidgetPredicate(
        (Widget w) => w is CustomPaint && w.painter is SkyMapPainter);
    await waitFor(sky);
    final SkyMapPainter painter =
        tester.widget<CustomPaint>(sky).painter! as SkyMapPainter;
    await tester.pump(const Duration(seconds: 3));
    Future<void> button(String label) async {
      await tester.tap(find.bySemanticsLabel(label).first);
      await tester.pump();
    }

    expect(find.bySemanticsLabel('Show ISS'), findsNothing);
    await button('Show constellations');
    expect(find.text('Turning off Constellation art'), findsOneWidget);
    await button('Show constellations');
    expect(find.text('Turning on constellation art'), findsOneWidget);
    await button('Show satellites');
    expect(find.text('Showing Satellites'), findsOneWidget);
    expect(find.textContaining('Satellite update due'), findsOneWidget);
    feed.clock = _now.add(const Duration(minutes: 119));
    await tester.pump(const Duration(seconds: 2));
    expect(feed.requests, 0);
    feed.clock = _now.add(const Duration(hours: 2));
    await tester.pump(const Duration(seconds: 2));
    expect(feed.requests, 1);
    for (int i = 0; i < 100 && painter.satellites.isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(painter.satellites, isNotEmpty);
    final SatelliteMarker marker = painter.satellites.first;
    final SkyFrame frame = painter.map.frame!;
    final SkyVector target =
        frame.horizontalDirection(marker.look.altitude, marker.look.azimuth);
    painter.map.camera = SkyCamera.level(SkyVector(frame.east.dot(target),
        frame.north.dot(target), frame.zenith.dot(target)));
    painter.map.invalidate();
    await tester.pump();
    final Offset center = tester.getCenter(sky);
    expect(painter.satelliteAt(center), marker);
    final double originalFov = painter.map.fov;
    painter.map.startGesture(center);
    painter.map.moveGesture(center, 2, 2);
    await tester.pump();
    expect(painter.map.fov, originalFov / 2);
    expect(painter.satelliteAt(center), marker);
    expect(feed.requests, 1);
    painter.map.moveGesture(center, 1, 2);
    await tester.pump();
    await tester.tapAt(center);
    await tester.pump();
    expect(find.byType(AstrPassGraph), findsOneWidget);
    expect(find.text('Center and track'), findsNothing);
    expect(painter.map.preview!.path.target.orbit!.identity.providerId,
        marker.orbit.identity.providerId);
    await button('Hide satellites');
    expect(find.text('Hiding Satellites'), findsOneWidget);
    expect(painter.satellites, isEmpty);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Hiding Satellites'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Close preview').first);
    await tester.pump();
    for (final int day in <int>[9, 7]) {
      await button('Choose a night');
      await waitFor(find.byType(AstrCalendar));
      await tester.tap(find.text(day.toString()));
      await tester.pump();
      final Finder status =
          find.text(day == 9 ? 'Showing Future' : 'Showing Past');
      await waitFor(status);
      await tester.pump(const Duration(seconds: 3));
      expect(status, findsOneWidget);
      expect(
          container.read(astrContextProvider).requireValue.selectedDate, _now);
      await tester.tap(status);
      await tester.pump();
      expect(status, findsNothing);
    }
    Future<void> open(String query, String result) async {
      await tester.tap(find.bySemanticsLabel('Search sky map').first);
      await waitFor(find.byType(SkySearchSheet));
      await tester.enterText(find.byType(EditableText), query);
      await tester.pump();
      await tester.tap(find.text(result).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Show path'));
      await tester.pump();
      await waitFor(find.byType(AstrPassGraph));
      await tester.pump();
    }

    await open('Sirius', 'Sirius');
    expect(painter.map.preview!.selected.utc, _now);
    expect(painter.map.preview!.nowIndex, 120);
    expect(painter.map.centered, isTrue);
    final SkyPathPreview view = painter.map.preview!;
    final SkyProjection projection = painter.map.projection!;
    final int tick = view.labels.keys.firstWhere((int i) {
      final Offset? p = projection
          .project(painter.map.frame!.toSky(view.path.samples[i].horizontal));
      return p != null &&
          (p.dy - projection.center.dy).abs() < 100 &&
          (p - projection.center).distance > 45 &&
          (Offset.zero & projection.size).deflate(40).contains(p);
    });
    await tester.tapAt(projection.project(
        painter.map.frame!.toSky(view.path.samples[tick].horizontal))!);
    await tester.pump();
    expect(view.index, tick);
    await tester.tapAt(tester.getRect(find.byType(AstrPassGraph)).center);
    await tester.pump();
    expect(view.selected.utc, DateTime.utc(2026, 12, 8, 18, 30));
    await tester.tap(find.bySemanticsLabel('Next night').first);
    await tester.pump();
    await waitFor(find.byType(AstrPassGraph));
    expect(
        painter.map.preview!.selected.utc, DateTime.utc(2026, 12, 9, 18, 30));
    expect(painter.map.preview!.nowIndex, isNull);
    final SkyCamera phone = SkyCamera.level(SkyVector.north);
    painter.map.updatePose(phone, accurate: true);
    await tester.pump();
    final Rect plot = tester.getRect(find.byType(AstrPassGraph));
    await tester.tapAt(Offset(plot.left + 2, plot.center.dy));
    await tester.pump();
    expect(painter.map.preview!.selected.utc, DateTime.utc(2026, 12, 9, 6, 30));
    expect(container.read(astrContextProvider).requireValue.selectedDate, _now);
    // The reload tile returns to the live moment and keeps the preview open and following the clock.
    await tester.tap(find.bySemanticsLabel('Back to live').first);
    await tester.pump();
    await waitFor(find.byType(AstrPassGraph));
    expect(painter.map.preview!.following, isTrue);
    expect(painter.map.preview!.nowIndex, isNotNull);
    await tester.tap(find.bySemanticsLabel('Close preview').first);
    await tester.pump();
    expect(painter.map.preview, isNull);
    expect(find.byType(AstrPassGraph), findsNothing);
    await open('Saturn', 'Saturn');
    expect(painter.map.preview!.path.target.body, CelestialBody.saturn);
    await tester.tap(find.bySemanticsLabel('Close preview').first);
    await tester.pump();
    await open('Ursa Major', 'Ursa Major');
    expect(painter.map.preview!.path.target.name, 'Ursa Major centre');
    await tester.tap(find.bySemanticsLabel('Close preview').first);
    await tester.pump();
    await open('Sun', 'Sun');
    expect(find.text('Aim phone'), findsNothing);
    expect(painter.map.following, isFalse);
    await tester.tap(find.bySemanticsLabel('Close preview').first);
    await tester.pump();
    await open('M31', 'Andromeda Galaxy (M31)');
    expect(painter.map.preview!.path.target.fixed, isNotNull);
    (container.read(astrContextProvider.notifier) as _Observer).move();
    await tester.pump();
    expect(painter.map.preview, isNull);

    // The search footer carries the raw text to Objects and changes nothing on the map (D-01): the sheet
    // closes, the URI holds the encoded text, and the history and the preview are as they were.
    final String? history =
        Hive.box<String>('prefs').get('sky_map_recent_targets');
    expect(history, isNotNull, reason: 'the picks above were remembered');
    await open('Sirius', 'Sirius');
    final String? afterPick =
        Hive.box<String>('prefs').get('sky_map_recent_targets');
    expect(afterPick, isNot(history), reason: 'a pick on the map is remembered');
    await tester.tap(find.bySemanticsLabel('Close preview').first);
    await tester.pump();
    final Object? preview = painter.map.preview;
    await tester.tap(find.bySemanticsLabel('Search sky map').first);
    await waitFor(find.byType(SkySearchSheet));
    const String typed = 'C/2025 R3 & more';
    await tester.enterText(find.byType(EditableText), typed);
    await tester.pump();
    expect(find.text('No matching objects'), findsOneWidget);
    await tester.tap(find.text('Search the full catalogue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SkySearchSheet), findsNothing);
    final Uri location = router.routerDelegate.currentConfiguration.uri;
    expect(location.path, '/catalog');
    expect(location.queryParameters['q'], typed);
    expect(location.query, contains('%26'), reason: 'the ampersand travels encoded');
    expect(location.queryParameters['h'], isNotEmpty);
    expect(find.text('Objects $typed ${location.queryParameters['h']}'),
        findsOneWidget);
    expect(Hive.box<String>('prefs').get('sky_map_recent_targets'), afterPick,
        reason: 'the ten-entry history is untouched');
    expect(painter.map.preview, preview, reason: 'the preview is untouched');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await _handedOverSatellite(tester);
    await tester.runAsync(() async {
      // A guard: the close has been seen to wait on a stream nobody cancels.
      await Hive.close().timeout(const Duration(seconds: 3), onTimeout: () => <void>[]);
      folder.deleteSync(recursive: true);
    });
  });

}

/// 18-10, D-09: Objects hands one satellite to the Map by its exact NORAD number. The Map shows its own
/// satellite layer and selects the satellite where its provisional position is usable on either side of the horizon. It runs at the end of
/// the Map test above because a second Map cannot be built in one test run: its sky assets do not load again.
Future<void> _handedOverSatellite(WidgetTester tester) async {
  // Which feed satellites the Map can place above the horizon at the test place and time.
  final SatellitePositions positions = (await tester.runAsync(() async {
    final Completer<SatellitePositions> result = Completer<SatellitePositions>();
    final SkySatellites layer =
        SkySatellites(result.complete, () => result.completeError(StateError('no positions')));
    layer.update((site: _site, utc: _now));
    await layer.start(_feed());
    final SatellitePositions got = await result.future.timeout(const Duration(seconds: 10));
    layer.dispose();
    return got;
  }))!;
  final Set<String> up = <String>{for (final SatelliteMarker m in positions.markers) if (m.look.altitude >= 0) m.orbit.identity.providerId};
  final String aboveId = up.firstWhere((String id) => id != '25544');
  final String belowId = List<String>.generate(23, (int i) => '${90001 + i}').firstWhere((String id) => !up.contains(id));

  Future<SkyMapPainter> openMap(String satellite, _Feed feed) async {
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      orbitClockProvider.overrideWithValue(() => feed.clock),
      astrContextProvider.overrideWith(_Observer.new),
      observerClockProvider.overrideWithValue(() => _now),
      orbitProviderClientsProvider.overrideWith((Ref ref) async => feed.clients()),
      issObserverSiteProvider.overrideWithValue(const CurrentInput<IssObserverSite>.ready(
          null, IssSiteUnavailable(IssSiteRefusal.elevationUnavailable))),
    ]);
    addTearDown(container.dispose);
    await tester.runAsync(() => container.read(astrContextProvider.future));
    final GoRouter router = GoRouter(
        initialLocation: Uri(path: '/', queryParameters: <String, String>{'satellite': satellite}).toString(),
        routes: <RouteBase>[
          GoRoute(
              path: '/',
              builder: (BuildContext context, GoRouterState state) => SkyMapScreen(
                  satellite: NoradCatalogNumber.tryParse(state.uri.queryParameters['satellite'] ?? '')?.value)),
        ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container, child: MaterialApp.router(routerConfig: router)));
    final Finder sky = find.byWidgetPredicate((Widget w) => w is CustomPaint && w.painter is SkyMapPainter);
    for (int i = 0; i < 200 && sky.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 8)));
      await tester.pump(const Duration(milliseconds: 30));
    }
    expect(sky, findsOneWidget);
    return tester.widget<CustomPaint>(sky).painter! as SkyMapPainter;
  }

  Future<void> until(bool Function() done) async {
    for (int i = 0; i < 200 && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  final Finder unavailable = find.text('Satellite position unavailable right now');

  // 1. A satellite the Map can place: selected, with its own path, and nothing else is.
  _Feed feed = _Feed()..policy = null;
  SkyMapPainter painter = await openMap(aboveId, feed);
  await until(() => painter.map.preview != null);
  // The Map moves to the preview's five-minute sample, so the layer places its markers again for that time.
  await until(() => painter.satellites.isNotEmpty);
  expect(feed.requests, 1, reason: 'the Map\'s own layer asked once, as for a person who turned it on');
  expect(painter.satellites, isNotEmpty);
  expect(painter.map.preview!.path.target.orbit!.identity.providerId, aboveId,
      reason: 'the exact NORAD number, no other satellite');
  expect(find.text('Showing Satellites'), findsOneWidget);
  expect(unavailable, findsNothing);

  // 2. A satellite below the horizon can still be selected from Objects.
  await tester.pumpWidget(const SizedBox());
  feed = _Feed()..policy = null;
  painter = await openMap(belowId, feed);
  await until(() => painter.map.preview != null);
  await until(() => painter.satellites.isNotEmpty);
  expect(unavailable, findsNothing);
  expect(painter.map.preview!.path.target.orbit!.identity.providerId, belowId);
  expect(painter.satellites.any((SatelliteMarker marker) => marker.look.altitude < 0), isTrue);
  expect(painter.satellites, isNotEmpty, reason: 'the other satellites are still on the Map');

  // 3. A satellite the feed does not hold at all.
  await tester.pumpWidget(const SizedBox());
  feed = _Feed()..policy = null;
  painter = await openMap('99999', feed);
  await until(() => unavailable.evaluate().isNotEmpty);
  expect(unavailable, findsOneWidget);
  expect(painter.map.preview, isNull);

  // 4. The layer cannot give positions (the request cadence has not passed): said so, and nothing is fetched.
  await tester.pumpWidget(const SizedBox());
  feed = _Feed();
  painter = await openMap('90001', feed);
  await until(() => unavailable.evaluate().isNotEmpty);
  expect(unavailable, findsOneWidget);
  expect(find.textContaining('Satellite update due'), findsOneWidget, reason: 'the layer\'s own status says why');
  expect(painter.map.preview, isNull);
  expect(feed.requests, 0);

  // 5. Anything but an exact NORAD number is no hand-over.
  for (final String text in <String>['', '0', 'abc', '25544&iss=1', '1234567890', '12 34']) {
    expect(NoradCatalogNumber.tryParse(text), isNull, reason: text);
  }
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox());
}
