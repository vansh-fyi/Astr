import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_graph.dart';
import '../../../../core/design/astr_roles.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../dashboard/domain/entities/hourly_forecast.dart';
import '../../../dashboard/presentation/providers/weather_provider.dart';
import '../../domain/entities/graph_point.dart';
import '../../domain/entities/visibility_graph_data.dart';
import '../providers/visibility_graph_notifier.dart';
import 'visibility_graph_painter.dart';

/// Object altitude, measured moon interference and available cloud forecasts.
class VisibilityGraphWidget extends ConsumerStatefulWidget {
  const VisibilityGraphWidget(
      {super.key, required this.objectId, this.tone = AstrTone.deepSpace});
  final String objectId;
  final AstrTone tone;
  @override
  ConsumerState<VisibilityGraphWidget> createState() =>
      _VisibilityGraphWidgetState();
}

class _VisibilityGraphWidgetState extends ConsumerState<VisibilityGraphWidget> {
  double _scrubberPosition = -1;
  DateTime? _scrubbedTime;
  double? _scrubbedAltitude;
  Timer? _timer;

  /// Five evenly spaced time labels, matching app-object-graph.tsx.
  static const int axisIntervals = 4;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(visibilityGraphProvider(widget.objectId).notifier)
          .calculateGraph();
    });
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _updateScrubber(double dx, double width, VisibilityGraphData data) {
    if (width <= 0 || data.objectCurve.isEmpty) return;
    final double position = (dx / width).clamp(0, 1);
    final int span = data.objectCurve.last.time
        .difference(data.objectCurve.first.time)
        .inMilliseconds;
    final DateTime time = data.objectCurve.first.time
        .add(Duration(milliseconds: (position * span).round()));
    final GraphPoint nearest = data.objectCurve.reduce((GraphPoint a,
            GraphPoint b) =>
        a.time.difference(time).abs() < b.time.difference(time).abs() ? a : b);
    setState(() {
      _scrubberPosition = position;
      _scrubbedTime = time;
      _scrubbedAltitude = nearest.value;
    });
  }

  void _clearScrubber() => setState(() {
        _scrubberPosition = -1;
        _scrubbedTime = null;
        _scrubbedAltitude = null;
      });

  @override
  Widget build(BuildContext context) {
    final VisibilityGraphState state =
        ref.watch(visibilityGraphProvider(widget.objectId));
    final List<HourlyForecast>? forecasts =
        ref.watch(hourlyForecastProvider).valueOrNull;
    final VisibilityGraphData? data = state.graphData;
    final bool hasCurve = data != null &&
        data.objectCurve.isNotEmpty &&
        data.objectCurve.last.time.isAfter(data.objectCurve.first.time);
    final bool hasCloud = hasCurve &&
        forecasts != null &&
        forecasts.any((HourlyForecast hour) =>
            !hour.time.isBefore(data.objectCurve.first.time
                .subtract(const Duration(hours: 1))) &&
            !hour.time.isAfter(
                data.objectCurve.last.time.add(const Duration(hours: 1))));
    Widget body;
    if (state.isLoading) {
      body = const AstrStatus(
          kind: AstrStatusKind.loading, title: 'Calculating visibility');
    } else if (state.error != null) {
      body = AstrStatus(
          kind: AstrStatusKind.error,
          title: 'Visibility unavailable',
          detail: state.error);
    } else if (!hasCurve) {
      body = const AstrStatus(
          kind: AstrStatusKind.empty,
          title: 'No visibility data for this night');
    } else {
      body = _buildGraph(data, hasCloud ? forecasts : null);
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
          AstrGraphFrame(wash: widget.tone, child: body),
          if (hasCurve && !state.isLoading && state.error == null) ...<Widget>[
            AstrGraphAxis(
                labels: _buildTimeLabels(
                    data.objectCurve.first.time, data.objectCurve.last.time)),
            if (!hasCloud)
              Text('Cloud forecast unavailable', style: AstrText.labelSm),
          ],
        ]);
  }

  Widget _buildGraph(VisibilityGraphData data, List<HourlyForecast>? clouds) =>
      LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) =>
            GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (DragStartDetails d) => _updateScrubber(
                    d.localPosition.dx, constraints.maxWidth, data),
                onHorizontalDragUpdate: (DragUpdateDetails d) =>
                    _updateScrubber(
                        d.localPosition.dx, constraints.maxWidth, data),
                onHorizontalDragEnd: (_) => _clearScrubber(),
                onHorizontalDragCancel: _clearScrubber,
                onTapDown: (TapDownDetails d) => _updateScrubber(
                    d.localPosition.dx, constraints.maxWidth, data),
                onTapUp: (_) => _clearScrubber(),
                onTapCancel: _clearScrubber,
                child: Stack(children: <Widget>[
                  AstrGraphPulse(
                      builder: (BuildContext context, double pulse) =>
                          CustomPaint(
                              size:
                                  Size(constraints.maxWidth, AstrGraph.height),
                              painter: VisibilityGraphPainter(
                                  data: data,
                                  scrubberPosition: _scrubberPosition,
                                  startTime: data.objectCurve.first.time,
                                  endTime: data.objectCurve.last.time,
                                  currentTime: DateTime.now(),
                                  tone: widget.tone,
                                  pulse: pulse,
                                  cloudCoverData: clouds))),
                  if (_scrubberPosition >= 0 &&
                      _scrubbedTime != null &&
                      _scrubbedAltitude != null)
                    Positioned(
                        left: (_scrubberPosition * constraints.maxWidth).clamp(
                            0,
                            math.max(0, constraints.maxWidth - AstrSpace.f144)),
                        top: AstrSpace.f8,
                        child: AstrGraphTooltip(
                            title: DateFormat.Hm().format(_scrubbedTime!),
                            value:
                                'Alt: ${_scrubbedAltitude!.toStringAsFixed(1)}°',
                            tone: widget.tone)),
                ])),
      );

  List<String> _buildTimeLabels(DateTime start, DateTime end) => <String>[
        for (int i = 0; i <= axisIntervals; i++)
          DateFormat.j().format(start.add(Duration(
              milliseconds:
                  (end.difference(start).inMilliseconds * i / axisIntervals)
                      .round()))),
      ];
}
