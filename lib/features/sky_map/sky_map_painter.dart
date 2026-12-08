import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/design/astr_colors.dart';
import '../../core/design/astr_opacity.dart';
import '../../core/design/astr_roles.dart';
import '../../core/design/astr_spacing.dart';
import '../astronomy/domain/entities/celestial_body.dart';
import 'sky_catalogue.dart';
import 'sky_geometry.dart';
import 'sky_map_controller.dart';

class SkyMapPainter extends CustomPainter {
  SkyMapPainter(this.map) : super(repaint: map);

  final SkyMapController map;
  final List<Float32List> _pointBatches =
      List<Float32List>.generate(15, (int _) => Float32List(32768));
  final List<int> _length = List<int>.filled(15, 0);
  final Map<String, TextPainter> _labels = <String, TextPainter>{};
  final List<Rect> _reservedLabels = <Rect>[];

  @override
  void paint(Canvas canvas, Size size) {
    _reservedLabels.clear();
    final Rect bounds = Offset.zero & size;
    final Paint paint = Paint();
    canvas.drawRect(bounds, paint..color = AstrRoles.ink);
    final SkyProjection? view = map.projection;
    final SkyFrame? frame = map.frame;
    if (view == null || frame == null) return;

    canvas
      ..save()
      ..clipRect(bounds);
    _skyGlow(canvas, view, frame, bounds);
    _horizon(canvas, view, frame);
    for (final MapEntry<String, double> entry in map.reveal.entries) {
      final double alpha = entry.value;
      if (alpha == 0) continue;
      final SkyPattern? pattern = map.catalogue.patterns[entry.key];
      if (pattern == null) continue;
      if (map.showArt) _art(canvas, view, frame, entry.key, alpha);
      _boundary(canvas, view, frame, pattern.code, alpha);
      _pattern(canvas, view, frame, pattern, alpha);
    }
    _stars(canvas, view, frame, bounds);
    _bodies(canvas, view, frame, bounds);
    _target(canvas, view, bounds);
    canvas.restore();
  }

  void _skyGlow(
      Canvas canvas, SkyProjection view, SkyFrame frame, Rect bounds) {
    final SkyVector forward = view.camera.forward;
    final SkyVector horizontal =
        forward - frame.zenith * forward.dot(frame.zenith);
    final SkyVector meridian =
        horizontal.dot(horizontal) < 1e-8 ? frame.north : horizontal.normalized;
    final Offset? horizon = view.project(meridian);
    if (horizon == null) return;
    final double radius = bounds.longestSide * 0.72;
    if (!bounds.inflate(radius).contains(horizon)) return;
    canvas.drawRect(
        bounds,
        Paint()
          ..shader = ui.Gradient.radial(horizon, radius,
              <Color>[AstrColors.deepSpace[800]!, AstrRoles.ink]));
  }

