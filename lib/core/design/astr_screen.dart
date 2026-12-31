import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'astr_colors.dart';
import 'astr_feedback.dart';
import 'astr_glass.dart';
import 'astr_gradients.dart';
import 'astr_layout.dart';
import 'astr_nav.dart';
import 'astr_opacity.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';
import 'astr_theme.dart';
import 'astr_time.dart';
import 'astr_type.dart';
import 'astr_widgets.dart';

/// The frame of a screen: the page ground, an optional sky [background]
/// behind everything, a [header], and the [body] under it, with
/// pull-to-refresh drawn by the system when [onRefresh] is set.
///
/// The header is fixed unless [scrollHeader] is set. A tab screen sets it, so
/// its header scrolls away with the body and gives the content the room; a
/// pushed screen keeps its header, and its back tile, in place. Under a
/// scrolling header, an optional [pinned] strip, such as a screen's filter
/// chips, scrolls up with it and then stays at the top on the page ground, 13
/// above and below it. A scrolling header needs a [body] that is one primary
/// vertical scroll view (a list with no controller of its own) or a status
/// that fills the rest of the screen.
///
/// The page ground is space grey nine hundred fifty (website/AGENTS.md, Colour
/// roles). The system bars follow [AstrTheme.overlay]. The header sits below
/// the top inset of the view; pages under the shell already get the top bar's
/// extent in their MediaQuery top padding, so the header clears it too. The
/// bottom is not inset: the body runs under the nav bar, and a scrolling body
/// clears it with [scrollPadding].
class AstrScreen extends StatelessWidget {
  const AstrScreen({
    super.key,
    required this.body,
    this.header,
    this.background,
    this.underNavBar = true,
    this.onRefresh,
    this.scrollHeader = false,
    this.pinned,
  }) : assert(pinned == null || scrollHeader, 'A pinned strip sits under a scrolling header');

  final Widget body;

  /// The header, such as [AstrScreenHeader]. Fixed unless [scrollHeader].
  final Widget? header;

  /// The header scrolls away with the body (tab screens).
  final bool scrollHeader;

  /// A strip under a scrolling header that stays at the top once the header
  /// has scrolled away, such as filter chips. It brings its own side margins.
  final Widget? pinned;

  /// Drawn behind everything and filling the screen, such as the sky background.
  final Widget? background;

  /// The screen is under the shell's nav bar. Read by the caller's
  /// [scrollPadding]; kept here so a screen states it once.
  final bool underNavBar;

  /// Pull-to-refresh. The body must scroll for the pull to reach it.
  final Future<void> Function()? onRefresh;

  /// The padding of a scrolling body: 21 at the sides and the top, and at the
  /// bottom the nav bar plus 55 and the view's bottom inset, or 34 and the
  /// inset when the screen is not under the nav bar.
  static EdgeInsets scrollPadding(BuildContext context, {bool underNavBar = true}) {
    final double inset = MediaQuery.paddingOf(context).bottom;
    final double clear = underNavBar ? AstrNavBar.height + AstrSpace.f55 : AstrSpace.f34;
    return EdgeInsets.fromLTRB(AstrSpace.f21, AstrSpace.f21, AstrSpace.f21, clear + inset);
  }

