import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import 'astr_colors.dart';
import 'astr_glass.dart';
import 'astr_layout.dart';
import 'astr_opacity.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';
import 'astr_time.dart';

/// What a card can show (`AppDataState`). Stale data is shown with its age;
/// loading and unavailable never show a value. Offline and stale are normal
/// states, not errors.
enum AstrDataState { data, stale, loading, unavailable }

/// The cloud bar's states (`state` on `AppCloudBar`).
enum AstrCloudBarState { data, loading, error }

/// The six US AQI categories (`aqiCategory` on the web), the one owner of the
/// band table, the labels, the tones and the standard's name. The bands are
/// AirNow's: Good 0 to 50, Moderate 51 to 100, Unhealthy for Sensitive Groups
/// 101 to 150, Unhealthy 151 to 200, Very Unhealthy 201 to 300 and Hazardous
/// 301 and above (see https://www.airnow.gov/aqi/aqi-basics/). It lives in the
/// design system because the mirrored design files cannot import from
/// `lib/features`.
///
/// The [tone] is supplementary: the number, the named [standard] and the
/// [label] (spoken) carry the meaning, so the tint survives the red overlay.
/// Tones are named by colour: aurora green, sodium airglow and oxygen airglow.
enum AstrAqiCategory {
  good,
  moderate,
  sensitive,
  unhealthy,
  veryUnhealthy,
  hazardous;

  /// The name of the standard, drawn in the badge and read in prose (D-01).
  static const String standard = 'US AQI';

  /// The category of a US AQI value; a value below 0 is [good].
  static AstrAqiCategory fromUsAqi(int value) {
    if (value <= 50) return AstrAqiCategory.good;
    if (value <= 100) return AstrAqiCategory.moderate;
    if (value <= 150) return AstrAqiCategory.sensitive;
    if (value <= 200) return AstrAqiCategory.unhealthy;
    if (value <= 300) return AstrAqiCategory.veryUnhealthy;
    return AstrAqiCategory.hazardous;
  }

  /// The full AirNow name.
  String get label => switch (this) {
        AstrAqiCategory.good => 'Good',
        AstrAqiCategory.moderate => 'Moderate',
        AstrAqiCategory.sensitive => 'Unhealthy for Sensitive Groups',
        AstrAqiCategory.unhealthy => 'Unhealthy',
        AstrAqiCategory.veryUnhealthy => 'Very Unhealthy',
        AstrAqiCategory.hazardous => 'Hazardous',
      };

  /// The tone of the badge, one of the three a toned [AstrPill] may carry
  /// besides deep space.
  AstrTone get tone => switch (this) {
        AstrAqiCategory.good => AstrTone.auroraGreen,
        AstrAqiCategory.moderate || AstrAqiCategory.sensitive => AstrTone.sodiumAirglow,
        AstrAqiCategory.unhealthy || AstrAqiCategory.veryUnhealthy || AstrAqiCategory.hazardous =>
          AstrTone.oxygenAirglow,
      };
}

/// The AQI foot of [AstrCloudBar] (`aqi` on `AppCloudBar`). Its [state] is its
/// own, independent of [AstrCloudBarState]: the foot reads the same in every
/// cloud state. [value] (US AQI, 0 to 500) is required for
/// [AstrDataState.data] and [AstrDataState.stale] and ignored otherwise.
@immutable
class AstrCloudAqi {
  const AstrCloudAqi({
    required this.state,
    this.value,
    this.note,
    this.onRetry,
    this.retryBusy = false,
  }) : assert(
          (state != AstrDataState.data && state != AstrDataState.stale) || value != null,
          'A data or stale AQI needs a value',
        );

  final AstrDataState state;

  /// US AQI, 0 to 500.
  final int? value;

  /// The one info pill under the badge (stale or unavailable); null draws
  /// none. Not drawn while loading.
  final String? note;

  /// The tiny Retry icon beside the note, only for a recoverable failure;
  /// null draws no Retry. Shown only with the note.
  final VoidCallback? onRetry;

  /// The Retry is running: the foot draws exactly its loading form, with no
  /// note and no Retry, so it cannot be pressed twice.
  final bool retryBusy;
}

/// The shape of the loading mark (`shape` on `AppSpinner`).
enum AstrSpinnerShape {
  /// The ordinary loading mark: a 13 ring with a gap.
  ring,

  /// The logo loader (`logo` on `AppSpinner`): the mark itself, rising,
  /// settling and turning, with no container. It is the loader shown over the
  /// dimmed screen when startup hands over to Home. The mark is the image
  /// given as `logo`, never redrawn or recoloured.
  logo,
}

/// The loading mark (`.app-spinner`), in the accent and read as "Loading".
/// The [AstrSpinnerShape.ring] (the default) is a 13 ring with an f2 stroke
/// and a quarter gap, painted here so its period is ours. It turns once per
/// step f89 ([AstrTime.f89], 840 ms) on a linear curve, as `app-spin` does on
/// the web, and holds still when the platform asks for reduced motion.
///
/// [AstrSpinnerShape.logo] draws [logo] at [AstrSize.mark], bare (no clip, no
/// decoration), as `.app-spinner.is-logo` does. It rises [AstrSpace.f13] over
/// [AstrTime.f89] and settles back over [AstrTime.f89], each on
/// [AstrCurves.orbitInOut], then turns once about the vertical axis in
/// [AstrTime.f55] on the same curve, in a perspective of [AstrLayout.w233].
/// The cycle is f89 + f89 + f55, 2088 ms, and repeats with no pause. Under
/// reduced motion the mark stands at rest, as `animation: none` does on the
/// web. [logo] is a parameter, so the component names no asset; the app gives
/// it the transparent Astr mark.
///
/// Every shape keeps its name, so the meaning never depends on movement or hue.
class AstrSpinner extends StatefulWidget {
  const AstrSpinner({super.key, this.shape = AstrSpinnerShape.ring, this.logo})
      : assert(shape != AstrSpinnerShape.logo || logo != null,
            'AstrSpinnerShape.logo needs the logo image');

  final AstrSpinnerShape shape;

  /// The mark drawn by [AstrSpinnerShape.logo]; unused by the other shapes.
  final ImageProvider? logo;

  @override
  State<AstrSpinner> createState() => _AstrSpinnerState();
}

class _AstrSpinnerState extends State<AstrSpinner>
    with SingleTickerProviderStateMixin {
  // The ring turns once per step f89 on a linear curve, as
  // `app-spin var(--time-f89) linear infinite` on the web (the Spinner page,
  // the Time page); the logo runs one cycle of f89 + f89 + f55, as
  // `app-spinner-logo-rise` does.
  static Duration _periodOf(AstrSpinnerShape shape) =>
      shape == AstrSpinnerShape.logo
          ? AstrTime.times(AstrTime.f89, 2) + AstrTime.f55
          : AstrTime.f89;

  late final AnimationController _turn =
      AnimationController(vsync: this, duration: _periodOf(widget.shape));
  late final Animation<double> _turns =
      _turn.drive(CurveTween(curve: AstrCurves.linear));

  // The logo's cycle as fractions of its period, weighted by the ladder steps
  // so the keyframe offsets are the web's 40.23 and 80.46 percent: it rises
  // (f89), settles (f89) and rests (f55) while it turns (f55) after resting
  // for the two f89 steps.
  static double _ms(Duration d) => d.inMilliseconds.toDouble();

  late final Animation<double> _rise = TweenSequence<double>(
    <TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
          tween: Tween<double>(begin: 0, end: 1)
              .chain(CurveTween(curve: AstrCurves.orbitInOut)),
          weight: _ms(AstrTime.f89)),
      TweenSequenceItem<double>(
          tween: Tween<double>(begin: 1, end: 0)
              .chain(CurveTween(curve: AstrCurves.orbitInOut)),
          weight: _ms(AstrTime.f89)),
      TweenSequenceItem<double>(
          tween: ConstantTween<double>(0), weight: _ms(AstrTime.f55)),
    ],
  ).animate(_turn);

  late final Animation<double> _angle = TweenSequence<double>(
    <TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
          tween: ConstantTween<double>(0),
          weight: _ms(AstrTime.times(AstrTime.f89, 2))),
      TweenSequenceItem<double>(
          tween: Tween<double>(begin: 0, end: 2 * math.pi)
              .chain(CurveTween(curve: AstrCurves.orbitInOut)),
          weight: _ms(AstrTime.f55)),
    ],
  ).animate(_turn);

  bool _still = false;

  // Every shape moves, and never under reduced motion: the mark stands at its
  // resting angle, as `animation: none` does on the web.
  void _sync() {
    if (_still) {
      _turn
        ..stop()
        ..value = 0;
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _sync();
  }

  @override
  void didUpdateWidget(AstrSpinner oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new shape has a new period: start it from its own beginning.
    if (oldWidget.shape != widget.shape) {
      _turn
        ..stop()
        ..duration = _periodOf(widget.shape)
        ..value = 0;
    }
    _sync();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading',
      child: switch (widget.shape) {
        AstrSpinnerShape.ring => SizedBox.square(
            dimension: AstrSpace.f13,
            child: RotationTransition(
              turns: _turns,
              child: CustomPaint(
                painter: _AstrRingPainter(color: AstrRoles.accent),
              ),
            ),
          ),
        AstrSpinnerShape.logo => AnimatedBuilder(
            animation: _turn,
            child: SizedBox.square(
              dimension: AstrSize.mark,
              child: Image(
                image: widget.logo!,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
              ),
            ),
            // The rise moves the mark; the turn is in a perspective whose
            // depth is w233, as `perspective: var(--container-f233)` is on the
            // web. A y turn is the rotation in the XZ plane.
            builder: (BuildContext context, Widget? mark) =>
                Transform.translate(
              offset: Offset(0, -_rise.value * AstrSpace.f13),
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, -1 / AstrLayout.w233)
                  ..rotateY(_angle.value),
                child: mark,
              ),
            ),
          ),
      },
    );
  }
}

