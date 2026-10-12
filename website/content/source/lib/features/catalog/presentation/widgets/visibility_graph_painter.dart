import 'package:flutter/material.dart';

import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_graph.dart';
import '../../../../core/design/astr_layout.dart';
import '../../../../core/design/astr_opacity.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../dashboard/domain/entities/hourly_forecast.dart';
import '../../domain/entities/graph_point.dart';
import '../../domain/entities/visibility_graph_data.dart';

/// AppObjectGraph's visibility layers, drawn from real caller data only.
class VisibilityGraphPainter extends CustomPainter {
  VisibilityGraphPainter(
      {required this.data,
      required this.scrubberPosition,
      required this.startTime,
      required this.endTime,
      required this.currentTime,
      this.tone = AstrTone.deepSpace,
      this.pulse = 0,
      this.cloudCoverData});

  final VisibilityGraphData data;
  final double scrubberPosition;
  final DateTime startTime;
  final DateTime endTime;
  final DateTime currentTime;
  final AstrTone tone;
  final double pulse;
  final List<HourlyForecast>? cloudCoverData;

  /// Altitude degrees at the plot scale maximum, app-object-graph.tsx objY.
  static const double altitudeMaximum = 90;

  /// Percentage denominator in app-object-graph.tsx cloudPts.
  static const double percentMaximum = 100;

