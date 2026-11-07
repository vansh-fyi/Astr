import 'package:flutter/material.dart';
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
import 'astr_widgets.dart';

/// The frame of a screen: the page ground, an optional sky [background]
/// behind everything, a fixed [header], and the [body] under it, with
/// pull-to-refresh drawn by the system when [onRefresh] is set.
///
/// The page ground is deep space nine hundred fifty (website/AGENTS.md, Colour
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
  });

  final Widget body;

  /// A fixed header, such as [AstrScreenHeader]. It does not scroll.
  final Widget? header;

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
        backgroundColor: AstrColors.deepSpace[950],
        extendBody: true,
        resizeToAvoidBottomInset: true,
        body: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (background != null) Positioned.fill(child: background!),
            SafeArea(
              bottom: false,
              child: Column(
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

/// The header of a pushed screen: an optional back tile, the [title] at type
/// step 3 with an optional muted [subtitle] under it, and [actions] at the end.
/// The back tile is drawn at 34 with a 55 hit area. Glyphs come from the app,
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
  }) : assert(onBack == null || backIcon != null, 'A back action needs a backIcon');

  final String title;
  final String? subtitle;

  /// Shows the back tile when set.
  final VoidCallback? onBack;
  final IconData? backIcon;

  /// Accessible name of the back tile.
  final String backLabel;

  /// Controls at the end of the header, 8 apart.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final VoidCallback? back = onBack;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AstrSpace.f21, AstrSpace.f13, AstrSpace.f21, AstrSpace.f13),
      child: Row(
        children: <Widget>[
          if (back != null) ...<Widget>[
            AstrHitTarget(
              onPressed: back,
              child: AstrGlassTile(icon: backIcon!, label: backLabel, size: AstrTileSize.sm, onPressed: back),
            ),
            const SizedBox(width: AstrSpace.f8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Semantics(
                  header: true,
                  child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AstrText.display(3)),
                ),
                if (subtitle != null) Text(subtitle!, style: AstrText.body.copyWith(color: AstrRoles.muted)),
              ],
            ),
          ),
          for (final Widget action in actions) ...<Widget>[
            const SizedBox(width: AstrSpace.f8),
            action,
          ],
        ],
      ),
    );
  }
}

/// The head of a section: a small label, one line, and an optional [trailing]
/// widget at the end, 8 apart. It has no outer padding; the parent's gap
/// spaces it.
class AstrSectionHeader extends StatelessWidget {
  const AstrSectionHeader(this.label, {super.key, this.trailing});

