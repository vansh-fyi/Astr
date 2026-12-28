import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'astr_colors.dart';
import 'astr_glass.dart';
import 'astr_layout.dart';
import 'astr_opacity.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';
import 'astr_time.dart';
import 'astr_type.dart';
import 'astr_widgets.dart' show AstrSpinner;

/// Value-for-value GRAPH mapping in website/src/components/app/tokens.ts.
abstract final class AstrGraphColors {
  /// GRAPH ink/cloud and the moon-rise label in app-graphs.tsx.
  static const int lightStop = 50;

  /// GRAPH moonLine in tokens.ts.
  static const int lineStop = 200;

  /// GRAPH moon and axis labels in app-graphs.tsx.
  static const int secondaryStop = 300;

  /// GRAPH rise/now/prime in tokens.ts.
  static const int markerStop = 400;
  static final Color cloud = AstrColors.spaceGrey[lightStop]!;
  static final Color ink = AstrColors.spaceGrey[lightStop]!;
  static final Color moon = AstrColors.deepSpace[secondaryStop]!;
  static final Color moonLine = AstrColors.deepSpace[lineStop]!;
  static final Color rise = AstrColors.auroraPink[markerStop]!;
  static final Color now = AstrColors.sodiumAirglow[markerStop]!;
  static final Color prime = AstrColors.auroraGreen[markerStop]!;
  static final Color axis = AstrColors.spaceGrey[secondaryStop]!;
  static final Color riseText = AstrColors.deepSpace[lightStop]!;
}

/// Shared geometry and painting from app-graphs.tsx and app-object-graph.tsx.
/// Helpers draw caller data; they never infer astronomical or weather values.
abstract final class AstrGraph {
  static const double height = AstrSpace.f144 + AstrSpace.f89;
  static const double compactHeight = AstrSpace.f144 + AstrSpace.f34;
  static const double labelBand = AstrSpace.f34;
  static const double nowTop = AstrSpace.f89 - AstrSpace.f8;

  /// Moon-rise label row in app-graphs.tsx and app-object-graph.tsx.
  static const double cloudLabelRow = 0.75;

  /// Conditions graph NowMarker top in app-graphs.tsx.
  static const double nowRow = 0.35;

  /// objY's altitude share in app-object-graph.tsx.
  static const double altitudeShare = 0.7;

  /// Cubic control-point multiplier in both web smooth functions.
  static const double tension = 0.2;

  /// Grid subdivisions in app-graphs.tsx.
  static const int gridRows = 4;
  static const int gridColumns = 4;

  /// .app-pulse start/end scale in app-ui.css.
  static const double pulseMin = 0.7;
  static const double pulseMax = 1.9;

  /// .app-pulse's repeat period in app-ui.css: step f144, one period P of an
  /// ambient loop (a single pulse has no partners, so no 2P or 4P).
  static const Duration pulsePeriod = AstrTime.f144;

  /// Where the pulse peaks in its period: the 55 percent keyframe of
  /// `app-pulse`, which grows to [pulseMax] and fades out, then returns.
  static const double pulsePeak = 0.55;

  /// The pulse fraction (0 at rest size and full strength, 1 at [pulseMax]
  /// and gone) for [t], the repeat position from 0 to 1. Each of the two
  /// keyframe spans eases on the in-out orbit curve, as the web applies
  /// `--ease-orbit-in-out` between keyframes.
  static double pulseFraction(double t) {
    if (t < pulsePeak) {
      return AstrCurves.orbitInOut.transform(t / pulsePeak);
    }
    return 1 - AstrCurves.orbitInOut.transform((t - pulsePeak) / (1 - pulsePeak));
  }

