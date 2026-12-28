import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'astr_colors.dart';
import 'astr_layout.dart';
import 'astr_opacity.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';
import 'astr_time.dart';
import 'astr_type.dart';

/// The tones for glass tiles and buttons, named by the colour they are: five
/// accents and the neutral space grey that inactive navigation uses
/// (`.app-navbar-tab .app-tile`). Each is a stop from [AstrColors], so a tone
/// can never drift from the colour system.
enum AstrTone {
  deepSpace,
  auroraGreen,
  auroraPink,
  sodiumAirglow,
  oxygenAirglow,
  spaceGrey;

  Color get color => switch (this) {
        AstrTone.deepSpace => AstrColors.deepSpace[200]!,
        AstrTone.auroraGreen => AstrColors.auroraGreen[400]!,
        AstrTone.auroraPink => AstrColors.auroraPink[400]!,
        AstrTone.sodiumAirglow => AstrColors.sodiumAirglow[400]!,
        AstrTone.oxygenAirglow => AstrColors.oxygenAirglow[400]!,
        AstrTone.spaceGrey => AstrColors.spaceGrey[300]!,
      };
}

/// Tile edge lengths: the Fibonacci steps 34, 55 and 89. The corner radius is
/// the golden minor part of the edge (0.382), which lands on the next
/// Fibonacci radius down: 13, 21 and 34.
enum AstrTileSize {
  sm(AstrSpace.f34),
  md(AstrSpace.f55),
  lg(AstrSpace.f89);

  const AstrTileSize(this.edge);
  final double edge;
}

/// Text and glyphs on a filled tone.
final Color _ink = AstrColors.spaceGrey[950]!;

/// The squeeze of a pressed control (`transform: scale(0.97)` on `:active`).
const double _squeeze = 0.97;

/// The interaction state of a pressable control, as [AstrPressable] hands it
/// to its builder. It mirrors the CSS pseudo-classes: `:hover` ([hovered]),
/// `:focus-visible` ([focused]), `:active` ([pressed]) and `[disabled]`
/// ([enabled] false). [still] is the reduced-motion preference: it drops the
/// lift and the squeeze, and keeps the glow.
@immutable
class AstrPressState {
  const AstrPressState({
    this.hovered = false,
    this.focused = false,
    this.pressed = false,
    this.enabled = true,
    this.still = false,
  });

  /// A mouse is over the control.
  final bool hovered;

  /// The control has focus and the focus should be shown (keyboard use).
  final bool focused;

  /// A pointer is down on the control.
  final bool pressed;

  /// False when the control cannot be used.
  final bool enabled;

  /// Reduced motion: no lift and no squeeze.
  final bool still;

  /// The scale to draw at: 0.97 while pressed, unless motion is reduced.
  double get scale => pressed && !still ? _squeeze : 1;

  /// The vertical offset to draw at: up by [step] (a spacing token, such as
  /// [AstrSpace.f3] for a tile or [AstrSpace.f2] for a button) while hovered.
  /// A press replaces the lift with the squeeze, as `:active` replaces the
  /// hover transform on the web. Reduced motion never lifts.
  double lift(double step) => hovered && !pressed && !still ? -step : 0;

  /// Hovered or pressed: the states that glow.
  bool get active => hovered || pressed;

  /// How long the lift and the squeeze take, going and returning alike: step
  /// f13 (`transition: transform var(--time-f13)`), the floor for a small
  /// movement. Zero when [still], as neither is drawn then.
  Duration get moveDuration => still ? Duration.zero : AstrTime.f13;

  /// How long the glow, the border and the fill take to change: step f21
  /// (`transition: box-shadow var(--time-f21)`). Colour and glow have no
  /// distance and keep their step under reduced motion.
  Duration get glowDuration => AstrTime.f21;
}

