import 'package:flutter/foundation.dart';

import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import 'graph_point.dart';
import 'time_range.dart';

/// A typed civil-day result and its independently eligible plot markers.
class VisibilityEventLayer {
  const VisibilityEventLayer(this.instant, this.day,
      [this.crossings = const <AstronomyCrossing>[]]);

  final DateTime instant;
  final AstronomyOutcome<DailyAstronomyEvents> day;
  final List<AstronomyCrossing> crossings;
}

/// Entity containing all data needed to render the visibility graph
@immutable
class VisibilityGraphData {
  const VisibilityGraphData({
    required this.objectCurve,
    required this.moonCurve,
    required this.optimalWindows,
    this.night,
    this.sunDays = const <VisibilityEventLayer>[],
    this.moonDays = const <VisibilityEventLayer>[],
  });
  final List<GraphPoint> objectCurve; // Object altitude over time
  final List<GraphPoint> moonCurve; // Moon interference over time
  final List<TimeRange> optimalWindows; // Time ranges where viewing is best
  final NightInterval? night;
  final List<VisibilityEventLayer> sunDays;
  final List<VisibilityEventLayer> moonDays;
  Iterable<AstronomyCrossing> get moonCrossings =>
      moonDays.expand((VisibilityEventLayer day) => day.crossings);

  VisibilityGraphData withLayers({
    required List<GraphPoint> moonCurve,
    List<VisibilityEventLayer> sunDays = const <VisibilityEventLayer>[],
    List<VisibilityEventLayer> moonDays = const <VisibilityEventLayer>[],
  }) =>
      VisibilityGraphData(
        night: night,
        objectCurve: objectCurve,
        moonCurve: moonCurve,
        optimalWindows: _optimalWindows(objectCurve, moonCurve),
        sunDays: sunDays,
        moonDays: moonDays,
      );

  static List<TimeRange> _optimalWindows(
      List<GraphPoint> object, List<GraphPoint> moon) {
    if (moon.length != object.length) return const <TimeRange>[];
    const double minimumObjectAltitude = 30;
    const double maximumMoonValue = 30;
    final List<TimeRange> windows = <TimeRange>[];
    DateTime? start;
    for (int i = 0; i < object.length; i++) {
      if (!object[i].time.isAtSameMomentAs(moon[i].time)) {
        return const <TimeRange>[];
      }
      if (object[i].value > minimumObjectAltitude &&
          moon[i].value < maximumMoonValue) {
        start ??= object[i].time;
      } else if (start != null) {
        windows.add(TimeRange(start: start, end: object[i].time));
        start = null;
      }
    }
    if (start != null) {
      windows.add(TimeRange(start: start, end: object.last.time));
    }
    return List<TimeRange>.unmodifiable(windows);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VisibilityGraphData &&
          runtimeType == other.runtimeType &&
          objectCurve == other.objectCurve &&
          moonCurve == other.moonCurve &&
          optimalWindows == other.optimalWindows &&
          sunDays == other.sunDays &&
          moonDays == other.moonDays;

  @override
  int get hashCode =>
      Object.hash(objectCurve, moonCurve, optimalWindows, sunDays, moonDays);

  @override
  String toString() {
    return 'VisibilityGraphData(objectPoints: ${objectCurve.length}, moonPoints: ${moonCurve.length}, optimalWindows: ${optimalWindows.length})';
  }
}
