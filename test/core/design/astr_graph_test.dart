import 'dart:io' show File;
import 'dart:typed_data' show ByteData;
import 'dart:ui' show PathMetric;

import 'package:astr/core/design/astr_colors.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_graph.dart';
import 'package:astr/core/design/astr_opacity.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_time.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget host(Widget child, {bool still = false}) => MaterialApp(
      home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Scaffold(body: child)));
  testWidgets('legend names every layer and maps swatches to the graph',
      (WidgetTester tester) async {
    await tester.pumpWidget(host(AstrLegend(items: <AstrLegendItem>[
      for (final AstrLegendKind kind in AstrLegendKind.values)
        AstrLegendItem(label: kind.name.toUpperCase(), kind: kind),
    ], objectTone: AstrTone.oxygenAirglow)));
    for (final AstrLegendKind kind in AstrLegendKind.values) {
      expect(find.text(kind.name.toUpperCase()), findsOneWidget);
    }
    expect(AstrLegend.colorOf(AstrLegendKind.cloud),
        AstrGraphColors.cloud.withValues(alpha: Mag.m3));
    expect(AstrLegend.colorOf(AstrLegendKind.moon), AstrGraphColors.moonLine);
    expect(AstrLegend.colorOf(AstrLegendKind.prime), AstrGraphColors.prime);
    expect(AstrLegend.colorOf(AstrLegendKind.now), AstrGraphColors.now);
    expect(AstrLegend.colorOf(AstrLegendKind.rise), AstrGraphColors.rise);
    expect(
        AstrLegend.colorOf(AstrLegendKind.object,
            objectTone: AstrTone.oxygenAirglow),
        AstrTone.oxygenAirglow.color);
  });
  testWidgets(
      'pulse repeats over f144, stops for reduced motion and disposes',
      (WidgetTester tester) async {
    double value = -1;
    Widget pulse({bool still = false}) =>
        host(AstrGraphPulse(builder: (BuildContext context, double p) {
          value = p;
          return const SizedBox.shrink();
        }), still: still);
    expect(AstrGraph.pulsePeriod, AstrTime.f144);
    await tester.pumpWidget(pulse());
    expect(value, 0);
    // It peaks at the 55 percent keyframe, eased on the in-out orbit curve
    // either side, and is back at rest at the end of the period.
    await tester.pump(AstrTime.f144 * AstrGraph.pulsePeak ~/ 2);
    expect(value, closeTo(AstrCurves.orbitInOut.transform(0.5), 0.02));
    await tester.pump(AstrTime.f144 * AstrGraph.pulsePeak ~/ 2);
    expect(value, closeTo(1, 0.01));
    await tester.pump(AstrTime.f144 * (1 - AstrGraph.pulsePeak) ~/ 2);
    expect(value, closeTo(0.5, 0.02));
    await tester.pump(AstrTime.f144 * (1 - AstrGraph.pulsePeak) ~/ 2);
    expect(value, closeTo(0, 0.01));
    // The loop repeats: a whole period on, it is at the same place.
    await tester.pump(AstrTime.f144 ~/ 2);
    final double half = value;
    await tester.pump(AstrTime.f144);
    expect(value, closeTo(half, 0.02));
    await tester.pumpWidget(pulse(still: true));
    await tester.pump();
    expect(value, 0);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
  test('the pulse fraction is 0 at rest, 1 at the peak and eased between', () {
    expect(AstrGraph.pulseFraction(0), 0);
    expect(AstrGraph.pulseFraction(AstrGraph.pulsePeak), closeTo(1, 1e-9));
    expect(AstrGraph.pulseFraction(1), closeTo(0, 1e-9));
    expect(AstrGraph.pulseFraction(AstrGraph.pulsePeak / 2),
        closeTo(AstrCurves.orbitInOut.transform(0.5), 1e-9));
    // Slow at both ends: well under a straight line a tenth of the way in.
    expect(AstrGraph.pulseFraction(AstrGraph.pulsePeak / 10), lessThan(0.1));
  });
  testWidgets('frame is clipped, token-sized plain glass with optional wash',
      (WidgetTester tester) async {
    await tester.pumpWidget(host(const AstrGraphFrame(
        wash: AstrTone.auroraPink, child: SizedBox.expand())));
    final ClipRRect clip = tester.widget<ClipRRect>(find.byType(ClipRRect));
    expect(clip.borderRadius, BorderRadius.circular(AstrRadius.f21));
    final BoxDecoration box = tester
        .widget<DecoratedBox>(find.descendant(
            of: find.byType(AstrGraphFrame),
            matching: find.byType(DecoratedBox)))
        .decoration as BoxDecoration;
    expect(box.boxShadow, isNull);
    expect(box.color, AstrRoles.text.withValues(alpha: Mag.m6));
    expect((box.border! as Border).top.color, AstrRoles.hairStrong);
    expect((box.gradient! as LinearGradient).colors, <Color>[
      AstrTone.auroraPink.color.withValues(alpha: Mag.m5),
      AstrTone.auroraPink.color.withValues(alpha: 0)
    ]);
    expect(
        tester.getSize(find.byType(AstrGraphFrame)).height, AstrGraph.height);
  });
  testWidgets('axis and tooltip display named values with token text roles',
      (WidgetTester tester) async {
    await tester.pumpWidget(host(const Column(children: <Widget>[
      AstrGraphAxis(labels: <String>['18:00', '00:00', '06:00']),
      AstrGraphTooltip(
          title: '21:00', value: '34°', tone: AstrTone.auroraGreen),
      AstrGraphHead(title: 'Visibility', legend: Text('OBJECT')),
    ])));
    expect(tester.widget<Text>(find.text('00:00')).style,
        AstrText.labelMd.copyWith(color: AstrRoles.muted));
    expect(tester.widget<Text>(find.text('34°')).style!.color,
        AstrTone.auroraGreen.color);
    expect(find.text('Visibility'), findsOneWidget);
    expect(find.text('OBJECT'), findsOneWidget);
  });
  testWidgets('the head keeps the whole legend on the title row at phone width',
      (WidgetTester tester) async {
    // The real faces, so the widths are the phone's, not the test font's.
    await tester.runAsync(() async {
      for (final (String family, List<String> files) in <(String, List<String>)>[
        ('Inter', <String>['Inter-Regular', 'Inter-SemiBold']),
        ('Satoshi', <String>['Satoshi-Bold', 'Satoshi-Medium', 'Satoshi-Regular']),
      ]) {
        final FontLoader loader = FontLoader(family);
        for (final String file in files) {
          loader.addFont(Future<ByteData>.value(ByteData.sublistView(
              File('assets/fonts/$file.ttf').readAsBytesSync())));
        }
        await loader.load();
      }
    });
    // About a 390-wide phone's sheet content: its gutters and sheet padding.
    await tester.pumpWidget(host(const SizedBox(
        width: 326,
        child: AstrGraphHead(
            title: 'Visibility',
            legend: AstrLegend(items: <AstrLegendItem>[
              AstrLegendItem(label: 'OBJECT', kind: AstrLegendKind.object),
              AstrLegendItem(label: 'MOON', kind: AstrLegendKind.moon),
              AstrLegendItem(label: 'CLOUD', kind: AstrLegendKind.cloud),
            ])))));
    final double title = tester.getCenter(find.text('Visibility')).dy;
    for (final String label in <String>['OBJECT', 'MOON', 'CLOUD']) {
      expect(tester.getCenter(find.text(label)).dy, closeTo(title, 1), reason: label);
    }
    expect(tester.widget<Wrap>(find.byType(Wrap)).spacing, AstrSpace.f13);
  });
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
  testWidgets('pill width measures text with 8 padding either side',
      (WidgetTester tester) async {
    final TextPainter text = TextPainter(
        text: TextSpan(text: 'NOW', style: AstrText.micro),
        textDirection: TextDirection.ltr)
      ..layout();
    expect(AstrGraph.pillWidth('NOW'),
        closeTo(text.width + AstrSpace.f8 * 2, 0.001));
  });
  test('smooth follows the website 0.2 tension control points', () {
    const List<Offset> points = <Offset>[
      Offset(0, 20),
      Offset(10, 0),
      Offset(20, 20)
    ];
    final Path expected = Path()
      ..moveTo(0, 20)
      ..cubicTo(2, 16, 6, 0, 10, 0)
      ..cubicTo(14, 0, 18, 16, 20, 20);
    final Path actual = AstrGraph.smooth(points);
    final PathMetric want = expected.computeMetrics().single;
    final PathMetric got = actual.computeMetrics().single;
    expect(got.length, closeTo(want.length, 0.001));
    for (final double fraction in <double>[0, 0.25, 0.5, 0.75, 1]) {
      expect(
          (got.getTangentForOffset(got.length * fraction)!.position -
                  want.getTangentForOffset(want.length * fraction)!.position)
              .distance,
          lessThan(0.001));
    }
  });
  test('smoothArea closes to its baseline', () {
    final Path path = AstrGraph.smoothArea(
        const <Offset>[Offset(0, 20), Offset(10, 0), Offset(20, 20)], 34);
    expect(path.computeMetrics().single.isClosed, isTrue);
    expect(path.contains(const Offset(10, 30)), isTrue);
    expect(path.contains(const Offset(10, 40)), isFalse);
    expect(AstrGraph.smooth(const <Offset>[]).computeMetrics(), isEmpty);
  });

  testWidgets('the empty plot keeps the graph height, the grid and --:-- time slots, with the spinner only while loading',
      (WidgetTester tester) async {
    Future<void> pumpEmpty({required bool loading}) => tester.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Center(child: SizedBox(width: 400, child: AstrGraphFrame(child: AstrGraphEmpty(loading: loading)))))));
    await pumpEmpty(loading: false);
    expect(tester.getSize(find.byType(AstrGraphEmpty)), const Size(400, AstrGraph.height));
    expect(find.byType(AstrSpinner), findsNothing);
    final Finder plot = find.descendant(of: find.byType(AstrGraphEmpty), matching: find.byType(CustomPaint));
    // Three rows and four columns of grid lines, nothing else drawn as data.
    expect(plot, paints..line()..line()..line()..line()..line()..line()..line());
    expect(plot, isNot(paints..path()));
    // No words reach assistive technology from the plot.
    expect(tester.getSemantics(find.byType(AstrGraphEmpty)).label, isEmpty);

    await pumpEmpty(loading: true);
    expect(find.byType(AstrSpinner), findsOneWidget);
    expect(tester.getSize(find.byType(AstrGraphEmpty)).height, AstrGraph.height);
    // The spinner sits in the middle of the plot, above the label band.
    expect(tester.getCenter(find.byType(AstrSpinner)).dy,
        moreOrLessEquals(tester.getTopLeft(find.byType(AstrGraphEmpty)).dy + (AstrGraph.height - AstrGraph.labelBand) / 2));
  });
}