/// The shared state machine of every pressable component. It tracks hover,
/// keyboard focus and press, activates on tap, Enter and Space, reads the
/// reduced-motion preference, reports the semantics, and dims the control to
/// [Mag.m2] when it is disabled. The [builder] draws the control for each
/// [AstrPressState]; it never handles input itself.
class AstrPressable extends StatefulWidget {
  const AstrPressable({
    super.key,
    required this.builder,
    this.onPressed,
    this.onLongPress,
    this.enabled = true,
    this.selected,
    this.toggled,
    this.semanticLabel,
    this.button = true,
    this.focusNode,
    this.autofocus = false,
  });

  /// Draws the control for its current state.
  final Widget Function(BuildContext context, AstrPressState state) builder;

  /// Called on tap, Enter and Space.
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;

  /// False disables the control. It is also disabled when both callbacks are null.
  final bool enabled;

  /// Reported to screen readers as the selected state, when not null.
  final bool? selected;

  /// Reported to screen readers as the toggled state of a switch, when not null.
  final bool? toggled;

  /// Accessible name. Leave null when the control's own text names it.
  final String? semanticLabel;

  /// Reported to screen readers as a button. A switch sets this to false.
  final bool button;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<AstrPressable> createState() => _AstrPressableState();
}

class _AstrPressableState extends State<AstrPressable> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  bool get _enabled => widget.enabled && (widget.onPressed != null || widget.onLongPress != null);

  @override
  void didUpdateWidget(AstrPressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_enabled) _pressed = false;
  }

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  void _activate() => widget.onPressed?.call();

  @override
  Widget build(BuildContext context) {
    final bool enabled = _enabled;
    final AstrPressState state = AstrPressState(
      hovered: enabled && _hovered,
      focused: enabled && _focused,
      pressed: enabled && _pressed,
      enabled: enabled,
      still: MediaQuery.maybeDisableAnimationsOf(context) ?? false,
    );

    return Semantics(
      button: widget.button,
      enabled: enabled,
      selected: widget.selected,
      toggled: widget.toggled,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        enabled: enabled,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        mouseCursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _activate()),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(onInvoke: (_) => _activate()),
        },
        onShowFocusHighlight: (bool value) => setState(() => _focused = value),
        // Hover follows the pointer, as `:hover` does, whatever the focus
        // highlight mode; touches never hover.
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            onTapDown: enabled ? (_) => _setPressed(true) : null,
            onTapUp: enabled ? (_) => _setPressed(false) : null,
            onTapCancel: enabled ? () => _setPressed(false) : null,
            onTap: enabled && widget.onPressed != null ? _activate : null,
            onLongPress: enabled ? widget.onLongPress : null,
            child: Opacity(
              opacity: enabled ? 1 : Mag.m2,
              child: widget.builder(context, state),
            ),
          ),
        ),
      ),
    );
  }
}

/// The lift and the squeeze of a pressable control, animated, and skipped
/// under reduced motion. Neither changes the layout.
class _AstrMotion extends StatelessWidget {
  const _AstrMotion({required this.state, required this.lift, required this.child});

  final AstrPressState state;

  /// The hover lift, a spacing token.
  final double lift;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: state.lift(lift)),
      duration: state.moveDuration,
      curve: AstrCurves.orbitOut,
      builder: (BuildContext context, double dy, Widget? child) => Transform.translate(offset: Offset(0, dy), child: child),
      child: AnimatedScale(
        scale: state.scale,
        duration: state.moveDuration,
        curve: AstrCurves.orbitOut,
        child: child,
      ),
    );
  }
}

/// The focus outline of a control (`outline: var(--spacing-f2) solid
/// var(--tone); outline-offset: var(--spacing-f3)`): an [AstrSize.focusRing]
/// stroke in [color] that follows the control's rounded rectangle, set
/// [AstrSpace.f3] outside it. It is painted over the child and outside its
/// bounds, so it never changes the layout.
class AstrFocusRing extends StatelessWidget {
  const AstrFocusRing({
    super.key,
    required this.child,
    required this.visible,
    required this.color,
    required this.radius,
  });

  final Widget child;

  /// Paint the ring; true while keyboard focus is shown.
  final bool visible;
  final Color color;

