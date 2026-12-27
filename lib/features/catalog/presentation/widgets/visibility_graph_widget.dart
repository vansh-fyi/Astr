import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_graph.dart';
import '../../../../core/design/astr_roles.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/moon_phase_info.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../astronomy/domain/repositories/i_astro_engine.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../../dashboard/domain/entities/hourly_forecast.dart';
import '../../../dashboard/presentation/providers/weather_provider.dart';
import '../../../dashboard/presentation/providers/home_facts_provider.dart' show moonPhaseStateProvider;
import '../../domain/entities/graph_point.dart';
import '../../domain/entities/visibility_graph_data.dart';
import '../providers/rise_set_provider.dart';
import '../providers/satellite_detail_position_provider.dart';
import '../providers/visibility_graph_notifier.dart';
import 'visibility_graph_painter.dart';

/// Object altitude, measured moon interference and available cloud forecasts.
///
/// The graph follows the shared place and date: a new selection is loading in
/// the first frame, never the previous selection's points. It never waits for
/// weather: the cloud layer joins when this place's hours cover the night, and
/// the caption says why it is missing otherwise. A missing Moon curve or
/// moonrise keeps its own outcome: one info pill under the axis names it,
/// with Retry beside it only for a recoverable curve failure (WR-01).
class VisibilityGraphWidget extends ConsumerStatefulWidget {
  const VisibilityGraphWidget(
      {super.key, required this.objectId, this.tone = AstrTone.deepSpace})
      : satellite = false, orbit = null;
  const VisibilityGraphWidget.satellite({super.key, required this.orbit, this.tone = AstrTone.deepSpace})
      : satellite = true, objectId = '';
  final String objectId;
  final AstrTone tone;
  final bool satellite;
  final SatelliteElements? orbit;
  @override
  ConsumerState<VisibilityGraphWidget> createState() =>
      _VisibilityGraphWidgetState();
}

class _VisibilityGraphWidgetState extends ConsumerState<VisibilityGraphWidget> {
  double _scrubberPosition = -1;
  DateTime? _scrubbedTime;
  double? _scrubbedAltitude;
  ObserverInputKey? _scrubbedKey;
  Timer? _timer;

  /// Five evenly spaced time labels, matching app-object-graph.tsx.
  static const int axisIntervals = 4;

  /// Repaints the NOW marker every minute; the time itself is the injected
  /// observer clock, never the wall clock (WR-06).
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _updateScrubber(double dx, double width, VisibilityGraphData data,
      ObserverInputKey? key) {
    if (width <= 0 || data.objectCurve.isEmpty) return;
    final double position = (dx / width).clamp(0, 1);
    final DateTime start = _start(data);
    final int span = _end(data).difference(start).inMilliseconds;
    final DateTime time = start.add(Duration(milliseconds: (position * span).round()));
    final GraphPoint nearest = data.objectCurve.reduce((GraphPoint a, GraphPoint b) =>
        a.time.difference(time).abs() < b.time.difference(time).abs() ? a : b);
    setState(() {
      _scrubberPosition = position;
      _scrubbedTime = time;
      _scrubbedAltitude = nearest.value.isFinite ? nearest.value : null;
      _scrubbedKey = key;
    });
  }

  void _clearScrubber() => setState(() {
        _scrubberPosition = -1;
        _scrubbedTime = null;
        _scrubbedAltitude = null;
        _scrubbedKey = null;
      });