/// The spinner ring (`.app-spinner`): a circle with an f2 stroke whose
/// trailing quarter, centred on the right, is left open, as the web draws it
/// with a transparent right border.
class _AstrRingPainter extends CustomPainter {
  const _AstrRingPainter({required this.color});

  final Color color;

  /// The open quarter of the ring, in radians.
  static const double _gap = math.pi / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect box = (Offset.zero & size).deflate(AstrSpace.f2 / 2);
    canvas.drawArc(
      box,
      _gap / 2,
      2 * math.pi - _gap,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = AstrSpace.f2
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_AstrRingPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Cloud cover as a glowing track: label and percentage over an 8-high track
/// whose fill grows to the value. Loading uses the shared spinner. Failure
/// keeps an empty dimmed track and factual error text, then an underlined
/// Retry only when [onRetry] is supplied: without a callback no Retry word or
/// control is drawn. The message and Retry form one trailing group that sits at
/// the trailing edge of the card in every case, as `.app-cloudbar-problem`
/// does on the web with `margin-inline-start: auto`: beside the label when it
/// fits, on its own line when it wraps, and at large text sizes (cloud-bar.mdx,
/// the trailing-edge contract).
///
/// [compact] is the short form for a narrow column, the mirror of
/// `AppCloudBar` compact (a proposal on the Cloud bar page): in the error state
/// it says just "Unavailable" with no info glyph, and Retry is the small
/// [AstrGlassTile] (the web's `AppIconTile` at size sm) holding
/// [TablerIcons.rotate], the counter-clockwise arrow the web draws as its
/// `replay` glyph (Tabler `rotate`); the bar's message uses
/// [TablerIcons.infoCircle]. The
/// label, the message and the tile then share one line that never wraps, the
/// group at the trailing edge: f3 after the label, f5 between the message and
/// the tile. The message gives way (an ellipsis) before the tile does, and the
/// label before the tile too. The data and loading states do not change.
class AstrCloudBar extends StatelessWidget {
  const AstrCloudBar({
    super.key,
    required this.value,
    this.state = AstrCloudBarState.data,
    this.message,
    this.onRetry,
    this.compact = false,
    this.aqi,
    this.onPressed,
  });

  /// Cloud cover in percent, 0 to 100.
  final double? value;
  final AstrCloudBarState state;

  /// Error text; defaults to "Weather unavailable".
  final String? message;

  /// Retry action for a recoverable failure; null draws no Retry at all.
  final VoidCallback? onRetry;

  /// The short form for a narrow column: the error says "Unavailable" (a
  /// supplied [message] is ignored) and Retry is the icon tile. Only the error
  /// state differs.
  final bool compact;

  /// The US AQI foot under the track, leading-aligned, in its own states
  /// (see [AstrCloudAqi]). Null draws no foot, and the bar is exactly what it
  /// was. The percentage, the track, the head and the error group keep their
  /// meaning in every case.
  final AstrCloudAqi? aqi;

  /// Makes the whole bar pressable, with its pressed state; null is a plain
  /// bar. A Retry keeps its own press.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final bool still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final VoidCallback? retry = onRetry;
    final double fraction =
        state == AstrCloudBarState.data ? value!.clamp(0, 100) / 100 : 0;
    final Widget label = Text('Cloud Cover', style: AstrText.labelMd);
    final Widget trailing = switch (state) {
      AstrCloudBarState.loading => const AstrSpinner(),
      AstrCloudBarState.error when compact =>
        const SizedBox.shrink(), // drawn by the compact head below
      AstrCloudBarState.error => Wrap(
          spacing: AstrSpace.f21,
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ExcludeSemantics(
                    child: Icon(TablerIcons.infoCircle,
                        size: AstrSpace.f13, color: AstrRoles.muted)),
                const SizedBox(width: AstrSpace.f8),
                Flexible(
                    child: Text(message ?? 'Weather unavailable',
                        style:
                            AstrText.labelMd.copyWith(color: AstrRoles.muted))),
              ],
            ),
            if (retry != null) _AstrCloudRetry(onPressed: retry),
          ],
        ),
      AstrCloudBarState.data =>
        Text('${value!.round()}%', style: AstrText.labelMd),
    };

    return _AstrCardPress(radius: AstrRadius.f13, onPressed: onPressed, builder: (Color? edge) => Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
          AstrSpace.f21, AstrSpace.f13, AstrSpace.f21, AstrSpace.f21),
      decoration:
          astrGlassSurface(radius: AstrRadius.f13, edge: edge ?? AstrRoles.hair),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (compact && state == AstrCloudBarState.error)
            _AstrCompactCloudHead(label: label, onRetry: retry)
          else
            _AstrCloudHead(label: label, trailing: trailing),
          const SizedBox(height: AstrSpace.f8),
          Opacity(
            opacity: state == AstrCloudBarState.error ? Mag.m2 : 1,
            child: Container(
              height: AstrSpace.f8,
              alignment: Alignment.centerLeft,
              decoration: ShapeDecoration(
                  shape: const StadiumBorder(), color: AstrRoles.track),
              child: state != AstrCloudBarState.data
                  ? null
                  : TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: fraction),
                      // The fill grows over step f55, the ceiling for a surface
                      // the user waits on, on the arriving orbit curve.
                      duration: still ? Duration.zero : AstrTime.f55,
                      curve: AstrCurves.orbitOut,
                      builder: (BuildContext context, double t, Widget? _) =>
                          FractionallySizedBox(
                        widthFactor: t,
                        heightFactor: 1,
                        child: DecoratedBox(
                          decoration: ShapeDecoration(
                            shape: const StadiumBorder(),
                            color: AstrRoles.accent,
                            shadows: AstrRoles.glow,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
          if (aqi case final AstrCloudAqi foot) ...<Widget>[
            const SizedBox(height: AstrSpace.f8),
            Align(alignment: AlignmentDirectional.centerStart, child: _AstrCloudAqiFoot(aqi: foot)),
          ],
        ],
      ),
    ));
  }
}

/// The AQI foot (`.app-cloudbar-aqi`): row 1 is the badge, row 2 the note and
/// its Retry, [AstrSpace.f5] under it. The badge never wraps and never shrinks
/// (it is a value); the note pill wraps and grows rather than clipping.
///
/// data and stale: a toned [AstrPill] of the standard and the value, the tone
/// from [AstrAqiCategory], read as "US AQI 42, Good". loading (and a running
/// Retry): a quiet pill of the standard and the shared [AstrSpinner], one
/// node reading "US AQI loading", as tall as the data badge. unavailable: a
/// quiet "US AQI --" read as "US AQI unavailable". The cell shows `--`, never
/// the word Unavailable.
class _AstrCloudAqiFoot extends StatelessWidget {
  const _AstrCloudAqiFoot({required this.aqi});