  @override
  Widget build(BuildContext context) {
    final Future<void> Function()? refresh = onRefresh;
    final Widget content = refresh == null
        ? body
        : RefreshIndicator(
            onRefresh: refresh,
            color: AstrRoles.text,
            backgroundColor: AstrRoles.ink,
            strokeWidth: AstrSpace.f2,
            child: body,
          );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AstrTheme.overlay,
      child: Scaffold(
        backgroundColor: AstrColors.spaceGrey[950],
        extendBody: true,
        resizeToAvoidBottomInset: true,
        body: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (background != null) Positioned.fill(child: background!),
            SafeArea(
              bottom: false,
              child: scrollHeader
                  ? NestedScrollView(
                      headerSliverBuilder: (BuildContext context, bool scrolled) => <Widget>[
                        if (header != null) SliverToBoxAdapter(child: header),
                        if (pinned != null)
                          PinnedHeaderSliver(
                            child: ColoredBox(
                              color: AstrColors.spaceGrey[950]!,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: AstrSpace.f13),
                                child: pinned,
                              ),
                            ),
                          ),
                      ],
                      body: content,
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (header != null) header!,
                        Expanded(child: content),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The header of a screen: an optional back tile at the start, [actions] at
/// the end, and the [title] at type step 3, with an optional muted [subtitle]
/// under it, centred on the screen.
///
/// It has 34 above it, under the top bar, and 21 below it before the body.
/// The back tile is drawn at 34 with a 55 hit area. Its visible edge sits on
/// the body's 21 margin, so the hit area reaches 10.5 into the gutter; the
/// [actions] are hit targets too and their tiles end on the same margin. The
/// start and the end reserve the same width, the wider of the two, so the
/// title stays centred whichever side has controls. Glyphs come from the app,
/// so the design system imports no icon package.
class AstrScreenHeader extends StatelessWidget {
  const AstrScreenHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.backIcon,
    this.backLabel = 'Back',
    this.actions = const <Widget>[],
    this.wrapTitle = false,
  }) : assert(onBack == null || backIcon != null,
            'A back action needs a backIcon');

  final String title;
  final String? subtitle;

  /// Shows the back tile when set.
  final VoidCallback? onBack;
  final IconData? backIcon;

  /// Accessible name of the back tile.
  final String backLabel;

  /// Hit-target controls at the end of the header, 8 apart.
  final List<Widget> actions;

  /// Show every line of the title, breaking inside a word that is wider than
  /// the space beside the back tile, in place of two lines with an ellipsis.
  /// For a title that must never be cut at large text, such as a name.
  final bool wrapTitle;

  /// How far a 55 hit area reaches past its 34 tile on each side.
  static const double _reach = (AstrSize.touchTarget - AstrSpace.f34) / 2;

  @override
  Widget build(BuildContext context) {
    final VoidCallback? back = onBack;
    final double start = back == null ? 0 : AstrSize.touchTarget;
    final double end = actions.isEmpty
        ? 0
        : actions.length * AstrSize.touchTarget +
            (actions.length - 1) * AstrSpace.f8;
    final double side = start > end ? start : end;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AstrSpace.f21 - _reach, AstrSpace.f34,
          AstrSpace.f21 - _reach, AstrSpace.f21),
      child: Row(
        spacing: side == 0 ? 0 : AstrSpace.f8,
        children: <Widget>[
          if (side > 0)
            SizedBox(
              width: side,
              child: Align(
                alignment: Alignment.centerLeft,
                child: back == null
                    ? null
                    : AstrHitTarget(
                        onPressed: back,
                        child: AstrGlassTile(
                            icon: backIcon!,
                            label: backLabel,
                            size: AstrTileSize.sm,
                            onPressed: back),
                      ),
              ),
            ),
          Expanded(
            child: Padding(
              // A title-only header still keeps its text on the 21 margin.
              padding: EdgeInsets.symmetric(horizontal: side == 0 ? _reach : 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Semantics(
                    header: true,
                    child: Text(title,
                        maxLines: wrapTitle ? null : 2,
                        overflow: wrapTitle ? null : TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: AstrText.display(3)),
                  ),
                  if (subtitle != null)
                    Text(subtitle!,
                        textAlign: TextAlign.center,
                        style: AstrText.body.copyWith(color: AstrRoles.muted)),
                ],
              ),
            ),
          ),
          if (side > 0)
            SizedBox(
              width: side,
              child: Align(
                alignment: Alignment.centerRight,
                child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: AstrSpace.f8,
                    children: actions),
              ),
            ),
        ],
      ),
    );
  }
}

