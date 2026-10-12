import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'astr_glass.dart';
import 'astr_layout.dart';
import 'astr_nav.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';
import 'astr_widgets.dart';

/// Offline and unavailable are normal states, not errors.
enum AstrStatusKind { loading, empty, offline, unavailable, error }

/// A named data state with an optional action. Error words survive red mode.
class AstrStatus extends StatelessWidget {
  const AstrStatus(
      {super.key,
      required this.kind,
      required this.title,
      this.detail,
      this.actionLabel,
      this.onAction});
  final AstrStatusKind kind;
  final String title;
  final String? detail;
  final String? actionLabel;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Center(
          child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
        child: Padding(
            padding: const EdgeInsets.all(AstrSpace.f21),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: AstrSpace.f8,
                children: <Widget>[
                  if (kind == AstrStatusKind.loading) const AstrSpinner(),
                  if (kind == AstrStatusKind.error) const _AstrErrorMark(),
                  Text(title,
                      textAlign: TextAlign.center,
                      style: AstrText.heading.copyWith(
                          color: kind == AstrStatusKind.error
                              ? AstrRoles.text
                              : AstrRoles.muted)),
                  if (detail != null)
                    Text(detail!,
                        textAlign: TextAlign.center, style: AstrText.labelSm),
                  if (actionLabel != null && onAction != null)
                    AstrHitTarget(
                        onPressed: onAction,
                        child: AstrGlassButton(
                            label: actionLabel!,
                            variant: AstrButtonVariant.glass,
                            compact: true,
                            onPressed: onAction)),
                ])),
      ));
}

class _AstrErrorMark extends StatelessWidget {
  const _AstrErrorMark();
  @override
  Widget build(BuildContext context) => Semantics(
      label: 'Error',
      excludeSemantics: true,
      child:
          Text('!', style: AstrText.heading.copyWith(color: AstrRoles.error)));
}

enum AstrToastKind { info, error }

/// Plain glass; error has an exclamation mark as well as the message.
class AstrToast extends StatelessWidget {
  const AstrToast(
      {super.key,
      required this.message,
      this.kind = AstrToastKind.info,
      this.onDismiss});
  final String message;
  final AstrToastKind kind;
  final VoidCallback? onDismiss;
  @override
  Widget build(BuildContext context) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onDismiss,
      child: _AstrFeedbackGlass(
          radius: BorderRadius.circular(AstrRadius.f34 * 2),
          child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AstrSpace.f21, vertical: AstrSpace.f13),
              child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AstrSpace.f8,
                  children: <Widget>[
                    if (kind == AstrToastKind.error) const _AstrErrorMark(),
                    Flexible(
                        child: Text(message,
                            style: AstrText.labelMd,
                            textAlign: TextAlign.center,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis)),
                  ]))));
}

_AstrToastHandle? _activeToast;

/// Replaces the active toast above the nav bar in the root overlay.
void showAstrToast(BuildContext context, String message,
    {AstrToastKind kind = AstrToastKind.info, Duration? duration}) {
  _activeToast?.dismiss();
  final OverlayState overlay = Overlay.of(context, rootOverlay: true);
  final _AstrToastHandle handle = _AstrToastHandle();
  final double bottom =
      AstrNavBar.height + AstrSpace.f34 + MediaQuery.paddingOf(context).bottom;
  final bool still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  handle.entry = OverlayEntry(
      builder: (_) => Positioned(
          left: AstrSpace.f21,
          right: AstrSpace.f21,
          bottom: bottom,
          child: Center(
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
                  child: _AstrToastPresentation(
                      handle: handle,
                      message: message,
                      kind: kind,
                      still: still,
                      duration: duration ??
                          (kind == AstrToastKind.error
                              ? _AstrToastPresentation.errorDuration
                              : _AstrToastPresentation.infoDuration))))));
  _activeToast = handle;
  overlay.insert(handle.entry!);
}

class _AstrToastHandle {
  OverlayEntry? entry;
  Timer? timer;
  void dismiss() {
    timer?.cancel();
    final OverlayEntry? current = entry;
    entry = null;
    if (identical(_activeToast, this)) _activeToast = null;
    current?.remove();
    current?.dispose();
  }
}

class _AstrToastPresentation extends StatefulWidget {
  const _AstrToastPresentation(
      {required this.handle,
      required this.message,
      required this.kind,
      required this.still,
      required this.duration});
  final _AstrToastHandle handle;
  final String message;
  final AstrToastKind kind;
  final bool still;
  final Duration duration;
  // Motion and reading durations, independent of the length scale.
  static const Duration entranceDuration = Duration(milliseconds: 300);
  static const Duration infoDuration = Duration(seconds: 3);
  static const Duration errorDuration = Duration(seconds: 5);
  static const Curve entranceCurve = Curves.easeOutCubic;
  @override
  State<_AstrToastPresentation> createState() => _AstrToastPresentationState();
}

class _AstrToastPresentationState extends State<_AstrToastPresentation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        vsync: this, duration: _AstrToastPresentation.entranceDuration)
      ..forward();
    _fade = CurvedAnimation(
        parent: _controller, curve: _AstrToastPresentation.entranceCurve);
    widget.handle.timer = Timer(widget.duration, widget.handle.dismiss);
  }

  @override
  void dispose() {
    widget.handle.timer?.cancel();
    if (identical(_activeToast, widget.handle)) _activeToast = null;
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget toast = Semantics(
        liveRegion: true,
        label: widget.message,
        child: ExcludeSemantics(
            child: AstrToast(
                message: widget.message,
                kind: widget.kind,
                onDismiss: widget.handle.dismiss)));
    if (!widget.still) {
      toast = SlideTransition(
          position: Tween<Offset>(
                  begin: const Offset(0, AstrLayout.minor), end: Offset.zero)
              .animate(_fade),
          child: toast);
    }
    return FadeTransition(opacity: _fade, child: toast);
  }
}

/// Shared plain-glass sheen and blur; sheets supply top-only corner radii.
class _AstrFeedbackGlass extends StatelessWidget {
  const _AstrFeedbackGlass({required this.radius, required this.child});
  final BorderRadius radius;
  final Widget child;
  @override
  Widget build(BuildContext context) => ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
          filter:
              ImageFilter.blur(sigmaX: AstrSpace.f13, sigmaY: AstrSpace.f13),
          child: DecoratedBox(
              decoration: astrGlassSurface(radius: AstrRadius.f21)
                  .copyWith(borderRadius: radius),
              child: child)));
}
