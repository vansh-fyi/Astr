import 'package:equatable/equatable.dart';

enum AstronomyHeightDatum { wgs84Ellipsoid }

sealed class AstronomyHeight extends Equatable {
  const AstronomyHeight();

  double get metres;
  String get source;
  AstronomyHeightDatum get datum => AstronomyHeightDatum.wgs84Ellipsoid;

  @override
  List<Object> get props => <Object>[metres, source];
}

/// A height already verified in WGS84 ellipsoidal metres by its source.
/// Weather-grid MSL height must never be wrapped in this type directly.
final class VerifiedEllipsoidalHeight extends AstronomyHeight {
  const VerifiedEllipsoidalHeight({required this.metres, required this.source});

  @override
  final double metres;
  @override
  final String source;
}

final class AssumedEllipsoidalHeight extends AstronomyHeight {
  const AssumedEllipsoidalHeight();

  @override
  double get metres => 0;
  @override
  String get source => 'Qualified ground-site zero-height assumption';
}

/// Requested coordinates, civil zone and any source-verified observer height.
class AstronomyObserverSite extends Equatable {
  const AstronomyObserverSite({
    required this.latitudeDegrees,
    required this.longitudeDegrees,
    required this.timeZoneId,
    this.verifiedHeight,
    this.isGroundSite = true,
  });

  final double latitudeDegrees;
  final double longitudeDegrees;
  final String timeZoneId;
  final VerifiedEllipsoidalHeight? verifiedHeight;

  /// Only use the ground-height error budget for sites known to be on the ground.
  final bool isGroundSite;

  bool get hasValidCoordinates =>
      latitudeDegrees.isFinite &&
      latitudeDegrees.abs() <= 90 &&
      longitudeDegrees.isFinite &&
      longitudeDegrees.abs() <= 180;

  @override
  List<Object?> get props => <Object?>[
        latitudeDegrees,
        longitudeDegrees,
        timeZoneId,
        verifiedHeight,
        isGroundSite,
      ];
}
