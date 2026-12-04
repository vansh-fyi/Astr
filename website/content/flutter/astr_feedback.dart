import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'astr_glass.dart';
import 'astr_layout.dart';
import 'astr_nav.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';
import 'astr_time.dart';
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
      this.onAction,
      this.actionBusy = false});
  final AstrStatusKind kind;
  final String title;
  final String? detail;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// The action is running: the status is the spinner alone, with no title,
  /// detail or action, until the answer, so nothing can be pressed twice; the
  /// spinner announces loading. Nothing promises a result.
  final bool actionBusy;
  @override
  Widget build(BuildContext context) => Center(
          child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
        child: Padding(
            padding: const EdgeInsets.all(AstrSpace.f21),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: AstrSpace.f8,
                children: actionBusy
                    ? const <Widget>[AstrSpinner()]
                    : <Widget>[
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
                    AstrBusyAction(label: actionLabel!, onPressed: onAction!),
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

/// Plain glass; error has an exclamation mark as well as the message. Text
/// wraps in full; a blank message draws nothing.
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
  Widget build(BuildContext context) {
    if (message.trim().isEmpty) return const SizedBox.shrink();
    // The root overlay has no Material; supply one so text never inherits the
    // fallback style.
    return Material(
        type: MaterialType.transparency,
        child: GestureDetector(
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
                          if (kind == AstrToastKind.error)
                            const _AstrErrorMark(),
                          Flexible(
                              child: Text(message,
                                  style: AstrText.labelMd,
                                  textAlign: TextAlign.center)),
                        ])))));
  }
}

_AstrToastHandle? _activeToast;

/// Replaces the active toast above the nav bar in the root overlay. One toast
/// at a time; a blank message shows nothing and leaves the active toast.
void showAstrToast(BuildContext context, String message,
    {AstrToastKind kind = AstrToastKind.info, Duration? duration}) {
  if (message.trim().isEmpty) return;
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
  // The entrance is step f21 on the arriving orbit curve (the Toast page, the
  // Time page); the web toast has no entrance.
  static const Duration entranceDuration = AstrTime.f21;
  static const Curve entranceCurve = AstrCurves.orbitOut;
  // Reading times, independent of the length scale. They are dwell times, not
  // movements, so they keep their numbers.
  static const Duration infoDuration = Duration(seconds: 3); // motion-allow: reading time before the toast dismisses, not a movement
  static const Duration errorDuration = Duration(seconds: 5); // motion-allow: reading time before the toast dismisses, not a movement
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
        vsync: this, duration: _AstrToastPresentation.entranceDuration);
    // Reduced motion shows the final state at once: no fade, no slide.
    if (widget.still) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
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
        label: widget.kind == AstrToastKind.error
            ? 'Error: ${widget.message}'
            : widget.message,
        onTap: widget.handle.dismiss,
        onTapHint: 'Dismiss',
        child: ExcludeSemantics(
            child: AstrToast(
                message: widget.message,
                kind: widget.kind,
                onDismiss: widget.handle.dismiss)));
    if (widget.still) return toast;
    toast = SlideTransition(
        position: Tween<Offset>(
                begin: const Offset(0, AstrLayout.minor), end: Offset.zero)
            .animate(_fade),
        child: toast);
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

/// The tall share of the height below the status bar: the major share plus the
/// major share of what is left, which is major times one plus minor, about
/// 85.4 percent (layout.mdx, the golden section). A proposal for owner review,
/// built from the two golden shares with no new token. An expanding sheet opens
/// at it and a content-fit sheet is capped at it.
const double _kSheetTall =
    AstrLayout.major + AstrLayout.major * AstrLayout.minor;

/// Glass modal chrome, with golden snap heights or content-fit scrolling.
/// The close glyph is supplied by the caller, keeping app icon packages out.
/// An optional [footer] is a fixed region under the scrolling body (sheet.mdx).
///
/// The header's tiles ([trailing] and the close tile) sit [AstrSpace.f3] apart,
/// as the top bar's arrows do, and the close tile is space grey. They are
/// drawn [AstrTileSize.sm] with no 55 hit margin around them: that conflicts
/// with the rule that a control drawn smaller than 55 keeps a 55 hit area, and
/// is reported to the owner, not resolved here (OQ-11). Do not wrap them in an
/// [AstrHitTarget].
class AstrSheet extends StatelessWidget {
  const AstrSheet(
      {super.key,
      this.title,
      this.subtitle,
      this.trailing = const <Widget>[],
      this.onClose,
      this.closeIcon,
      required this.children,
      this.bodySidePadding = AstrSpace.f21,
      this.footer,
      this.expand = true})
      : assert(onClose == null || closeIcon != null,
            'A close action needs a closeIcon');
  final String? title;
  final String? subtitle;