  /// The control's own corner radius; the ring grows it by its offset.
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _AstrFocusRingPainter(visible: visible, color: color, radius: radius),
      child: child,
    );
  }
}

class _AstrFocusRingPainter extends CustomPainter {
  const _AstrFocusRingPainter({required this.visible, required this.color, required this.radius});

  final bool visible;
  final Color color;
  final BorderRadius radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (!visible) return;
    // The stroke is centred on its path, so the path sits half a ring further
    // out: the ring's inner edge is then exactly the offset away.
    final RRect ring = radius.toRRect(Offset.zero & size).inflate(AstrSpace.f3 + AstrSize.focusRing / 2);
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = AstrSize.focusRing
      ..color = color;
    canvas.drawRRect(ring, paint);
  }

  @override
  bool shouldRepaint(_AstrFocusRingPainter oldDelegate) =>
      oldDelegate.visible != visible || oldDelegate.color != color || oldDelegate.radius != radius;
}

/// The invisible hit area of a compact control: at least [AstrSize.touchTarget]
/// square (55), with the control drawn at its own size in the centre. A tap in
/// the margin calls [onPressed], which should be the control's own action; a
/// tap on the control reaches only the control. The margin adds no semantics
/// node, so screen readers still hear one control.
class AstrHitTarget extends StatelessWidget {
  const AstrHitTarget({super.key, required this.child, this.onPressed});

  final Widget child;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      excludeFromSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: AstrSize.touchTarget, minHeight: AstrSize.touchTarget),
        child: Center(widthFactor: 1, heightFactor: 1, child: child),
      ),
    );
  }
}

/// A glow under a control, in its tone: `0 [y] [blur] -[spread]` in CSS.
List<BoxShadow> _glow(Color color, {required double y, required double blur, required double spread}) =>
    <BoxShadow>[BoxShadow(color: color, blurRadius: blur, spreadRadius: -spread, offset: Offset(0, y))];

/// A tinted glass square holding one glyph, with a bloom of its tone along the
/// bottom edge. When [selected] the tile fills with the tone. Hovered, it
/// lifts and its glow grows; pressed, it squeezes slightly and glows; focused
/// from the keyboard, it shows a ring in its tone. Disabled is [Mag.m2].
///
/// A [decorative] tile is a mark, not a control: a glyph that labels a row, such
/// as the round event-type mark. It draws the same material and tone at rest and
/// at full strength (never the disabled [Mag.m2]), has no press, hover or focus
/// state and is excluded from semantics, so it is not a button and its [label]
/// is never spoken. It honours [round], [size], [tone] and [iconSize].
class AstrGlassTile extends StatelessWidget {
  const AstrGlassTile({
    super.key,
    required this.icon,
    required this.label,
    this.tone = AstrTone.deepSpace,
    this.size = AstrTileSize.md,
    this.selected = false,
    this.round = false,
    this.iconSize,
    this.decorative = false,
    this.onPressed,
  }) : assert(!decorative || onPressed == null,
            'a decorative tile is a mark, not a control: give no onPressed, and its label is not spoken');

  final IconData icon;

  /// Accessible name, read by screen readers. Not spoken when [decorative].
  final String label;
  final AstrTone tone;
  final AstrTileSize size;
  final bool selected;

  /// A fully rounded tile (`.app-tile.is-round`), as the nav bar's centre action.
  final bool round;

  /// The glyph's size; null is the tile edge times the golden minor.
  final double? iconSize;

  /// A mark, not a control (`.app-tile.is-decorative`): no press behaviour, full
  /// strength, excluded from semantics. False (the default) is the pressable tile.
  final bool decorative;
  final VoidCallback? onPressed;

