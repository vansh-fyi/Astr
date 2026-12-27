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

  /// Whether this day's rise is known for the plotted night. A day with a
  /// day-level limitation left part of it unresolved, so it may still hold an
  /// uncertified rise inside the night: it is settled only when it already
  /// gave a certified rise inside the night, the same rule as Home's graph.
  /// Unsupported, height-limited and failed days are not settled.
  bool get riseSettled => switch (day) {
        AstronomyComputed<DailyAstronomyEvents>(
          :final DailyAstronomyEvents value
        ) =>
          switch (value.rise) {
            AstronomyEventIndeterminate() => false,
            AstronomyEventCrossings() => value.isComplete ||
                crossings.any((AstronomyCrossing c) =>
                    c.kind == AstronomyCrossingKind.rise),
            AstronomyEventAbsent() => value.isComplete,
          },
        _ => false,
      };
}

/// Entity containing all data needed to render the visibility graph
@immutable
class VisibilityGraphData {
  const VisibilityGraphData({
    required this.objectCurve,
    required this.moonCurve,
    required this.optimalWindows,
    this.night,
    this.moonLayer,
    this.sunDays = const <VisibilityEventLayer>[],
    this.moonDays = const <VisibilityEventLayer>[],
  });
  final List<GraphPoint> objectCurve; // Object altitude over time
  final List<GraphPoint> moonCurve; // Moon interference over time
  final List<TimeRange> optimalWindows; // Time ranges where viewing is best
  final NightInterval? night;

  /// The Moon curve's own outcome, or null while it loads. [moonCurve] holds
  /// its points only when it was computed; any other outcome keeps its kind
  /// so the graph can say why the layer is missing (WR-01).
  final AstronomyOutcome<List<GraphPoint>>? moonLayer;
  final List<VisibilityEventLayer> sunDays;
  final List<VisibilityEventLayer> moonDays;
  Iterable<AstronomyCrossing> get moonCrossings =>
      moonDays.expand((VisibilityEventLayer day) => day.crossings);

  VisibilityGraphData withLayers({
    required AstronomyOutcome<List<GraphPoint>>? moonLayer,
    List<VisibilityEventLayer> sunDays = const <VisibilityEventLayer>[],
    List<VisibilityEventLayer> moonDays = const <VisibilityEventLayer>[],
    bool includeOptimalWindows = true,
  }) {
    final List<GraphPoint> moonCurve = switch (moonLayer) {
      AstronomyComputed<List<GraphPoint>>(:final List<GraphPoint> value) =>
        value,
      _ => const <GraphPoint>[],
    };
    return VisibilityGraphData(
      night: night,
      objectCurve: objectCurve,
      moonCurve: moonCurve,
      optimalWindows: includeOptimalWindows ? _optimalWindows(objectCurve, moonCurve) : const <TimeRange>[],
      moonLayer: moonLayer,
      sunDays: sunDays,
      moonDays: moonDays,
    );
  }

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
          moonLayer == other.moonLayer &&
          sunDays == other.sunDays &&
          moonDays == other.moonDays;

  @override
  int get hashCode => Object.hash(
      objectCurve, moonCurve, optimalWindows, moonLayer, sunDays, moonDays);

  @override
  String toString() {
    return 'VisibilityGraphData(objectPoints: ${objectCurve.length}, moonPoints: ${moonCurve.length}, optimalWindows: ${optimalWindows.length})';
  }
}
