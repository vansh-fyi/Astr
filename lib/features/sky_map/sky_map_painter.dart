import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/design/astr_colors.dart';
import '../../core/design/astr_opacity.dart';
import '../../core/design/astr_roles.dart';
import '../../core/design/astr_spacing.dart';
import '../../core/design/astr_time.dart';
import '../astronomy/domain/entities/celestial_body.dart';
import '../catalog/data/repositories/catalog_repository_impl.dart'
    show kIssNoradNumber, kIssObjectId;
import '../catalog/presentation/providers/iss_tracking_provider.dart';
import 'iss_sky_track.dart';
import 'sky_catalogue.dart';
import 'sky_geometry.dart';
import 'sky_map_controller.dart';
import 'sky_path.dart';
import 'sky_satellites.dart';

typedef _StarLabel = ({SkyStar star, Offset at, String name, bool designation});

class SkyMapPainter extends CustomPainter {
  SkyMapPainter(this.map,
      {this.labelInsets = const EdgeInsets.only(top: 95, bottom: 105)})
      : super(repaint: map);

  static const int _skyColumns = 18;
  static const int _skyRows = 36;
  static const int _skyVertexCount = _skyColumns * _skyRows * 6;
  static final Float64List _identity = Matrix4.identity().storage;
  static final double _polarFadeStart = math.sin(68 * degrees);
  static final double _polarFadeEnd = math.sin(84 * degrees);
  static final Color _milkyWayTint =
      Color.lerp(AstrRoles.text, AstrColors.deepSpace[950], Mag.m2)!;
  static final int _skyTint =
      _milkyWayTint.withValues(alpha: Mag.m2).toARGB32();
  static final int _groundTint =
      _milkyWayTint.withValues(alpha: Mag.m3).toARGB32();

  final SkyMapController map;
  final EdgeInsets labelInsets;
  bool showGuidance = true;
  double headerInset = 0;
  double get _topInset => math.max(labelInsets.top, headerInset);
  double controlsInset = 0;
  double get _bottomInset => math.max(labelInsets.bottom, controlsInset);
  final List<Float32List> _pointBatches =
      List<Float32List>.generate(30, (int _) => Float32List(1024));
  final List<int> _length = List<int>.filled(30, 0);
  final Map<({String text, Color color, bool pattern}), TextPainter> _labels =
      <({String text, Color color, bool pattern}), TextPainter>{};
  final List<Rect> _reservedLabels = <Rect>[];
  final List<({Rect area, Object target})> _labelHits =
      <({Rect area, Object target})>[];
  final List<({Offset center, double radius, Object target})> _markerHits =
      <({Offset center, double radius, Object target})>[];
  Rect? _guidanceHit;
  Rect? _stationHit;
  final Map<int, Offset> _passPoints = <int, Offset>{};
  final Map<Rect, int> _pathLabels = <Rect, int>{};
  int? passIndexAt(Offset point) {
    for (final MapEntry<Rect, int> entry in _pathLabels.entries) {
      if (entry.key.contains(point)) return entry.value;
    }
    int? index;
    double best = AstrSpace.f21 * AstrSpace.f21;
    for (final MapEntry<int, Offset> hit in _passPoints.entries) {
      final double distance = (hit.value - point).distanceSquared;
      if (distance < best) {
        index = hit.key;
        best = distance;
      }
    }
    return index;
  }

  final Map<SkyStar, double> _constellationStars = <SkyStar, double>{};
  final Float32List _skyPoints = Float32List(_skyVertexCount * 2);
  final Float32List _skyTexels = Float32List(_skyVertexCount * 2);
  final Int32List _skyColors = Int32List(_skyVertexCount);
  final Float32List _skyU = Float32List((_skyColumns + 1) * (_skyRows + 1));
  final Float32List _skyV = Float32List((_skyColumns + 1) * (_skyRows + 1));
  final Int32List _skyTintGrid = Int32List((_skyColumns + 1) * (_skyRows + 1));
  Size? _skyMeshSize;

  Rect _labelBounds(Size size) => labelInsets
      .copyWith(top: _topInset, bottom: _bottomInset)
      .deflateRect(Offset.zero & size);

  bool hitsStation(Offset point) => _stationHit?.contains(point) ?? false;

  bool hitsGuidance(Offset point) => _guidanceHit?.contains(point) ?? false;

  Object? objectAt(Offset point) {
    for (final ({Rect area, Object target}) hit in _labelHits.reversed) {
      if (hit.area.contains(point)) return hit.target;
    }
    Object? closest;
    double best = double.infinity;
    for (final ({Offset center, double radius, Object target}) hit
        in _markerHits) {
      final double distance = (hit.center - point).distanceSquared;
      if (distance <= hit.radius * hit.radius && distance < best) {
        best = distance;
        closest = hit.target;
      }
    }
    return closest;
  }