  static Path smooth(List<Offset> points) {
    final Path path = Path();
    if (points.isEmpty) return path;
    path.moveTo(points.first.dx, points.first.dy);
    for (int i = 0; i < points.length - 1; i++) {
      final Offset before = points[math.max(0, i - 1)];
      final Offset from = points[i];
      final Offset to = points[i + 1];
      final Offset after = points[math.min(points.length - 1, i + 2)];
      final Offset c1 = from + (to - before) * tension;
      final Offset c2 = to - (after - from) * tension;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, to.dx, to.dy);
    }
    return path;
  }

  static Path smoothArea(List<Offset> points, double baseline) {
    if (points.isEmpty) return Path();
    return smooth(points)
      ..lineTo(points.last.dx, baseline)
      ..lineTo(points.first.dx, baseline)
      ..close();
  }

  static void paintGrid(Canvas canvas, Size plot) {
    final Paint paint = Paint()
      ..color = AstrGraphColors.ink.withValues(alpha: Mag.m6)
      ..strokeWidth = AstrSize.hairline;
    for (int i = 1; i < gridRows; i++) {
      final double y = plot.height * i / gridRows;
      canvas.drawLine(Offset(0, y), Offset(plot.width, y), paint);
    }
    for (int i = 1; i <= gridColumns; i++) {
      final double x = plot.width * i / gridColumns;
      canvas.drawLine(Offset(x, 0), Offset(x, plot.height), paint);
    }
  }

  static TextPainter _pillText(String text, FontWeight weight, Color color) =>
      TextPainter(
          text: TextSpan(
              text: text,
              style: AstrText.micro.copyWith(fontWeight: weight, color: color)),
          textDirection: TextDirection.ltr)
        ..layout();

  /// graph-pill.tsx padding and height; tracking/weight follow the type system.
  static double pillWidth(String text, {FontWeight weight = FontWeight.w500}) =>
      _pillText(text, weight, AstrGraphColors.ink).width + AstrSpace.f8 * 2;

  static void paintPill(Canvas canvas,
      {required Offset leftCentre,
      required String text,
      required Color textColor,
      required Color fill,
      required Color stroke,
      FontWeight weight = FontWeight.w500,
      double radius = AstrRadius.f5}) {
    final TextPainter label = _pillText(text, weight, textColor);
    final Rect rect = Rect.fromLTWH(
        leftCentre.dx,
        leftCentre.dy - AstrSpace.f21 / 2,
        label.width + AstrSpace.f8 * 2,
        AstrSpace.f21);
    final RRect pill = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas
      ..drawRRect(pill, Paint()..color = fill)
      ..drawRRect(
          pill,
          Paint()
            ..color = stroke
            ..style = PaintingStyle.stroke
            ..strokeWidth = AstrSize.hairline);
    label.paint(canvas,
        Offset(rect.left + AstrSpace.f8, leftCentre.dy - label.height / 2));
  }

  /// NowMarker's glow stroke, pulse, core dot and NOW label in app-graphs.tsx.
  static void paintNowMarker(Canvas canvas,
      {required double x,
      required double top,
      required double bottom,
      double pulse = 0}) {
    if (bottom <= top) return;
    final Rect glow =
        Rect.fromLTRB(x - AstrSpace.f2, top, x + AstrSpace.f2, bottom);
    final Shader gradient = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          AstrGraphColors.now.withValues(alpha: Mag.m1),
          AstrGraphColors.now.withValues(alpha: Mag.m10)
        ]).createShader(glow);
    canvas
      ..drawRect(
          glow,
          Paint()
            ..shader = gradient
            ..maskFilter =
                const MaskFilter.blur(BlurStyle.normal, AstrSpace.f3))
      ..drawRect(
          Rect.fromLTRB(x - AstrSize.hairline / 2, top,
              x + AstrSize.hairline / 2, bottom),
          Paint()..shader = gradient);
    final double fraction = pulse.clamp(0, 1);
    canvas
      ..drawCircle(
          Offset(x, top),
          AstrSpace.f8 * (pulseMin + (pulseMax - pulseMin) * fraction),
          Paint()
            ..color =
                AstrGraphColors.now.withValues(alpha: Mag.m2 * (1 - fraction)))
      ..drawCircle(
          Offset(x, top), AstrSpace.f3, Paint()..color = AstrGraphColors.now);
    paintPill(canvas,
        leftCentre: Offset(x + AstrSpace.f13, top),
        text: 'NOW',
        weight: FontWeight.w700,
        textColor: AstrGraphColors.now,
        fill: AstrGraphColors.now.withValues(alpha: Mag.m5),
        stroke: AstrGraphColors.now.withValues(alpha: Mag.m3));
  }

  /// Moon-rise group in app-graphs.tsx, including its f5 label-row offset.
  static void paintMoonRise(Canvas canvas,
      {required double x, required double labelY, required double bottom}) {
    canvas.drawLine(
        Offset(x, bottom),
        Offset(x, labelY + AstrSpace.f8),
        Paint()
          ..color = AstrGraphColors.moonLine.withValues(alpha: Mag.m2)
          ..strokeWidth = AstrSize.hairline);
    final Offset centre = Offset(x, labelY + AstrSpace.f5);
    canvas
      ..drawCircle(centre, AstrSpace.f8,
          Paint()..color = AstrGraphColors.rise.withValues(alpha: Mag.m3))
      ..drawCircle(centre, AstrSpace.f3, Paint()..color = AstrGraphColors.rise);
    paintPill(canvas,
        leftCentre: Offset(x + AstrSpace.f13, centre.dy),
        text: 'MOON RISE',
        textColor: AstrGraphColors.riseText,
        fill: AstrGraphColors.moon.withValues(alpha: Mag.m4),
        stroke: AstrGraphColors.moonLine.withValues(alpha: Mag.m3));
  }

  /// Prime gradient and pill in AppConditionsGraph.
  static void paintPrimeView(Canvas canvas,
      {required double start,
      required double end,
      required double plotHeight,
      required double width}) {
    if (end <= start || plotHeight <= 0 || width <= 0) return;
    final Rect band = Rect.fromLTRB(start, 0, end, plotHeight);
    canvas.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                AstrGraphColors.prime.withValues(alpha: Mag.m5),
                AstrGraphColors.prime.withValues(alpha: Mag.m8)
              ]).createShader(band));
    final double minimum = math.min(AstrSpace.f55, width / 2);
    final double middle = ((start + end) / 2)
        .clamp(minimum, math.max(minimum, width - AstrSpace.f55));
    paintPill(canvas,
        leftCentre: Offset(middle - pillWidth('PRIME VIEW') / 2,
            AstrSpace.f8 + AstrSpace.f21 / 2),
        text: 'PRIME VIEW',
        radius: AstrRadius.f21,
        textColor: AstrGraphColors.prime,
        fill: AstrGraphColors.prime.withValues(alpha: Mag.m5),
        stroke: AstrGraphColors.prime.withValues(alpha: Mag.m3));
  }

  static void paintTimeLabels(Canvas canvas, Size plot, List<String> labels,
      {int? emphasise}) {
    for (int i = 0; i < labels.length; i++) {
      final TextPainter label = TextPainter(
          text: TextSpan(
              text: labels[i],
              style: AstrText.labelSm.copyWith(
                  color: i == emphasise
                      ? AstrGraphColors.ink
                      : AstrGraphColors.axis,
                  fontWeight:
                      i == emphasise ? FontWeight.w700 : FontWeight.w500)),
          textDirection: TextDirection.ltr)
        ..layout();
      final double x =
          labels.length == 1 ? 0 : plot.width * i / (labels.length - 1);
      // The first and last labels sit f8 inside the plot: the frame's rounded corner would clip a label that
      // starts or ends on its edge.
      final double left = i == 0
          ? x + AstrSpace.f8
          : i == labels.length - 1
              ? x - label.width - AstrSpace.f8
              : x - label.width / 2;
      label.paint(
          canvas, Offset(left, plot.height + AstrSpace.f21 - label.height / 2));
    }
  }
}