  final AstrCloudAqi aqi;

  @override
  Widget build(BuildContext context) {
    // A running Retry is the loading form, exactly: no second busy look.
    final bool loading = aqi.state == AstrDataState.loading || aqi.retryBusy;
    final int? value = aqi.value;
    final bool known = !loading && value != null && (aqi.state == AstrDataState.data || aqi.state == AstrDataState.stale);
    final String? note = loading ? null : aqi.note;
    final Widget badge;
    if (loading) {
      badge = Semantics(
        container: true,
        label: '${AstrAqiCategory.standard} loading',
        excludeSemantics: true,
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AstrSpace.f8,
          children: <Widget>[
            AstrPill(AstrAqiCategory.standard, quiet: true),
            AstrSpinner(),
          ],
        ),
      );
    } else if (known) {
      final AstrAqiCategory category = AstrAqiCategory.fromUsAqi(value);
      badge = AstrPill(
        '${AstrAqiCategory.standard} $value',
        tone: category.tone,
        spoken: '${AstrAqiCategory.standard} $value, ${category.label}',
      );
    } else {
      badge = const AstrPill(
        '${AstrAqiCategory.standard} --',
        quiet: true,
        spoken: '${AstrAqiCategory.standard} unavailable',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: AstrSpace.f5,
      children: <Widget>[
        Wrap(
          spacing: AstrSpace.f8,
          runSpacing: AstrSpace.f5,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[badge],
        ),
        if (note != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AstrSpace.f5,
            children: <Widget>[
              Flexible(child: AstrPill(note, quiet: true, info: true)),
              if (aqi.onRetry case final VoidCallback retry)
                AstrBusyAction(label: 'Retry', icon: TablerIcons.rotate, onPressed: retry),
            ],
          ),
      ],
    );
  }
}

/// The compact head (`.app-cloudbar.is-compact .app-cloudbar-head`): one line
/// that never wraps, with `gap: f3` between the label and the group. The label
/// does not shrink unless the line cannot hold the tile (`flex: none`,
/// `white-space: nowrap`); the group (`.app-cloudbar-problem`, `gap: f5`) sits at
/// the trailing edge (`margin-inline-start: auto`) and is the message, which
/// gives way with an ellipsis, then the Retry tile, drawn only with a callback.
class _AstrCompactCloudHead extends StatelessWidget {
  const _AstrCompactCloudHead({required this.label, required this.onRetry});