  @override
  void paint(Canvas canvas, Size size) {
    _reservedLabels.clear();
    _labelHits.clear();
    _markerHits.clear();
    _guidanceHit = null;
    _stationHit = null;
    _satelliteHits.clear();
    _passPoints.clear();
    _pathLabels.clear();
    _constellationStars.clear();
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
    _milkyWay(canvas, view, frame, bounds);
    _horizon(canvas, view, frame);
    _station(canvas, view, frame, bounds);
    if (map.preview case final SkyPathPreview preview) {
      _skyPath(canvas, view, frame, bounds, preview);
    }
    if (map.showArt) {
      for (final MapEntry<String, double> entry in map.reveal.entries) {
        final double alpha = entry.value;
        if (alpha == 0) continue;
        final SkyPattern? pattern = map.catalogue.patterns[entry.key];
        if (pattern == null) continue;
        final double artOpacity = map.artReveal[entry.key] ?? 0;
        if (artOpacity > 0) _art(canvas, view, frame, entry.key, artOpacity);
        _boundary(canvas, view, pattern.code, alpha);
        _pattern(canvas, view, frame, pattern, alpha);
      }
    }
    _stars(canvas, view, frame, bounds);
    _bodies(canvas, view, frame, bounds);
    _satellites(canvas, view, frame, bounds);
    if (showGuidance) _target(canvas, view, bounds);
    canvas.restore();
  }

  void _skyGlow(
      Canvas canvas, SkyProjection view, SkyFrame frame, Rect bounds) {
    final SkyVector forward = view.camera.forward;
    final double altitude = forward.dot(frame.zenith);
    final SkyVector horizontal = forward - frame.zenith * altitude;
    final SkyVector meridian =
        horizontal.dot(horizontal) < 1e-8 ? frame.north : horizontal.normalized;
    final Offset? horizon = view.project(meridian);
    if (horizon == null) return;
    final double radius = bounds.longestSide * 0.72;
    if (!bounds.inflate(radius).contains(horizon)) return;
    canvas.drawRect(
        bounds,
        Paint()
          ..shader = ui.Gradient.radial(horizon, radius, <Color>[
            AstrColors.deepSpace[800]!.withValues(alpha: Mag.m2),
            AstrColors.deepSpace[950]!.withValues(alpha: 0),
          ]));
  }

  double _skyBrightness(SkyFrame frame, SkyVector direction) =>
      frame.zenith.dot(direction) >= 0 ? Mag.m0 : Mag.m1;

  void _milkyWay(
      Canvas canvas, SkyProjection view, SkyFrame frame, Rect bounds) {
    final ui.Image? texture = map.milkyWayTexture;
    if (texture == null) return;
    final double stepX = bounds.width / _skyColumns;
    final double stepY = bounds.height / _skyRows;
    for (int y = 0; y <= _skyRows; y++) {
      for (int x = 0; x <= _skyColumns; x++) {
        final SkyVector ray = view.ray(Offset(x * stepX, y * stepY));
        final int index = y * (_skyColumns + 1) + x;
        _skyU[index] = 0.5 - math.atan2(ray.y, ray.x) / (2 * math.pi);
        _skyV[index] = 0.5 - math.asin(ray.z.clamp(-1.0, 1.0)) / math.pi;
        final bool aboveHorizon = frame.zenith.dot(ray) >= 0;
        final double gain =
            ((_polarFadeEnd - ray.z.abs()) / (_polarFadeEnd - _polarFadeStart))
                .clamp(0.0, 1.0);
        // Equirectangular texels converge at the celestial poles. The Milky
        // Way is clear of both caps, so taper faint background there.
        _skyTintGrid[index] = gain == 1
            ? (aboveHorizon ? _skyTint : _groundTint)
            : _milkyWayTint
                .withValues(alpha: gain * (aboveHorizon ? Mag.m2 : Mag.m3))
                .toARGB32();
      }
    }

    int vertex = 0;
    final bool resized = _skyMeshSize != view.size;
    _skyMeshSize = view.size;
    void append(int x, int y, double referenceU) {
      final int grid = y * (_skyColumns + 1) + x;
      final int pixel = vertex * 2;
      final double u = _skyU[grid];
      // Sampling repeats in right ascension. Keep seam-crossing triangles
      // local to the wrap so they don't pull in the opposite side of the sky.
      _skyTexels[pixel] = (u - (u - referenceU).round()) * texture.width;
      _skyTexels[pixel + 1] = _skyV[grid] * texture.height;
      _skyColors[vertex] = _skyTintGrid[grid];
      if (resized) {
        _skyPoints[pixel] = x * stepX;
        _skyPoints[pixel + 1] = y * stepY;
      }
      vertex++;
    }

    for (int y = 0; y < _skyRows; y++) {
      for (int x = 0; x < _skyColumns; x++) {
        final double referenceU = _skyU[y * (_skyColumns + 1) + x];
        append(x, y, referenceU);
        append(x + 1, y, referenceU);
        append(x, y + 1, referenceU);
        append(x + 1, y, referenceU);
        append(x + 1, y + 1, referenceU);
        append(x, y + 1, referenceU);
      }
    }
    final ui.Vertices mesh = ui.Vertices.raw(
        ui.VertexMode.triangles, _skyPoints,
        textureCoordinates: _skyTexels, colors: _skyColors);
    canvas.drawVertices(
        mesh,
        BlendMode.modulate,
        Paint()
          ..shader = ui.ImageShader(
              texture, TileMode.repeated, TileMode.clamp, _identity)
          ..filterQuality = FilterQuality.low
          ..blendMode = BlendMode.plus);
    mesh.dispose();
  }

