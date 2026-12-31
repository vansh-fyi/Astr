import 'dart:ui';

import 'package:flutter/material.dart';

import 'astr_glass.dart';
import 'astr_layout.dart';
import 'astr_opacity.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';

/// One tab of the bottom bar.
class AstrNavTab {
  const AstrNavTab({required this.label, required this.icon, required this.activeIcon});

  final String label;

  /// The outline glyph, drawn while the tab is not selected.
  final IconData icon;

  /// The filled variant of the same glyph, drawn while the tab is selected.
  final IconData activeIcon;
}

/// The bottom tab bar (`AppNavBar variant="bottom"`): a glass bar 89 tall and
/// up to 377 wide with rounded corners and a notch for the centre action. Four
/// tabs, each a 55 glass tile with only its icon, the active one filled with
/// its filled icon; the action sits in the notch.
class AstrNavBar extends StatelessWidget {
  const AstrNavBar({
    super.key,
    required this.tabs,
    required this.currentIndex,
    required this.onSelect,
    this.actionIcon,
    this.actionLabel = '',
    this.onAction,
  }) : assert(tabs.length == 4, 'The bar holds four tabs, two each side of the notch');

  final List<AstrNavTab> tabs;
  final int currentIndex;
  final ValueChanged<int> onSelect;

  /// The centre action's glyph; null hides the action.
  final IconData? actionIcon;

  /// Accessible name of the centre action.
  final String actionLabel;
  final VoidCallback? onAction;

  static const double height = AstrSpace.f89;

  /// The gap between Home and Objects, and between Forecast and Settings.
  static const double pairGap = AstrSpace.f21;

  /// The least space between the bar's side edge and the outer tile. At the full
  /// 377 it is exactly what is left (377 - 220 - 42 - 89 = 26, 13 a side).
  static const double sideMargin = AstrSpace.f13;

  /// The gap between the bar's bottom edge and the view's bottom inset.
  static const double bottomGap = AstrSpace.f8;

  /// How far above the bar's bottom edge the shell clips each page: the page
  /// passes behind the bar but stops 13 inside it, so nothing shows in the
  /// bar's lower band, the gap or the inset below it.
  static const double pageCutRise = AstrSpace.f13;

  /// Room the widget keeps above the bar for the map tile, which stands 27.5
  /// above the bar's top edge. It is part of the widget's own box, not an
  /// overflow: a tap is only delivered inside the box, so a tile drawn outside it
  /// would take taps on its lower half only. The area is transparent, and the
  /// shell puts no padding above the bar for it.
  static const double overhang = AstrSpace.f34;

