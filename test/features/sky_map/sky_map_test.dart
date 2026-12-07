import 'dart:io';
import 'dart:ui' as ui;

import 'package:astr/features/sky_map/sky_catalogue.dart';
import 'package:astr/features/sky_map/sky_geometry.dart';
import 'package:astr/features/sky_map/sky_map_controller.dart';
import 'package:astr/features/sky_map/sky_map_painter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
    expect(SkyFrame.at(DateTime.utc(2027, 2, 27), 20, 75), isNull);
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
      ..camera = SkyCamera.level(art.direction(0.50, 0.50))
      ..resize(size)
      ..updateFrame(
          const SkyFrame(SkyVector(1, 0, 0), SkyVector.north, SkyVector.up));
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
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
