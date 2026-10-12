import 'dart:ui' show PathMetric;

import 'package:astr/core/design/astr_colors.dart';
import 'package:astr/core/design/astr_graph.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('GRAPH colour mapping matches the website', () {
    expect(AstrGraphColors.cloud, AstrColors.spaceGrey[50]);
    expect(AstrGraphColors.ink, AstrColors.spaceGrey[50]);
    expect(AstrGraphColors.moon, AstrColors.deepSpace[300]);
    expect(AstrGraphColors.moonLine, AstrColors.deepSpace[200]);
    expect(AstrGraphColors.rise, AstrColors.auroraPink[400]);
    expect(AstrGraphColors.now, AstrColors.sodiumAirglow[400]);
    expect(AstrGraphColors.prime, AstrColors.auroraGreen[400]);
    expect(AstrGraphColors.axis, AstrColors.spaceGrey[300]);
    expect(AstrGraphColors.riseText, AstrColors.deepSpace[50]);
  });
  testWidgets('pill width measures text with 8 padding either side', (WidgetTester tester) async {
    final TextPainter text = TextPainter(text: TextSpan(text: 'NOW', style: AstrText.micro), textDirection: TextDirection.ltr)..layout();
    expect(AstrGraph.pillWidth('NOW'), closeTo(text.width + AstrSpace.f8 * 2, 0.001));
  });
  test('smooth follows the website 0.2 tension control points', () {
    const List<Offset> points = <Offset>[Offset(0, 20), Offset(10, 0), Offset(20, 20)];
    final Path expected = Path()..moveTo(0, 20)..cubicTo(2, 16, 6, 0, 10, 0)..cubicTo(14, 0, 18, 16, 20, 20);
    final Path actual = AstrGraph.smooth(points);
    final PathMetric want = expected.computeMetrics().single;
    final PathMetric got = actual.computeMetrics().single;
    expect(got.length, closeTo(want.length, 0.001));
    for (final double fraction in <double>[0, 0.25, 0.5, 0.75, 1]) {
      expect((got.getTangentForOffset(got.length * fraction)!.position - want.getTangentForOffset(want.length * fraction)!.position).distance, lessThan(0.001));
    }
  });
  test('smoothArea closes to its baseline', () {
    final Path path = AstrGraph.smoothArea(const <Offset>[Offset(0, 20), Offset(10, 0), Offset(20, 20)], 34);
    expect(path.computeMetrics().single.isClosed, isTrue);
    expect(path.contains(const Offset(10, 30)), isTrue);
    expect(path.contains(const Offset(10, 40)), isFalse);
    expect(AstrGraph.smooth(const <Offset>[]).computeMetrics(), isEmpty);
  });
}