  final Widget label;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final VoidCallback? retry = onRetry;
    // What the label must leave for the tile and its gaps before it gives way.
    final double reserved = AstrSpace.f3 +
        (retry == null ? 0 : AstrTileSize.sm.edge + AstrSpace.f5);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) => Row(
        children: <Widget>[
          ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: constraints.hasBoundedWidth
                    ? math.max(0, constraints.maxWidth - reserved)
                    : double.infinity),
            child: label,
          ),
          const SizedBox(width: AstrSpace.f3),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Flexible(
                    child: Text('Unavailable',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style:
                            AstrText.labelMd.copyWith(color: AstrRoles.muted)),
                  ),
                  if (retry != null) ...<Widget>[
                    const SizedBox(width: AstrSpace.f5),
                    AstrGlassTile(
                      icon: TablerIcons.rotate,
                      label: 'Retry',
                      size: AstrTileSize.sm,
                      onPressed: retry,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The head of the cloud bar (`.app-cloudbar-head`): the label at the leading
/// edge and the trailing group at the trailing edge. When the two do
/// not fit on one line, with an f13 gap, the group moves onto its own line,
/// f5 below the label, and stays at the trailing edge: a plain [Wrap] would
/// leave a wrapped single child at the leading edge, which the web does not.
class _AstrCloudHead extends MultiChildRenderObjectWidget {
  _AstrCloudHead({required Widget label, required Widget trailing})
      : super(children: <Widget>[label, trailing]);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderAstrCloudHead();
}

class _AstrCloudHeadParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderAstrCloudHead extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, ContainerBoxParentData<RenderBox>>,
        RenderBoxContainerDefaultsMixin<RenderBox, ContainerBoxParentData<RenderBox>> {
  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _AstrCloudHeadParentData) {
      child.parentData = _AstrCloudHeadParentData();
    }
  }

  /// The size and the two offsets for [constraints], given how each child is
  /// measured ([measure] is the dry layout or the real one).
  ({Size size, Offset label, Offset trailing}) _arrange(
      BoxConstraints constraints, Size Function(RenderBox child, BoxConstraints constraints) measure) {
    final RenderBox label = firstChild!;
    final RenderBox trailing = lastChild!;
    final bool bounded = constraints.hasBoundedWidth;
    final BoxConstraints loose = BoxConstraints(maxWidth: bounded ? constraints.maxWidth : double.infinity);
    final Size labelSize = measure(label, loose);
    final Size trailingSize = measure(trailing, loose);
    final double line = labelSize.width + AstrSpace.f13 + trailingSize.width;
    final double width = bounded ? constraints.maxWidth : line;
    if (line <= width) {
      final double height = math.max(labelSize.height, trailingSize.height);
      return (
        size: constraints.constrain(Size(width, height)),
        label: Offset(0, (height - labelSize.height) / 2),
        trailing: Offset(width - trailingSize.width, (height - trailingSize.height) / 2),
      );
    }
    return (
      size: constraints.constrain(Size(width, labelSize.height + AstrSpace.f5 + trailingSize.height)),
      label: Offset.zero,
      trailing: Offset(width - trailingSize.width, labelSize.height + AstrSpace.f5),
    );
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _arrange(constraints, (RenderBox child, BoxConstraints c) => child.getDryLayout(c)).size;

  @override
  void performLayout() {
    final ({Size size, Offset label, Offset trailing}) arranged = _arrange(constraints, (RenderBox child, BoxConstraints c) {
      child.layout(c, parentUsesSize: true);
      return child.size;
    });
    (firstChild!.parentData! as ContainerBoxParentData<RenderBox>).offset = arranged.label;
    (lastChild!.parentData! as ContainerBoxParentData<RenderBox>).offset = arranged.trailing;
    size = arranged.size;
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      math.max(firstChild!.getMinIntrinsicWidth(height), lastChild!.getMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) =>
      firstChild!.getMaxIntrinsicWidth(height) + AstrSpace.f13 + lastChild!.getMaxIntrinsicWidth(height);

  @override
  double computeMinIntrinsicHeight(double width) =>
      computeDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) => computeMinIntrinsicHeight(width);

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    final RenderBox label = firstChild!;
    final double? distance = label.getDistanceToActualBaseline(baseline);
    return distance == null ? null : distance + (label.parentData! as ContainerBoxParentData<RenderBox>).offset.dy;
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

class _AstrCloudRetry extends StatelessWidget {
  const _AstrCloudRetry({required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => AstrPressable(
        onPressed: onPressed,
        builder: (BuildContext context, AstrPressState state) => AstrFocusRing(
          visible: state.focused,
          color: AstrRoles.text,
          radius: BorderRadius.circular(AstrRadius.f5),
          child: Text('Retry',
              style: AstrText.labelMd.copyWith(
                  color: state.pressed ? AstrRoles.muted : AstrRoles.text,
                  decoration: TextDecoration.underline,
                  decorationThickness:
                      state.hovered ? AstrSpace.f2 : AstrSpace.f1,
                  decorationColor:
                      state.pressed ? AstrRoles.muted : AstrRoles.text)),
        ),
      );
}

/// A card or panel that can be pressed (`.is-pressable`). A card never glows, so
/// a press answers with the squeeze and the accent edge, a hover with the lift
/// and the same edge, and the keyboard focus with the ring; reduced motion keeps
/// the edge alone. With no [onPressed] the card is plain, not a disabled button.
/// [builder] draws the card with the edge it is given (null is its own edge).
class _AstrCardPress extends StatelessWidget {
  const _AstrCardPress({required this.radius, required this.onPressed, required this.builder});

  final double radius;
  final VoidCallback? onPressed;
  final Widget Function(Color? edge) builder;

  @override
  Widget build(BuildContext context) {
    if (onPressed == null) return builder(null);
    return AstrPressable(
      onPressed: onPressed,
      builder: (BuildContext context, AstrPressState state) => TweenAnimationBuilder<double>(
        tween: Tween<double>(end: state.lift(AstrSpace.f2)),
        duration: state.moveDuration,
        curve: AstrCurves.orbitOut,
        builder: (BuildContext context, double dy, Widget? child) =>
            Transform.translate(offset: Offset(0, dy), child: child),
        child: AnimatedScale(
          scale: state.scale,
          duration: state.moveDuration,
          curve: AstrCurves.orbitOut,
          child: AstrFocusRing(
            visible: state.focused,
            color: AstrRoles.accent,
            radius: BorderRadius.circular(radius),
            child: builder(state.active ? AstrRoles.accent : null),
          ),
        ),
      ),
    );
  }
}

/// The mini card frame: 144 wide and at least 144 + 21 tall, glass, blurred
/// behind. No glow. Alone it is 144 by 165 at normal text; 165 is its least
/// height, so it grows with its words instead of clipping them, and in an
/// [AstrCardPair] it takes the width the pair gives it. Its children may use
/// [Expanded]: an [IntrinsicHeight] bounds them.
class _AstrMiniCard extends StatelessWidget {
  const _AstrMiniCard({required this.children, this.onPressed});

  final List<Widget> children;

  /// Makes the whole card pressable; null is a plain card.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return _AstrCardPress(
      radius: AstrRadius.f21,
      onPressed: onPressed,
      builder: (Color? edge) => RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AstrRadius.f21),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: AstrSpace.f13, sigmaY: AstrSpace.f13),
            child: Container(
              width: AstrSpace.f144,
              constraints: const BoxConstraints(minHeight: AstrSpace.f144 + AstrSpace.f21),
              padding: const EdgeInsets.all(AstrSpace.f13),
              decoration: astrGlassSurface(radius: AstrRadius.f21, edge: edge),
              child: IntrinsicHeight(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A mini card's head: a small label and its value, centred on each other.
class _AstrCardHead extends StatelessWidget {
  const _AstrCardHead({required this.label, required this.trailing});

  final String label;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: AstrSpace.f8,
      children: <Widget>[
        Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AstrText.labelSm)),
        trailing,
      ],
    );
  }
}

/// The stop the words of a toned [AstrPill] use: the tone palette's 50 (deep
/// space 50 is the accent ink). Only the tones a pill may take are mapped.
Color _pillToneInk(AstrTone tone) => switch (tone) {
      AstrTone.auroraGreen => AstrColors.auroraGreen[50]!,
      AstrTone.sodiumAirglow => AstrColors.sodiumAirglow[50]!,
      AstrTone.oxygenAirglow => AstrColors.oxygenAirglow[50]!,
      AstrTone.spaceGrey => AstrColors.spaceGrey[50]!,
      _ => AstrRoles.accentInk,
    };

/// A short tag in a pill (`.app-zone-pill`), such as a zone: the accent at
/// magnitude four with its edge and accent ink text at step -2, bold. [quiet]
/// (`.is-quiet`) is for a value that is not known: the track fill, the strong
/// hairline and muted text, so the words carry the meaning, not the hue.
/// [tone] (`.is-toned`) is optional and limited to [AstrTone.deepSpace] (the
/// default look), [AstrTone.auroraGreen], [AstrTone.sodiumAirglow] and
/// [AstrTone.oxygenAirglow] and [AstrTone.spaceGrey]: the stroke is the tone's colour
/// ([AstrTone.color], its 400 stop), the fill that colour at [Mag.m4] and the
/// words the tone palette's 50 stop. Null keeps today's look exactly, and
/// [quiet] wins over [tone]. The tint is supplementary: the words carry the
/// meaning, and [spoken] supplies the full reading, such as "US AQI 42, Good",
/// so the pill survives the red overlay. A toned pill is as static as any
/// pill: no hover, press or focus.
/// [info] (`.is-info`) is a plain statement about the content above it, such
/// as "Moonset unavailable today": the info mark before the words, which wrap
/// at large text so the pill grows in height. Several statements share one
/// pill, joined with a middle dot. The pill stays a label: a Retry goes beside
/// it, never inside it. [spoken] is what a screen reader hears in place of
/// short words that need their context, such as "Moon phase not supported
/// for this date" for "Not supported"; it is never drawn.
class AstrPill extends StatelessWidget {
  const AstrPill(this.text,
      {super.key, this.quiet = false, this.compact = false, this.info = false, this.spoken, this.tone})
      : assert(
          tone == null ||
              tone == AstrTone.deepSpace ||
              tone == AstrTone.auroraGreen ||
              tone == AstrTone.sodiumAirglow ||
              tone == AstrTone.oxygenAirglow ||
              tone == AstrTone.spaceGrey,
          'A pill takes deepSpace, auroraGreen, sodiumAirglow, oxygenAirglow or spaceGrey',
        );

  final String text;
  final bool quiet;

  /// The optional tint; see the class comment. Ignored when [quiet].
  final AstrTone? tone;

  /// Heard instead of [text]; null to hear [text] itself.
  final String? spoken;

  /// The statement form: the info mark ([AstrSpace.f13], the text's colour,
  /// hidden from semantics) [AstrSpace.f5] before the words, which may wrap.
  final bool info;

  /// A pill for a head row, beside icons: one line of micro text tall, with no
  /// fixed height, so it is as tall as the row's label line and the row and the
  /// card keep their height. Zero vertical padding, [AstrSpace.f5] across, and
  /// the hairline is drawn outside the box so it adds nothing to the height.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final AstrTone? toned = quiet ? null : tone;
    final Color edge = quiet ? AstrRoles.hairStrong : (toned?.color ?? AstrRoles.accent);
    final Color ink = quiet ? AstrRoles.muted : (toned == null ? AstrRoles.accentInk : _pillToneInk(toned));
    final TextStyle style = AstrText.micro.copyWith(fontWeight: FontWeight.w700, color: ink);
    final BorderSide side = BorderSide(
      color: edge,
      strokeAlign: compact ? BorderSide.strokeAlignOutside : BorderSide.strokeAlignInside,
    );
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? AstrSpace.f5 : AstrSpace.f8, vertical: compact ? 0 : AstrSpace.f3),
      decoration: ShapeDecoration(
        shape: StadiumBorder(side: side),
        color: quiet ? AstrRoles.track : edge.withValues(alpha: Mag.m4),
      ),
      child: info
          ? Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AstrSpace.f5,
              children: <Widget>[
                ExcludeSemantics(child: Icon(TablerIcons.infoCircle, size: AstrSpace.f13, color: style.color)),
                Flexible(child: Text(text, semanticsLabel: spoken, style: style)),
              ],
            )
          : Text(
              text,
              semanticsLabel: spoken,
              maxLines: 1,
              softWrap: false,
              style: style,
            ),
    );
  }
}

/// A rating as a row of [count] bars (`.app-rating`), [lit] of them lit from
/// the left: each takes an equal share of the width, 5 tall and 5 apart. A lit
/// bar is the accent and glows, as a lit track may; the rest are the track.
/// Read as "3 of 5", so the count never depends on the hue.
class AstrRatingBars extends StatelessWidget {
  const AstrRatingBars({super.key, required this.lit, this.count = 5})
      : assert(count > 0, 'A rating has at least one bar'),
        assert(lit >= 0 && lit <= count, 'lit is between 0 and count');