/// .app-pulse in app-ui.css. Reduced motion starts no ticker and passes zero.
class AstrGraphPulse extends StatefulWidget {
  const AstrGraphPulse({super.key, required this.builder});
  final Widget Function(BuildContext, double pulse) builder;
  @override
  State<AstrGraphPulse> createState() => _AstrGraphPulseState();
}

class _AstrGraphPulseState extends State<AstrGraphPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _still = true;
  @override
  void initState() {
    super.initState();
    _controller =
        AnimationController(vsync: this, duration: AstrGraph.pulsePeriod);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_still) {
      _controller
        ..stop()
        ..value = 0;
    } else {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? child) =>
          widget.builder(
              context, _still ? 0 : AstrGraph.pulseFraction(_controller.value)));
}

enum AstrLegendKind { cloud, moon, prime, now, rise, object }

class AstrLegendItem {
  const AstrLegendItem({required this.label, required this.kind});
  final String label;
  final AstrLegendKind kind;
}

/// AppLegend/legendColor in app-graphs.tsx; words retain meaning in red mode.
class AstrLegend extends StatelessWidget {
  const AstrLegend(
      {super.key, required this.items, this.objectTone = AstrTone.deepSpace});
  final List<AstrLegendItem> items;
  final AstrTone objectTone;
  static Color colorOf(AstrLegendKind kind,
          {AstrTone objectTone = AstrTone.deepSpace}) =>
      switch (kind) {
        AstrLegendKind.cloud => AstrGraphColors.cloud.withValues(alpha: Mag.m3),
        AstrLegendKind.moon => AstrGraphColors.moonLine,
        AstrLegendKind.prime => AstrGraphColors.prime,
        AstrLegendKind.now => AstrGraphColors.now,
        AstrLegendKind.rise => AstrGraphColors.rise,
        AstrLegendKind.object => objectTone.color,
      };
  @override
  Widget build(BuildContext context) {
    // .app-og-head .app-legend: in a graph head the items share the title's
    // row, 13 apart and right-aligned; only large text wraps them.
    final bool inHead =
        context.findAncestorWidgetOfExactType<AstrGraphHead>() != null;
    return Wrap(
        spacing: inHead ? AstrSpace.f13 : AstrSpace.f21,
        runSpacing: AstrSpace.f8,
        alignment: inHead ? WrapAlignment.end : WrapAlignment.start,
        children: <Widget>[
          for (final AstrLegendItem item in items)
            Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AstrSpace.f8,
                children: <Widget>[
                  Container(
                      width: AstrSpace.f8,
                      height: AstrSpace.f8,
                      decoration: ShapeDecoration(
                          color: colorOf(item.kind, objectTone: objectTone),
                          shape: const CircleBorder())),
                  Flexible(child: Text(item.label, style: AstrText.labelSm))
                ])
        ]);
  }
}

