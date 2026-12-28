import 'dart:io';
import 'dart:ui' as ui;

import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/features/astronomy/data/jpl_astro_engine.dart';
import 'package:astr/features/astronomy/data/jpl_operation_coverage.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/sky_map/gaia_sky_tiles.dart';
import 'package:astr/features/sky_map/sky_catalogue.dart';
import 'package:astr/features/sky_map/sky_geometry.dart';
import 'package:astr/features/sky_map/sky_map_controller.dart';
import 'package:astr/features/sky_map/sky_map_painter.dart';
import 'package:astr/features/sky_map/sky_object_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Gaia nested IDs survive disk cache and an offline reload', () async {
    const String sourceId = '200055870094875008';
    const String tileData = 'source_id,ra,dec,phot_g_mean_mag,pmra,pmdec\n'
        '$sourceId,74.0655145772569,40.46140540183267,11.563743,-0.831989,-4.595509';
    final Directory folder =
        await Directory.systemTemp.createTemp('astr-gaia-test');
    Hive.init(folder.path);
    addTearDown(() async {
      await Hive.close();
      await folder.delete(recursive: true);
    });
    await Hive.openBox<String>('prefs');
    final int tile = GaiaSkyTiles.tileFor(SkyVector.radec(
        74.0655145772569 * degrees, 40.46140540183267 * degrees));
    final BigInt span = BigInt.one << (59 - 2 * GaiaSkyTiles.order);
    expect(BigInt.from(tile), BigInt.parse(sourceId) ~/ span);
    final GaiaSkyTiles online =
        GaiaSkyTiles(client: MockClient((http.Request request) async {
      expect(request.url.queryParameters['QUERY'],
          contains('source_id >= ${BigInt.from(tile) * span}'));
      return http.Response(tileData, 200);
    }));
    expect(
        (await online.load(tile, DateTime.utc(2026))).single.gaiaId, sourceId);
    online.dispose();
    await Hive.close();
    await Hive.openBox<String>('prefs');
    final GaiaSkyTiles offline =
        GaiaSkyTiles(client: MockClient((http.Request request) async {
      fail('Cached Gaia tiles remain usable without a network request');
    }));
    addTearDown(offline.dispose);
    expect((await offline.load(tile, DateTime.utc(2026))).single.designation,
        'Gaia DR3 $sourceId');
  });

  testWidgets('a sky object sheet preserves local details when Wikipedia fails',
      (WidgetTester tester) async {
    final MockClient client =
        MockClient((http.Request request) async => http.Response('', 503));
    addTearDown(client.close);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SkyObjectSheet(
                title: 'Sirius',
                subtitle: 'HIP 32349',
                facts: 'Altitude 40°',
                articleTitles: const <String>['Sirius (star)'],
                client: client))));
    await tester.pumpAndSettle();
    expect(find.text('Altitude 40°'), findsOneWidget);
    expect(find.text('Wikipedia unavailable'), findsOneWidget);
  });

  test(
      'Ursa Major anchors and line stars resolve offline with exact texture placement',
      () async {
    final SkyCatalogue catalogue =
        await SkyCatalogue.open(rootBundle, DateTime.utc(2026, 12, 8));
    final SkyPattern bear = catalogue.patterns['UMa']!;
    final SkyArtwork art = bear.artwork(catalogue.bright)!;
    final Set<int> ids = bear.lines
        .expand((List<dynamic> line) => line.whereType<int>())
        .toSet();
    expect(ids.length, 18);
    expect(ids.every(catalogue.bright.containsKey), isTrue);
    expect(catalogue.constellation(catalogue.bright[54061]!.direction), 'UMa');
    for (final (int id, int x, int y) in <(int, int, int)>[
      (67301, 26, 75),
      (41704, 452, 272),
      (50372, 258, 394),
    ]) {
      final SkyVector difference =
          art.direction(x / 512, y / 512) - catalogue.bright[id]!.direction;
      expect(difference.dot(difference), lessThan(1e-20));
    }
    expect(catalogue.edges('UMa'), isNotEmpty);
    final List<List<SkyStar>> deep = await Future.wait(catalogue.tiles
        .map((SkyTile tile) => catalogue.loadTile(rootBundle, tile)));
    expect(catalogue.tiles, hasLength(192));
    expect(deep.expand((List<SkyStar> rows) => rows).length, 106368);
    expect(
        deep
            .expand((List<SkyStar> rows) => rows)
            .any((SkyStar star) => catalogue.bright.containsKey(star.hip)),
        isFalse);
  });

  test('stereographic projection round trips across a portrait viewport', () {
    final SkyCamera camera = SkyCamera.level(const SkyVector(0.2, -0.7, 0.5));
    final SkyProjection projection =
        SkyProjection(camera, const Size(390, 844), 62 * degrees);
    for (final Offset pixel in <Offset>[
      Offset.zero,
      const Offset(180, 422),
      const Offset(390, 844)
    ]) {
      expect((projection.project(projection.ray(pixel))! - pixel).distance,
          lessThan(1e-8));
    }
    expect(SkyFrame.at(DateTime.utc(2026, 12, 8), 20, 75), isNotNull);
    // At the end of the Earth-rotation data, or of the verified UTC-TAI table
    // when that comes first, there is no frame; an instant before it still has one.
    final DateTime end = JplOperationCoverage.rotationEndUtc.isBefore(LeapSeconds.verifiedUntil)
        ? JplOperationCoverage.rotationEndUtc
        : LeapSeconds.verifiedUntil;
    expect(SkyFrame.at(end.subtract(const Duration(microseconds: 1)), 20, 75), isNotNull);
    expect(SkyFrame.at(end, 20, 75), isNull);
    const SkyFrame frame =
        SkyFrame(SkyVector(1, 0, 0), SkyVector.north, SkyVector.up);
    expect(frame.horizontalDirection(0, 90).dot(frame.east), closeTo(1, 1e-12));
    expect(
        frame.horizontalDirection(90, 0).dot(frame.zenith), closeTo(1, 1e-12));
    expect(frame.horizontalDirection(-20, 270).dot(frame.zenith), lessThan(0));
  });

  test('the bundled ephemeris supplies positions for every map body', () async {
    final JplAstroEngine engine = JplAstroEngine();
    const AstronomyObserverSite site = AstronomyObserverSite(
        latitudeDegrees: 20, longitudeDegrees: 75, timeZoneId: 'Asia/Kolkata');
    final DateTime instant = DateTime.utc(2026, 12, 8, 18);
    final SkyFrame frame =
        SkyFrame.at(instant, site.latitudeDegrees, site.longitudeDegrees)!;
    for (final CelestialBody body in CelestialBody.values
        .where((CelestialBody body) => body != CelestialBody.pluto)) {
      final CelestialPosition position = (await engine.getPositionForSite(
              body: body, time: instant, site: site))
          .getOrElse((_) => throw StateError('Missing ${body.name}'));
      expect(position.body, body);
      expect(
          frame
              .horizontalDirection(position.altitude, position.azimuth)
              .dot(frame.zenith),
          closeTo(
              frame.horizontalDirection(position.altitude, 0).dot(frame.zenith),
              1e-12));
    }
  });

  testWidgets('lifting a pinch finger keeps follow and the current zoom',
      (WidgetTester tester) async {
    final SkyCatalogue catalogue = (await tester.runAsync(
        () => SkyCatalogue.open(rootBundle, DateTime.utc(2026, 12, 8))))!;
    final SkyMapController map = SkyMapController(catalogue, rootBundle, () {});
    const Offset center = Offset(195, 350);
    const SkyFrame frame =
        SkyFrame(SkyVector(1, 0, 0), SkyVector.north, SkyVector.up);
    final SkyCamera north = SkyCamera.level(const SkyVector(0, 1, 0.5));
    final SkyCamera east = SkyCamera.level(const SkyVector(1, 0, -0.4));
    map
      ..resize(const Size(390, 700))
      ..updateFrame(frame)
      ..updatePose(north, accurate: false)
      ..follow();
    expect(map.following, isFalse);
    map.updatePose(north, accurate: true);
    expect(map.following, isTrue);

    map
      ..pointerDown(1)
      ..pointerDown(2)
      ..startGesture(center)
      ..moveGesture(center, 2, 2)
      ..pointerUp(2)
      ..startGesture(center)
      ..moveGesture(center + const Offset(20, 0), 1, 1)
      ..pointerUp(1);
    expect(map.following, isTrue);
    expect(map.fov, closeTo(31 * degrees, 1e-12));
    map.updatePose(east, accurate: true);
    await tester.pump();
    expect(map.heading, closeTo(90 * degrees, 1e-12));

    map
      ..updateBodies(<CelestialBody, SkyVector>{
        CelestialBody.moon: map.projection!.camera.forward,
      })
      ..select(CelestialBody.moon);
    expect(map.selectedBody, CelestialBody.moon);

    map
      ..pointerDown(3)
      ..startGesture(center)
      ..moveGesture(center + const Offset(20, 0), 1, 1)
      ..pointerUp(3);
    expect(map.following, isFalse);
    map.follow();
    expect(map.following, isTrue);
    expect(map.camera.forward.dot(east.forward), closeTo(1, 1e-12));
    map.dispose();
  });

  testWidgets('search guidance preserves the calibrated live camera',
      (WidgetTester tester) async {
    final SkyCatalogue catalogue = (await tester.runAsync(
        () => SkyCatalogue.open(rootBundle, DateTime.utc(2026, 12, 8))))!;
    final SkyMapController map = SkyMapController(catalogue, rootBundle, () {});
    const SkyVector mars = SkyVector(-1, 0, 0);
    final SkyCamera initial = SkyCamera.level(SkyVector.north);
    final SkyCamera changed = SkyCamera.level(const SkyVector(1, 0, 0));
    map
      ..updatePose(initial, accurate: true)
      ..follow()
      ..updateBodies(<CelestialBody, SkyVector>{CelestialBody.mars: mars})
      ..guideTo(name: 'Mars', body: CelestialBody.mars);
    expect(map.following, isTrue);
    expect(map.camera, same(initial));
    expect(map.targetDirection, same(mars));
    map.updatePose(changed, accurate: true);
    expect(map.camera, same(changed));
    expect(map.targetDirection, same(mars));
    map.dispose();
  });

  testWidgets('the opening sky centers Ursa Major at different observer sites',
      (WidgetTester tester) async {
    final DateTime now = DateTime.utc(2026, 12, 8);
    final SkyCatalogue catalogue =
        (await tester.runAsync(() => SkyCatalogue.open(rootBundle, now)))!;
    for (final (double latitude, double longitude) site in <(double, double)>[
      (30.3, 78.0),
      (-34, 151)
    ]) {
      final SkyFrame frame = SkyFrame.at(now, site.$1, site.$2)!;
      final SkyMapController map =
          SkyMapController(catalogue, rootBundle, () {})
            ..resize(const Size(390, 700))
            ..updateFrame(null)
            ..updateFrame(frame);
      expect(catalogue.constellation(map.projection!.camera.forward), 'UMa');
      if (site.$1 < 0) expect(map.camera.forward.z, lessThan(0));
      const Offset center = Offset(195, 350);
      map
        ..startGesture(center)
        ..moveGesture(center + const Offset(100, 0), 1, 1);
      final SkyCamera panned = map.camera;
      map.updateFrame(
          SkyFrame.at(now.add(const Duration(seconds: 3)), site.$1, site.$2));
      expect(map.camera, same(panned));

      final SkyCamera phone = SkyCamera.level(SkyVector.north);
      map
        ..updatePose(phone, accurate: true)
        ..follow();
      expect(map.camera, same(phone));
      map.dispose();
    }
  });

  testWidgets('constellation lines lead the 840 ms artwork fade',
      (WidgetTester tester) async {
    final SkyCatalogue catalogue = (await tester.runAsync(
        () => SkyCatalogue.open(rootBundle, DateTime.utc(2026, 12, 8))))!;
    final SkyMapController map = SkyMapController(catalogue, rootBundle, () {});
    final SkyArtwork art = map.artwork['UMa']!;
    map.images['UMa'] = (await tester
        .runAsync(() => catalogue.loadImage(rootBundle, art.file)))!;
    map
      ..resize(const Size(390, 700))
      ..updateFrame(
          const SkyFrame(SkyVector(1, 0, 0), SkyVector.north, SkyVector.up))
      ..camera = SkyCamera.level(art.direction(0.50, 0.50))
      ..selectedPattern = 'UMa';

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(map.reveal['UMa'], greaterThan(0));
    expect(map.artReveal['UMa'] ?? 0, 0);
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(map.reveal['UMa'], 1);
    expect(map.artReveal['UMa'], inExclusiveRange(0, 0.75));
    for (int i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(map.artReveal['UMa'], 1);
    map.dispose();
  });

  testWidgets(
      'zoom preserves its anchor and the offline Ursa Major scene paints',
      (WidgetTester tester) async {
    final SkyCatalogue catalogue = (await tester.runAsync(
        () => SkyCatalogue.open(rootBundle, DateTime.utc(2026, 12, 8))))!;
    final SkyMapController controller =
        SkyMapController(catalogue, rootBundle, () {})..animate = false;
    await tester.binding.setSurfaceSize(const Size(390, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const Size size = Size(390, 700);
    const Offset finger = Offset(110, 570);
    final SkyArtwork art = controller.artwork['UMa']!;
    controller
      ..resize(size)
      ..updateFrame(
          const SkyFrame(SkyVector(1, 0, 0), SkyVector.north, SkyVector.up))
      ..camera = SkyCamera.level(art.direction(0.50, 0.50));
    final SkyVector before = controller.projection!.ray(finger);
    controller
      ..startGesture(finger)
      ..moveGesture(finger, 2, 2);
    expect((controller.projection!.project(before)! - finger).distance,
        lessThan(1e-7));

    controller
      ..fov = 53 * degrees
      ..camera = SkyCamera.level(art.direction(0.50, 0.50));
    final ui.Image image = (await tester
        .runAsync(() => catalogue.loadImage(rootBundle, art.file)))!;
    controller.images['UMa'] = image;
    await tester.runAsync(controller.loadSkyTextures);
    expect(controller.milkyWayTexture, isNotNull);
    expect(controller.moonTexture, isNotNull);
    controller.selectedPattern = 'UMa';
    final String screenshot =
        Platform.environment['ASTR_SKY_MAP_SCREENSHOT'] ?? '';
    if (screenshot.isNotEmpty) {
      await tester.runAsync(() async {
        await (FontLoader('Satoshi')
              ..addFont(rootBundle.load('assets/fonts/Satoshi-Medium.ttf')))
            .load();
      });
    }
    final GlobalKey scene = GlobalKey();
    await tester.pumpWidget(Center(
        child: RepaintBoundary(
            key: scene,
            child: SizedBox.fromSize(
                size: size,
                child: CustomPaint(painter: SkyMapPainter(controller))))));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(controller.reveal['UMa'], 1);
    if (screenshot.isNotEmpty) {
      Future<void> capture(String destination) async {
        await tester.runAsync(() async {
          final RenderRepaintBoundary boundary = scene.currentContext!
              .findRenderObject()! as RenderRepaintBoundary;
          final ui.Image preview = await boundary.toImage(pixelRatio: 2);
          final ByteData buffer =
              (await preview.toByteData(format: ui.ImageByteFormat.png))!;
          await File(destination).writeAsBytes(buffer.buffer.asUint8List());
          preview.dispose();
        });
      }

      await capture(screenshot);
      await tester.binding.setSurfaceSize(const Size(320, 680));
      controller.resize(const Size(320, 680));
      await tester.pump();
      await capture(screenshot.replaceFirst('.png', '-narrow.png'));
    }
    final SkyProjection view = controller.projection!;
    final SkyVector moon = view.ray(view.center);
    controller
      ..updateBodies(<CelestialBody, SkyVector>{CelestialBody.moon: moon})
      ..select(CelestialBody.moon);
    expect(controller.selectedBody, CelestialBody.moon);
    controller.centerSelection();
    final SkyVector moved = controller.frame!.horizontalDirection(50, 15);
    controller
        .updateBodies(<CelestialBody, SkyVector>{CelestialBody.moon: moved});
    expect(controller.projection!.camera.forward.dot(moved), closeTo(1, 1e-12));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