  final int lit;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$lit of $count',
      child: ExcludeSemantics(
        child: Row(
          spacing: AstrSpace.f5,
          children: List<Widget>.generate(count, (int i) {
            final bool on = i < lit;
            return Expanded(
              child: Container(
                height: AstrSpace.f5,
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: on ? AstrRoles.accent : AstrRoles.track,
                  shadows: on ? AstrRoles.glow : null,
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// The Astr zone as a pill, the sky label, the sky brightness and five rating
/// bars. Zone 1 lights five bars and zone 9 lights one. Stale adds its age;
/// loading and unavailable show no zone and light no bars.
class AstrVisibilityCard extends StatelessWidget {
  const AstrVisibilityCard({
    super.key,
    required this.zone,
    required this.mpsas,
    this.state = AstrDataState.data,
    this.note,
    this.onPressed,
  });

  /// The Astr zone, 1 to 9. Ignored unless [state] is data or stale.
  final int zone;

  /// Sky brightness in magnitudes per square arcsecond.
  final double mpsas;
  final AstrDataState state;

  /// Stale: the age, such as "Updated 3 days ago". Unavailable: the reason,
  /// such as "Offline".
  final String? note;

  /// Makes the whole card pressable, with its pressed state; null is a plain card.
  final VoidCallback? onPressed;

  /// Sky label as the card words it.
  static String skyLabel(int zone) =>
      zone <= 2 ? 'Dark Sky' : zone <= 4 ? 'Rural Sky' : zone <= 6 ? 'Suburban Sky' : 'Urban Sky';

  /// Lit bars: zone 1 lights five, zone 9 lights one.
  static int activeBars(int zone) => (5 - ((zone - 1) / 2).floor()).clamp(0, 5);

  @override
  Widget build(BuildContext context) {
    final bool known = state == AstrDataState.data || state == AstrDataState.stale;
    return _AstrMiniCard(
      onPressed: onPressed,
      children: <Widget>[
        _AstrCardHead(
          label: 'VISIBILITY',
          trailing: state == AstrDataState.loading
              ? const AstrSpinner()
              : AstrPill(known ? 'Zone $zone' : 'No data', quiet: !known),
        ),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: AstrSpace.f2,
            children: <Widget>[
              if (known) ...<Widget>[
                Text(skyLabel(zone), maxLines: 1, softWrap: false, style: AstrText.title),
                Text('${mpsas.toStringAsFixed(2)} MPSAS', style: AstrText.labelSm),
                if (state == AstrDataState.stale) Text(note ?? 'Stale', style: AstrText.labelSm),
              ] else if (state == AstrDataState.unavailable) ...<Widget>[
                Text('Unavailable', maxLines: 1, softWrap: false, style: AstrText.title),
                Text(note ?? 'No zone data', textAlign: TextAlign.center, style: AstrText.labelSm),
              ],
            ],
          ),
        ),
        AstrRatingBars(lit: known ? activeBars(zone) : 0),
      ],
    );
  }
}

/// The painted moon for a phase angle, its illuminated percentage and the
/// phase name. Loading and unavailable never draw the calculated moon.
///
/// Loading keeps the spinner and draws the waning crescent in the moon's
/// place, decorative, its opacity pulsing between [Mag.m3] and [Mag.m1] on
/// [AstrCurves.orbitInOut] over [AstrTime.f144] each way; under reduced
/// motion it rests at [Mag.m2]. "Loading…" sits on the phase name's line in
/// its style, hidden from semantics, since the spinner announces loading. Unavailable shows `--%` for the lit share
/// (heard as Illumination unavailable), the new moon at [Mag.m2], the
/// disabled role, in the moon's place, and centred on the phase name's line
/// one quiet info [AstrPill] with short words ([note]: "Not available", "Not
/// supported") that a screen reader hears in full ([spoken]). A Retry for a
/// recoverable failure ([onRetry]) sits on the dimmed moon, the small replay
/// tile of [AstrBusyAction]. While it runs ([retryBusy]) the card is exactly
/// its Loading variant until the answer arrives.
class AstrMoonCard extends StatelessWidget {
  const AstrMoonCard({
    super.key,
    required this.angle,
    this.illumination,
    this.state = AstrDataState.data,
    this.note = 'Not available',
    this.spoken = 'Moon phase not available',
    this.onRetry,
    this.retryBusy = false,
    this.assetDirectory = 'assets/img/',
    this.onPressed,
  }) : assert(state != AstrDataState.stale, 'The moon is calculated, never stale');

  /// Phase angle in degrees: 0 new, 180 full.
  final double angle;

  /// Illuminated fraction, 0 to 1; derived from [angle] when omitted.
  final double? illumination;

  /// Data, loading or unavailable.
  final AstrDataState state;

  /// Unavailable: the pill's short words, "Not available" or "Not supported".
  final String note;

  /// Unavailable: what a screen reader hears for the pill, such as "Moon
  /// phase not supported for this date".
  final String spoken;

  /// Retry on the dimmed moon, only for a recoverable failure: never for an
  /// unsupported date. Shown only when unavailable.
  final VoidCallback? onRetry;

  /// The Retry is running: the card draws its Loading variant.
  final bool retryBusy;

  /// Folder holding the `moon_*.webp` artwork.
  final String assetDirectory;

  /// Makes the whole card pressable, with its pressed state; null is a plain
  /// card. A Retry keeps its own press.
  final VoidCallback? onPressed;

  /// Artwork name and label for [angle], with the app's phase bands.
  static ({String asset, String label}) phase(double angle) {
    final double a = ((angle % 360) + 360) % 360;
    if (a >= 355 || a <= 5) return (asset: 'moon_new', label: 'New Moon');
    if (a < 85) return (asset: 'moon_waxing_crescent', label: 'Waxing Crescent');
    if (a <= 95) return (asset: 'moon_first_quarter', label: 'First Quarter');
    if (a < 175) return (asset: 'moon_waxing_gibbous', label: 'Waxing Gibbous');
    if (a <= 185) return (asset: 'moon_full', label: 'Full Moon');
    if (a < 265) return (asset: 'moon_waning_gibbous', label: 'Waning Gibbous');
    if (a <= 275) return (asset: 'moon_last_quarter', label: 'Last Quarter');
    return (asset: 'moon_waning_crescent', label: 'Waning Crescent');
  }

  @override
  Widget build(BuildContext context) {
    // A running Retry is the Loading variant, exactly: no second busy look.
    final AstrDataState state = this.state == AstrDataState.unavailable && retryBusy ? AstrDataState.loading : this.state;
    final ({String asset, String label}) p = phase(angle);
    final int lit = ((illumination ?? (1 - math.cos(angle * math.pi / 180)) / 2) * 100).round();
    final TextStyle value = AstrText.labelSm.copyWith(color: AstrRoles.text);
    // A stand-in artwork in the moon's place, decorative.
    Widget artwork(String asset) => Image.asset(
          '$assetDirectory$asset.webp',
          width: AstrSpace.f89,
          height: AstrSpace.f89,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
        );
    return _AstrMiniCard(
      onPressed: onPressed,
      children: <Widget>[
        _AstrCardHead(
          label: 'MOON',
          trailing: switch (state) {
            AstrDataState.loading => const AstrSpinner(),
            AstrDataState.data => Text('$lit%', style: value),
            _ => Text('--%', semanticsLabel: 'Illumination unavailable', style: value),
          },
        ),
        Expanded(
          child: Center(
            child: switch (state) {
              AstrDataState.data => Image.asset(
                  '$assetDirectory${p.asset}.webp',
                  width: AstrSpace.f89,
                  height: AstrSpace.f89,
                  fit: BoxFit.contain,
                  semanticLabel: p.label,
                ),
              AstrDataState.loading => AstrMoonPulse(child: artwork('moon_waning_crescent')),
              // The dimmed new moon, and a Retry on it for a recoverable
              // failure, in the same place.
              _ => Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    Opacity(opacity: Mag.m2, child: artwork('moon_new')),
                    if (onRetry case final VoidCallback retry)
                      AstrBusyAction(
                          label: 'Retry', icon: TablerIcons.rotate, onPressed: retry),
                  ],
                ),
            },
          ),
        ),
        // The name's line in every state, so the stand-in moons sit exactly
        // where the moon does: the pill is centred on that line.
        switch (state) {
          AstrDataState.data => Text(p.label, textAlign: TextAlign.center, style: AstrText.labelMd),
          // The spinner announces loading once; the words are for the eye.
          AstrDataState.loading =>
            ExcludeSemantics(child: Text('Loading…', textAlign: TextAlign.center, style: AstrText.labelMd)),
          _ => Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: <Widget>[
                Text('', style: AstrText.labelMd),
                // Positioned across the line, so the pill never sizes it.
                Positioned(
                  left: 0,
                  right: 0,
                  child: Center(child: AstrPill(note, quiet: true, info: true, spoken: spoken)),
                ),
              ],
            ),
        },
      ],
    );
  }
}

/// The Moon card's loading pulse (`.app-moon-img.is-pulse`): [child]'s
/// opacity moves between [Mag.m3] and [Mag.m1] and back, [AstrTime.f144]
/// each way on [AstrCurves.orbitInOut], as `app-moon-pulse` alternates on the
/// web. Under reduced motion it holds still at [Mag.m2].
class AstrMoonPulse extends StatefulWidget {
  const AstrMoonPulse({super.key, required this.child});

  final Widget child;

  @override
  State<AstrMoonPulse> createState() => _AstrMoonPulseState();
}

class _AstrMoonPulseState extends State<AstrMoonPulse> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: AstrTime.f144);
  late final Animation<double> _opacity = _pulse
      .drive(CurveTween(curve: AstrCurves.orbitInOut))
      .drive(Tween<double>(begin: Mag.m3, end: Mag.m1));