/// .app-og-head in app-ui.css: the title keeps its width, up to half the
/// row, and the legend takes the rest of the same row, right-aligned.
class AstrGraphHead extends StatelessWidget {
  const AstrGraphHead({super.key, required this.title, required this.legend});
  final String title;
  final Widget legend;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(
          vertical: AstrSpace.f8, horizontal: AstrSpace.f13),
      // The title keeps its own width up to half the row, so large text
      // wraps it rather than pushing the legend off the row.
      child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints row) => Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  spacing: AstrSpace.f8,
                  children: <Widget>[
                    ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: row.maxWidth / 2),
                        child: Text(title,
                            style: AstrType.style(1, fontFamily: 'Satoshi')
                                .copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AstrRoles.text))),
                    Flexible(
                        child: Align(
                            alignment: Alignment.centerRight, child: legend))
                  ])));
}

/// .app-og-plot in app-ui.css; wash from AppObjectGraph's inline gradient.
class AstrGraphFrame extends StatelessWidget {
  const AstrGraphFrame(
      {super.key,
      required this.child,
      this.height = AstrGraph.height,
      this.wash});
  final Widget child;
  final double height;
  final AstrTone? wash;
  @override
  Widget build(BuildContext context) => ClipRRect(
      borderRadius: BorderRadius.circular(AstrRadius.f21),
      child: SizedBox(
          height: height,
          child: DecoratedBox(
              decoration: BoxDecoration(
                  color: AstrRoles.text.withValues(alpha: Mag.m6),
                  border: Border.all(color: AstrRoles.hairStrong),
                  borderRadius: BorderRadius.circular(AstrRadius.f21),
                  gradient: wash == null
                      ? null
                      : LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: <Color>[
                              wash!.color.withValues(alpha: Mag.m5),
                              wash!.color.withValues(alpha: 0)
                            ])),
              child: child)));
}

