import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import 'astr_glass.dart';
import 'astr_layout.dart';
import 'astr_opacity.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';

/// The cloud bar's states (`state` on `AppCloudBar`).
enum AstrCloudBarState { data, loading, error }

/// Cloud cover as a glowing track: label and percentage over an 8-high track
/// whose fill grows to the value. Loading shows a spinner and an empty track;
/// error shows a mark and a message in place of the track.
class AstrCloudBar extends StatelessWidget {
  const AstrCloudBar({
    super.key,
    required this.value,
    this.state = AstrCloudBarState.data,
    this.message,
  });

  /// Cloud cover in percent, 0 to 100.
  final double value;
  final AstrCloudBarState state;

  /// Error text; defaults to "Weather unavailable".
  final String? message;

  @override
  Widget build(BuildContext context) {
    final bool still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final double fraction = state == AstrCloudBarState.loading ? 0 : value.clamp(0, 100) / 100;
    final Widget trailing = switch (state) {
      AstrCloudBarState.loading => Semantics(
          label: 'Loading',
          child: SizedBox.square(
            dimension: AstrSpace.f13,
            child: CircularProgressIndicator(
              strokeWidth: AstrSpace.f2,
              color: AstrRoles.text,
              value: still ? Mag.m1 : null,
            ),
          ),
        ),
      AstrCloudBarState.error => Semantics(
          label: 'Error',
          child: Text('!', style: AstrText.heading.copyWith(color: AstrRoles.error)),
        ),
      AstrCloudBarState.data => Text('${value.round()}%', style: AstrText.labelMd),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(AstrSpace.f21, AstrSpace.f13, AstrSpace.f21, AstrSpace.f21),
      decoration: astrGlassSurface(radius: AstrRadius.f13, edge: AstrRoles.hair),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[Text('Cloud Cover', style: AstrText.labelMd), trailing],
          ),
          const SizedBox(height: AstrSpace.f8),
          if (state == AstrCloudBarState.error)
            Text(message ?? 'Weather unavailable', style: AstrText.labelSm.copyWith(color: AstrRoles.error))
          else
            Container(
              height: AstrSpace.f8,
              alignment: Alignment.centerLeft,
              decoration: ShapeDecoration(shape: const StadiumBorder(), color: AstrRoles.track),
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(end: fraction),
                duration: still ? Duration.zero : const Duration(seconds: 1),
                curve: Curves.easeOutCubic,
                builder: (BuildContext context, double t, Widget? _) => FractionallySizedBox(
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
        ],
      ),
    );
  }
}

/// The mini card frame: 144 by 144 + 21, glass, blurred behind. No glow.
class _AstrMiniCard extends StatelessWidget {
  const _AstrMiniCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AstrRadius.f21),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: AstrSpace.f13, sigmaY: AstrSpace.f13),
          child: Container(
            width: AstrSpace.f144,
            height: AstrSpace.f144 + AstrSpace.f21,
            padding: const EdgeInsets.all(AstrSpace.f13),
            decoration: astrGlassSurface(radius: AstrRadius.f21),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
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

/// The Astr zone as a pill, the sky label, the sky brightness and five rating
/// bars. Zone 1 lights five bars and zone 9 lights one.
class AstrVisibilityCard extends StatelessWidget {
  const AstrVisibilityCard({super.key, required this.zone, required this.mpsas});

  /// The Astr zone, 1 to 9.
  final int zone;

  /// Sky brightness in magnitudes per square arcsecond.
  final double mpsas;

  /// Sky label as the card words it.
  static String skyLabel(int zone) =>
      zone <= 2 ? 'Dark Sky' : zone <= 4 ? 'Rural Sky' : zone <= 6 ? 'Suburban Sky' : 'Urban Sky';

  /// Lit bars: zone 1 lights five, zone 9 lights one.
  static int activeBars(int zone) => (5 - ((zone - 1) / 2).floor()).clamp(0, 5);

  @override
  Widget build(BuildContext context) {
    final int bars = activeBars(zone);
    return _AstrMiniCard(
      children: <Widget>[
        _AstrCardHead(
          label: 'VISIBILITY',
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: AstrSpace.f8, vertical: AstrSpace.f3),
            decoration: ShapeDecoration(
              shape: StadiumBorder(side: BorderSide(color: AstrRoles.accent)),
              color: AstrRoles.accent.withValues(alpha: Mag.m4),
            ),
            child: Text(
              'Zone $zone',
              style: AstrText.micro.copyWith(fontWeight: FontWeight.w700, color: AstrRoles.accentInk),
            ),
          ),
        ),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: AstrSpace.f2,
            children: <Widget>[
              Text(skyLabel(zone), maxLines: 1, softWrap: false, style: AstrText.title),
              Text('${mpsas.toStringAsFixed(2)} MPSAS', style: AstrText.labelSm),
            ],
          ),
        ),
        Row(
          spacing: AstrSpace.f5,
          children: List<Widget>.generate(5, (int i) {
            final bool on = i < bars;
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
      ],
    );
  }
}