  bool _still = false;

  void _sync() {
    if (_still) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _sync();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _still
      ? Opacity(opacity: Mag.m2, child: widget.child)
      : FadeTransition(opacity: _opacity, child: widget.child);
}

/// Two mini cards sharing a row (`AppCardPair`), as on Home: each takes an
/// equal half of the free width, 13 apart, up to 377, at least 165 tall and
/// equally high, the taller one's content deciding. Sizes stay fixed; the
/// layout is liquid.
///
/// Each card is at least 144 wide, at the person's text size. When two such
/// cards and the 13 between them do not fit, on a phone 320 wide or with
/// enlarged text, the first stands above the second, 13 apart, each the full
/// width of the pair and as tall as its words need. A pair that fits is
/// exactly as it was.
class AstrCardPair extends StatelessWidget {
  const AstrCardPair({super.key, required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    // A card is never narrower than 144 at the person's text size, so its
    // label and pill keep whole words.
    final double least = MediaQuery.textScalerOf(context).scale(AstrSpace.f144);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) =>
            !constraints.maxWidth.isFinite || 2 * least + AstrSpace.f13 <= constraints.maxWidth
                ? IntrinsicHeight(
                    child: Row(
                      spacing: AstrSpace.f13,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[Expanded(child: first), Expanded(child: second)],
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AstrSpace.f13,
                    children: <Widget>[first, second],
                  ),
      ),
    );
  }
}

/// What one rise or set cell says (`AppTimeValue`): the event's time in the
/// place's time zone, or no time. A value without a time shows `--:--` and
/// nothing else. [spoken] is what a screen reader hears in its place, such as
/// "No set today" or "Stays above the horizon" for a confirmed answer;
/// Unavailable when null. The card's note says why in words, under the cells,
/// never in them.
class AstrTimeValue {
  const AstrTimeValue.time(String this.time) : spoken = null;
  const AstrTimeValue.none([this.spoken]) : time = null;

  final String? time;
  final String? spoken;
}

/// One rise or set cell: a small label over the local time, or `--:--` when
/// there is no time. Nothing else goes in the cell: a confirmed answer such as
/// "No set today" and an unavailable time both show `--:--`, and the content
/// around the cell (the conditions card's note) says which in words. A screen
/// reader hears [spoken] for `--:--`, or Unavailable. Loading shows the shared
/// spinner in place of the time, so no previous time is carried over. The
/// unavailable state says Unavailable, for a screen that has no note under its
/// cells. The label and what it says are one semantics node, so a screen
/// reader reads the event with its outcome. At least 55 tall with 3 of inline
/// padding; it grows rather than clipping when large text wraps.
class AstrTimeCell extends StatelessWidget {
  const AstrTimeCell({super.key, required this.label, this.time, this.spoken, this.state = AstrDataState.data});

  /// The cell for one [AstrTimeValue].
  AstrTimeCell.value({super.key, required this.label, required AstrTimeValue value})
      : time = value.time,
        spoken = value.spoken,
        state = AstrDataState.data;

  final String label;

  /// Local time, already formatted. Ignored unless [state] is data.
  final String? time;

  /// What a screen reader hears for `--:--` when there is no [time], such as
  /// "No set today"; Unavailable when null. Never drawn.
  final String? spoken;

  /// Data, loading or unavailable. Times are calculated, so stale reads as data.
  final AstrDataState state;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: AstrSpace.f55),
        padding: const EdgeInsets.symmetric(vertical: AstrSpace.f5, horizontal: AstrSpace.f3),
        alignment: Alignment.center,
        decoration: astrGlassSurface(radius: AstrRadius.f13, edge: AstrRoles.hair),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(label, textAlign: TextAlign.center, style: AstrText.labelSm),
            switch (state) {
              AstrDataState.loading => const AstrSpinner(),
              AstrDataState.unavailable => Text('Unavailable', textAlign: TextAlign.center, style: AstrText.labelSm),
              _ => switch (time) {
                  final String shown => Text(shown, textAlign: TextAlign.center, style: AstrText.labelMd),
                  null => Text('--:--',
                      semanticsLabel: spoken ?? 'Unavailable', textAlign: TextAlign.center, style: AstrText.labelMd),
                },
            },
          ],
        ),
      ),
    );
  }
}

/// One labelled cell for [AstrEventTimes.events] (`AppEventTime`): the label
/// drawn over the cell and its value, a time or `--:--`.
class AstrEventTime {
  const AstrEventTime(this.label, this.value);

  final String label;
  final AstrTimeValue? value;
}

/// The four rise and set cells and, when a cell has no time, one note under
/// them (`AppEventTimes`). The conditions card draws its times with it, and a
/// sheet that lists the day's rise and set times (the celestial detail sheet)
/// uses it alone under its section header. [events] draws other cells in
/// their place, in order, with the same rules: the object detail screen shows
/// an object's RISES and SETS this way.
///
/// The four cells are always there. Each takes its own [AstrTimeValue], so a
/// known time stays beside an absent, pending or unavailable sibling. A cell
/// with no time shows `--:--`, and [note] says which and why in one quiet
/// info [AstrPill] under the cells, 13 below them. A Retry for a recoverable
/// failure ([onRetry]) goes beside that pill, never in a cell, and wraps
/// under it, still centred, when the two do not fit on one line. While it
/// runs ([retryBusy]) the cells are exactly their Loading variant: the shared
/// spinner in every cell, no note and no Retry, until the answer arrives.
///
/// The four cells share one row. When a quarter of the row, less the cell's
/// padding and hairline, cannot hold the widest label (MOONRISE) on one line,
/// at a narrow width or with enlarged text, they stand in two rows of two,
/// sunrise and sunset above moonrise and moonset, f8 apart both ways and in
/// the same order. The cell and its type never change, and a row of two cells
/// never changes form.
class AstrEventTimes extends StatelessWidget {
  const AstrEventTimes({
    super.key,
    this.sunrise,
    this.sunset,
    this.moonrise,
    this.moonset,
    this.events,
    this.state = AstrDataState.data,
    this.note,
    this.onRetry,
    this.retryBusy = false,
  });

  final AstrTimeValue? sunrise;
  final AstrTimeValue? sunset;
  final AstrTimeValue? moonrise;
  final AstrTimeValue? moonset;

  /// Other cells in place of the day's four, in order, such as an object's
  /// RISES and SETS; null for the four. Each is still a time or `--:--`.
  final List<AstrEventTime>? events;

  /// All four cells at once: loading while this day's times are calculated.
  /// Any other state shows each cell's value.
  final AstrDataState state;

  /// One plain line under the cells on why cells have no time, such as
  /// "Sunset unavailable today · The Moon doesn't set today"; null for none.
  /// Not shown while the times load.
  final String? note;

  /// Retry beside the note, only for a recoverable failure: never for an
  /// unsupported date, a height requirement or a deterministic indeterminate
  /// slot. Shown only with the note.
  final VoidCallback? onRetry;

  /// The Retry is running: the cells draw their Loading variant.
  final bool retryBusy;

  /// Whether a row of four must stand two by two: a quarter of [width] (less
  /// the three f8 gaps), less the cell's own padding (f3) and hairline (f1) on
  /// both sides, cannot hold the widest label on one line. The label is
  /// measured in its own style with the person's text size, so enlarged text
  /// changes the form at a wider row. Nothing is made smaller to fit.
  static bool _needsTwoRows(BuildContext context, List<AstrEventTime> list, double width) {
    if (list.length != 4 || !width.isFinite) return false;
    final TextPainter painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    double widest = 0;
    for (final AstrEventTime e in list) {
      painter
        ..text = TextSpan(text: e.label, style: AstrText.labelSm)
        ..layout();
      widest = math.max(widest, painter.width);
    }
    painter.dispose();
    final double quarter = (width - 3 * AstrSpace.f8) / 4;
    return widest > quarter - 2 * (AstrSpace.f3 + AstrSpace.f1);
  }