  @override
  Widget build(BuildContext context) {
    final bool satellite = widget.satellite;
    final CurrentInput<VisibilityGraphData> sky = satellite
        ? ref.watch(satelliteVisibilityGraphStateProvider(widget.orbit))
        : ref.watch(visibilityGraphStateProvider(widget.objectId));
    // Retry is running: the graph is exactly its Loading variant until the
    // answer, with no separate busy look (owner decision, 4 December 2026).
    final bool retrying = !satellite && sky.hasError &&
        ref.watch(visibilityGraphResultProvider(widget.objectId)).isLoading;
    final CurrentInput<List<HourlyForecast>> weather =
        ref.watch(weatherHoursStateProvider);
    final List<HourlyForecast>? forecasts =
        weather.hasValue && !weather.hasError ? weather.value : null;
    final VisibilityGraphData? data = sky.value;
    final bool hasCurve = data != null &&
        (satellite ? data.night != null : data.objectCurve.isNotEmpty) &&
        _end(data).isAfter(_start(data));
    final bool hasCloud = hasCurve &&
        forecasts != null &&
        forecasts.any((HourlyForecast hour) =>
            !hour.time.isBefore(_start(data)
                .subtract(const Duration(hours: 1))) &&
            !hour.time.isAfter(
                _end(data).add(const Duration(hours: 1))));
    final bool showGraph = hasCurve && !sky.isLoading && !sky.hasError;
    final ({String text, bool retry})? note = showGraph && !satellite ? moonNote(data) : null;
    final MoonPhaseInfo? phase = satellite ? ref.watch(moonPhaseStateProvider).value : null;
    // The plotted graph keeps its fixed height. A status grows with the text
    // scale instead, so it stays readable at 200 %.
    final double frameHeight = showGraph
        ? AstrGraph.height
        : math.max(AstrGraph.height,
            MediaQuery.textScalerOf(context).scale(AstrGraph.height));
    Widget body;
    if (satellite && !showGraph) {
      body = const AstrGraphEmpty();
    } else if (sky.isLoading || retrying) {
      body = const AstrStatus(
          kind: AstrStatusKind.loading, title: 'Calculating visibility');
    } else if (sky.hasError) {
      body = _problem(sky.error);
    } else if (!hasCurve) {
      body = const AstrStatus(
          kind: AstrStatusKind.empty,
          title: 'No visibility data for this night');
    } else {
      body = _buildGraph(data, hasCloud ? forecasts : null, sky.key);
    }
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AstrSpace.f8,
        children: <Widget>[
          AstrGraphHead(
              title: 'Visibility',
              legend:
                  AstrLegend(objectTone: widget.tone, items: <AstrLegendItem>[
                const AstrLegendItem(
                    label: 'OBJECT', kind: AstrLegendKind.object),
                const AstrLegendItem(label: 'MOON', kind: AstrLegendKind.moon),
                if (hasCloud)
                  const AstrLegendItem(
                      label: 'CLOUD', kind: AstrLegendKind.cloud),
              ])),
          AstrGraphFrame(wash: widget.tone, height: frameHeight, child: body),
          if (!satellite && sky.hasError &&
              !retrying &&
              canRetryCalculation(sky.error)) ...<Widget>[
            Text('The graph could not be calculated for this place and night.',
                textAlign: TextAlign.center, style: AstrText.labelSm),
            Align(
                child: AstrBusyAction(
                    label: 'Retry',
                    onPressed: () => ref.invalidate(
                        visibilityGraphResultProvider(widget.objectId)))),
          ],
          if (showGraph) ...<Widget>[
            AstrGraphAxis(
                labels: _buildTimeLabels(
                    _start(data), _end(data))),
            if (phase != null)
              Text(AstrMoonCard.phase(phase.phaseAngle).label,
                  textAlign: TextAlign.center, style: AstrText.labelSm),
            // One plain pill for what the Moon layer is missing, with Retry
            // beside it only when a new attempt can help.
            if (note != null)
              Wrap(
                  alignment: WrapAlignment.center,
                  runAlignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AstrSpace.f13,
                  runSpacing: AstrSpace.f13,
                  children: <Widget>[
                    AstrPill(note.text, quiet: true, info: true),
                    if (note.retry)
                      AstrBusyAction(
                          label: 'Retry',
                          icon: TablerIcons.rotate,
                          onPressed: () =>
                              retryVisibilityMoonCurve(ref, widget.objectId)),
                  ]),
            // Weather is a separate input: say whether it is still coming or
            // could not cover this night.
            if (!satellite && !hasCloud)
              Text(
                  weather.isLoading
                      ? 'Cloud forecast loading'
                      : 'Cloud forecast unavailable',
                  style: AstrText.labelSm),
          ],
        ]);
  }

  /// The one note under a plotted graph, or null when the Moon layer is
  /// complete or still loading. It uses the Conditions graph's words: the
  /// curve's limitation, then each date whose moonrise is unknown, joined
  /// with a middle dot. The object's rise and set cells are not the Moon's,
  /// so both of the night's dates are named here.
  static ({String text, bool retry})? moonNote(VisibilityGraphData data) {
    final List<String> parts = <String>[];
    bool retry = false;
    switch (data.moonLayer) {
      case null:
      case AstronomyComputed<List<GraphPoint>>():
        break;
      case AstronomyDateUnsupported<List<GraphPoint>>():
        parts.add('Moon altitude not supported for this date');
      case AstronomyVerifiedHeightRequired<List<GraphPoint>>():
        parts.add('Moon altitude needs a verified observer height');
      case AstronomyFailure<List<GraphPoint>>(:final bool recoverable):
        parts.add('Moon altitude unavailable');
        retry = recoverable;
    }
    final DateTime? first = data.night?.start;
    for (final VisibilityEventLayer day in data.moonDays) {
      if (day.riseSettled) continue;
      parts.add(first != null && day.instant.isAtSameMomentAs(first)
          ? 'Moonrise unavailable before midnight'
          : 'Moonrise unavailable after midnight');
    }
    if (parts.isEmpty) return null;
    return (text: parts.join(' · '), retry: retry);
  }

  /// The graph's local limitation, inside the documented frame. A failure's
  /// explanation and Retry sit under the frame, so the frame holds only the
  /// short status; raw exception text never reaches the screen.
  Widget _problem(Object? error) {
    if (error is NoObservingNight) {
      return const AstrStatus(
          kind: AstrStatusKind.empty,
          title: 'No night on this date',
          detail:
              'The Sun does not set here on this date, so there is no night to plot.');
    }
    if (error is ObjectInputUnsupported) {
      return const AstrStatus(
          kind: AstrStatusKind.unavailable,
          title: 'Visibility not calculated',
          detail:
              'This catalogue entry has no sky position, so it cannot be plotted.');
    }
    if (error is AstroDateUnsupportedFailure) {
      return const AstrStatus(
          kind: AstrStatusKind.unavailable, title: 'Date not supported');
    }
    if (error is AstroVerifiedHeightRequiredFailure) {
      return const AstrStatus(
          kind: AstrStatusKind.unavailable,
          title: 'Verified observer height required');
    }
    return const AstrStatus(
        kind: AstrStatusKind.error, title: 'Visibility unavailable');
  }

  Widget _buildGraph(VisibilityGraphData data, List<HourlyForecast>? clouds,
      ObserverInputKey? key) {
    final bool hasScrubber = _scrubbedKey == key && _scrubberPosition >= 0;
    final DateTime start = _start(data);
    // The observer's "now", like the verdict and Home's graph (WR-06).
    final DateTime now = ref.watch(observerClockProvider)();
    final String label = <String>[
      'Object visibility over the night',
      for (final AstronomyCrossing crossing in data.moonCrossings)
        if (crossing.kind == AstronomyCrossingKind.rise)
          'Moon rise ${DateFormat.Hm().format(start.add(crossing.utc.difference(start)))}',
    ].join('. ');
    return Semantics(
        label: label,
        image: true,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) =>
              GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (DragStartDetails d) =>
                      _updateScrubber(
                          d.localPosition.dx, constraints.maxWidth, data, key),
                  onHorizontalDragUpdate: (DragUpdateDetails d) =>
                      _updateScrubber(
                          d.localPosition.dx, constraints.maxWidth, data, key),
                  onHorizontalDragEnd: (_) => _clearScrubber(),
                  onHorizontalDragCancel: _clearScrubber,
                  onTapDown: (TapDownDetails d) => _updateScrubber(
                      d.localPosition.dx, constraints.maxWidth, data, key),
                  onTapUp: (_) => _clearScrubber(),
                  onTapCancel: _clearScrubber,
                  child: Stack(children: <Widget>[
                    AstrGraphPulse(
                        builder: (BuildContext context, double pulse) =>
                            CustomPaint(
                                size: Size(
                                    constraints.maxWidth, AstrGraph.height),
                                painter: VisibilityGraphPainter(
                                    data: data,
                                    scrubberPosition:
                                        hasScrubber ? _scrubberPosition : -1,
                                    startTime: start,
                                    endTime: _end(data),
                                    currentTime: now,
                                    tone: widget.tone,
                                    pulse: pulse,
                                    cloudCoverData: clouds))),
                    if (hasScrubber &&
                        _scrubbedTime != null &&
                        _scrubbedAltitude != null)
                      Positioned(
                          left: (_scrubberPosition * constraints.maxWidth)
                              .clamp(
                                  0,
                                  math.max(0,
                                      constraints.maxWidth - AstrSpace.f144)),
                          top: AstrSpace.f8,
                          child: AstrGraphTooltip(
                              title: DateFormat.Hm().format(_scrubbedTime!),
                              value:
                                  'Alt: ${_scrubbedAltitude!.toStringAsFixed(1)}°',
                              tone: widget.tone)),
                  ])),
        ));
  }

  DateTime _start(VisibilityGraphData data) => widget.satellite ? data.night!.start : data.objectCurve.first.time;

  DateTime _end(VisibilityGraphData data) => widget.satellite ? data.night!.end : data.objectCurve.last.time;

  List<String> _buildTimeLabels(DateTime start, DateTime end) => <String>[
        for (int i = 0; i <= axisIntervals; i++)
          DateFormat.j().format(start.add(Duration(
              milliseconds:
                  (end.difference(start).inMilliseconds * i / axisIntervals)
                      .round()))),
      ];
}