/// AppGraphEmpty in app-graphs.tsx: the plot of a graph whose required data
/// is missing, so the graph keeps its place and shape. The shared grid and the
/// time label slots, each `--:--`, at [height] with the [AstrGraph.labelBand]
/// reserved; nothing in it is a value, so it says nothing to assistive
/// technology. While [loading], the shared spinner sits in the middle of the
/// plot and announces loading once (.app-graph-wait). Why the plot is empty is
/// said once, in the info pill under the graph.
class AstrGraphEmpty extends StatelessWidget {
  const AstrGraphEmpty(
      {super.key, this.loading = false, this.height = AstrGraph.height});
  final bool loading;
  final double height;
  @override
  Widget build(BuildContext context) => SizedBox(
      height: height,
      child: Stack(children: <Widget>[
        const Positioned.fill(
            child: ExcludeSemantics(
                child: CustomPaint(painter: _AstrGraphEmptyPainter()))),
        if (loading)
          const Positioned.fill(
              bottom: AstrGraph.labelBand,
              child: Center(child: AstrSpinner())),
      ]));
}

class _AstrGraphEmptyPainter extends CustomPainter {
  const _AstrGraphEmptyPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final Size plot =
        Size(size.width, math.max(0, size.height - AstrGraph.labelBand));
    AstrGraph.paintGrid(canvas, plot);
    AstrGraph.paintTimeLabels(canvas, plot,
        List<String>.filled(AstrGraph.gridColumns + 1, '--:--'));
  }

  @override
  bool shouldRepaint(covariant _AstrGraphEmptyPainter old) => false;
}

/// .app-og-axis in app-ui.css.
class AstrGraphAxis extends StatelessWidget {
  const AstrGraphAxis({super.key, required this.labels});
  final List<String> labels;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(
          left: AstrSpace.f13, top: AstrSpace.f8, right: AstrSpace.f13),
      child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            for (final String label in labels)
              Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AstrText.labelMd.copyWith(color: AstrRoles.muted)))
          ]));
}

/// .app-og-tip in app-ui.css.
class AstrGraphTooltip extends StatelessWidget {
  const AstrGraphTooltip(
      {super.key,
      required this.title,
      required this.value,
      required this.tone});
  final String title;
  final String value;
  final AstrTone tone;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(AstrSpace.f8),
      decoration: BoxDecoration(
          color: AstrRoles.fill,
          borderRadius: BorderRadius.circular(AstrRadius.f8),
          border: Border.all(color: AstrRoles.hairStrong)),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AstrSpace.f2,
          children: <Widget>[
            Text(title,
                style: AstrText.labelMd.copyWith(fontWeight: FontWeight.w700)),
            Text(value, style: AstrText.labelMd.copyWith(color: tone.color))
          ]));
}

/// One sky path or pass, in time order. The whole plot is an adjustable time control.
class AstrPassGraph extends StatelessWidget {
  const AstrPassGraph({
    super.key,
    required this.altitudes,
    required this.index,
    required this.labelForIndex,
    required this.onChanged,
    this.wholeSky = false,
    this.nowIndex,
  })  : assert(altitudes.length > 1, 'A path needs at least two samples'),
        assert(
            nowIndex == null || (nowIndex >= 0 && nowIndex < altitudes.length),
            'The present must be inside the plot'),
        assert(index >= 0 && index < altitudes.length,
            'Select an available sample');