  /// Tiles at the end of the header, before the close tile, such as a refresh
  /// [AstrGlassTile] in [AstrTone.spaceGrey]. They keep their drawn size
  /// ([AstrTileSize.sm]) with no 55 hit margin (see the class comment).
  final List<Widget> trailing;
  final VoidCallback? onClose;
  final IconData? closeIcon;
  final List<Widget> children;
  final double bodySidePadding;

  /// Fixed actions under the scrolling body: a hairline above, f21 at the
  /// sides, f34 plus the inset below. The body's own bottom padding drops to
  /// f13 so the two do not stack.
  final Widget? footer;
  final bool expand;
  @override
  Widget build(BuildContext context) {
    final EdgeInsets padding = EdgeInsets.only(
        left: bodySidePadding,
        right: bodySidePadding,
        bottom: footer == null
            ? AstrSpace.f34 + MediaQuery.paddingOf(context).bottom
            : AstrSpace.f13);
    const BorderRadius radius =
        BorderRadius.vertical(top: Radius.circular(AstrRadius.f21));
    Widget pane(Widget body) => _AstrFeedbackGlass(radius: radius, child: body);
    if (expand) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: _kSheetTall,
        minChildSize: AstrLayout.minor,
        maxChildSize: _kSheetTall,
        snap: true,
        snapSizes: const <double>[
          AstrLayout.minor,
          AstrLayout.major,
          _kSheetTall
        ],
        shouldCloseOnMinExtent: false,
        builder: (BuildContext context, ScrollController controller) => pane(
            Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
              _header(),
              Expanded(
                  child: ListView.separated(
                      controller: controller,
                      padding: padding,
                      itemCount: children.length,
                      itemBuilder: (_, int i) => children[i],
                      separatorBuilder: (_, int i) =>
                          const SizedBox(height: AstrSpace.f21))),
              if (footer != null) _footer(context),
            ])),
      );
    }
    return ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * _kSheetTall),
        child: pane(Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Flexible(
                  child: SingleChildScrollView(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                    _header(),
                    Padding(
                        padding: padding,
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: AstrSpace.f21,
                            children: children)),
                  ]))),
              if (footer != null) _footer(context),
            ])));
  }

  Widget _footer(BuildContext context) => DecoratedBox(
      decoration: BoxDecoration(
          border: Border(top: BorderSide(color: AstrRoles.hairStrong))),
      child: Padding(
          padding: EdgeInsets.fromLTRB(
              AstrSpace.f21,
              AstrSpace.f13,
              AstrSpace.f21,
              AstrSpace.f34 + MediaQuery.paddingOf(context).bottom),
          child: footer));

  Widget _header() => Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
        Padding(
            padding: const EdgeInsets.only(top: AstrSpace.f8),
            child: Center(
                child: Container(
                    width: AstrSpace.f34,
                    height: AstrSpace.f3,
                    decoration: ShapeDecoration(
                        color: AstrRoles.track,
                        shape: const StadiumBorder())))),
        Padding(
            padding: const EdgeInsets.fromLTRB(
                AstrSpace.f21, AstrSpace.f13, AstrSpace.f21, AstrSpace.f13),
            child: Row(spacing: AstrSpace.f8, children: <Widget>[
              Expanded(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                    if (title != null)
                      Semantics(
                          header: true,
                          child: Text(title!, style: AstrText.title)),
                    if (subtitle != null)
                      Text(subtitle!, style: AstrText.labelSm),
                  ])),
              // The header's tiles sit f3 apart, as the top bar's arrows do, in
              // space grey so no hue competes with the sheet's content.
              Row(spacing: AstrSpace.f3, children: <Widget>[
                ...trailing,
                if (onClose != null)
                  AstrGlassTile(
                      icon: closeIcon!,
                      label: 'Close',
                      tone: AstrTone.spaceGrey,
                      size: AstrTileSize.sm,
                      onPressed: onClose),
              ]),
            ])),
      ]);
}