  final String label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: AstrSpace.f8,
      children: <Widget>[
        Expanded(
          child: Semantics(
            header: true,
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AstrText.labelSm),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// The startup composition (`AppStartup`): a short brand introduction, then
/// the real work. The actual app [logo] at 89 fades in, dips to the mark size
/// with a tap and springs back with one overshoot while a deep space ring
/// pulses outward from it; the Astr wordmark at display step 4 fades in 13
/// below the logo; 34 below them the turning star spinner with the caller's
/// real-work [status] 8 under it shows while the app is not [ready]. The whole
/// screen then fades out and [onFinished] is called once.
///
/// Timeline (website/content/components/screen.mdx, Startup; a proposal for
/// owner review), in milliseconds from the first frame: 0 to 300 the logo fades
/// in; 300 to 450 it dips to [AstrSize.mark]; 450 to 1050 it springs back with
/// [Curves.easeOutBack]; 450 to 1450 the ring pulses from [AstrSize.markLarge]
/// to [AstrLayout.w233] and fades along the [Mag] ladder; 450 to 750 the
/// wordmark fades in; from 750 the star and status show. The introduction
/// ends at 1450. The exit is the 300 ms feedback fade and starts only once the
/// introduction has run and [ready] is true, so it ends 1750 ms after the
/// first frame at the earliest, and a slow start holds the finished brand
/// with the real status instead of cutting off.
///
/// Only the separate star turns; the brand is never rotated or recoloured.
/// Reduced motion shows the final brand at once with no ring and holds the
/// star, and a [ready] app finishes on the next frame with no fade. Without
/// [ready] and [onFinished] the composition plays and holds, as the bootstrap
/// recovery uses it. The caller sets [status] only while that work runs.
///
/// A critical [failure] replaces the star and status with the shared error
/// [AstrStatus]; Retry appears only with [onRetry], when retrying can recover.
/// A failure never exits, even when [ready] is true. The cluster is centred in
/// the safe area and scrolls instead of clipping on a short screen or at large
/// text.
class AstrStartup extends StatefulWidget {
  const AstrStartup({
    super.key,
    required this.logo,
    this.status,
    this.failure,
    this.onRetry,
    this.retryLabel = 'Retry',
    this.ready = false,
    this.onFinished,
  });

  /// The actual app icon, such as `AssetImage('assets/favicon/Icon.png')`.
  final ImageProvider logo;

  /// The step running now, such as Loading sky data. Null shows no message.
  final String? status;

  /// A failure that stops initialization. Replaces the star and [status].
  final String? failure;

  /// Retries the failed initialization. Shown with [failure] only.
  final VoidCallback? onRetry;
  final String retryLabel;

  /// The app is usable. The exit begins once the introduction has run and this
  /// is true. Ignored while [failure] is set.
  final bool ready;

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
  // The timeline in milliseconds. The 300 ms feedback fade and the 1 s loader
  // cycle are the system's; the dip and the spring are proposals (screen.mdx).
  static const int _kFadeMs = 300;
  static const int _kDipMs = 150;
  static const int _kSpringMs = 600;
  static const int _kPulseStartMs = 450;
  static const int _kPulseMs = 1000;
  static const int _kStatusStartMs = 750;
  static const int _kSequenceMs = 1450;

  // The sequence, from the first frame to the end of the ring.
  late final AnimationController _run =
      AnimationController(vsync: this, duration: const Duration(milliseconds: _kSequenceMs));
  // The exit: the whole screen fades out.
  late final AnimationController _out =
      AnimationController(vsync: this, duration: const Duration(milliseconds: _kFadeMs));

  static double _at(int ms) => ms / _kSequenceMs;

  late final Animation<double> _logoOpacity =
      CurvedAnimation(parent: _run, curve: Interval(0, _at(_kFadeMs), curve: Curves.easeOut));
  // 1 at rest, easeOut down to the mark size, then easeOutBack back to 1.
  late final Animation<double> _logoScale = TweenSequence<double>(<TweenSequenceItem<double>>[
    TweenSequenceItem<double>(tween: ConstantTween<double>(1), weight: _kFadeMs.toDouble()),
    TweenSequenceItem<double>(
        tween: Tween<double>(begin: 1, end: AstrSize.mark / AstrSize.markLarge).chain(CurveTween(curve: Curves.easeOut)),
        weight: _kDipMs.toDouble()),
    TweenSequenceItem<double>(
        tween: Tween<double>(begin: AstrSize.mark / AstrSize.markLarge, end: 1).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: _kSpringMs.toDouble()),
    TweenSequenceItem<double>(
        tween: ConstantTween<double>(1), weight: (_kSequenceMs - _kPulseStartMs - _kSpringMs).toDouble()),
  ]).animate(_run);
  late final Animation<double> _wordmarkOpacity = CurvedAnimation(
      parent: _run, curve: Interval(_at(_kPulseStartMs), _at(_kPulseStartMs + _kFadeMs), curve: Curves.easeOut));
  late final Animation<double> _statusOpacity = CurvedAnimation(
      parent: _run, curve: Interval(_at(_kStatusStartMs), _at(_kStatusStartMs + _kFadeMs), curve: Curves.easeOut));
  late final Animation<double> _screenOpacity =
      Tween<double>(begin: 1, end: 0).animate(CurvedAnimation(parent: _out, curve: Curves.easeOut));

  bool _calm = false;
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
      WidgetsBinding.instance.addPostFrameCallback((Duration _) => _finish());
    } else if (_run.isCompleted && _out.isDismissed) {
      _out.forward();
    }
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

  /// The ring now, or null before the pulse starts and after it has ended. It grows from the logo size to [AstrLayout.w233] and
  /// its colour falls along the [Mag] ladder, from [Mag.m2] to transparent.
  Widget? _ring() {
    final double raw = (_run.value * _kSequenceMs - _kPulseStartMs) / _kPulseMs;
    if (raw < 0 || raw >= 1) return null;
    final double diameter = AstrSize.markLarge +
        (AstrLayout.w233 - AstrSize.markLarge) * Curves.easeOut.transform(raw);
    // Ten stops, m2 to m10 then transparent: nine equal segments.
    final List<double> stops = <double>[...Mag.steps.sublist(2), 0];
    final double position = raw * (stops.length - 1);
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
        background: Opacity(
          opacity: Mag.m3,
          child: DecoratedBox(decoration: BoxDecoration(gradient: AstrGradients.extinction(AstrColors.deepSpace[300]!))),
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
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(AstrRadius.f21),
                                    child: Image(image: widget.logo, width: AstrSize.markLarge, height: AstrSize.markLarge),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AstrSpace.f13),
                      FadeTransition(
                        opacity: _wordmarkOpacity,
                        child: Semantics(
                          header: true,
                          child: Text('Astr', textAlign: TextAlign.center, style: AstrText.display(4)),
                        ),
                      ),
                      const SizedBox(height: AstrSpace.f34),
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
                            : FadeTransition(
                                opacity: _statusOpacity,
                                // Once the app is ready the star and step give way.
                                child: AnimatedOpacity(
                                  opacity: widget.ready ? 0 : 1,
                                  duration: _calm ? Duration.zero : const Duration(milliseconds: _kFadeMs),
                                  curve: Curves.easeOut,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      const AstrSpinner(shape: AstrSpinnerShape.star),
                                      if (status != null) ...<Widget>[
                                        const SizedBox(height: AstrSpace.f8),
                                        Text(status,
                                            textAlign: TextAlign.center,
                                            style: AstrText.body.copyWith(color: AstrRoles.muted)),
                                      ],
                                    ],
                                  ),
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
