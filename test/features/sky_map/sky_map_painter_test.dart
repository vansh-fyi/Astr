import 'dart:ui' as ui;

import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/sky_map/sky_catalogue.dart';
import 'package:astr/features/sky_map/sky_geometry.dart';
import 'package:astr/features/sky_map/sky_map_controller.dart';
import 'package:astr/features/sky_map/sky_map_painter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const ui.Size _size = ui.Size(360, 640);
const SkyFrame _frame =
    SkyFrame(SkyVector(1, 0, 0), SkyVector.north, SkyVector.up);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the bundled Milky Way core projects to Sagittarius', () async {
    final SkyMapController map =
        _map(SkyVector.radec(266.405 * degrees, -28.936 * degrees));
    addTearDown(map.dispose);
    final SkyMapPainter painter = SkyMapPainter(map);
    final ByteData baseline = await _render(painter);
    map.milkyWayTexture = await _texture('milky_way.jpg');
    final ByteData composite = await _render(painter);

    expect(_lightAt(composite, 180, 320),
        greaterThan(_lightAt(baseline, 180, 320) + 12));
  });

  test('constellation artwork adds light gradually as opacity rises', () async {
    final SkyCatalogue catalogue =
        await SkyCatalogue.open(rootBundle, DateTime.utc(2026, 12, 8));
    final SkyMapController map = SkyMapController(catalogue, rootBundle, () {});
    addTearDown(map.dispose);
    final SkyArtwork art = map.artwork['UMa']!;
    map
      ..size = _size
      ..frame = _frame
      ..camera = SkyCamera.level(art.direction(0.5, 0.5));
    map.images['UMa'] = await catalogue.loadImage(rootBundle, art.file);
    map.reveal['UMa'] = 1;
    final SkyMapPainter painter = SkyMapPainter(map);
    Future<int> lightAtReveal(double alpha) async {
      map.artReveal['UMa'] = alpha;
      final ByteData frame = await _render(painter);
      int total = 0;
      for (int y = 0; y < _size.height; y += 5) {
        for (int x = 0; x < _size.width; x += 5) {
          total += _lightAt(frame, x, y);
        }
      }
      return total;
    }

    final List<int> light = <int>[
      for (final double alpha in <double>[0, 0.2, 0.5, 1])
        await lightAtReveal(alpha),
    ];
    expect(light[1], greaterThan(light[0]));
    expect(light[2], greaterThan(light[1]));
    expect(light[3], greaterThan(light[2]));
    expect(light[1] - light[0], lessThan((light[3] - light[0]) / 3));

    // Flip the horizon while keeping the artwork in the same screen position.
    final SkyFrame inverted =
        SkyFrame(_frame.east, _frame.north * -1, _frame.zenith * -1);
    map
      ..frame = inverted
      ..camera = map.camera.inFrame(inverted);
    final int belowBaseline = await lightAtReveal(0);
    final int belowArtwork = await lightAtReveal(1);
    expect(belowArtwork - belowBaseline, greaterThan(light[3] - light[0]));
  });

  test('an unnamed HIP star is pickable only when its zoom label is drawn',
      () async {
    final SkyVector direction = const SkyVector(0, 1, 0.4).normalized;
    final SkyMapController map = _map(direction);
    addTearDown(map.dispose);
    final SkyStar faint = SkyStar(1234, 6, direction, 0.5);
    map.catalogue.bright[faint.hip] = faint;
    final SkyMapPainter painter = SkyMapPainter(map);
    const ui.Offset center = ui.Offset(180, 320);
    final ByteData wide = await _render(painter);
    expect(painter.objectAt(center), isNull);

    map.fov = 8 * degrees;
    final ByteData zoomed = await _render(painter);
    expect(_lightAt(zoomed, 180, 320), greaterThan(_lightAt(wide, 180, 320)));
    expect(painter.objectAt(center), same(faint));
    expect(painter.objectAt(const ui.Offset(165, 320)), isNull);

    expect(map.select(faint), isTrue);
    map.centerSelection();
    expect(map.tracking, isTrue);
    expect(map.select(faint), isFalse);
    expect(map.tracking, isFalse);
    expect(map.targetDirection, isNull);
  });

  test('guidance arrow moves with the camera and marks an acquired target',
      () async {
    final SkyMapController map = _map(SkyVector.north);
    addTearDown(map.dispose);
    final SkyMapPainter painter = SkyMapPainter(map);
    const SkyVector east = SkyVector(1, 0, 0);
    map.guideTo(name: 'Target', direction: east);
    final ByteData arrow = await _render(painter);
    expect(painter.hitsGuidance(const ui.Offset(326, 320)), isTrue);
    painter.showGuidance = false;
    await _render(painter);
    expect(painter.hitsGuidance(const ui.Offset(326, 320)), isFalse);
    painter.showGuidance = true;
    expect(
        _lightAt(arrow, 321, 321), greaterThan(_lightAt(arrow, 38, 321) + 30));

    map.camera = SkyCamera.level(east);
    final ByteData marker = await _render(painter);
    expect(_lightAt(marker, 180, 312),
        greaterThan(_lightAt(marker, 321, 321) + 30));
  });

  test('a Moon below the horizon has its illuminated limb toward the Sun',
      () async {
    final SkyVector moon = const SkyVector(0, 1, -0.55).normalized;
    final SkyMapController map = _map(moon);
    addTearDown(map.dispose);
    map
      ..bodies = <CelestialBody, SkyVector>{
        CelestialBody.moon: moon,
        CelestialBody.sun: const SkyVector(0.7, 1, -0.55).normalized,
      }
      ..moonIllumination = 0.5
      ..moonTexture = await _texture('moon_disc.webp');
    final ByteData composite = await _render(SkyMapPainter(map));
    final int litSide = _lightAt(composite, 184, 320);
    final int darkSide = _lightAt(composite, 176, 320);
    expect(litSide, greaterThan(darkSide + 20));
  });
}

SkyMapController _map(SkyVector direction) => SkyMapController(
    SkyCatalogue(
        <int, SkyStar>{},
        <SkyTile>[],
        <String, SkyPattern>{},
        <String, List<dynamic>>{},
        <({double from, double to, double dec, String code})>[],
        <String, dynamic>{},
        0),
    rootBundle,
    () {})
  ..size = _size
  ..frame = _frame
  ..camera = SkyCamera.level(direction);

Future<ui.Image> _texture(String path) async {
  final ByteData asset = await rootBundle.load('assets/sky_map/$path');
  final ui.Codec codec = await ui.instantiateImageCodec(
      asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes));
  final ui.FrameInfo frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

Future<ByteData> _render(SkyMapPainter painter) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  painter.paint(ui.Canvas(recorder), _size);
  final ui.Picture drawing = recorder.endRecording();
  final ui.Image image =
      await drawing.toImage(_size.width.toInt(), _size.height.toInt());
  final ByteData data = (await image.toByteData())!;
  image.dispose();
  drawing.dispose();
  return data;
}

int _lightAt(ByteData data, int x, int y) {
  final int pixel = (y * _size.width.toInt() + x) * 4;
  return data.getUint8(pixel) +
      data.getUint8(pixel + 1) +
      data.getUint8(pixel + 2);
}