  Widget _body(BorderRadius radius, {required bool lit, required Duration duration}) {
    final Color c = tone.color;
    return Material(
      type: MaterialType.transparency,
      child: AnimatedContainer(
        duration: duration,
        curve: AstrCurves.orbitOut,
        width: size.edge,
        height: size.edge,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: c.withValues(alpha: Mag.m3)),
          color: selected ? c : null,
          gradient: selected
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    Color.alphaBlend(c.withValues(alpha: Mag.m4), _ink),
                    Color.alphaBlend(c.withValues(alpha: Mag.m6), _ink),
                  ],
                ),
          boxShadow: _glow(
            c.withValues(alpha: selected || lit ? Mag.m0 : Mag.m1),
            y: AstrSpace.f13,
            blur: AstrSpace.f34,
            spread: lit ? AstrSpace.f8 : AstrSpace.f13,
          ),
        ),
        child: Icon(
          icon,
          size: iconSize ?? size.edge * AstrLayout.minor,
          color: selected ? _ink : c,
          shadows: selected
              ? null
              : <Shadow>[Shadow(color: c.withValues(alpha: Mag.m1), blurRadius: AstrSpace.f8)],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color c = tone.color;
    final BorderRadius radius = BorderRadius.circular(round ? size.edge / 2 : size.edge * AstrLayout.minor);

    if (decorative) {
      return ExcludeSemantics(child: _body(radius, lit: false, duration: Duration.zero));
    }

    return AstrPressable(
      onPressed: onPressed,
      selected: selected,
      semanticLabel: label,
      builder: (BuildContext context, AstrPressState state) {
        return _AstrMotion(
          state: state,
          lift: AstrSpace.f3,
          child: AstrFocusRing(
            visible: state.focused,
            color: c,
            radius: radius,
            child: _body(radius, lit: state.active, duration: state.glowDuration),
          ),
        );
      },
    );
  }
}

/// Visual weight of an [AstrGlassButton]. Filled is the default.
enum AstrButtonVariant { filled, glass, outline }

/// A pill button, [AstrSize.control] tall (55, the touch target), or
/// [AstrSize.controlCompact] (34). Filled uses the tone as its fill with dark
/// text; glass tints the surface; outline draws only the edge. A glass button
/// can be [selected] (`.app-button.is-glass[aria-selected="true"]`): it fills
/// with its tone, like the filled button, and its label turns ink and bold.
///
/// Hovered, it lifts and glows; pressed, it squeezes slightly and glows in its
/// tone, even the quiet variants. A compact glass or outline button is a quiet
/// control, often one of many in a row: it glows only while pressed. Focused
/// from the keyboard, it shows a ring in its tone. Disabled is [Mag.m2] with
/// no glow. Its label is a type step: 0, or -1 when compact.
class AstrGlassButton extends StatelessWidget {
  const AstrGlassButton({
    super.key,
    required this.label,
    this.semanticLabel,
    this.icon,
    this.tone = AstrTone.deepSpace,
    this.variant = AstrButtonVariant.filled,
    this.compact = false,
    this.selected = false,
    this.wrapLabel = false,
    this.snug = false,
    this.rounded = false,
    this.onPressed,
  });

  final String label;
  final String? semanticLabel;
  final IconData? icon;
  final AstrTone tone;
  final AstrButtonVariant variant;
  final bool compact;

  /// A rounded rectangle instead of a pill, with the corner of a glass tile of
  /// the same height (the tile edge times [AstrLayout.minor]: [AstrRadius.f13]
  /// when compact, [AstrRadius.f21] otherwise), so a button beside tiles
  /// shares their shape. The top bar's place and date buttons use it.
  final bool rounded;

  /// Side padding steps down to [AstrSpace.f5], for a control fixed narrower
  /// than its label wants (`.is-snug`): the top bar's date pill is
  /// [AstrSpace.f55] wide.
  final bool snug;
  /// Allows a complete label to grow vertically at large text sizes.
  final bool wrapLabel;

  /// The selected state of a glass button, as one of a set of choices.
  /// Ignored by the filled and outline variants.
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final Color c = tone.color;
    final Color text = AstrColors.spaceGrey[50]!;
    final bool chosen = selected && variant == AstrButtonVariant.glass;
    final bool filled = variant == AstrButtonVariant.filled || chosen;
    final bool quiet = compact && !filled;
    final Color fg = filled
        ? _ink
        : switch (variant) {
            AstrButtonVariant.outline => c,
            _ => text,
          };
    final Color tint = Color.alphaBlend(text.withValues(alpha: Mag.m3), c);
    // One corner feeds the surface, the glow and the focus ring alike.
    final double tileCorner = compact ? AstrRadius.f13 : AstrRadius.f21;
    const double pillCorner = AstrRadius.f34 * 2;
    final BorderRadius radius = BorderRadius.circular(rounded ? tileCorner : pillCorner);