  @override
  Widget build(BuildContext context) {
    // A running Retry is the Loading variant, exactly: no second busy look.
    final bool loading = state == AstrDataState.loading || retryBusy;
    AstrTimeCell cell(String label, AstrTimeValue? value) => loading
        ? AstrTimeCell(label: label, state: AstrDataState.loading)
        : AstrTimeCell.value(label: label, value: value ?? const AstrTimeValue.none());
    final String? shown = loading ? null : note;
    final List<AstrEventTime> list = events ??
        <AstrEventTime>[
          AstrEventTime('SUNRISE', sunrise),
          AstrEventTime('SUNSET', sunset),
          AstrEventTime('MOONRISE', moonrise),
          AstrEventTime('MOONSET', moonset),
        ];
    // The cells of one row share the tallest one's height, as the web row's
    // stretched flex items do, when a long answer wraps.
    Widget row(List<AstrEventTime> cells) => IntrinsicHeight(
          child: Row(
            spacing: AstrSpace.f8,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final AstrEventTime e in cells) Expanded(child: cell(e.label, e.value)),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AstrSpace.f13,
      children: <Widget>[
        // One row of four; when a quarter of it cannot hold MOONRISE on one
        // line, two rows of two, sun above moon, f8 apart both ways, in the
        // same order. A row of two never changes.
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) => _needsTwoRows(context, list, constraints.maxWidth)
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AstrSpace.f8,
                  children: <Widget>[row(list.sublist(0, 2)), row(list.sublist(2))],
                )
              : row(list),
        ),
        // The note, and a Retry beside it, centred under the cells; at large
        // text or in a narrow card the Retry wraps under the pill.
        if (shown != null)
          Wrap(
            alignment: WrapAlignment.center,
            runAlignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AstrSpace.f13,
            runSpacing: AstrSpace.f13,
            children: <Widget>[
              AstrPill(shown, quiet: true, info: true),
              if (onRetry case final VoidCallback retry)
                AstrBusyAction(label: 'Retry', icon: TablerIcons.rotate, onPressed: retry),
            ],
          ),
      ],
    );
  }
}

/// The headline card: title and subtitle with the compact Explore button, the
/// cloud bar and the four rise and set cells. Up to 377 wide; its height comes
/// from its content.
///
/// The four cells are always there. Each takes its own [AstrTimeValue], so a
/// known time stays beside an absent, pending or unavailable sibling. A cell
/// with no time shows `--:--`, and [timesNote] says which and why in one quiet
/// info [AstrPill] under the cells, such as "Sunset unavailable today · The
/// Moon doesn't set today" or "Rise and set times unavailable today". A Retry
/// for a recoverable failure ([onTimesRetry]) goes beside that pill, never in
/// a cell, and wraps under it, still centred, when the two do not fit on one
/// line. While it runs ([timesRetryBusy]) the times are exactly their
/// Loading variant (the spinner in every cell, no note, no Retry); the answer
/// replaces them quietly. The cells, the note and the Retry are
/// [AstrEventTimes].
class AstrConditionsCard extends StatelessWidget {
  const AstrConditionsCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.cloud,
    this.cloudState = AstrCloudBarState.data,
    this.cloudMessage,
    this.onCloudRetry,
    this.onCloudPressed,
    this.aqi,
    this.sunrise,
    this.sunset,
    this.moonrise,
    this.moonset,
    this.timesState = AstrDataState.data,
    this.timesNote,
    this.onTimesRetry,
    this.timesRetryBusy = false,
    this.onExplore,
  });

  final String title;
  final String subtitle;

  /// Cloud cover in percent.
  final double? cloud;
  final AstrCloudBarState cloudState;
  final String? cloudMessage;
  final VoidCallback? onCloudRetry;

  /// Makes the cloud bar pressable, with its pressed state; null is a plain bar.
  final VoidCallback? onCloudPressed;

  /// The US AQI foot, passed to the cloud bar as is; null draws none.
  final AstrCloudAqi? aqi;
  final AstrTimeValue? sunrise;
  final AstrTimeValue? sunset;
  final AstrTimeValue? moonrise;
  final AstrTimeValue? moonset;

  /// All four cells at once: loading while this day's times are calculated.
  /// Any other state shows each cell's value.
  final AstrDataState timesState;

  /// One plain line under the cells on why cells have no time, such as
  /// "Sunset unavailable today · The Moon doesn't set today"; null for none.
  /// Not shown while the times load.
  final String? timesNote;

  /// Retry beside the note, only for a recoverable failure: never for an
  /// unsupported date, a height requirement or a deterministic indeterminate
  /// slot. Shown only with the note.
  final VoidCallback? onTimesRetry;

  /// The Retry is running: the times draw their Loading variant.
  final bool timesRetryBusy;
  final VoidCallback? onExplore;

  @override
  Widget build(BuildContext context) {
    return _AstrPanel(
      children: <Widget>[
        Row(
          spacing: AstrSpace.f8,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, style: AstrText.heading),
                  Text(subtitle, style: AstrText.labelSm),
                ],
              ),
            ),
            AstrGlassButton(label: 'Explore', compact: true, onPressed: onExplore),
          ],
        ),
        AstrCloudBar(value: cloud, state: cloudState, message: cloudMessage, onRetry: onCloudRetry, aqi: aqi, onPressed: onCloudPressed),
        AstrEventTimes(
          sunrise: sunrise,
          sunset: sunset,
          moonrise: moonrise,
          moonset: moonset,
          state: timesState,
          note: timesNote,
          onRetry: onTimesRetry,
          retryBusy: timesRetryBusy,
        ),
      ],
    );
  }
}