/// The head of a section: a small label, one line, and an optional [trailing]
/// widget at the end, 8 apart. It has no outer padding; the parent's gap
/// spaces it. With [wrap] the label takes as many lines as it needs, as the
/// web heading always does, for a label that must never be cut at large text.
class AstrSectionHeader extends StatelessWidget {
  const AstrSectionHeader(this.label, {super.key, this.trailing, this.wrap = false, this.prominent = false, this.large = false});

  final String label;
  final Widget? trailing;

  /// Show every line of the label in place of one line with an ellipsis.
  final bool wrap;

  /// Centred and one type step up ([AstrText.labelMd]), for the headings that open a major part of a page.
  final bool prominent;

  /// Centred at the title step ([AstrText.title]), for the heading of a card that is a section of its own.
  /// The label is centred on the card itself: [trailing] sits at the end and never moves it.
  final bool large;

  @override
  Widget build(BuildContext context) {
    if (large) {
      return Stack(alignment: Alignment.center, children: <Widget>[
        Padding(
          padding: EdgeInsets.symmetric(horizontal: trailing == null ? 0 : AstrSpace.f34),
          child: SizedBox(
            width: double.infinity,
            child: Semantics(
              header: true,
              child: Text(label, textAlign: TextAlign.center, style: AstrText.title),
            ),
          ),
        ),
        if (trailing != null) PositionedDirectional(end: 0, child: trailing!),
      ]);
    }
    return Row(
      spacing: AstrSpace.f8,
      children: <Widget>[
        Expanded(
          child: Semantics(
            header: true,
            child: Text(label,
                maxLines: wrap ? null : 1,
                overflow: wrap ? null : TextOverflow.ellipsis,
                textAlign: prominent ? TextAlign.center : null,
                style: prominent ? AstrText.labelMd : AstrText.labelSm),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// The startup composition (`AppStartup`): a short brand introduction, then
/// the real work. It shows the actual app [logo] with no container (no clip, no
/// corner radius, no ground of its own), a ring and the Astr wordmark at type
/// step 2, over the Moffat glow ([AstrGradients.moffat]) in deep space 900 on a
/// space grey 950 ground. It shows no loader.
///
/// The timeline is the Time ladder (website/content/components/screen.mdx,
/// Startup, and `/time#startup`), in milliseconds from the first frame. The
/// logo fades in over [AstrTime.f55] on [AstrCurves.orbitOut] (0 to 408); it
/// dips to the golden minor of its size over [AstrTime.f21] (408 to 504); and
/// it is released over [AstrTime.f89] on [AstrCurves.spring] (504 to 1344, a
/// peak of about 1.10). The ring grows from [AstrSize.markLarge] to
/// [AstrLayout.w233] over [AstrTime.f89] on [AstrCurves.orbitOut] from the
/// release, its colour falling along the [Mag] ladder to transparent. The
/// wordmark fades in over [AstrTime.f55] on [AstrCurves.orbitOut] at the
/// release, and the caller's [status] after it (912 to 1320). The introduction
/// ends at 1752 ms, when the finished brand has held for [AstrTime.f55]. The
/// exit fades the whole screen over [AstrTime.f55] on [AstrCurves.orbitInOut],
/// and starts only once the introduction has run and [ready] is true, so it
/// ends 2160 ms after the first frame at the earliest; a slow start holds the
/// finished brand with the real status instead of cutting off.
///
/// [onLeaving] is called once as the exit starts, so the caller can show what
/// comes next, such as the logo spinner on its scrim ([AstrStartupHandoff]);
/// [onFinished] is called once when the fade ends. Reduced motion shows the
/// final brand at once with no ring, and a [ready] app calls [onLeaving] and
/// finishes on the next frame with no fade. Without [ready] and [onFinished]
/// the composition plays and holds, as the bootstrap recovery uses it. The
/// caller sets [status] only while that work runs, and it gives way when the
/// app is [ready].
///
/// The logo is never rotated or recoloured. A critical [failure] replaces the
/// status with the shared error [AstrStatus]; Retry appears only with
/// [onRetry], when retrying can recover. A failure never exits, even when
/// [ready] is true. The cluster is centred in the safe area and scrolls
/// instead of clipping on a short screen or at large text.
class AstrStartup extends StatefulWidget {
  const AstrStartup({
    super.key,
    required this.logo,
    this.status,
    this.failure,
    this.onRetry,
    this.retryLabel = 'Retry',
    this.ready = false,
    this.onLeaving,
    this.onFinished,
  });

  /// The Astr mark with no container, such as
  /// `AssetImage('assets/icons/astr/astr-mark.png')`: the app icon's own pixels
  /// with the square ground transparent. It is drawn at [AstrSize.markLarge]
  /// and never clipped.
  final ImageProvider logo;

  /// The step running now, such as Loading sky data, at type step -2 in the
  /// muted role. Null shows no message.
  final String? status;

  /// A failure that stops initialization. Replaces [status].
  final String? failure;

  /// Retries the failed initialization. Shown with [failure] only.
  final VoidCallback? onRetry;
  final String retryLabel;

  /// The app is usable. The exit begins once the introduction has run and this
  /// is true. Ignored while [failure] is set.
  final bool ready;

  /// Called once as the exit starts (on the next frame under reduced motion,
  /// where the exit is at once), so the caller can show what comes next while
  /// the startup fades out.
  final VoidCallback? onLeaving;

  /// Called once when the exit fade ends, or on the next frame under reduced
  /// motion.
  final VoidCallback? onFinished;

  @override
  State<AstrStartup> createState() => _AstrStartupState();
}

/// The ring of the startup pulse: one stroked circle in [color], [diameter]
/// across and [strokeWidth] wide, centred on its box. It paints outside the
/// box it is given, so the logo's layout never moves.
class AstrStartupRingPainter extends CustomPainter {
  const AstrStartupRingPainter({required this.diameter, required this.color, required this.strokeWidth});

  final double diameter;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    // The stroke sits inside the diameter, as a CSS border does.
    canvas.drawCircle(
      size.center(Offset.zero),
      (diameter - strokeWidth) / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(AstrStartupRingPainter old) =>
      old.diameter != diameter || old.color != color || old.strokeWidth != strokeWidth;
}

class _AstrStartupState extends State<AstrStartup> with TickerProviderStateMixin {
  // The timeline is sums of the Time ladder, as the web's `--t-release` is.
  // The release starts after the fade and the dip; the introduction ends when
  // the finished brand has held for one more f55.
  // The sequence, from the first frame to the end of the introduction.
  late final AnimationController _run = AnimationController(vsync: this, duration: _sequence);
  // The exit: the whole screen fades out.
  late final AnimationController _out = AnimationController(vsync: this, duration: AstrTime.f55);

  static final Duration _sequence = AstrTime.f55 + AstrTime.f21 + AstrTime.f89 + AstrTime.f55;
  static final Duration _releaseAt = AstrTime.f55 + AstrTime.f21;

  static double _at(Duration d) => d.inMicroseconds / _sequence.inMicroseconds;
  static double _ms(Duration d) => d.inMilliseconds.toDouble();

  late final Animation<double> _logoOpacity =
      CurvedAnimation(parent: _run, curve: Interval(0, _at(AstrTime.f55), curve: AstrCurves.orbitOut));
  // 1 at rest while the logo fades in, a dip to the golden minor of its size
  // (the mark over the large mark), the release on the spring from there to 1.
  late final Animation<double> _logoScale = TweenSequence<double>(<TweenSequenceItem<double>>[
    TweenSequenceItem<double>(tween: ConstantTween<double>(1), weight: _ms(AstrTime.f55)),
    TweenSequenceItem<double>(
        tween: Tween<double>(begin: 1, end: AstrSize.mark / AstrSize.markLarge)
            .chain(CurveTween(curve: AstrCurves.orbitOut)),
        weight: _ms(AstrTime.f21)),
    TweenSequenceItem<double>(
        tween: Tween<double>(begin: AstrSize.mark / AstrSize.markLarge, end: 1)
            .chain(CurveTween(curve: AstrCurves.spring)),
        weight: _ms(AstrTime.f89)),
    TweenSequenceItem<double>(tween: ConstantTween<double>(1), weight: _ms(AstrTime.f55)),
  ]).animate(_run);
  late final Animation<double> _wordmarkOpacity = CurvedAnimation(
      parent: _run, curve: Interval(_at(_releaseAt), _at(_releaseAt + AstrTime.f55), curve: AstrCurves.orbitOut));
  // The status follows the wordmark.
  late final Animation<double> _statusOpacity = CurvedAnimation(
      parent: _run,
      curve: Interval(_at(_releaseAt + AstrTime.f55), _at(_releaseAt + AstrTime.f55 + AstrTime.f55),
          curve: AstrCurves.orbitOut));
  late final Animation<double> _screenOpacity =
      Tween<double>(begin: 1, end: 0).animate(CurvedAnimation(parent: _out, curve: AstrCurves.orbitInOut));

  bool _calm = false;
  bool _leaving = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _run.addStatusListener((AnimationStatus status) {
      if (status == AnimationStatus.completed) _maybeExit();
    });
    _out.addStatusListener((AnimationStatus status) {
      if (status == AnimationStatus.completed) _finish();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calm = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_calm) {
      // Nothing animates: the final brand at once.
      _run.value = 1;
      _out.value = 0;
    } else if (_run.isDismissed) {
      _run.forward();
    }
    _maybeExit();
  }

  @override
  void didUpdateWidget(AstrStartup oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A failure that arrives mid-exit brings the screen back; it never exits.
    if (widget.failure != null && _out.isAnimating) _out.reverse();
    _maybeExit();
  }

  /// Starts the exit once the introduction has run and the app is ready.
  void _maybeExit() {
    if (!mounted || _finished || widget.failure != null || !widget.ready) return;
    if (_calm) {
      _leave();
      WidgetsBinding.instance.addPostFrameCallback((Duration _) => _finish());
    } else if (_run.isCompleted) {
      _leave();
      if (_out.isDismissed) _out.forward();
    }
  }

  /// Tells the caller the exit has started, once. It runs after the frame, so
  /// the caller may set state in it even when the exit began during a build.
  void _leave() {
    if (_leaving) return;
    _leaving = true;
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (mounted) widget.onLeaving?.call();
    });
  }

  void _finish() {
    if (!mounted || _finished || widget.failure != null || !widget.ready) return;
    _finished = true;
    widget.onFinished?.call();
  }

  @override
  void dispose() {
    _run.dispose();
    _out.dispose();
    super.dispose();
  }

  /// The ring now, or null before the release and after the ring has ended. It
  /// grows from the logo size to [AstrLayout.w233] on [AstrCurves.orbitOut] and
  /// its colour falls along the [Mag] ladder, from [Mag.m2] to transparent.
  Widget? _ring() {
    // Whole microseconds, so the edges of the ring are exact.
    final int elapsed = (_run.value * _sequence.inMicroseconds).round();
    final int start = _releaseAt.inMicroseconds;
    if (elapsed < start || elapsed >= start + AstrTime.f89.inMicroseconds) return null;
    final double raw = (elapsed - start) / AstrTime.f89.inMicroseconds;
    final double diameter = AstrSize.markLarge +
        (AstrLayout.w233 - AstrSize.markLarge) * AstrCurves.orbitOut.transform(raw);
    // Ten stops, m2 to m10 then transparent: nine equal segments, linear.
    final List<double> stops = <double>[...Mag.steps.sublist(2), 0];
    final double position = AstrCurves.linear.transform(raw) * (stops.length - 1);
    final int segment = position.floor().clamp(0, stops.length - 2);
    final double alpha = stops[segment] + (stops[segment + 1] - stops[segment]) * (position - segment);
    return CustomPaint(
      size: const Size.square(AstrSize.markLarge),
      painter: AstrStartupRingPainter(
        diameter: diameter,
        color: AstrRoles.accent.withValues(alpha: alpha),
        strokeWidth: AstrSpace.f2,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String? failure = widget.failure;
    final String? status = widget.status;
    final VoidCallback? retry = widget.onRetry;
    final EdgeInsets padding = EdgeInsets.fromLTRB(
        AstrSpace.f21, AstrSpace.f21, AstrSpace.f21, AstrSpace.f21 + MediaQuery.paddingOf(context).bottom);

    return FadeTransition(
      opacity: _screenOpacity,
      child: AstrScreen(
        underNavBar: false,
        // The space grey 950 ground with the Moffat glow in deep space 900, at
        // full strength: `.app-startup-sky` on the web.
        background: ColoredBox(
          color: AstrColors.spaceGrey[950]!,
          child: DecoratedBox(decoration: BoxDecoration(gradient: AstrGradients.moffat(AstrColors.deepSpace[900]!))),
        ),
        body: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) => SingleChildScrollView(
            padding: padding,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: (constraints.maxHeight - padding.vertical).clamp(0, double.infinity)),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      // The logo's box keeps its size, so the dip and the ring
                      // never move the layout; the ring is centred on it.
                      SizedBox.square(
                        dimension: AstrSize.markLarge,
                        child: Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: <Widget>[
                            AnimatedBuilder(
                              animation: _run,
                              builder: (BuildContext context, Widget? child) => _ring() ?? const SizedBox.shrink(),
                            ),
                            FadeTransition(
                              opacity: _logoOpacity,
                              child: ScaleTransition(
                                scale: _logoScale,
                                // The wordmark below already names the screen.
                                child: ExcludeSemantics(
                                  child: Image(image: widget.logo, width: AstrSize.markLarge, height: AstrSize.markLarge),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AstrSpace.f3),
                      FadeTransition(
                        opacity: _wordmarkOpacity,
                        // Pulled up by f21 to cancel the mark's own empty
                        // margin; the column is really that much shorter.
                        child: _AstrPullUp(
                          pull: AstrSpace.f21,
                          child: Semantics(
                            header: true,
                            child: Text('Astr', textAlign: TextAlign.center, style: AstrText.display(2)),
                          ),
                        ),
                      ),
                      if (failure != null || status != null) const SizedBox(height: AstrSpace.f34),
                      Semantics(
                        container: true,
                        liveRegion: true,
                        child: failure != null
                            ? AstrStatus(
                                kind: AstrStatusKind.error,
                                title: failure,
                                actionLabel: retry == null ? null : widget.retryLabel,
                                onAction: retry,
                              )
                            : status == null
                                ? const SizedBox.shrink()
                                : AnimatedOpacity(
                                    // Once the app is ready the step gives way.
                                    opacity: widget.ready ? 0 : 1,
                                    duration: _calm ? Duration.zero : AstrTime.f55,
                                    curve: AstrCurves.orbitIn,
                                    child: FadeTransition(
                                      opacity: _statusOpacity,
                                      child: Text(status,
                                          textAlign: TextAlign.center,
                                          style: AstrType.style(-2)
                                              .copyWith(fontWeight: FontWeight.w400, color: AstrRoles.muted)),
                                    ),
                                  ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A child pulled up by [pull] with its box really shortened by that much, so
/// what follows moves up with it (a negative margin on the web). The child is
/// laid out in full and painted [pull] higher than the top of the box.
class _AstrPullUp extends SingleChildRenderObjectWidget {
  const _AstrPullUp({required this.pull, super.child});

  final double pull;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPullUp(pull);

  @override
  void updateRenderObject(BuildContext context, _RenderPullUp renderObject) => renderObject.pull = pull;
}

class _RenderPullUp extends RenderShiftedBox {
  _RenderPullUp(this._pull) : super(null);

  double _pull;

  double get pull => _pull;

  set pull(double value) {
    if (value == _pull) return;
    _pull = value;
    markNeedsLayout();
  }

  double _shorter(double height) => height > _pull ? height - _pull : 0;

  @override
  double computeMinIntrinsicHeight(double width) => _shorter(child?.getMinIntrinsicHeight(width) ?? 0);

  @override
  double computeMaxIntrinsicHeight(double width) => _shorter(child?.getMaxIntrinsicHeight(width) ?? 0);

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final RenderBox? box = child;
    if (box == null) return constraints.smallest;
    final Size inner = box.getDryLayout(constraints);
    return constraints.constrain(Size(inner.width, _shorter(inner.height)));
  }

  @override
  void performLayout() {
    final RenderBox? box = child;
    if (box == null) {
      size = constraints.smallest;
      return;
    }
    box.layout(constraints, parentUsesSize: true);
    size = constraints.constrain(Size(box.size.width, _shorter(box.size.height)));
    (box.parentData! as BoxParentData).offset = Offset(0, size.height - box.size.height);
  }
}

/// The startup hand-off, composed from the components (`StartupHandoff` on the
/// Time page): [home] underneath, [AstrStartup] on top, and when its exit
/// starts ([AstrStartup.onLeaving]) the Dialog's scrim ([AstrRoles.fill], the
/// colour of the barrier of [AstrDialog]) over the dimmed [home] with the logo
/// [AstrSpinner] centred on it, fading in over [AstrTime.f55] on
/// [AstrCurves.orbitInOut] as the startup fades out. The scrim and the
/// centring belong to this hand-off, not to the spinner, which has no scrim.
///
/// The startup is removed when it has finished; the dimmed [home] and the
/// loader then stay until the caller replaces this widget (the app's router
/// does that when Home is ready). Under reduced motion the dimmed [home] and
/// the still logo show at once. [status], [failure], [onRetry], [retryLabel]
/// and [ready] go to the startup unchanged, and [onFinished] is called when it
/// has finished.
class AstrStartupHandoff extends StatefulWidget {
  const AstrStartupHandoff({
    super.key,
    required this.home,
    required this.logo,
    this.status,
    this.failure,
    this.onRetry,
    this.retryLabel = 'Retry',
    this.ready = false,
    this.onFinished,
  });

  /// What comes next, drawn under the startup and dimmed by the scrim.
  final Widget home;

  /// The mark, for the startup and for the logo spinner.
  final ImageProvider logo;
  final String? status;
  final String? failure;
  final VoidCallback? onRetry;
  final String retryLabel;
  final bool ready;
  final VoidCallback? onFinished;

  @override
  State<AstrStartupHandoff> createState() => _AstrStartupHandoffState();
}

class _AstrStartupHandoffState extends State<AstrStartupHandoff> {
  bool _leaving = false;
  bool _finished = false;

  @override
  Widget build(BuildContext context) {
    final bool calm = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        widget.home,
        if (_leaving)
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: calm ? 1 : 0, end: 1),
            duration: calm ? Duration.zero : AstrTime.f55,
            curve: AstrCurves.orbitInOut,
            builder: (BuildContext context, double opacity, Widget? child) => Opacity(opacity: opacity, child: child),
            child: ColoredBox(
              color: AstrRoles.fill,
              child: Center(child: AstrSpinner(shape: AstrSpinnerShape.logo, logo: widget.logo)),
            ),
          ),
        if (!_finished)
          AstrStartup(
            logo: widget.logo,
            status: widget.status,
            failure: widget.failure,
            onRetry: widget.onRetry,
            retryLabel: widget.retryLabel,
            ready: widget.ready,
            onLeaving: () => setState(() => _leaving = true),
            onFinished: () {
              setState(() => _finished = true);
              widget.onFinished?.call();
            },
          ),
      ],
    );
  }
}