    return AstrPressable(
      onPressed: onPressed,
      selected: chosen ? true : null,
      builder: (BuildContext context, AstrPressState state) {
        final List<BoxShadow>? glow = !state.enabled
            ? null
            : state.pressed
                ? quiet
                    ? _glow(c, y: AstrSpace.f8, blur: AstrSpace.f21, spread: AstrSpace.f8)
                    : _glow(c, y: AstrSpace.f13, blur: AstrSpace.f21, spread: AstrSpace.f5)
                : state.hovered && !quiet && variant != AstrButtonVariant.outline
                    ? _glow(c, y: AstrSpace.f13, blur: AstrSpace.f21, spread: AstrSpace.f5)
                    : filled
                        ? _glow(c, y: AstrSpace.f8, blur: AstrSpace.f21, spread: AstrSpace.f8)
                        : null;

        return _AstrMotion(
          state: state,
          lift: AstrSpace.f2,
          child: AstrFocusRing(
            visible: state.focused,
            color: c,
            radius: radius,
            child: Material(
              type: MaterialType.transparency,
              child: AnimatedContainer(
                duration: state.glowDuration,
                curve: AstrCurves.orbitOut,
                height: wrapLabel ? null : compact ? AstrSize.controlCompact : AstrSize.control,
                constraints: wrapLabel ? const BoxConstraints(minHeight: AstrSize.control) : null,
                padding: EdgeInsets.symmetric(horizontal: snug ? AstrSpace.f5 : compact ? AstrSpace.f13 : AstrSpace.f21,
                    vertical: wrapLabel ? AstrSpace.f8 : 0),
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: filled
                        ? tint
                        : switch (variant) {
                            AstrButtonVariant.outline => c,
                            _ => c.withValues(alpha: Mag.m2),
                          },
                  ),
                  color: variant == AstrButtonVariant.outline && state.pressed ? c.withValues(alpha: Mag.m5) : null,
                  gradient: filled
                      ? LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: <Color>[tint, c],
                        )
                      : switch (variant) {
                          AstrButtonVariant.glass => LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Color.alphaBlend(c.withValues(alpha: Mag.m3), _ink),
                                Color.alphaBlend(c.withValues(alpha: Mag.m5), _ink),
                              ],
                            ),
                          _ => null,
                        },
                  boxShadow: glow,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    if (icon != null) ...<Widget>[
                      Icon(icon, size: AstrSize.icon, color: variant == AstrButtonVariant.glass && !chosen ? c : fg),
                      const SizedBox(width: AstrSpace.f8),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        semanticsLabel: semanticLabel,
                        maxLines: wrapLabel ? null : 1,
                        overflow: wrapLabel ? null : TextOverflow.ellipsis,
                        textAlign: wrapLabel ? TextAlign.center : null,
                        style: AstrType.style(compact ? -1 : 0, fontFamily: 'Satoshi').copyWith(
                          fontWeight: filled ? FontWeight.w700 : FontWeight.w500,
                          color: fg,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The glass surface for cards: a sheen over the surface and a hairline edge.
/// The glass material of cards, panels and cells (`background: var(--sheen),
/// var(--fill)` with a hairline edge): the sheen is composited over the fill so
/// both layers show, as on the web. Never adds a glow.
BoxDecoration astrGlassSurface({required double radius, Color? edge}) => BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: edge ?? AstrRoles.hairStrong),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          Color.alphaBlend(AstrRoles.text.withValues(alpha: Mag.m5), AstrRoles.fill),
          Color.alphaBlend(AstrRoles.text.withValues(alpha: Mag.m8), AstrRoles.fill),
        ],
      ),
    );

/// Cards do not glow; glow belongs to buttons and tiles. Mini cards are
/// [AstrSpace.f144] wide and 144 + 21 tall.
class AstrGlassCard extends StatelessWidget {
  const AstrGlassCard({
    super.key,
    required this.child,
    this.width,
    this.height,
  });

