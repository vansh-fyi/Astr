import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'astr_colors.dart';
import 'astr_glass.dart';
import 'astr_nav.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';
import 'astr_theme.dart';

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

class AstrStartup extends StatelessWidget {
  const AstrStartup({
    super.key,
    required this.logo,
    this.status,
    this.failure,
    this.onRetry,
    this.retryLabel = 'Retry',
  });

  final ImageProvider logo;
  final String? status;
  final String? failure;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) => const AstrScreen(body: SizedBox.shrink());
}