/// The motion of a modal route (a sheet or a dialog): in over [AstrTime.f55] on
/// the orbit-out curve, out over the same step on the orbit-in curve. Reduced
/// motion shows and removes it at once. A dialog takes the curves as well; the
/// framework draws a sheet's slide on its own curve, so a sheet takes the steps.
AnimationStyle _modalAnimationStyle(BuildContext context) =>
    (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: AstrTime.f55,
            curve: AstrCurves.orbitOut,
            reverseDuration: AstrTime.f55,
            reverseCurve: AstrCurves.orbitIn);

/// Opens system modal routing around Astr's sheet chrome. Transparent background
/// uses the stop-at-alpha-zero idiom, and the barrier uses the fill role.
Future<T?> showAstrSheet<T>(
        {required BuildContext context,
        required WidgetBuilder builder,
        bool useRootNavigator = true}) =>
    showModalBottomSheet<T>(
        context: context,
        builder: builder,
        useRootNavigator: useRootNavigator,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: false,
        backgroundColor: AstrRoles.ink.withValues(alpha: 0),
        barrierColor: AstrRoles.fill,
        elevation: 0,
        sheetAnimationStyle: _modalAnimationStyle(context));

/// An explicit dialog action is distinct from route/barrier dismissal.
enum AstrDialogResult { primary, secondary, dismissed }

/// Plain-glass modal content, with scroll and full-label action stacking.
class AstrDialog extends StatelessWidget {
  const AstrDialog(
      {super.key,
      required this.title,
      this.message,
      required this.confirmLabel,
      this.cancelLabel = 'Cancel',
      this.confirmTone = AstrTone.deepSpace,
      this.stackActions = false,
      this.onResult});
  final String title;
  final String? message;
  final String confirmLabel;
  final String cancelLabel;
  final AstrTone confirmTone;

  /// Always stack the actions, secondary above primary, f8 apart and both the
  /// full width of the dialog, instead of sharing a row when they fit.
  final bool stackActions;
  final ValueChanged<AstrDialogResult>? onResult;

  void _finish(BuildContext context, AstrDialogResult result) {
    if (onResult != null) {
      onResult!(result);
    } else {
      Navigator.pop(context, result == AstrDialogResult.primary);
    }
  }

  /// Actions stack when both full labels cannot share a row; never shrink them.
  bool _stacks(BuildContext context, double width) {
    double labelWidth(String label) {
      // Measured in the filled default button's own label style.
      final TextPainter painter = TextPainter(
        text: TextSpan(
            text: label,
            style: AstrText.heading.copyWith(fontWeight: FontWeight.w700)),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final double measured = painter.width;
      painter.dispose();
      return measured;
    }

    final double cancel = labelWidth(cancelLabel);
    final double confirm = labelWidth(confirmLabel);
    final double widest = cancel > confirm ? cancel : confirm;
    return (widest + AstrSpace.f21 * 2) * 2 + AstrSpace.f8 > width;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
        final double maxHeight = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : MediaQuery.sizeOf(context).height - AstrSpace.f21 * 2;
        final List<Widget> actions = <Widget>[
          AstrGlassButton(
              label: cancelLabel,
              variant: AstrButtonVariant.glass,
              wrapLabel: true,
              onPressed: () => _finish(context, AstrDialogResult.secondary)),
          AstrGlassButton(
              label: confirmLabel,
              tone: confirmTone,
              wrapLabel: true,
              onPressed: () => _finish(context, AstrDialogResult.primary)),
        ];
        return ConstrainedBox(
            constraints:
                BoxConstraints(maxWidth: AstrLayout.w377, maxHeight: maxHeight),
            child: Semantics(
                scopesRoute: true,
                explicitChildNodes: true,
                child: Material(
                    type: MaterialType.transparency,
                    child: _AstrFeedbackGlass(
                        radius: BorderRadius.circular(AstrRadius.f21),
                        // Padding inside the scroll view keeps focus rings and
                        // pressed glow visible instead of clipping them.
                        child: SingleChildScrollView(
                            padding: const EdgeInsets.all(AstrSpace.f21),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                spacing: AstrSpace.f13,
                                children: <Widget>[
                                  Semantics(
                                      header: true,
                                      namesRoute: true,
                                      child: Text(title,
                                          style: AstrText.display(2))),
                                  if (message != null)
                                    Text(message!,
                                        style: AstrText.body
                                            .copyWith(color: AstrRoles.muted)),
                                  LayoutBuilder(
                                      builder: (BuildContext context,
                                              BoxConstraints space) =>
                                          stackActions ||
                                                  _stacks(
                                                      context, space.maxWidth)
                                              ? Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment
                                                          .stretch,
                                                  spacing: AstrSpace.f8,
                                                  children: actions)
                                              : Row(
                                                  spacing: AstrSpace.f8,
                                                  children: <Widget>[
                                                      for (final Widget action
                                                          in actions)
                                                        Expanded(child: action)
                                                    ])),
                                ]))))));
      });
}