  final List<double> altitudes;
  final int index;
  final bool wholeSky;
  final int? nowIndex;
  final String Function(int) labelForIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final Color clear = AstrGraphColors.ink.withValues(alpha: 0);
    return AstrGraphFrame(
      height: AstrSpace.f89,
      child: SizedBox.expand(
          child: CustomPaint(
        painter: _AstrPassPainter(altitudes, index, nowIndex, wholeSky: wholeSky),
        child: Semantics(
          label: wholeSky ? 'Sky path time' : 'Pass time',
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackShape: const RectangularSliderTrackShape(),
                trackHeight: 0,
                thumbShape: SliderComponentShape.noThumb,
                overlayShape:
                    const RoundSliderOverlayShape(overlayRadius: AstrSpace.f13),
                overlayColor:
                    AstrGraphColors.moonLine.withValues(alpha: Mag.m2),
                activeTickMarkColor: clear,
                inactiveTickMarkColor: clear,
                showValueIndicator: ShowValueIndicator.never,
              ),
              child: Slider(
                max: (altitudes.length - 1).toDouble(),
                divisions: altitudes.length - 1,
                value: index.toDouble(),
                semanticFormatterCallback: (double value) =>
                    labelForIndex(value.round()),
                onChanged: (double value) => onChanged(value.round()),
              ),
            ),
          ),
        ),
      )),
    );
  }
}

class _AstrPassPainter extends CustomPainter {
  const _AstrPassPainter(
      this.altitudes, this.index, this.nowIndex, {required this.wholeSky});
  final List<double> altitudes;
  final int index;
  final bool wholeSky;
  final int? nowIndex;

  @override
  void paint(Canvas canvas, Size size) {
    AstrGraph.paintGrid(canvas, size);
    final Rect plot = (Offset.zero & size).deflate(AstrSpace.f13);
    final double floor = wholeSky ? -90 : 0;
    Offset sample(int i) => Offset(
          plot.left + plot.width * i / (altitudes.length - 1),
          plot.bottom -
              plot.height *
                  (altitudes[i].clamp(floor, 90) - floor) /
                  (90 - floor),
        );
    if (wholeSky) {
      canvas.drawLine(
          Offset(0, plot.center.dy),
          Offset(size.width, plot.center.dy),
          Paint()
            ..color = AstrGraphColors.ink.withValues(alpha: Mag.m2)
            ..strokeWidth = AstrSpace.f1);
    }
    if (nowIndex case final int current) {
      canvas.drawCircle(
          sample(current),
          AstrSpace.f5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = AstrSpace.f2
            ..color = AstrGraphColors.ink);
    }
    final Offset selected = sample(index);
    final Paint line = Paint()
      ..style = PaintingStyle.stroke
      ..color = AstrGraphColors.moonLine
      ..strokeWidth = AstrSpace.f2;
    canvas
      ..drawPath(
          Path()
            ..addPolygon(
                List<Offset>.generate(altitudes.length, sample), false),
          line)
      ..drawLine(
          Offset(selected.dx, 0),
          Offset(selected.dx, size.height),
          line
            ..strokeWidth = AstrSpace.f1
            ..color = AstrGraphColors.ink.withValues(alpha: Mag.m2))
      ..drawCircle(
          selected, AstrSpace.f5, Paint()..color = AstrGraphColors.ink);
  }

  @override
  bool shouldRepaint(_AstrPassPainter oldDelegate) =>
      oldDelegate.index != index ||
      oldDelegate.altitudes != altitudes ||
      oldDelegate.wholeSky != wholeSky ||
      oldDelegate.nowIndex != nowIndex;
}