  @override
  Widget build(BuildContext context) {
    Widget tab(int i) => _AstrNavItem(tab: tabs[i], active: i == currentIndex, onTap: () => onSelect(i));
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
        child: SizedBox(
          height: overhang + height,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Positioned(
                top: overhang,
                left: 0,
                right: 0,
                height: height,
                child: Stack(
                  children: <Widget>[
                    Positioned.fill(
                      child: ClipPath(
                        clipper: const _AstrNotchClipper(),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(
                              sigmaX: AstrSpace.f13, sigmaY: AstrSpace.f13),
                          child:
                              const CustomPaint(painter: _AstrNavBarPainter()),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: LayoutBuilder(
                        builder: (BuildContext context, BoxConstraints box) {
                          // The tiles are drawn 55 wide, so a tab is its own touch
                          // target. Home and Objects, Forecast and Settings sit
                          // [pairGap] apart; the notch takes the clearance between
                          // Objects and Forecast, up to 89; the rest is the outer
                          // margin, never under [sideMargin]. On a narrow bar the
                          // clearance shrinks first, to 55, then the pair gaps,
                          // then the tiles.
                          const double target = AstrSize.touchTarget;
                          final double inner = box.maxWidth - sideMargin * 2;
                          final double room = inner - tabs.length * target;
                          final double clearance = (room - pairGap * 2)
                              .clamp(AstrSpace.f55, AstrSpace.f89);
                          final double gap =
                              ((room - clearance) / 2).clamp(0, pairGap);
                          final double slot =
                              ((inner - clearance - gap * 2) / tabs.length)
                                  .clamp(0, target);
                          Widget fit(int i) =>
                              SizedBox(width: slot, child: tab(i));
                          return Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              fit(0),
                              SizedBox(width: gap),
                              fit(1),
                              SizedBox(width: clearance),
                              fit(2),
                              SizedBox(width: gap),
                              fit(3),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              if (actionIcon != null)
                Positioned(
                  top: overhang - AstrSpace.f55 / 2,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: AstrGlassTile(
                      icon: actionIcon!,
                      label: actionLabel,
                      round: true,
                      iconSize: AstrSpace.f34,
                      onPressed: onAction,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tab: a 55 glass tile holding only its icon, at the tile's own size (the
/// edge times the golden minor, 21). The label is the tile's accessible name,
/// not drawn. The active tab fills with deep space two hundred and draws the
/// filled variant of its icon; the others stay space grey with the outline.
class _AstrNavItem extends StatelessWidget {
  const _AstrNavItem({required this.tab, required this.active, required this.onTap});

  final AstrNavTab tab;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AstrGlassTile(
      icon: active ? tab.activeIcon : tab.icon,
      label: tab.label,
      tone: active ? AstrTone.deepSpace : AstrTone.spaceGrey,
      selected: active,
      onPressed: onTap,
    );
  }
}

/// The bar outline: radius-21 corners and the notch, 34 deep and 55 to each
/// side of the centre, as `barPath` in `app-nav-bar.tsx`.
Path _astrBarPath(Size size) {
  final double w = size.width;
  final double h = size.height;
  final double c = w / 2;
  const double r = AstrRadius.f21;
  return Path()
    ..moveTo(r, 0)
    ..lineTo(c - AstrSpace.f55, 0)
    ..cubicTo(c - AstrSpace.f34, 0, c - AstrSpace.f34, AstrSpace.f34, c, AstrSpace.f34)
    ..cubicTo(c + AstrSpace.f34, AstrSpace.f34, c + AstrSpace.f34, 0, c + AstrSpace.f55, 0)
    ..lineTo(w - r, 0)
    ..arcToPoint(Offset(w, r), radius: const Radius.circular(r))
    ..lineTo(w, h - r)
    ..arcToPoint(Offset(w - r, h), radius: const Radius.circular(r))
    ..lineTo(r, h)
    ..arcToPoint(Offset(0, h - r), radius: const Radius.circular(r))
    ..lineTo(0, r)
    ..arcToPoint(const Offset(r, 0), radius: const Radius.circular(r))
    ..close();
}

class _AstrNotchClipper extends CustomClipper<Path> {
  const _AstrNotchClipper();

  @override
  Path getClip(Size size) => _astrBarPath(size);

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Fill (ink at magnitude one), sheen, hairline edge, and the notch shine:
/// deep space two hundred, brightest halfway down the notch.
class _AstrNavBarPainter extends CustomPainter {
  const _AstrNavBarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Path bar = _astrBarPath(size);
    final Rect bounds = Offset.zero & size;
    canvas
      ..drawPath(bar, Paint()..color = AstrRoles.fill)
      ..drawPath(
        bar,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[AstrRoles.text.withValues(alpha: Mag.m5), AstrRoles.text.withValues(alpha: Mag.m8)],
          ).createShader(bounds),
      )
      ..drawPath(
        bar,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = AstrSize.hairline
          ..color = AstrRoles.hairStrong,
      );
    final double c = size.width / 2;
    final Path notch = Path()
      ..moveTo(c - AstrSpace.f55, 0)
      ..cubicTo(c - AstrSpace.f34, 0, c - AstrSpace.f34, AstrSpace.f34, c, AstrSpace.f34)
      ..cubicTo(c + AstrSpace.f34, AstrSpace.f34, c + AstrSpace.f34, 0, c + AstrSpace.f55, 0);
    canvas.drawPath(
      notch,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = AstrSpace.f2
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            AstrRoles.accent.withValues(alpha: Mag.m10),
            AstrRoles.accent.withValues(alpha: Mag.m1),
            AstrRoles.accent.withValues(alpha: Mag.m10),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, AstrSpace.f34)),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// The width of each flank of the top bar: two [AstrSize.controlCompact] arrow
/// tiles, the date pill at [_kTopBarDate] and two [AstrSpace.f3] gaps (142).
/// The location pill and the arrows-and-date group both take it, whatever the
/// place name or the date says, so the logo between them sits on the exact
/// centre of the column.
const double _kTopBarFlank = AstrSize.controlCompact * 2 + _kTopBarDate + AstrSpace.f3 * 2;

/// The least width of the date pill: [AstrSpace.f55] and [AstrSpace.f13] (68),
/// which holds the longest date, such as "Mar 30", whole.
const double _kTopBarDate = AstrSpace.f55 + AstrSpace.f13;

/// The header (`AppNavBar variant="top"`): the location button, the logo and
/// the date stepper, each its own glass on the sky, at the edges of the 377
/// column; no bar behind them. The location pill and the stepper group are
/// the same fixed width, so the logo is centred and the stepper never shifts;
/// the date pill is at least 68 wide ([AstrSpace.f55] and [AstrSpace.f13]) and
/// the gap inside the group [AstrSpace.f3]. A date is never cut: at large text
/// the pill widens and the group scales down to its flank. A place name that does not fit ends in an ellipsis on one
/// line, and the button's accessible label keeps the full name. Control
/// height is unchanged ([AstrSize.controlCompact]). The words say whether the
/// place and date are current, never the hue alone.
class AstrTopBar extends StatelessWidget {
  const AstrTopBar({
    super.key,
    required this.location,
    required this.date,
    required this.logo,
    required this.locationIcon,
    required this.previousIcon,
    required this.nextIcon,
    this.onLocation,
    this.onDate,
    this.onPreviousDay,
    this.onNextDay,
  });

  /// Place label, such as "Current Location" or a place name.
  final String location;

  /// Date label, such as "Oct 10".
  final String date;

  /// The real Astr app icon.
  final ImageProvider logo;
  final IconData locationIcon;
  final IconData previousIcon;
  final IconData nextIcon;
  final VoidCallback? onLocation;
  final VoidCallback? onDate;
  final VoidCallback? onPreviousDay;
  final VoidCallback? onNextDay;

  @override
  Widget build(BuildContext context) {
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) {
            // Equal flanks. Only a column narrower than both flanks and the
            // logo shrinks them, together, so the logo stays centred.
            final double room = (box.maxWidth - AstrSpace.f34 - AstrSpace.f8 * 2) / 2;
            final double flank = room < _kTopBarFlank ? room : _kTopBarFlank;
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              spacing: AstrSpace.f8,
              children: <Widget>[
                SizedBox(
                  width: flank,
                  child: AstrGlassButton(
                    label: location,
                    icon: locationIcon,
                    variant: AstrButtonVariant.glass,
                    compact: true,
                    rounded: true,
                    onPressed: onLocation,
                  ),
                ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AstrRadius.f8),
                  child: Image(image: logo, width: AstrSpace.f34, height: AstrSpace.f34, semanticLabel: 'Astr'),
                ),
                SizedBox(
                  width: flank,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: AstrSpace.f3,
                      children: <Widget>[
                        AstrGlassTile(
                            icon: previousIcon, label: 'Previous day', size: AstrTileSize.sm, onPressed: onPreviousDay),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: _kTopBarDate),
                          child: AstrGlassButton(
                              label: date,
                              variant: AstrButtonVariant.glass,
                              compact: true,
                              snug: true,
                              rounded: true,
                              onPressed: onDate),
                        ),
                        AstrGlassTile(icon: nextIcon, label: 'Next day', size: AstrTileSize.sm, onPressed: onNextDay),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