final Expando<Future<void>> _dialogTurns =
    Expando<Future<void>>('Astr dialog ownership');

/// One dialog at a time per navigator. A concurrent request waits for the
/// active dialog to close, then opens its own; every caller receives only its
/// own outcome, never another dialog's explicit action. A waiting caller that
/// is no longer mounted resolves dismissed without opening.
///
/// [stackActions] always stacks the actions. [dismissible] false makes the
/// dialog a required decision: the barrier, Escape and the back gesture do
/// nothing and the only exits are the two actions.
Future<AstrDialogResult> showAstrDialogResult({
  required BuildContext context,
  required String title,
  String? message,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
  AstrTone confirmTone = AstrTone.deepSpace,
  bool stackActions = false,
  bool dismissible = true,
  FocusNode? fallbackFocus,
}) async {
  final NavigatorState navigator = Navigator.of(context, rootNavigator: true);
  final Future<void>? previous = _dialogTurns[navigator];
  final Completer<void> turn = Completer<void>();
  _dialogTurns[navigator] = turn.future;
  try {
    if (previous != null) {
      await previous;
      // Let the closed dialog hand focus back before recording the trigger.
      await WidgetsBinding.instance.endOfFrame;
      if (!context.mounted || !navigator.mounted) {
        return AstrDialogResult.dismissed;
      }
    }
    final FocusNode? previousFocus = FocusManager.instance.primaryFocus;
    final AstrDialogResult result = await showDialog<AstrDialogResult>(
          context: context,
          barrierColor: AstrRoles.fill,
          barrierDismissible: dismissible,
          requestFocus: true,
          traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
          animationStyle: _modalAnimationStyle(context),
          builder: (BuildContext routeContext) => PopScope(
            canPop: dismissible,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AstrSpace.f21),
                child: Center(
                    child: AstrDialog(
                  title: title,
                  message: message,
                  confirmLabel: confirmLabel,
                  cancelLabel: cancelLabel,
                  confirmTone: confirmTone,
                  stackActions: stackActions,
                  onResult: (AstrDialogResult value) =>
                      Navigator.pop(routeContext, value),
                )),
              ),
            ),
          ),
        ) ??
        AstrDialogResult.dismissed;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final FocusNode? target =
          previousFocus?.context != null && previousFocus!.canRequestFocus
              ? previousFocus
              : fallbackFocus;
      if (target?.context != null && target!.canRequestFocus) {
        target.requestFocus();
      }
    });
    return result;
  } finally {
    if (identical(_dialogTurns[navigator], turn.future)) {
      _dialogTurns[navigator] = null;
    }
    turn.complete();
  }
}

/// Compatibility helper: only primary is true; secondary/dismissal are false.
Future<bool> showAstrDialog(
        {required BuildContext context,
        required String title,
        String? message,
        required String confirmLabel,
        String cancelLabel = 'Cancel',
        AstrTone confirmTone = AstrTone.deepSpace,
        bool stackActions = false,
        bool dismissible = true}) async =>
    await showAstrDialogResult(
        context: context,
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        confirmTone: confirmTone,
        stackActions: stackActions,
        dismissible: dismissible) ==
    AstrDialogResult.primary;
