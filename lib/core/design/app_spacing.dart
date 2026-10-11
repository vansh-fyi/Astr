import 'astr_layout.dart';
import 'astr_spacing.dart';

/// Deprecated bridge to the Astr scale (docs/next-steps.md A4, Appendix A and
/// the conversion table in website/AGENTS.md). Only names still in use remain.
/// Migrate each widget to [AstrSpace], [AstrRadius] and [AstrSize], then delete
/// this file.
@Deprecated('Use AstrSpace, AstrRadius and AstrSize')
abstract final class AppSpacing {
  static const double sm = AstrSpace.f8;
  static const double md = AstrSpace.f13;
  static const double lg = AstrSpace.f21;

  static const double kCardRadius = AstrRadius.f21;
  static const double kInnerRadius = AstrRadius.f13;
  static const double kCardPadding = AstrSpace.f13;

  /// Pill ends: half the drawn height.
  static const double kBadgeRadius = AstrSize.controlCompact / 2;
  static const double kExploreButtonRadius = AstrSize.controlCompact / 2;
  static const double kExploreButtonWidth = AstrSpace.f89;
  static const double kExploreButtonHeight = AstrSize.controlCompact;

  static const double kMiniCardWidth = AstrSpace.f144;
  static const double kMiniCardHeight = AstrSpace.f144 + AstrSpace.f21;
  static const double kCloudTrackHeight = AstrSpace.f8;
  static const double kRatingBarHeight = AstrSpace.f5;
  static const double kRatingBarGap = AstrSpace.f5;
  static const double kSunMoonCellHeight = AstrSize.control;

  // Not bridged: the conditions card's fixed frame and absolute offsets. The
  // documented card is a flow layout up to 377 wide with height from content;
  // these go when that card is migrated (Appendix B), not by re-pointing.
  static const double kConditionsCardWidth = 345;
  static const double kConditionsCardHeight = 242;
  static const double kCloudSectionTop = 69;
  static const double kSunMoonLabelTop = 12;
  static const double kSunMoonTimeTop = 31;
}
