import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_graph.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/catalog/domain/entities/time_range.dart';
import 'package:astr/features/catalog/domain/entities/visibility_graph_data.dart';
import 'package:astr/features/catalog/presentation/widgets/visibility_graph_painter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';

@GenerateNiceMocks(<MockSpec<Canvas>>[MockSpec<Canvas>()])
import 'visibility_graph_painter_test.mocks.dart';

void main() {
  final DateTime start = DateTime(2025, 12, 3, 18);
  final DateTime end = DateTime(2025, 12, 4, 6);
  final VisibilityGraphData data =
      VisibilityGraphData(objectCurve: <GraphPoint>[
    GraphPoint(time: start, value: 0),
    GraphPoint(time: start.add(const Duration(hours: 6)), value: 90),
    GraphPoint(time: end, value: 0),
  ], moonCurve: const <GraphPoint>[], optimalWindows: const <TimeRange>[]);
  VisibilityGraphPainter painter(
          {DateTime? now,
          AstrTone tone = AstrTone.deepSpace,
          double pulse = 0,
          VisibilityGraphData? curve}) =>
      VisibilityGraphPainter(
          data: curve ?? data,
          scrubberPosition: -1,
          startTime: start,
          endTime: end,
          currentTime: now ?? start.add(const Duration(hours: 3)),
          tone: tone,
          pulse: pulse);

  test('current position is interpolated at the expected coordinates', () {
    final MockCanvas canvas = MockCanvas();
    painter().paint(canvas, const Size(400, 200));
    verify(canvas.drawCircle(const Offset(100, 130), AstrSpace.f8, any))
        .called(1);
    verify(canvas.drawCircle(const Offset(100, 130), AstrSpace.f5, any))
        .called(2);
  });
  test('object curve uses its named tone and f3/f5 strokes', () {
    final MockCanvas canvas = MockCanvas();
    painter(tone: AstrTone.oxygenAirglow).paint(canvas, const Size(400, 200));
    final List<Paint> paints =
        verify(canvas.drawPath(any, captureAny)).captured.cast<Paint>();
    expect(
        paints.where((Paint p) =>
            p.strokeWidth == AstrSpace.f3 &&
            p.color.toARGB32() == AstrTone.oxygenAirglow.color.toARGB32()),
        isNotEmpty);
    expect(
        paints.where((Paint p) =>
            p.strokeWidth == AstrSpace.f5 &&
            p.color.toARGB32() == AstrTone.oxygenAirglow.color.toARGB32() &&
            p.maskFilter != null),
        isNotEmpty);
    final List<Paint> circles = verify(
            canvas.drawCircle(const Offset(100, 130), AstrSpace.f5, captureAny))
        .captured
        .cast<Paint>();
    expect(
        circles.any((Paint p) =>
            p.style == PaintingStyle.fill &&
            p.color.toARGB32() == AstrGraphColors.ink.toARGB32()),
        isTrue);
    expect(
        circles.any((Paint p) =>
            p.style == PaintingStyle.stroke &&
            p.strokeWidth == AstrSpace.f3 &&
            p.color.toARGB32() == AstrTone.oxygenAirglow.color.toARGB32()),
        isTrue);
  });
  test('outside the window there is no current-position indicator', () {
    final MockCanvas canvas = MockCanvas();
    painter(now: start.subtract(const Duration(hours: 1)))
        .paint(canvas, const Size(400, 200));
    verifyNever(canvas.drawCircle(
        argThat(predicate<Offset>((Offset p) => p.dx < 0)), any, any));
  });
  test('missing cloud data draws no fabricated path', () {
    final MockCanvas canvas = MockCanvas();
    painter(
            curve: const VisibilityGraphData(
                objectCurve: <GraphPoint>[],
                moonCurve: <GraphPoint>[],
                optimalWindows: <TimeRange>[]),
            now: start.subtract(const Duration(hours: 1)))
        .paint(canvas, const Size(400, 200));
    verifyNever(canvas.drawPath(any, any));
  });

  test(
      'draws the certified rise at its exact time before geometric altitude reaches zero',
      () {
    final DateTime rise =
        start.add(const Duration(hours: 3, seconds: 47, microseconds: 25));
    final AstronomyCrossing marker =
        AstronomyCrossing(AstronomyCrossingKind.rise, rise);
    const AstronomyEventIndeterminate missing =
        AstronomyEventIndeterminate(AstronomyEventUncertainty.invalidSample);
    final AstronomyComputed<DailyAstronomyEvents> day =
        AstronomyComputed<DailyAstronomyEvents>(
      DailyAstronomyEvents(
        startUtc: start,
        endUtc: end,
        crossings: <AstronomyCrossing>[marker],
        rise: AstronomyEventCrossings(<AstronomyCrossing>[marker]),
        set: missing,
        limitation: missing,
      ),
      const AstronomyProvenance(
        kernelSha256: 'fixture',
        timeSource: 'fixture',
        frame: 'fixture',
        targetIdentity: AstronomyTargetIdentity.bodyCentre,
        targetNaifId: 301,
      ),
    );
    final MockCanvas canvas = MockCanvas();
    final double x = rise.difference(start).inMicroseconds /
        end.difference(start).inMicroseconds *
        400;
    const double row = 200 * AstrGraph.cloudLabelRow;
    final VisibilityGraphData graph = data.withLayers(
        moonLayer: AstronomyComputed<List<GraphPoint>>(<GraphPoint>[
          GraphPoint(time: start, value: 0),
          GraphPoint(time: start.add(const Duration(hours: 6)), value: 45),
        ], day.provenance),
        moonDays: <VisibilityEventLayer>[
      VisibilityEventLayer(rise, day, <AstronomyCrossing>[marker]),
    ]);
    painter(curve: graph, now: start.subtract(const Duration(hours: 1)))
        .paint(canvas, const Size(400, 200));
    verify(canvas.drawLine(Offset(x, 200), Offset(x, row + AstrSpace.f8), any))
        .called(1);
    verifyNever(canvas.drawLine(
        const Offset(0, 200), Offset(0, row + AstrSpace.f8), any));
  });
  test('tone and pulse changes trigger repaint', () {
    expect(painter(tone: AstrTone.auroraPink).shouldRepaint(painter()), isTrue);
    expect(painter(pulse: 0.5).shouldRepaint(painter()), isTrue);
    expect(painter().shouldRepaint(painter()), isFalse);
  });
}