/// A full-width card (`.app-card.is-conditions`, `.is-highlights`): the glass
/// material up to 377 wide, 13 of padding and 13 between its children. Plain:
/// no glow. Its height comes from its content.
class _AstrPanel extends StatelessWidget {
  const _AstrPanel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AstrRadius.f21),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: AstrSpace.f13, sigmaY: AstrSpace.f13),
            child: Container(
              padding: const EdgeInsets.all(AstrSpace.f13),
              decoration: astrGlassSurface(radius: AstrRadius.f21),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AstrSpace.f13,
                children: children,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What the highlights feed can show (`AppHighlightsState`). Positions are
/// calculated, never stale. No night: the Sun never gets 6 degrees below the
/// horizon, so nothing is ranked.
enum AstrHighlightsState { data, loading, empty, unavailable, noNight }

/// One highlight row (`AppHighlightItem`): the glyph for its tile, the name,
/// one line on when and how high it is, and what pressing the tile does.
class AstrHighlight {
  const AstrHighlight({required this.icon, required this.name, required this.detail, this.onPressed});

  final IconData icon;
  final String name;

  /// Already worded, such as "Highest at 21:40, 42° up · magnitude −2.4".
  final String detail;

  /// Opens the object; null disables the tile.
  final VoidCallback? onPressed;
}

/// Tonight's brightest objects, at most three, on the plain card: a 55 icon
/// tile (the pressable part), the name and a detail line per row. The head
/// shows the dark span, or a spinner while loading; empty, unavailable and no
/// night show a note instead of rows.
class AstrHighlights extends StatelessWidget {
  const AstrHighlights({
    super.key,
    this.items = const <AstrHighlight>[],
    this.state = AstrHighlightsState.data,
    this.window,
    this.note,
  });

  final List<AstrHighlight> items;
  final AstrHighlightsState state;

  /// Tonight's dark span in local time, such as "18:40 – 05:30".
  final String? window;

  /// Replaces the state's own note when there are no rows.
  final String? note;

  /// The note each state shows when it has no rows (`highlightsNote`).
  static String noteFor(AstrHighlightsState state) => switch (state) {
        AstrHighlightsState.empty => 'Nothing bright clears 10° after dark tonight',
        AstrHighlightsState.unavailable => 'Positions unavailable',
        AstrHighlightsState.noNight => 'The sky does not get dark enough tonight',
        _ => '',
      };

  @override
  Widget build(BuildContext context) {
    final List<AstrHighlight> rows =
        state == AstrHighlightsState.data ? items.take(3).toList() : const <AstrHighlight>[];
    final AstrHighlightsState shown =
        state == AstrHighlightsState.data && rows.isEmpty ? AstrHighlightsState.empty : state;
    return _AstrPanel(
      children: <Widget>[
        _AstrCardHead(
          label: "TONIGHT'S HIGHLIGHTS",
          trailing: shown == AstrHighlightsState.loading
              ? const AstrSpinner()
              : shown == AstrHighlightsState.data && window != null
                  ? Text(window!, style: AstrText.labelSm)
                  : const SizedBox.shrink(),
        ),
        if (rows.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AstrSpace.f8,
            children: <Widget>[for (final AstrHighlight item in rows) _AstrHighlightRow(item)],
          )
        else if (shown != AstrHighlightsState.loading)
          Text(note ?? noteFor(shown), style: AstrText.labelSm),
      ],
    );
  }
}

/// One highlight (`.app-highlight`): at least 55 tall, the tile, then the name
/// over the detail line.
class _AstrHighlightRow extends StatelessWidget {
  const _AstrHighlightRow(this.item);

  final AstrHighlight item;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AstrSpace.f55),
      child: Row(
        spacing: AstrSpace.f13,
        children: <Widget>[
          AstrGlassTile(icon: item.icon, label: item.name, onPressed: item.onPressed),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AstrText.heading),
                Text(item.detail, style: AstrText.labelSm),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What the sky hero can show (`AppHeroState`). No night means the Sun never
/// reaches -18 degrees: there is no verdict.
enum AstrHeroState { data, loading, unavailable, noNight }

/// A compact glass action for a local retry or recovery; it never promises a
/// result. With [icon] it is the small [AstrGlassTile] instead (34, in
/// [AstrTone.spaceGrey], named [label]) inside the 55 [AstrHitTarget], as the
/// text field's clear button is: the Retry beside an info pill (event times,
/// moon card, the Atmospherics graph) holds
/// [TablerIcons.rotate], the counter-clockwise arrow the web draws as its
/// `replay` glyph (Tabler `rotate`). It has
/// no busy look: once it is pressed, the component that owns it shows its own
/// Loading variant until the answer, so it is gone and cannot be pressed twice
/// (owner decision, 4 December 2026).
class AstrBusyAction extends StatelessWidget {
  const AstrBusyAction({super.key, required this.label, required this.onPressed, this.icon});

  final String label;
  final VoidCallback onPressed;

  /// The small icon tile's glyph; null for the labelled button.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return AstrHitTarget(
      onPressed: onPressed,
      child: switch (icon) {
        final IconData glyph => AstrGlassTile(
            icon: glyph, label: label, size: AstrTileSize.sm, tone: AstrTone.spaceGrey, onPressed: onPressed),
        // At least one scale wider than the compact button (status.mdx, a
        // proposal): f89, the step above f55. The label stays centred.
        null => ConstrainedBox(
            constraints: const BoxConstraints(minWidth: AstrSpace.f89),
            child: AstrGlassButton(
                label: label, variant: AstrButtonVariant.glass, compact: true, wrapLabel: true, onPressed: onPressed),
          ),
      },
    );
  }
}

/// The home hero: the night's sky state and what limits it. Every value
/// arrives as words, so the screen supplies the labels and the hero only lays
/// them out. In the data state the cause is followed by the Best time line,
/// one type step lower, when a window speaks for the night. A routine
/// refresh changes nothing here: there is no stale badge or Updating label.
class AstrSkyHero extends StatelessWidget {
  const AstrSkyHero({
    super.key,
    this.state = AstrHeroState.data,
    this.title,
    this.cause,
    this.bestTime,
    this.note,
    this.notes = const <String>[],
    this.onRetry,
    this.retryBusy = false,
    this.retryLabel = 'Retry',
  });

  final AstrHeroState state;

  /// The night state, such as "Starry skies".
  final String? title;

  /// What limits the sky, such as "Limited by cloud".
  final String? cause;

  /// Data: the best window as one line, such as "Best time: 21:00 - 02:00",
  /// in the observed place's local time. Null hides it. It is set one type
  /// step below the cause (step -1, muted) and sits after it.
  final String? bestTime;

  /// Data: a material context disclosure, such as retained previous-location
  /// content, never a routine age. Unavailable: the reason.
  final String? note;

  /// Unavailable: one line per limitation, each kept beside the verdict it
  /// withholds. Shown after [note]. Data: one plain line each, after the Best
  /// time and [note], such as "Haze unavailable, assuming clear air" (words
  /// only: no icon, pill or Retry, and the hero never waits on it).
  final List<String> notes;

  /// Unavailable: Retry, only when retrying can help.
  final VoidCallback? onRetry;

  /// The Retry is running: the hero draws its Loading variant.
  final bool retryBusy;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    // A running Retry is the Loading variant, exactly: no second busy look.
    if (state == AstrHeroState.loading || (state == AstrHeroState.unavailable && retryBusy)) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AstrSpace.f8,
        children: <Widget>[
          const AstrSpinner(),
          Text('Reading the sky', style: AstrText.heading.copyWith(color: AstrRoles.muted)),
        ],
      );
    }
    final String? heading = switch (state) {
      AstrHeroState.noNight => 'No astronomical night',
      AstrHeroState.unavailable => 'No verdict',
      _ => title,
    };
    final List<String> why = switch (state) {
      AstrHeroState.noNight => const <String>['The Sun stays above \u221218\u00b0 all night'],
      AstrHeroState.unavailable => <String>[
          if (note != null) note!,
          ...notes,
          if (note == null && notes.isEmpty) 'Sky data is missing',
        ],
      _ => <String>[if (cause != null) cause!],
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: AstrSpace.f8,
      children: <Widget>[
        if (heading != null)
          Text(heading, textAlign: TextAlign.center, maxLines: 2, style: AstrText.display(4)),
        for (final String line in why)
          Text(line, textAlign: TextAlign.center, style: AstrText.heading.copyWith(color: AstrRoles.muted)),
        if (state == AstrHeroState.data && bestTime != null)
          Text(bestTime!, textAlign: TextAlign.center, style: AstrText.labelMd.copyWith(color: AstrRoles.muted)),
        if (state == AstrHeroState.data && note != null)
          Text(note!, textAlign: TextAlign.center, style: AstrText.labelSm),
        if (state == AstrHeroState.data)
          for (final String line in notes) Text(line, textAlign: TextAlign.center, style: AstrText.labelSm),
        if (state == AstrHeroState.unavailable && onRetry != null)
          AstrBusyAction(label: retryLabel, onPressed: onRetry!),
      ],
    );
  }
}

/// The region the hero sits in on Home (`.app-hero-region`): at least the
/// golden minor share ([AstrLayout.minor], 38.2 percent) of the scrolling
/// viewport, with the hero centred in it. The cards begin in the rest, after
/// the f8 gap a screen leaves under the region. This is a component rule for
/// any screen with a hero region (sky-hero.mdx, Hero region; layout.mdx, the
/// golden section); the share is the owner's decision of 2026-11-22. A screen
/// passes the measured height of its scroll viewport as [viewportHeight]; a
/// taller hero makes the region taller, never shorter than the share.
class AstrHeroRegion extends StatelessWidget {
  const AstrHeroRegion({super.key, required this.viewportHeight, required this.child});

  /// The height of the scrolling viewport the region takes its share of.
  final double viewportHeight;

  /// The hero, centred in the region.
  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: viewportHeight * AstrLayout.minor),
        child: Center(child: child),
      );
}

/// The sky state picture behind a screen (`.app-state`): the artwork at
/// magnitude five (10 percent) over ink, under a wash of deep space two
/// hundred at magnitude four. The screen chooses the artwork for the night
/// state; without a state
/// it shows no picture.
class AstrSkyBackground extends StatelessWidget {
  const AstrSkyBackground({super.key, required this.image});

  final ImageProvider image;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ColoredBox(color: AstrRoles.ink),
        Opacity(opacity: Mag.m5, child: Image(image: image, fit: BoxFit.cover)),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              // Fades to the accent at zero alpha: Flutter interpolates unpremultiplied,
              // so fading to transparent black would darken the middle, unlike CSS.
              colors: <Color>[AstrRoles.accent.withValues(alpha: Mag.m4), AstrRoles.accent.withValues(alpha: 0)],
            ),
          ),
        ),
      ],
    );
  }
}