  void _stars(Canvas canvas, SkyProjection view, SkyFrame frame, Rect bounds) {
    _length.fillRange(0, _length.length, 0);
    final List<({SkyStar star, Offset at, String name})> names =
        <({SkyStar star, Offset at, String name})>[];
    final double labelLimit =
        map.magnitudeLimit - (view.fieldOfView / degrees / 10).clamp(0.0, 3.5);
    final double cap = math.cos(view.capRadius + 0.035);
    final double maxMagnitude = map.magnitudeLimit;
    for (final SkyStar star in map.stars) {
      if (star.magnitude > maxMagnitude ||
          view.camera.forward.dot(star.direction) < cap ||
          frame.zenith.dot(star.direction) < 0) {
        continue;
      }
      final Offset? point = view.project(star.direction);
      if (point == null || !bounds.contains(point)) continue;
      if (star.magnitude <= labelLimit || star == map.selected) {
        final String? name = map.catalogue.nameOf(star);
        if (name != null ||
            view.fieldOfView < 24 * degrees ||
            star == map.selected) {
          names.add((star: star, at: point, name: name ?? star.mapDesignation));
        }
      }
      final int brightness =
          ((maxMagnitude - star.magnitude) * 0.63).floor().clamp(0, 4);
      final int tint = star.colour < 0.39
          ? 0
          : star.colour < 0.88
              ? 1
              : 2;
      final int bin = brightness * 3 + tint;
      final int n = _length[bin];
      if (n + 1 >= _pointBatches[bin].length) continue;
      _pointBatches[bin][n] = point.dx;
      _pointBatches[bin][n + 1] = point.dy;
      _length[bin] += 2;
    }
    final Paint paint = Paint()..strokeCap = StrokeCap.round;
    final List<Color> colors = <Color>[
      AstrRoles.accentInk,
      AstrRoles.text,
      Color.lerp(AstrRoles.text, AstrRoles.error, Mag.m5)!
    ];
    const List<double> width = <double>[1, 1, 1.35, 2, 2.8];
    const List<double> alpha = <double>[0.26, 0.45, 0.64, 0.82, 1];
    for (int bin = 0; bin < _length.length; bin++) {
      if (_length[bin] == 0) continue;
      final int level = bin ~/ 3;
      paint
        ..strokeWidth = width[level]
        ..color = colors[bin % 3].withValues(alpha: alpha[level]);
      canvas.drawRawPoints(ui.PointMode.points,
          Float32List.sublistView(_pointBatches[bin], 0, _length[bin]), paint);
    }
    names.sort((({SkyStar star, Offset at, String name}) a,
        ({SkyStar star, Offset at, String name}) b) {
      if (a.star == map.selected) return -1;
      if (b.star == map.selected) return 1;
      return a.star.magnitude.compareTo(b.star.magnitude);
    });
    final List<Rect> occupied = <Rect>[
      ..._reservedLabels,
      for (final SkyVector direction in map.bodies.values)
        if (frame.zenith.dot(direction) >= 0)
          if (view.project(direction) case final Offset point)
            Rect.fromCenter(
                center: point + const Offset(0, AstrSpace.f8),
                width: AstrSpace.f55,
                height: AstrSpace.f21),
    ];
    for (final ({SkyStar star, Offset at, String name}) candidate
        in names.take(240)) {
      final TextPainter label = _label(candidate.name, AstrRoles.text);
      final Offset at = candidate.at + const Offset(AstrSpace.f5, AstrSpace.f3);
      final Rect area = (at & label.size).inflate(AstrSpace.f3);
      if (area.intersect(bounds) != area || occupied.any(area.overlaps)) {
        continue;
      }
      occupied.add(area);
      label.paint(canvas, at);
      if (occupied.length >= 48) break;
    }
  }

  void _boundary(Canvas canvas, SkyProjection view, SkyFrame frame, String code,
      double opacity) {
    final Rect bounds = (Offset.zero & view.size).inflate(AstrSpace.f5);
    final Paint paint = Paint()
      ..color = AstrRoles.error.withValues(alpha: Mag.m4 * opacity)
      ..strokeWidth = AstrSpace.f1;
    double gap = 0;
    for (final (SkyVector a, SkyVector b) in map.catalogue.edges(code)) {
      if (frame.zenith.dot(a) < 0 ||
          frame.zenith.dot(b) < 0 ||
          view.camera.forward.dot(a) < -0.55 ||
          view.camera.forward.dot(b) < -0.55) {
        continue;
      }
      final Offset? start = view.project(a);
      final Offset? end = view.project(b);
      if (start == null ||
          end == null ||
          !bounds.overlaps(Rect.fromPoints(start, end).inflate(1))) {
        continue;
      }
      final Offset delta = end - start;
      final double distance = delta.distance;
      if (distance == 0) continue;
      final Offset unit = delta / distance;
      for (double at = -gap; at < distance; at += AstrSpace.f8) {
        final double stop = math.min(distance, at + AstrSpace.f5);
        if (stop > 0) {
          canvas.drawLine(
              start + unit * math.max(0, at), start + unit * stop, paint);
        }
      }
      gap = (gap + distance) % AstrSpace.f8;
    }
  }

  void _pattern(Canvas canvas, SkyProjection view, SkyFrame frame,
      SkyPattern pattern, double alpha) {
    final Paint line = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = AstrSpace.f1;
    SkyVector centroid = const SkyVector(0, 0, 0);
    int count = 0;
    final double reveal = Curves.easeInOut.transform(math.min(1, alpha * 1.6));
    for (final List<dynamic> group in pattern.lines) {
      final bool thin = group.first == 'thin';
      line.color = AstrRoles.accentInk
          .withValues(alpha: alpha * (thin ? Mag.m4 : Mag.m2));
      SkyVector? prior;
      for (final int hip in group.whereType<int>()) {
        final SkyVector? position = map.catalogue.bright[hip]?.direction;
        if (position == null) {
          prior = null;
          continue;
        }
        centroid = centroid + position;
        count++;
        if (prior != null) {
          final SkyVector end =
              (prior * (1 - reveal) + position * reveal).normalized;
          _arc(canvas, view, prior, end, line, frame.zenith, gap: true);
        }
        prior = position;
      }
    }
    if (count == 0) return;
    final SkyVector direction = centroid.normalized;
    final Offset? at = view.project(direction);
    if (at != null &&
        (Offset.zero & view.size).contains(at) &&
        frame.zenith.dot(direction) > 0 &&
        alpha > 0.42) {
      _text(canvas, pattern.name, at + const Offset(0, AstrSpace.f13),
          AstrRoles.accentInk);
    }
  }