  void _stars(Canvas canvas, SkyProjection view, SkyFrame frame, Rect bounds) {
    _length.fillRange(0, _length.length, 0);
    final List<_StarLabel> names = <_StarLabel>[];
    final bool showDesignations = view.fieldOfView <= 12 * degrees;
    final double labelLimit =
        map.magnitudeLimit - (view.fieldOfView / degrees / 10).clamp(0.0, 3.5);
    final double cap = math.cos(view.capRadius + 0.035);
    final double maxMagnitude = map.magnitudeLimit;
    final List<Color> colors = <Color>[
      AstrRoles.accentInk,
      AstrRoles.text,
      AstrColors.sodiumAirglow[100]!,
    ];
    final Paint light = Paint();
    for (final SkyStar star in map.stars) {
      if (star.magnitude > maxMagnitude ||
          view.camera.forward.dot(star.direction) < cap) {
        continue;
      }
      final Offset? point = view.project(star.direction);
      if (point == null || !bounds.contains(point)) continue;
      final bool selected = star == map.selected;
      final bool brightEnough = star.magnitude <= labelLimit;
      final String? name =
          selected || brightEnough ? map.catalogue.nameOf(star) : null;
      final bool canLabelDesignation =
          showDesignations && star.magnitude <= labelLimit - 1;
      if (name == null
          ? canLabelDesignation || showDesignations && selected
          : selected || brightEnough) {
        names.add((
          star: star,
          at: point,
          name: name ?? star.mapDesignation,
          designation: name == null
        ));
      }
      if (name != null && (selected || brightEnough)) {
        _markerHits.add((center: point, radius: AstrSpace.f5, target: star));
      }
      final int brightness =
          (4.6 - (star.magnitude - (maxMagnitude - 6.5) * 0.12) * 0.61)
              .floor()
              .clamp(0, 4);
      final int tint = star.colour < 0.39
          ? 0
          : star.colour < 0.88
              ? 1
              : 2;
      final double altitudeGain = _skyBrightness(frame, star.direction);
      final int bin = brightness * 3 + tint + (altitudeGain < 1 ? 15 : 0);
      final int n = _length[bin];
      Float32List batch = _pointBatches[bin];
      if (n == batch.length) {
        if (n == 32768) continue;
        batch = _pointBatches[bin] = Float32List(n * 2)..setRange(0, n, batch);
      }
      batch[n] = point.dx;
      batch[n + 1] = point.dy;
      _length[bin] += 2;
      final double constellation = _constellationStars[star] ?? 0;
      if (star.magnitude < 3.2 || constellation > 0) {
        final double brightness =
            ((3.2 - star.magnitude) / 4.2).clamp(0.0, 1.0);
        _glow(
            canvas,
            light,
            point,
            AstrSpace.f3 +
                AstrSpace.f8 * brightness +
                AstrSpace.f3 * constellation,
            colors[tint],
            (Mag.m1 * brightness + Mag.m2 * constellation).clamp(0, 1) *
                altitudeGain);
      }
    }
    final Paint paint = Paint()..strokeCap = StrokeCap.round;
    const List<double> width = <double>[1, 1, 1.35, 2.25, 3.5];
    const List<double> alpha = <double>[0.26, 0.45, 0.64, 0.82, 1];
    for (int bin = 0; bin < _length.length; bin++) {
      if (_length[bin] == 0) continue;
      final int level = (bin % 15) ~/ 3;
      paint
        ..strokeWidth = width[level]
        ..color = colors[bin % 3]
            .withValues(alpha: alpha[level] * (bin >= 15 ? Mag.m1 : Mag.m0));
      canvas.drawRawPoints(ui.PointMode.points,
          Float32List.sublistView(_pointBatches[bin], 0, _length[bin]), paint);
    }
    for (final MapEntry<SkyStar, double> member
        in _constellationStars.entries) {
      final Offset? point = view.project(member.key.direction);
      if (point == null || !bounds.contains(point)) continue;
      canvas.drawCircle(
          point,
          AstrSpace.f2,
          light
            ..shader = null
            ..color = AstrRoles.accentInk.withValues(
                alpha: member.value *
                    _skyBrightness(frame, member.key.direction)));
    }
    names.sort((_StarLabel a, _StarLabel b) {
      if (a.star == b.star) return 0;
      if (a.star == map.selected) return -1;
      if (b.star == map.selected) return 1;
      if (a.designation != b.designation) return a.designation ? 1 : -1;
      return a.star.magnitude.compareTo(b.star.magnitude);
    });
    final List<Rect> occupied = <Rect>[
      ..._reservedLabels,
      for (final MapEntry<CelestialBody, SkyVector> body in map.bodies.entries)
        if (view.project(body.value) case final Offset point)
          Rect.fromCenter(
              center:
                  point + Offset(0, _bodyRadius(view, body.key) + AstrSpace.f8),
              width: AstrSpace.f55,
              height: AstrSpace.f21),
    ];
    final Rect labelBounds = _labelBounds(view.size);
    int designations = 0;
    for (final _StarLabel candidate in names.take(240)) {
      if (candidate.designation &&
          designations >= 8 &&
          candidate.star != map.selected) {
        continue;
      }
      final TextPainter label = _label(
          candidate.name,
          (candidate.designation ? AstrRoles.muted : AstrRoles.text).withValues(
              alpha: _skyBrightness(frame, candidate.star.direction)));
      final Offset at = candidate.at + const Offset(AstrSpace.f5, AstrSpace.f3);
      final Rect area = (at & label.size).inflate(AstrSpace.f3);
      if (area.intersect(labelBounds) != area || occupied.any(area.overlaps)) {
        continue;
      }
      occupied.add(area);
      label.paint(canvas, at);
      _labelHits.add((area: area, target: candidate.star));
      if (candidate.designation) {
        designations++;
        canvas.drawCircle(
            candidate.at,
            AstrSpace.f1,
            Paint()
              ..color = AstrRoles.text.withValues(
                  alpha: _skyBrightness(frame, candidate.star.direction)));
        _markerHits.add((
          center: candidate.at,
          radius: AstrSpace.f5,
          target: candidate.star
        ));
      }
      if (occupied.length >= 48) break;
    }
  }

