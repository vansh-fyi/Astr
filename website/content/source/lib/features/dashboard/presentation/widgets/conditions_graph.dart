import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/design/astr_graph.dart';
import '../../../../core/design/astr_opacity.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/engine/prime_view_calculator.dart';
import '../../../catalog/domain/entities/graph_point.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../domain/entities/hourly_forecast.dart';

/// The night's cloud cover, Moon curve, moonrise markers, Prime View and Now
/// marker on the shared graph chrome. The time axis reads in the observed
/// place's time zone when [location] is given, never the phone's.
///
/// The axes span [startTime] to [endTime] and the altitude scale is fixed at
/// 0° to 90°, so every layer is optional: a missing layer or marker leaves the
/// axes, the time labels and the other layers where they are (D-04, D-07).
class ConditionsGraph extends StatelessWidget {
  const ConditionsGraph(
      {super.key,
      this.themeColor,
      this.moonRises = const <DateTime>[],
      this.moonCurve,
      this.cloudCoverData,
      required this.startTime,
      required this.endTime,
      this.primeViewWindow,
      this.location});
  static const int _labelIntervals = 4;

  /// The axis labels from [startTime] to [endTime], in [location]'s time zone.
  /// Without a location the instants' own fields are used.
  static List<String> timeLabels(DateTime startTime, DateTime endTime,
          {GeoLocation? location}) =>
      _axisTimes(startTime, endTime, location)
          .map((DateTime t) =>
              '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}')
          .toList();

  /// The rises drawn: those strictly inside the night, in time order.
  static List<DateTime> risesInside(List<DateTime> rises, DateTime startTime, DateTime endTime) =>
      <DateTime>[
        for (final DateTime t in rises)
          if (t.isAfter(startTime) && t.isBefore(endTime)) t
      ]..sort();

  static List<DateTime> _axisTimes(
          DateTime startTime, DateTime endTime, GeoLocation? location) =>
      List<DateTime>.generate(_labelIntervals + 1, (int i) {
        final DateTime t = startTime.add(Duration(
            minutes:
                (endTime.difference(startTime).inMinutes * i / _labelIntervals)
                    .round()));
        return location == null ? t : observerTime(location, t);
      });

  final Color? themeColor;

  /// Certified moonrises, each drawn at its own time when it falls inside the
  /// night. A standard rise is the Moon's centre crossing its event altitude,
  /// which is below 0° geometric (planets-sky.mdx, D-05), so a marker can sit
  /// where the curve is still on the baseline; it never moves the curve or the
  /// scale. An uncertified rise is left out, never estimated.
  final List<DateTime> moonRises;

  /// Geometric altitude in degrees, drawn floored at 0°.
  final List<GraphPoint>? moonCurve;
  final List<HourlyForecast>? cloudCoverData;
  final DateTime startTime;
  final DateTime endTime;
  final PrimeViewWindow? primeViewWindow;

  /// The observed place; its time zone labels the axis.
  final GeoLocation? location;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: AstrGraph.height,
        child: AstrGraphPulse(
            builder: (BuildContext context, double pulse) => CustomPaint(
                  // A childless CustomPaint collapses to zero width under loose
                  // constraints (the sheet's centred Column), painting nothing.
                  size: Size.infinite,
                  painter: _ConditionsGraphPainter(
                      moonRises: moonRises,
                      moonCurve: moonCurve,
                      cloudCoverData: cloudCoverData,
                      startTime: startTime,
                      endTime: endTime,
                      primeViewWindow: primeViewWindow,
                      location: location,
                      pulse: pulse),
                )),
      );
}

class _ConditionsGraphPainter extends CustomPainter {
  _ConditionsGraphPainter(
      {required this.moonRises,
      this.moonCurve,
      this.cloudCoverData,
      required this.startTime,
      required this.endTime,
      this.primeViewWindow,
      this.location,
      required this.pulse});
  static const double _zenith = 90;
  static const double _percent = 100;
  final List<DateTime> moonRises;
  final List<GraphPoint>? moonCurve;
  final List<HourlyForecast>? cloudCoverData;
  final DateTime startTime;
  final DateTime endTime;
  final PrimeViewWindow? primeViewWindow;
  final GeoLocation? location;
  final double pulse;

  double _x(DateTime time, double width) =>
      time.difference(startTime).inMinutes /
      endTime.difference(startTime).inMinutes *
      width;