  void _art(Canvas canvas, SkyProjection view, SkyFrame frame, String code,
      double alpha) {
    final SkyArtwork? art = map.artwork[code];
    final ui.Image? image = map.images[code];
    if (art == null || image == null) return;
    final double extent = math
        .acos(art.direction(0, 0).dot(art.direction(1, 1)).clamp(-1.0, 1.0));
    final double zoomFade =
        (view.fieldOfView / (extent * 0.60) - 0.35).clamp(0.0, 1.0);
    if (zoomFade == 0) return;
    const int subdivisions = 12;
    final List<Offset?> points = <Offset?>[];
    final List<Offset> uv = <Offset>[];
    for (int y = 0; y <= subdivisions; y++) {
      for (int x = 0; x <= subdivisions; x++) {
        final double u = x / subdivisions;
        final double v = y / subdivisions;
        final SkyVector direction = art.direction(u, v);
        final Offset? projected = frame.zenith.dot(direction) >= 0 &&
                view.camera.forward.dot(direction) > -0.55
            ? view.project(direction)
            : null;
        points.add(projected);
        uv.add(Offset(u * image.width, v * image.height));
      }
    }
    final List<Offset> vertices = <Offset>[];
    final List<Offset> texels = <Offset>[];
    void triangle(int a, int b, int c) {
      final Offset? pa = points[a];
      final Offset? pb = points[b];
      final Offset? pc = points[c];
      if (pa == null || pb == null || pc == null) return;
      vertices.addAll(<Offset>[pa, pb, pc]);
      texels.addAll(<Offset>[uv[a], uv[b], uv[c]]);
    }

    const int stride = subdivisions + 1;
    for (int y = 0; y < subdivisions; y++) {
      for (int x = 0; x < subdivisions; x++) {
        final int p = y * stride + x;
        triangle(p, p + 1, p + stride);
        triangle(p + 1, p + stride + 1, p + stride);
      }
    }
    if (vertices.isEmpty) return;
    final ui.Vertices mesh = ui.Vertices(ui.VertexMode.triangles, vertices,
        textureCoordinates: texels);
    final double intensity = alpha * zoomFade * 0.68;
    final Paint paint = Paint()
      ..shader = ui.ImageShader(
          image,
          TileMode.clamp,
          TileMode.clamp,
          Float64List.fromList(
              <double>[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]))
      ..filterQuality = FilterQuality.low
      ..blendMode = BlendMode.plus
      ..colorFilter = ColorFilter.matrix(<double>[
        intensity,
        0,
        0,
        0,
        0,
        0,
        intensity,
        0,
        0,
        0,
        0,
        0,
        intensity,
        0,
        0,
        0,
        0,
        0,
        1,
        0,
      ]);
    canvas.drawVertices(mesh, BlendMode.src, paint);
    mesh.dispose();
  }

  void _arc(Canvas canvas, SkyProjection view, SkyVector a, SkyVector b,
      Paint paint, SkyVector? horizon,
      {bool gap = false}) {
    Offset? previous;
    for (int i = 0; i <= 8; i++) {
      final double progress = i / 8;
      final double t = gap ? 0.035 + progress * 0.93 : progress;
      final SkyVector position = (a * (1 - t) + b * t).normalized;
      final Offset? projected =
          (horizon == null || horizon.dot(position) >= 0) &&
                  view.camera.forward.dot(position) > -0.55
              ? view.project(position)
              : null;
      if (projected != null && previous != null) {
        canvas.drawLine(previous, projected, paint);
      }
      previous = projected;
    }
  }

  void _horizon(Canvas canvas, SkyProjection view, SkyFrame frame) {
    final Paint paint = Paint()
      ..color = AstrRoles.hairStrong
      ..strokeWidth = AstrSpace.f1;
    SkyVector at(double az) =>
        frame.toSky(SkyVector(math.sin(az), math.cos(az), 0));
    for (int i = 0; i < 72; i++) {
      _arc(canvas, view, at(i * 5 * degrees), at((i + 1) * 5 * degrees), paint,
          null);
    }
    const List<String> directions = <String>['N', 'E', 'S', 'W'];
    for (int i = 0; i < directions.length; i++) {
      final SkyVector direction = at(i * math.pi / 2);
      final Offset? point = view.project(direction);
      if (point != null && (Offset.zero & view.size).contains(point)) {
        _text(canvas, directions[i], point + const Offset(0, AstrSpace.f13),
            AstrRoles.muted);
      }
    }
  }