/// The painted moon for a phase angle, its illuminated percentage and the
/// phase name.
class AstrMoonCard extends StatelessWidget {
  const AstrMoonCard({
    super.key,
    required this.angle,
    this.illumination,
    this.assetDirectory = 'assets/img/',
  });

  /// Phase angle in degrees: 0 new, 180 full.
  final double angle;

  /// Illuminated fraction, 0 to 1; derived from [angle] when omitted.
  final double? illumination;

  /// Folder holding the `moon_*.webp` artwork.
  final String assetDirectory;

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
    final ({String asset, String label}) p = phase(angle);
    final int lit = ((illumination ?? (1 - math.cos(angle * math.pi / 180)) / 2) * 100).round();
    return _AstrMiniCard(
      children: <Widget>[
        _AstrCardHead(
          label: 'MOON',
          trailing: Text('$lit%', style: AstrText.labelSm.copyWith(color: AstrRoles.text)),
        ),
        Expanded(
          child: Center(
            child: Image.asset(
              '$assetDirectory${p.asset}.webp',
              width: AstrSpace.f89,
              height: AstrSpace.f89,
              fit: BoxFit.contain,
              semanticLabel: p.label,
            ),
          ),
        ),
        Text(p.label, textAlign: TextAlign.center, style: AstrText.labelMd),
      ],
    );
  }
}

/// One rise or set cell: a small label over the local time, or `--:--`.
class AstrTimeCell extends StatelessWidget {
  const AstrTimeCell({super.key, required this.label, this.time});

  final String label;

  /// Local time, already formatted; null shows `--:--`.
  final String? time;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: AstrSpace.f55,
      decoration: astrGlassSurface(radius: AstrRadius.f13, edge: AstrRoles.hair),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Text(label, style: AstrText.labelSm),
          Text(time ?? '--:--', style: AstrText.labelMd),
        ],
      ),
    );
  }
}

/// The headline card: title and subtitle with the compact Explore button, the
/// cloud bar and the four rise and set cells. Up to 377 wide; its height comes
/// from its content.
class AstrConditionsCard extends StatelessWidget {
  const AstrConditionsCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.cloud,
    this.cloudState = AstrCloudBarState.data,
    this.cloudMessage,
    this.sunrise,
    this.sunset,
    this.moonrise,
    this.moonset,
    this.onExplore,
  });

  final String title;
  final String subtitle;

  /// Cloud cover in percent.
  final double cloud;
  final AstrCloudBarState cloudState;
  final String? cloudMessage;
  final String? sunrise;
  final String? sunset;
  final String? moonrise;
  final String? moonset;
  final VoidCallback? onExplore;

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
                  AstrCloudBar(value: cloud, state: cloudState, message: cloudMessage),
                  Row(
                    spacing: AstrSpace.f8,
                    children: <Widget>[
                      Expanded(child: AstrTimeCell(label: 'SUNRISE', time: sunrise)),
                      Expanded(child: AstrTimeCell(label: 'SUNSET', time: sunset)),
                      Expanded(child: AstrTimeCell(label: 'MOONRISE', time: moonrise)),
                      Expanded(child: AstrTimeCell(label: 'MOONSET', time: moonset)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