  void _boundary(
      Canvas canvas, SkyProjection view, String code, double opacity) {
    final Rect bounds = (Offset.zero & view.size).inflate(AstrSpace.f5);
    final Paint paint = Paint()
      ..color = AstrRoles.error.withValues(alpha: Mag.m7 * opacity)
      ..strokeWidth = AstrSpace.f1;
    double gap = 0;
    for (final (SkyVector a, SkyVector b) in map.catalogue.edges(code)) {
      if (view.camera.forward.dot(a) < -0.55 ||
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
    SkyVector centroid = const SkyVector(0, 0, 0);
    int count = 0;
    final Path main = Path();
    final Path secondary = Path();
    for (final List<dynamic> group in pattern.lines) {
      final Path path = group.first == 'thin' ? secondary : main;
      SkyVector? prior;
      int edge = 0;
      for (final int hip in group.whereType<int>()) {
        final SkyStar? star = map.catalogue.bright[hip];
        if (star == null) {
          prior = null;
          continue;
        }
        final SkyVector position = star.direction;
        centroid = centroid + position;
        count++;
        final double stagger = 0.12 + 0.1 * (edge % 4);
        final double reveal = Curves.easeInOut
            .transform(((alpha - stagger) / 0.55).clamp(0.0, 1.0));
        final double shine = Curves.easeOut.transform(
            ((alpha - (prior == null ? 0 : stagger + 0.24)) / 0.38)
                .clamp(0.0, 1.0));
        _constellationStars.update(
            star, (double value) => math.max(value, shine),
            ifAbsent: () => shine);
        if (prior != null) {
          if (reveal > 0) _arc(path, view, prior, position, reveal, gap: true);
          edge++;
        }
        prior = position;
      }
    }
    if (count == 0) return;
    final SkyVector direction = centroid.normalized;
    final double brightness = _skyBrightness(frame, direction);
    final Paint line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = AstrSpace.f3
      ..color =
          AstrRoles.accentInk.withValues(alpha: alpha * brightness * Mag.m3)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, AstrSpace.f2);
    canvas.drawPath(main, line);
    line
      ..strokeWidth = AstrSpace.f1
      ..maskFilter = null;
    canvas
      ..drawPath(
          main,
          line
            ..color = AstrRoles.accentInk
                .withValues(alpha: alpha * brightness * Mag.m1))
      ..drawPath(
          secondary,
          line
            ..color = AstrRoles.accentInk
                .withValues(alpha: alpha * brightness * Mag.m3));
    final Offset? at = view.project(direction);
    final double labelOpacity = ((alpha - 0.3) / 0.5).clamp(0, 1);
    if (at != null &&
        (Offset.zero & view.size).contains(at) &&
        labelOpacity > 0) {
      _text(
          canvas,
          pattern.name.toUpperCase(),
          at + const Offset(0, AstrSpace.f13),
          AstrRoles.accentInk
              .withValues(alpha: brightness * labelOpacity * Mag.m1),
          _labelBounds(view.size),
          pattern: true,
          target: pattern);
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
        final Offset? projected = view.camera.forward.dot(direction) > -0.55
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
    final double maxOpacity =
        frame.zenith.dot(art.direction(0.5, 0.5)) >= 0 ? Mag.m2 : Mag.m3;
    final double opacity =
        AstrCurves.orbitInOut.transform(alpha) * zoomFade * maxOpacity;
    final ui.Vertices mesh = ui.Vertices(
      ui.VertexMode.triangles,
      vertices,
      textureCoordinates: texels,
      colors: List<Color>.filled(
          vertices.length, AstrRoles.text.withValues(alpha: opacity)),
    );
    final Paint paint = Paint()
      ..shader =
          ui.ImageShader(image, TileMode.clamp, TileMode.clamp, _identity)
      ..filterQuality = FilterQuality.low
      ..blendMode = BlendMode.plus;
    canvas.drawVertices(mesh, BlendMode.modulate, paint);
    mesh.dispose();
  }

  void _arc(
      Path path, SkyProjection view, SkyVector a, SkyVector b, double reveal,
      {bool gap = false}) {
    Offset? previous;
    for (int i = 0; i <= 8; i++) {
      final double progress = reveal * i / 8;
      final double t = gap ? 0.035 + progress * 0.93 : progress;
      final SkyVector position = (a * (1 - t) + b * t).normalized;
      final Offset? projected = view.camera.forward.dot(position) > -0.55
          ? view.project(position)
          : null;
      if (projected != null) {
        if (previous == null) {
          path.moveTo(projected.dx, projected.dy);
        } else {
          path.lineTo(projected.dx, projected.dy);
        }
      }
      previous = projected;
    }
  }

  void _horizon(Canvas canvas, SkyProjection view, SkyFrame frame) {
    final double altitude =
        math.asin(view.camera.forward.dot(frame.zenith).clamp(-1.0, 1.0));
    if (altitude.abs() > view.capRadius + 5 * degrees) return;
    final Paint paint = Paint()
      ..color = AstrRoles.hairStrong
      ..strokeWidth = AstrSpace.f1
      ..style = PaintingStyle.stroke;
    SkyVector at(double az) =>
        frame.toSky(SkyVector(math.sin(az), math.cos(az), 0));
    final Path path = Path();
    for (int i = 0; i < 72; i++) {
      _arc(path, view, at(i * 5 * degrees), at((i + 1) * 5 * degrees), 1);
    }
    canvas.drawPath(path, paint);
    final Rect labelBounds = _labelBounds(view.size);
    const List<String> directions = <String>['N', 'E', 'S', 'W'];
    for (int i = 0; i < directions.length; i++) {
      final SkyVector direction = at(i * math.pi / 2);
      final Offset? point = view.project(direction);
      if (point != null && (Offset.zero & view.size).contains(point)) {
        _text(canvas, directions[i], point + const Offset(0, AstrSpace.f13),
            AstrRoles.muted, labelBounds);
      }
    }
  }

  void _bodies(Canvas canvas, SkyProjection view, SkyFrame frame, Rect bounds) {
    final List<Rect> labels = <Rect>[..._reservedLabels];
    final Rect labelBounds = _labelBounds(view.size);
    for (final MapEntry<CelestialBody, SkyVector> entry in map.bodies.entries) {
      final CelestialBody body = entry.key;
      final double radius = _bodyRadius(view, body);
      final Offset? point = view.project(entry.value);
      if (point == null || !bounds.inflate(radius).contains(point)) continue;
      final double brightness = _skyBrightness(frame, entry.value);
      final Color color = switch (body) {
        CelestialBody.sun => AstrColors.sodiumAirglow[50]!,
        CelestialBody.moon => AstrRoles.text,
        CelestialBody.mars => AstrColors.oxygenAirglow[200]!,
        _ => AstrRoles.accentInk,
      };
      final double bloom = switch (body) {
        CelestialBody.sun => Mag.m0,
        CelestialBody.moon => Mag.m2 * (map.moonIllumination ?? 1),
        _ => Mag.m2,
      };
      _glow(
          canvas,
          Paint(),
          point,
          body == CelestialBody.sun ? radius * 2.8 : radius + AstrSpace.f5,
          color,
          brightness * bloom);
      if (body == CelestialBody.moon) {
        _moon(canvas, view, point, entry.value, radius, brightness);
      } else {
        canvas.drawCircle(point, radius,
            Paint()..color = color.withValues(alpha: brightness));
      }
      if (body == CelestialBody.saturn) {
        canvas.drawOval(
            Rect.fromCenter(
                center: point, width: AstrSpace.f13, height: AstrSpace.f5),
            Paint()
              ..style = PaintingStyle.stroke
              ..color = color);
      }
      _markerHits
          .add((center: point, radius: radius + AstrSpace.f3, target: body));
      final Offset at = point + Offset(0, radius + AstrSpace.f8);
      final TextPainter label = _label(
          body.displayName, AstrRoles.text.withValues(alpha: brightness));
      final Rect area =
          Rect.fromCenter(center: at, width: label.width, height: label.height)
              .inflate(AstrSpace.f2);
      if (area.intersect(labelBounds) == area &&
          (map.selectedBody == body || !labels.any(area.overlaps))) {
        label.paint(
            canvas, area.center - Offset(label.width / 2, label.height / 2));
        labels.add(area);
        _labelHits.add((area: area, target: body));
      }
    }
  }

  double _bodyRadius(SkyProjection view, CelestialBody body) {
    final double minimum = switch (body) {
      CelestialBody.sun => AstrSpace.f13,
      CelestialBody.moon => AstrSpace.f8,
      CelestialBody.venus || CelestialBody.jupiter => AstrSpace.f3,
      _ => AstrSpace.f2,
    };
    final double angularRadius = map.bodyAngularRadii[body] ?? 0;
    return (2 * view.scale * math.tan(angularRadius / 2))
        .clamp(minimum, AstrSpace.f144);
  }

  void _moon(Canvas canvas, SkyProjection view, Offset point,
      SkyVector direction, double radius, double brightness) {
    final Rect disk = Rect.fromCircle(center: point, radius: radius);
    final double? phase = map.moonIllumination;
    final ui.Image? texture = map.moonTexture;
    canvas.drawCircle(
        point,
        radius,
        Paint()
          ..color = Color.lerp(AstrRoles.ink, AstrRoles.text, Mag.m5)!
              .withValues(alpha: brightness));
    if (phase != null && phase <= 0.001) return;
    canvas
      ..save()
      ..clipPath(Path()..addOval(disk));
    final SkyVector? sun = map.bodies[CelestialBody.sun];
    if (phase != null && sun != null && phase < 0.999) {
      final SkyVector tangent = sun - direction * sun.dot(direction);
      final Offset? towardSun =
          view.project((direction + tangent * 0.01).normalized);
      final double angle =
          towardSun == null ? 0 : (towardSun - point).direction;
      final double terminator = (1 - 2 * phase.clamp(0.0, 1.0)) * radius;
      final double control = terminator * 4 / 3;
      final Path illuminated = Path()
        ..arcTo(Rect.fromCircle(center: Offset.zero, radius: radius),
            -math.pi / 2, math.pi, true)
        ..cubicTo(control, radius, control, -radius, 0, -radius)
        ..close();
      final Matrix4 rotation = Matrix4.identity()
        ..setEntry(0, 0, math.cos(angle))
        ..setEntry(0, 1, -math.sin(angle))
        ..setEntry(1, 0, math.sin(angle))
        ..setEntry(1, 1, math.cos(angle))
        ..setEntry(0, 3, point.dx)
        ..setEntry(1, 3, point.dy);
      canvas.clipPath(illuminated.transform(rotation.storage));
    }
    if (texture == null) {
      canvas.drawCircle(point, radius,
          Paint()..color = AstrRoles.text.withValues(alpha: brightness));
    } else {
      final SkyVector north = SkyVector.up - direction * direction.z;
      final Offset? towardNorth =
          view.project((direction + north * 0.01).normalized);
      if (towardNorth != null && (towardNorth - point).distanceSquared > 1e-8) {
        canvas
          ..translate(point.dx, point.dy)
          ..rotate((towardNorth - point).direction + math.pi / 2)
          ..translate(-point.dx, -point.dy);
      }
      canvas.drawImageRect(
          texture,
          Rect.fromLTWH(
              0, 0, texture.width.toDouble(), texture.height.toDouble()),
          disk,
          Paint()
            ..filterQuality = FilterQuality.medium
            ..color = AstrRoles.text.withValues(alpha: brightness));
    }
    canvas.restore();
  }

  void _glow(Canvas canvas, Paint paint, Offset point, double radius,
      Color color, double brightness) {
    canvas.drawCircle(
        point,
        radius,
        paint
          ..shader = ui.Gradient.radial(point, radius, <Color>[
            color.withValues(alpha: brightness),
            color.withValues(alpha: brightness * Mag.m2),
            color.withValues(alpha: 0),
          ], const <double>[
            0.12,
            0.43,
            1
          ]));
  }

  void _skyPath(Canvas canvas, SkyProjection view, SkyFrame frame, Rect bounds,
      SkyPathPreview preview) {
    final List<SkyPathSample> samples = preview.path.samples;
    final Paint line = Paint()
      ..strokeWidth = AstrSpace.f2
      ..strokeCap = StrokeCap.round;
    final Rect clip = bounds.inflate(AstrSpace.f34);
    final Offset? selected =
        view.project(frame.toSky(preview.selected.horizontal));
    final Offset? now = preview.nowIndex == null
        ? null
        : view.project(frame.toSky(samples[preview.nowIndex!].horizontal));
    final Paint dot = Paint()..color = AstrRoles.accentInk;
    Offset? prior;
    for (int i = 0; i < samples.length; i++) {
      final SkyPathSample sample = samples[i];
      final Offset? point = view.project(frame.toSky(sample.horizontal));
      if (point != null &&
          prior != null &&
          (clip.contains(prior) || clip.contains(point)) &&
          (i > preview.index || i.isEven)) {
        line.color = sample.horizontal.z >= 0
            ? AstrRoles.accent
            : AstrRoles.accent.withValues(alpha: Mag.m2);
        canvas.drawLine(prior, point, line);
      }
      final Offset? previous = prior;
      prior = point;
      if (point == null || !bounds.contains(point)) continue;
      _passPoints[i] = point;
      final String? label = preview.labels[i];
      if (label != null &&
          (selected == null || (point - selected).distance > AstrSpace.f34) &&
          (now == null || (point - now).distance > AstrSpace.f34)) {
        canvas.drawCircle(point, AstrSpace.f3, dot);
        // Offset the clock perpendicular to the path, even on steep arcs.
        final Offset tangent =
            previous == null ? const Offset(1, 0) : point - previous;
        final Offset normal = tangent.distance < 0.001
            ? const Offset(0, -1)
            : Offset(tangent.dy, -tangent.dx) / tangent.distance;
        final Offset offset = normal *
            (normal.dy > 0 ? -1 : 1) *
            (AstrSpace.f13 + normal.dx.abs() * AstrSpace.f13);
        _text(canvas, label, point + offset, AstrRoles.accentInk,
            _labelBounds(view.size),
            pathIndex: i);
      }
    }
    if (now != null &&
        bounds.contains(now) &&
        (selected == null || (now - selected).distance > AstrSpace.f21)) {
      canvas.drawCircle(
          now,
          AstrSpace.f5,
          dot
            ..style = PaintingStyle.stroke
            ..strokeWidth = AstrSpace.f2);
      _text(canvas, 'Now', now + const Offset(AstrSpace.f21, AstrSpace.f13),
          AstrRoles.accentInk, _labelBounds(view.size),
          pathIndex: preview.nowIndex);
    }
  }

  void _station(
      Canvas canvas, SkyProjection view, SkyFrame frame, Rect bounds) {
    final SkyVector? direction = map.stationDirection;
    if (direction == null) return;
    final Offset? point = view.project(direction);
    if (point != null && bounds.contains(point)) {
      _text(canvas, 'ISS', point + const Offset(0, -AstrSpace.f21),
          AstrRoles.accentInk, _labelBounds(view.size),
          target: kIssObjectId);
    }
    final IssSkyTrack? track = map.passTrack;
    if (track != null) {
      final Paint line = Paint()
        ..strokeWidth = AstrSpace.f2
        ..strokeCap = StrokeCap.round
        ..color = AstrRoles.accent;
      final Rect clip = bounds.inflate(AstrSpace.f34);
      Offset? prior;
      for (int i = 0; i < track.samples.length; i++) {
        final IssPositionReading step = track.samples[i];
        final Offset? next = view.project(frame.horizontalDirection(
            step.altitudeDegrees, step.azimuthDegrees));
        if (next != null && bounds.contains(next)) {
          _passPoints[i] = next;
          final String? label = map.passLabels[i];
          if (label != null &&
              (point == null || (point - next).distance > AstrSpace.f34)) {
            canvas.drawCircle(
                next, AstrSpace.f3, Paint()..color = AstrRoles.accentInk);
            _text(canvas, label, next + const Offset(0, -AstrSpace.f13),
                AstrRoles.accentInk, _labelBounds(view.size),
                pathIndex: i);
          }
        }
        if (next != null &&
            prior != null &&
            (clip.contains(prior) || clip.contains(next))) {
          final bool earlier =
              step.instantUtc.isBefore(map.station!.instantUtc);
          if (!earlier || (i ~/ 5).isEven) canvas.drawLine(prior, next, line);
        }
        prior = next;
      }
    }
    if (point == null || !bounds.contains(point)) return;
    _stationHit = Rect.fromCenter(
        center: point, width: AstrSpace.f55, height: AstrSpace.f55);
    _diagonal(canvas, point, _satellitePaint(frame, direction));
  }

  static void _diagonal(Canvas canvas, Offset point, Paint paint) {
    const Offset half = Offset(AstrSpace.f3, -AstrSpace.f3);
    canvas.drawLine(point - half, point + half, paint);
  }

  static final Paint _markerPaint = Paint()
    ..strokeWidth = AstrSpace.f2
    ..strokeCap = StrokeCap.round
    ..color = AstrRoles.accentInk;

  Paint _satellitePaint(SkyFrame frame, SkyVector direction) => _markerPaint
    ..color = AstrRoles.accentInk.withValues(alpha: _skyBrightness(frame, direction));

  List<SatelliteMarker> satellites = const <SatelliteMarker>[];
  final Map<Offset, SatelliteMarker> _satelliteHits =
      <Offset, SatelliteMarker>{};

  SatelliteMarker? satelliteAt(Offset point) {
    SatelliteMarker? best;
    double nearest = AstrSpace.f13;
    for (final MapEntry<Offset, SatelliteMarker> entry
        in _satelliteHits.entries) {
      final double d = (entry.key - point).distance;
      if (d < nearest) {
        nearest = d;
        best = entry.value;
      }
    }
    return best;
  }

  void _satellites(
      Canvas canvas, SkyProjection view, SkyFrame frame, Rect bounds) {
    final String? selected =
        map.preview?.path.target.orbit?.identity.providerId;
    for (final SatelliteMarker satellite in satellites) {
      final String id = satellite.orbit.identity.providerId;
      if (id == selected || (map.station != null && id == kIssNoradNumber)) {
        continue;
      }
      final SkyVector direction = frame.horizontalDirection(satellite.look.altitude, satellite.look.azimuth);
      final Offset? point = view.project(direction);
      if (point == null || !bounds.contains(point)) continue;
      final Paint paint = _satellitePaint(frame, direction);
      if (majorSatelliteIds.contains(id)) {
        _diagonal(canvas, point, paint);
      } else {
        canvas.drawRect(
            Rect.fromCenter(
                center: point, width: AstrSpace.f3, height: AstrSpace.f3),
            paint);
      }
      _satelliteHits[point] = satellite;
    }
  }

  void _target(Canvas canvas, SkyProjection view, Rect bounds) {
    final SkyVector? target = map.targetDirection;
    if (target == null) return;
    final Offset? point = view.project(target);
    final Paint paint = Paint()
      ..color = AstrRoles.accentInk
      ..style = PaintingStyle.stroke
      ..strokeWidth = AstrSpace.f2;
    final Offset direction =
        Offset(view.right.dot(target), -view.camera.up.dot(target));
    // Either turn direction reaches a target directly behind the phone.
    final Offset normal = direction.distanceSquared < 1e-8
        ? const Offset(1, 0)
        : direction / direction.distance;
    final Offset perpendicular = Offset(-normal.dy, normal.dx);
    final Rect guide = Rect.fromLTRB(
      AstrSpace.f34,
      _topInset + AstrSpace.f13,
      bounds.right - AstrSpace.f34,
      bounds.bottom - _bottomInset,
    );
    if (point != null && guide.contains(point)) {
      if (map.stationSelected) return;
      if (map.preview != null) {
        canvas.drawCircle(point, AstrSpace.f13, paint);
        return;
      }
      canvas.drawCircle(point, AstrSpace.f8, paint);
      _guidanceHit = Rect.fromCircle(center: point, radius: AstrSpace.f8);
      return;
    }
    if (!guide.contains(view.center)) return;
    final double dx = normal.dx >= 0
        ? guide.right - view.center.dx
        : view.center.dx - guide.left;
    final double dy = normal.dy >= 0
        ? guide.bottom - view.center.dy
        : view.center.dy - guide.top;
    final double travel = math.min(dx / normal.dx.abs(), dy / normal.dy.abs());
    final Offset center = view.center + normal * travel;
    _guidanceHit = Rect.fromCircle(center: center, radius: AstrSpace.f21);
    final Offset tip = center + normal * AstrSpace.f8;
    final Path arrow = Path()
      ..moveTo(tip.dx, tip.dy)
      ..relativeLineTo(-normal.dx * AstrSpace.f21, -normal.dy * AstrSpace.f21)
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(center.dx + perpendicular.dx * AstrSpace.f8,
          center.dy + perpendicular.dy * AstrSpace.f8)
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(center.dx - perpendicular.dx * AstrSpace.f8,
          center.dy - perpendicular.dy * AstrSpace.f8);
    canvas
      ..drawCircle(center, AstrSpace.f21,
          Paint()..color = AstrColors.deepSpace[950]!.withValues(alpha: Mag.m1))
      ..drawCircle(center, AstrSpace.f21,
          paint..color = AstrRoles.accent.withValues(alpha: Mag.m1))
      ..drawPath(
        arrow,
        paint
          ..color = AstrRoles.accentInk
          ..strokeWidth = AstrSpace.f3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
  }

  void _text(Canvas canvas, String value, Offset at, Color color, Rect clip,
      {bool pattern = false, Object? target, int? pathIndex}) {
    final TextPainter label = _label(value, color, pattern: pattern);
    final Rect bounds =
        Rect.fromCenter(center: at, width: label.width, height: label.height);
    final Rect reserved = bounds.inflate(AstrSpace.f3);
    if (reserved.intersect(clip) != reserved ||
        _reservedLabels.any(reserved.overlaps)) {
      return;
    }
    _reservedLabels.add(reserved);
    label.paint(canvas, bounds.topLeft);
    if (pathIndex != null) _pathLabels[reserved] = pathIndex;
    if (target != null) _labelHits.add((area: reserved, target: target));
  }

  TextPainter _label(String value, Color color, {bool pattern = false}) {
    final ({String text, Color color, bool pattern}) key =
        (text: value, color: color, pattern: pattern);
    final TextPainter? cached = _labels.remove(key);
    if (cached != null) return _labels[key] = cached;
    if (_labels.length >= 300) _labels.remove(_labels.keys.first)?.dispose();
    return _labels[key] = TextPainter(
        text: TextSpan(
            text: value,
            style: pattern
                ? AstrText.labelMd
                    .copyWith(color: color, letterSpacing: AstrSpace.f2)
                : AstrText.labelSm.copyWith(color: color)),
        textDirection: TextDirection.ltr)
      ..layout();
  }

  @override
  bool shouldRepaint(SkyMapPainter oldDelegate) =>
      oldDelegate.map != map || oldDelegate.labelInsets != labelInsets;
}