  void _bodies(Canvas canvas, SkyProjection view, SkyFrame frame, Rect bounds) {
    final Paint paint = Paint();
    final List<Rect> labels = <Rect>[..._reservedLabels];
    for (final MapEntry<CelestialBody, SkyVector> entry in map.bodies.entries) {
      if (frame.zenith.dot(entry.value) < 0) continue;
      final Offset? point = view.project(entry.value);
      if (point == null || !bounds.contains(point)) continue;
      final CelestialBody body = entry.key;
      final double radius = switch (body) {
        CelestialBody.sun || CelestialBody.moon => AstrSpace.f5,
        CelestialBody.venus || CelestialBody.jupiter => AstrSpace.f3,
        _ => AstrSpace.f2,
      };
      final Color color = switch (body) {
        CelestialBody.sun ||
        CelestialBody.mars =>
          Color.lerp(AstrRoles.text, AstrRoles.error, Mag.m1)!,
        _ => AstrRoles.accentInk,
      };
      canvas
        ..drawCircle(point, radius + AstrSpace.f3,
            paint..color = color.withValues(alpha: Mag.m4))
        ..drawCircle(point, radius, paint..color = color);
      if (body == CelestialBody.saturn) {
        canvas.drawOval(
            Rect.fromCenter(
                center: point, width: AstrSpace.f13, height: AstrSpace.f5),
            Paint()
              ..style = PaintingStyle.stroke
              ..color = color);
      }
      final Offset at = point + Offset(0, radius + AstrSpace.f8);
      final TextPainter label = _label(body.displayName, AstrRoles.text);
      final Rect area =
          Rect.fromCenter(center: at, width: label.width, height: label.height)
              .inflate(AstrSpace.f2);
      if (area.intersect(bounds) == area &&
          (map.selectedBody == body || !labels.any(area.overlaps))) {
        label.paint(
            canvas, area.center - Offset(label.width / 2, label.height / 2));
        labels.add(area);
      }
    }
  }

  void _target(Canvas canvas, SkyProjection view, Rect bounds) {
    final SkyVector? target = map.targetDirection;
    if (target == null) return;
    final Offset? point = view.project(target);
    final Paint paint = Paint()
      ..color = AstrRoles.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = AstrSpace.f1;
    if (point != null && bounds.deflate(AstrSpace.f13).contains(point)) {
      canvas.drawCircle(point, AstrSpace.f8, paint);
      return;
    }
    final Offset direction =
        Offset(view.right.dot(target), -view.camera.up.dot(target));
    if (direction.distanceSquared < 1e-8) return;
    final Offset normal = direction / direction.distance;
    final Offset perpendicular = Offset(-normal.dy, normal.dx);
    final Offset half =
        view.center - const Offset(AstrSpace.f34, AstrSpace.f55);
    final double travel =
        math.min(half.dx / normal.dx.abs(), half.dy / normal.dy.abs());
    final Offset tip = view.center + normal * travel;
    final Offset base = tip - normal * AstrSpace.f13;
    canvas
      ..drawLine(tip, base + perpendicular * AstrSpace.f5, paint)
      ..drawLine(tip, base - perpendicular * AstrSpace.f5, paint);
  }

  void _text(Canvas canvas, String value, Offset at, Color color) {
    final TextPainter label = _label(value, color);
    final Rect bounds =
        Rect.fromCenter(center: at, width: label.width, height: label.height);
    final Rect reserved = bounds.inflate(AstrSpace.f3);
    if (_reservedLabels.any(reserved.overlaps)) return;
    _reservedLabels.add(reserved);
    label.paint(canvas, bounds.topLeft);
  }

  TextPainter _label(String value, Color color) {
    final TextPainter? cached = _labels.remove(value);
    if (cached != null) return _labels[value] = cached;
    if (_labels.length >= 300) _labels.remove(_labels.keys.first)?.dispose();
    return _labels[value] = TextPainter(
        text: TextSpan(
            text: value, style: AstrText.labelSm.copyWith(color: color)),
        textDirection: TextDirection.ltr)
      ..layout();
  }

  @override
  bool shouldRepaint(SkyMapPainter oldDelegate) => oldDelegate.map != map;
}