  @override
  void paint(Canvas canvas, Size size) {
    final Size plot =
        Size(size.width, math.max(0, size.height - AstrGraph.labelBand));
    AstrGraph.paintGrid(canvas, plot);
    if (endTime.isAfter(startTime)) {
      canvas
        ..save()
        ..clipRect(Offset.zero & plot);
      _drawCloudCover(canvas, plot.width, plot.height);
      _drawMoonCurve(canvas, plot.width, plot.height);
      for (final DateTime rise in ConditionsGraph.risesInside(moonRises, startTime, endTime)) {
        AstrGraph.paintMoonRise(canvas,
            x: _x(rise, plot.width),
            labelY: plot.height * AstrGraph.cloudLabelRow,
            bottom: plot.height);
      }
      if (primeViewWindow != null) {
        AstrGraph.paintPrimeView(canvas,
            start: _x(primeViewWindow!.start, plot.width),
            end: _x(primeViewWindow!.end, plot.width),
            plotHeight: plot.height,
            width: plot.width);
      }
      final DateTime now = DateTime.now();
      if (now.isAfter(startTime) && now.isBefore(endTime)) {
        AstrGraph.paintNowMarker(canvas,
            x: _x(now, plot.width),
            top: plot.height * AstrGraph.nowRow,
            bottom: plot.height,
            pulse: pulse);
      }
      canvas.restore();
    }
    final List<DateTime> times =
        ConditionsGraph._axisTimes(startTime, endTime, location);
    final int midnight =
        times.indexWhere((DateTime t) => t.hour == 0 && t.minute == 0);
    AstrGraph.paintTimeLabels(canvas, plot,
        ConditionsGraph.timeLabels(startTime, endTime, location: location),
        emphasise: midnight < 0 ? null : midnight);
  }

  void _drawMoonCurve(Canvas canvas, double width, double height) {
    final List<Offset> points = moonCurve
            ?.map((GraphPoint p) => Offset(_x(p.time, width),
                height * (1 - math.max(0, p.value) / _zenith)))
            .toList() ??
        <Offset>[];
    if (points.isEmpty) return;
    final Path line = Path()..moveTo(points.first.dx, points.first.dy);
    for (final Offset p in points.skip(1)) {
      line.lineTo(p.dx, p.dy);
    }
    final Path area = Path.from(line)
      ..lineTo(width, height)
      ..lineTo(0, height)
      ..close();
    canvas
      ..drawPath(
          area, Paint()..color = AstrGraphColors.moon.withValues(alpha: Mag.m4))
      ..drawPath(
          line,
          Paint()
            ..color = AstrGraphColors.moonLine.withValues(alpha: Mag.m2)
            ..style = PaintingStyle.stroke
            ..strokeWidth = AstrSpace.f2);
  }

  void _drawCloudCover(Canvas canvas, double width, double height) {
    final List<HourlyForecast> data = cloudCoverData
            ?.where((HourlyForecast f) =>
                !f.time
                    .isBefore(startTime.subtract(const Duration(hours: 1))) &&
                !f.time.isAfter(endTime.add(const Duration(hours: 1))))
            .toList() ??
        <HourlyForecast>[]
      ..sort((HourlyForecast a, HourlyForecast b) => a.time.compareTo(b.time));
    final List<Offset> points = data
        .map((HourlyForecast f) =>
            Offset(_x(f.time, width), height * (1 - f.cloudCover / _percent)))
        .toList();
    if (points.isEmpty) return;
    canvas
      ..drawPath(
          AstrGraph.smoothArea(points, height),
          Paint()
            ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  AstrGraphColors.cloud.withValues(alpha: Mag.m3),
                  AstrGraphColors.cloud.withValues(alpha: Mag.m6)
                ]).createShader(Rect.fromLTWH(0, 0, width, height)))
      ..drawPath(
          AstrGraph.smooth(points),
          Paint()
            ..color = AstrGraphColors.cloud.withValues(alpha: Mag.m3)
            ..style = PaintingStyle.stroke
            ..strokeWidth = AstrSpace.f2);
  }

  @override
  bool shouldRepaint(covariant _ConditionsGraphPainter old) =>
      pulse != old.pulse ||
      !listEquals(moonRises, old.moonRises) ||
      moonCurve != old.moonCurve ||
      cloudCoverData != old.cloudCoverData ||
      startTime != old.startTime ||
      endTime != old.endTime ||
      primeViewWindow != old.primeViewWindow ||
      location != old.location;
}