  double get _span => endTime.difference(startTime).inMilliseconds.toDouble();
  double _x(DateTime time, Size size) =>
      time.difference(startTime).inMilliseconds / _span * size.width;
  double _y(double value, Size size) =>
      size.height -
      value / altitudeMaximum * size.height * AstrGraph.altitudeShare;
  List<Offset> _points(List<GraphPoint> curve, Size size) => <Offset>[
        for (final GraphPoint point in curve)
          Offset(_x(point.time, size), _y(point.value, size)),
      ];
  Path _line(List<Offset> points) {
    final Path path = Path();
    if (points.isEmpty) return path;
    path.moveTo(points.first.dx, points.first.dy);
    for (final Offset point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (_span <= 0 || size.isEmpty) return;
    _drawCloudCover(canvas, size);
    _drawMoonInterference(canvas, size);
    _drawObjectCurve(canvas, size);
    _drawCurrentPositionIndicator(canvas, size);
    if (!currentTime.isBefore(startTime) && !currentTime.isAfter(endTime)) {
      AstrGraph.paintNowMarker(canvas,
          x: _x(currentTime, size),
          top: AstrGraph.nowTop,
          bottom: size.height,
          pulse: pulse);
    }
    _drawMoonRiseIndicator(canvas, size);
    _drawPeakIndicator(canvas, size);
    if (scrubberPosition >= 0) {
      canvas.drawLine(
          Offset(scrubberPosition * size.width, 0),
          Offset(scrubberPosition * size.width, size.height),
          Paint()
            ..color = tone.color
            ..strokeWidth = AstrSize.hairline);
    }
  }

  void _drawCloudCover(Canvas canvas, Size size) {
    final List<HourlyForecast>? forecasts = cloudCoverData;
    if (forecasts == null || forecasts.isEmpty) return;
    final List<HourlyForecast> relevant = forecasts
        .where((HourlyForecast hour) =>
            !hour.time.isBefore(startTime.subtract(const Duration(hours: 1))) &&
            !hour.time.isAfter(endTime.add(const Duration(hours: 1))))
        .toList()
      ..sort((HourlyForecast a, HourlyForecast b) => a.time.compareTo(b.time));
    if (relevant.isEmpty) return;
    final List<Offset> points = <Offset>[
      for (final HourlyForecast hour in relevant)
        Offset(_x(hour.time, size),
            size.height - hour.cloudCover / percentMaximum * size.height)
    ];
    canvas
      ..drawPath(
          AstrGraph.smoothArea(points, size.height),
          Paint()
            ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  AstrGraphColors.cloud.withValues(alpha: Mag.m3),
                  AstrGraphColors.cloud.withValues(alpha: Mag.m6)
                ]).createShader(Offset.zero & size))
      ..drawPath(
          AstrGraph.smooth(points),
          Paint()
            ..color = AstrGraphColors.cloud.withValues(alpha: Mag.m3)
            ..style = PaintingStyle.stroke
            ..strokeWidth = AstrSpace.f2);
  }

  void _drawMoonInterference(Canvas canvas, Size size) {
    final List<Offset> points = _points(data.moonCurve, size);
    if (points.isEmpty) return;
    final Path area = _line(points)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();
    canvas
      ..drawPath(
          area, Paint()..color = AstrGraphColors.moon.withValues(alpha: Mag.m4))
      ..drawPath(
          _line(points),
          Paint()
            ..color = AstrGraphColors.moonLine.withValues(alpha: Mag.m2)
            ..style = PaintingStyle.stroke
            ..strokeWidth = AstrSpace.f2);
  }

  void _drawObjectCurve(Canvas canvas, Size size) {
    if (data.objectCurve.isEmpty) return;
    final Path path = _line(_points(data.objectCurve, size));
    canvas
      ..drawPath(
          path,
          Paint()
            ..color = tone.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = AstrSpace.f5
            ..maskFilter =
                const MaskFilter.blur(BlurStyle.normal, AstrSpace.f3))
      ..drawPath(
          path,
          Paint()
            ..color = tone.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = AstrSpace.f3
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round);
  }

  void _drawCurrentPositionIndicator(Canvas canvas, Size size) {
    if (currentTime.isBefore(startTime) || currentTime.isAfter(endTime)) return;
    double? altitude;
    for (final GraphPoint point in data.objectCurve) {
      if (point.time.isAtSameMomentAs(currentTime)) {
        altitude = point.value;
        break;
      }
    }
    for (int i = 0; altitude == null && i < data.objectCurve.length - 1; i++) {
      final GraphPoint from = data.objectCurve[i];
      final GraphPoint to = data.objectCurve[i + 1];
      if (from.time.isBefore(currentTime) && to.time.isAfter(currentTime)) {
        final double fraction =
            currentTime.difference(from.time).inMilliseconds /
                to.time.difference(from.time).inMilliseconds;
        altitude = from.value + (to.value - from.value) * fraction;
      }
    }
    if (altitude == null) return;
    final Offset centre = Offset(_x(currentTime, size), _y(altitude, size));
    canvas
      ..drawCircle(
          centre,
          AstrSpace.f8,
          Paint()
            ..color = tone.color
            ..maskFilter =
                const MaskFilter.blur(BlurStyle.normal, AstrSpace.f3))
      ..drawCircle(centre, AstrSpace.f5, Paint()..color = AstrGraphColors.ink)
      ..drawCircle(
          centre,
          AstrSpace.f5,
          Paint()
            ..color = tone.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = AstrSpace.f3);
  }

  void _drawMoonRiseIndicator(Canvas canvas, Size size) {
    for (int i = 0; i < data.moonCurve.length - 1; i++) {
      final GraphPoint from = data.moonCurve[i];
      final GraphPoint to = data.moonCurve[i + 1];
      if (from.value <= 0 && to.value > 0) {
        final double fraction = -from.value / (to.value - from.value);
        final DateTime rise = from.time.add(Duration(
            milliseconds:
                (to.time.difference(from.time).inMilliseconds * fraction)
                    .round()));
        if (!rise.isBefore(startTime) && !rise.isAfter(endTime)) {
          AstrGraph.paintMoonRise(canvas,
              x: _x(rise, size),
              labelY: size.height * AstrGraph.cloudLabelRow,
              bottom: size.height);
        }
        return;
      }
    }
  }

  void _drawPeakIndicator(Canvas canvas, Size size) {
    GraphPoint? peak;
    for (final GraphPoint point in data.objectCurve) {
      if (point.time.isBefore(startTime) || point.time.isAfter(endTime)) {
        continue;
      }
      if (peak == null || point.value > peak.value) peak = point;
    }
    if (peak != null) {
      canvas.drawCircle(Offset(_x(peak.time, size), _y(peak.value, size)),
          AstrSpace.f5, Paint()..color = tone.color);
    }
  }

  @override
  bool shouldRepaint(covariant VisibilityGraphPainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.scrubberPosition != scrubberPosition ||
      oldDelegate.startTime != startTime ||
      oldDelegate.endTime != endTime ||
      oldDelegate.currentTime != currentTime ||
      oldDelegate.tone != tone ||
      oldDelegate.pulse != pulse ||
      oldDelegate.cloudCoverData != cloudCoverData;
}
