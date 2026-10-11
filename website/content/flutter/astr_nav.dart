import 'dart:ui';

import 'package:flutter/material.dart';

import 'astr_glass.dart';
import 'astr_layout.dart';
import 'astr_opacity.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';

/// One tab of the bottom bar.
class AstrNavTab {
  const AstrNavTab({required this.label, required this.icon});

  final String label;

  /// A filled glyph, so the tile's glow reads.
  final IconData icon;
}

/// The bottom tab bar (`AppNavBar variant="bottom"`): a glass bar 89 tall and
/// up to 377 wide with rounded corners and a notch for the centre action. Four
/// tabs, the active one filled and its label lit; the action sits in the notch.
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

  @override
  Widget build(BuildContext context) {
    Widget tab(int i) => _AstrNavItem(tab: tabs[i], active: i == currentIndex, onTap: () => onSelect(i));
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
        child: SizedBox(
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Positioned.fill(
                child: ClipPath(
                  clipper: const _AstrNotchClipper(),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: AstrSpace.f13, sigmaY: AstrSpace.f13),
                    child: const CustomPaint(painter: _AstrNavBarPainter()),
                  ),
                ),
              ),
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AstrSpace.f21),
                  // Each tab gets at most a quarter of the room beside the notch, so a
                  // long label at a large text size truncates instead of overflowing.
                  child: LayoutBuilder(
                    builder: (BuildContext context, BoxConstraints box) {
                      final double slot = (box.maxWidth - AstrSpace.f89) / 4;
                      Widget fit(int i) => ConstrainedBox(constraints: BoxConstraints(maxWidth: slot), child: tab(i));
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[fit(0), fit(1), const SizedBox(width: AstrSpace.f89), fit(2), fit(3)],
                      );
                    },
                  ),
                ),
              ),
              if (actionIcon != null)
                Positioned(
                  top: -AstrSpace.f55 / 2,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: AstrGlassTile(icon: actionIcon!, label: actionLabel, round: true, onPressed: onAction),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tab: a small tile over its micro label. The active tile fills with deep
/// space two hundred and its label lights; the others stay space grey.
class _AstrNavItem extends StatelessWidget {
  const _AstrNavItem({required this.tab, required this.active, required this.onTap});

  final AstrNavTab tab;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // The whole tab selects, as `.app-navbar-tab` does on the web.
    return Semantics(
      selected: active,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AstrSpace.f3,
          children: <Widget>[
            AstrGlassTile(
              icon: tab.icon,
              label: tab.label,
              size: AstrTileSize.sm,
              tone: active ? AstrTone.deepSpace : AstrTone.spaceGrey,
              selected: active,
              onPressed: onTap,
            ),
            ExcludeSemantics(
              child: AnimatedDefaultTextStyle(
                duration: (MediaQuery.maybeDisableAnimationsOf(context) ?? false)
                    ? Duration.zero
                    : const Duration(milliseconds: 300),
                style: AstrText.micro.copyWith(
                  color: active ? AstrRoles.text : AstrRoles.muted,
                  shadows: active
                      ? <Shadow>[
                          Shadow(
                              color: AstrRoles.accent,
                              blurRadius: AstrSpace.f13,
                              offset: const Offset(0, AstrSpace.f1)),
                          Shadow(color: AstrRoles.text.withValues(alpha: Mag.m3), blurRadius: AstrSpace.f1),
                        ]
                      : null,
                ),
                child: Text(tab.label, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        ),
      ),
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

/// The header (`AppNavBar variant="top"`): the location button, the logo and
/// the date stepper, on one glass bar. The words say whether the place and
/// date are current, never the hue alone.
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
    this.place,
    this.updated,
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

  /// Caption under the bar: the resolved place name, such as "Greater London".
  final String? place;

  /// Caption under the bar: data freshness in words, such as "Updated now".
  final String? updated;

  @override
  Widget build(BuildContext context) {
    final Widget bar = _bar();
    if (place == null && updated == null) return bar;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        bar,
        Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AstrSpace.f13, AstrSpace.f5, AstrSpace.f13, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                spacing: AstrSpace.f5,
                children: <Widget>[
                  if (place != null)
                    Flexible(
                      child: Text(place!, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: AstrText.labelSm.copyWith(color: AstrRoles.text)),
                    ),
                  if (updated != null) Text(updated!, style: AstrText.labelSm),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _bar() {
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AstrSpace.f13, vertical: AstrSpace.f8),
          decoration: astrGlassSurface(radius: AstrRadius.f21, edge: AstrRoles.hair),
          child: Row(
            spacing: AstrSpace.f8,
            children: <Widget>[
              Flexible(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: AstrSpace.f144),
                    child: AstrGlassButton(
                      label: location,
                      icon: locationIcon,
                      variant: AstrButtonVariant.glass,
                      compact: true,
                      onPressed: onLocation,
                    ),
                  ),
                ),
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(AstrRadius.f8),
                child: Image(image: logo, width: AstrSpace.f34, height: AstrSpace.f34, semanticLabel: 'Astr'),
              ),
              Row(
                spacing: AstrSpace.f5,
                children: <Widget>[
                  AstrGlassTile(
                      icon: previousIcon, label: 'Previous day', size: AstrTileSize.sm, onPressed: onPreviousDay),
                  AstrGlassButton(label: date, variant: AstrButtonVariant.glass, compact: true, onPressed: onDate),
                  AstrGlassTile(icon: nextIcon, label: 'Next day', size: AstrTileSize.sm, onPressed: onNextDay),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