  final Widget child;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AstrRadius.f21),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: AstrSpace.f13, sigmaY: AstrSpace.f13),
          child: Container(
            width: width,
            height: height,
            padding: const EdgeInsets.all(AstrSpace.f13),
            decoration: astrGlassSurface(radius: AstrRadius.f21),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A switch. The track is a golden rectangle, 55 by 34, with a 21 thumb; when
/// [compact] it steps down the Fibonacci ladder to 34 by 21 and a 13 thumb.
/// On, the track fills with the tone and the thumb turns dark. Hovered or
/// pressed, the track glows in its tone; Enter and Space flip it; focused from
/// the keyboard, it shows a ring in its tone around the track. Null
/// [onChanged] disables it at [Mag.m2].
class AstrGlassToggle extends StatelessWidget {
  const AstrGlassToggle({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.tone = AstrTone.deepSpace,
    this.compact = false,
  });

  final bool value;

  /// Null disables the switch.
  final ValueChanged<bool>? onChanged;

  /// Accessible name, read by screen readers.
  final String label;
  final AstrTone tone;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final Color c = tone.color;
    final Color text = AstrColors.spaceGrey[50]!;
    final double trackW = compact ? AstrSpace.f34 : AstrSpace.f55;
    final double trackH = compact ? AstrSpace.f21 : AstrSpace.f34;
    final double thumb = compact ? AstrSpace.f13 : AstrSpace.f21;
    final double inset = (trackH - thumb) / 2;
    final ValueChanged<bool>? changed = onChanged;

    return AstrPressable(
      onPressed: changed == null ? null : () => changed(!value),
      toggled: value,
      button: false,
      semanticLabel: label,
      builder: (BuildContext context, AstrPressState state) {
        // The thumb travels the track: 21 units, or 13 when compact, so one
        // step each; it does not move under reduced motion. The track only
        // changes colour and glow, which keep step f21.
        final Duration travel = state.still ? Duration.zero : (compact ? AstrTime.f13 : AstrTime.f21);
        return AstrFocusRing(
          visible: state.focused,
          color: c,
          radius: BorderRadius.circular(trackH),
          child: AnimatedContainer(
            duration: AstrTime.f21,
            curve: AstrCurves.orbitOut,
            width: trackW,
            height: trackH,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(trackH),
              border: Border.all(color: value ? Color.alphaBlend(text.withValues(alpha: Mag.m3), c) : text.withValues(alpha: Mag.m5)),
              gradient: value
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[Color.alphaBlend(text.withValues(alpha: Mag.m3), c), c],
                    )
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: <Color>[text.withValues(alpha: Mag.m5), text.withValues(alpha: Mag.m8)],
                    ),
              boxShadow: value || state.active
                  ? _glow(c, y: AstrSpace.f8, blur: AstrSpace.f21, spread: AstrSpace.f8)
                  : null,
            ),
            child: AnimatedAlign(
              duration: travel,
              curve: AstrCurves.orbitInOut,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: inset - AstrSpace.f1),
                // The thumb colour is feedback, so it keeps step f21 under
                // reduced motion, like the track colour and glow.
                child: AnimatedContainer(
                  duration: AstrTime.f21,
                  curve: AstrCurves.orbitOut,
                  width: thumb,
                  height: thumb,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: value ? _ink : AstrColors.spaceGrey[300],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A text field on the glass material: a label above, the control with an
/// optional leading icon, and a line of help or error text below. The control
/// is [AstrSize.control] tall (55), or [AstrSize.controlCompact] (34); focus
/// draws [tone] on the border. Its text is a type step: 0, or -1 when compact.
///
/// [clearable] adds the clear button (text-field.mdx, "Clear button"): the
/// small [AstrGlassTile] in [AstrTone.spaceGrey] named Clear, inside an
/// [AstrHitTarget], so a tap anywhere in its 55 square clears. It is drawn only
/// while the field is enabled and holds text, and the field keeps its height.
/// A press empties the field, reports '' through [onChanged] and puts focus
/// back in the field. Escape does the same; on an empty field Escape goes on to
/// the ancestors ([DismissIntent]), so a sheet or menu closes. The glyph comes
/// from the caller as [clearIcon], keeping icon packages out of the design
/// layer, as AstrSheet takes its closeIcon. The clear is offered on a
/// single-line field at the default size only: the constructor asserts a
/// [clearIcon], `compact` false and `maxLines` 1.
class AstrGlassTextField extends StatefulWidget {
  const AstrGlassTextField({
    super.key,
    required this.label,
    this.controller,
    this.hintText,
    this.helperText,
    this.errorText,
    this.icon,
    this.tone = AstrTone.deepSpace,
    this.compact = false,
    this.maxLines = 1,
    this.enabled = true,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.keyboardType,
    this.clearable = false,
    this.clearIcon,
    this.onFocusChanged,
    this.unfocusOnTapOutside = false,
    this.clearWhenFocused = false,
  })  : assert(!clearable || clearIcon != null, 'A clear action needs a clearIcon'),
        assert(!clearable || (!compact && maxLines == 1), 'The clear tile needs a single-line field at the default size'),
        assert(onSubmitted == null || maxLines == 1, 'Submit needs a single-line field: Enter in a multiline field starts a new line');

  final String label;
  final TextEditingController? controller;
  final String? hintText;
  final String? helperText;
  final String? errorText;
  final IconData? icon;
  final AstrTone tone;
  final bool compact;

  /// 1 for a single line, more for a multiline field.
  final int maxLines;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  /// Called once with the text when the keyboard action is pressed, on a single-line field. The field keeps focus and
  /// the text, so the keyboard stays up while the answer arrives. Nothing is sent by typing, clearing or losing focus.
  final ValueChanged<String>? onSubmitted;

  /// The keyboard action key. Left null it is the platform default, or Search when [onSubmitted] is set.
  final TextInputAction? textInputAction;
  final TextInputType? keyboardType;

  /// Offers the Clear tile while the field is enabled and holds text.
  final bool clearable;

  /// The close glyph of the Clear tile, supplied by the caller.
  final IconData? clearIcon;

  /// Told when the field gains or loses focus, so a screen can show what belongs to a focused field.
  final ValueChanged<bool>? onFocusChanged;

  /// Whether a press anywhere outside the field, other than inside a [TextFieldTapRegion], ends its focus
  /// and puts the keyboard away.
  final bool unfocusOnTapOutside;

  /// Offers the Clear tile for as long as the field has focus, even with no text. Pressing it on an empty field
  /// ends the focus: the same as pressing outside it.
  final bool clearWhenFocused;

  @override
  State<AstrGlassTextField> createState() => _AstrGlassTextFieldState();
}

class _AstrGlassTextFieldState extends State<AstrGlassTextField> {
  TextEditingController? _owned;
  late final FocusNode _focus = FocusNode(onKeyEvent: _onKey);
  late bool _hasText;

  TextEditingController get _controller => widget.controller ?? _owned!;

  bool get _offersClear => widget.clearable && widget.enabled;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) _owned = TextEditingController();
    _controller.addListener(_onText);
    _hasText = _controller.text.isNotEmpty;
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(AstrGlassTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    (oldWidget.controller ?? _owned)?.removeListener(_onText);
    if (widget.controller == null) {
      _owned = TextEditingController(text: oldWidget.controller?.text);
    } else {
      _owned?.dispose();
      _owned = null;
    }
    _controller.addListener(_onText);
    _hasText = _controller.text.isNotEmpty;
  }

  @override
  void dispose() {
    _controller.removeListener(_onText);
    _focus.removeListener(_onFocus);
    _owned?.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool _hadFocus = false;

  void _onFocus() {
    final bool has = _focus.hasFocus;
    if (has == _hadFocus) return;
    _hadFocus = has;
    if (widget.clearWhenFocused && mounted) setState(() {});
    widget.onFocusChanged?.call(has);
  }

  /// Rebuilds only when the text turns empty or not empty: the tile comes and goes.
  void _onText() {
    final bool hasText = _controller.text.isNotEmpty;
    if (hasText != _hasText) setState(() => _hasText = hasText);
  }

  /// Escape clears a field holding text and stops there; otherwise it goes on to the ancestors.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    if (!_offersClear || _controller.text.isEmpty) return KeyEventResult.ignored;
    _clear();
    return KeyEventResult.handled;
  }

  /// Submitting leaves focus where it is.
  void _keepFocus() {}

  void _clear() {
    if (_controller.text.isEmpty) {
      _focus.unfocus();
      return;
    }
    _controller.clear();
    widget.onChanged?.call('');
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final Color text = AstrRoles.text;
    final Color muted = AstrRoles.muted;
    final Color error = AstrRoles.error;
    final bool compact = widget.compact;
    final double radius = compact ? AstrRadius.f8 : AstrRadius.f13;
    final int step = compact ? -1 : 0;
    final bool showClear = _offersClear && (_hasText || (widget.clearWhenFocused && _hadFocus));

    OutlineInputBorder border(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: color),
        );

    return Opacity(
      opacity: widget.enabled ? 1 : Mag.m2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(widget.label, style: AstrText.labelMd),
          const SizedBox(height: AstrSpace.f5),
          TextField(
            controller: _controller,
            focusNode: _focus,
            enabled: widget.enabled,
            onChanged: widget.onChanged,
            onTapOutside: widget.unfocusOnTapOutside ? (PointerDownEvent _) => _focus.unfocus() : null,
            onSubmitted: widget.onSubmitted,
            // A supplied onEditingComplete replaces the default unfocus that Search, Done and Go would do.
            onEditingComplete: widget.onSubmitted == null ? null : _keepFocus,
            textInputAction: widget.textInputAction ?? (widget.onSubmitted == null ? null : TextInputAction.search),
            keyboardType: widget.keyboardType,
            maxLines: widget.maxLines,
            style: AstrType.style(step).copyWith(color: text),
            cursorColor: widget.tone.color,
            decoration: InputDecoration(
              hintText: widget.hintText,
              hintStyle: AstrType.style(step).copyWith(color: muted.withValues(alpha: Mag.m1)),
              helperText: widget.helperText,
              helperStyle: AstrText.labelSm,
              errorText: widget.errorText,
              errorStyle: AstrText.labelSm.copyWith(color: error),
              prefixIcon: widget.icon == null ? null : Icon(widget.icon, size: compact ? AstrSpace.f13 : AstrSize.icon, color: muted),
              suffixIcon: showClear
                  ? AstrHitTarget(
                      onPressed: _clear,
                      child: AstrGlassTile(
                        icon: widget.clearIcon!,
                        label: 'Clear',
                        size: AstrTileSize.sm,
                        tone: AstrTone.spaceGrey,
                        onPressed: _clear,
                      ),
                    )
                  : null,
              suffixIconConstraints: const BoxConstraints(minWidth: AstrSize.touchTarget, minHeight: AstrSize.touchTarget),
              filled: true,
              fillColor: text.withValues(alpha: Mag.m7),
              constraints: BoxConstraints(minHeight: compact ? AstrSize.controlCompact : AstrSize.control),
              contentPadding: EdgeInsets.symmetric(horizontal: compact ? AstrSpace.f8 : AstrSpace.f13, vertical: AstrSpace.f13),
              enabledBorder: border(text.withValues(alpha: Mag.m5)),
              focusedBorder: border(widget.tone.color),
              errorBorder: border(error),
              focusedErrorBorder: border(error),
              disabledBorder: border(text.withValues(alpha: Mag.m5)),
            ),
          ),
        ],
      ),
    );
  }
}
