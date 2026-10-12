import 'celestial_type.dart';

/// Entity representing a celestial object in the catalog
class CelestialObject { // Declination in degrees (for Deep Sky Objects)

  const CelestialObject({
    required this.id,
    required this.name,
    required this.type,
    required this.iconPath,
    this.magnitude,
    this.ephemerisId,
    this.ra,
    this.dec,
  });
  final String id;
  final String name;
  final CelestialType type;
  final String iconPath;
  final double? magnitude; // Visual magnitude (null for constellations)
  final int? ephemerisId; // Legacy Swiss id: only its presence marks a solar-system body, resolved by name (null otherwise)
  final double? ra; // Right Ascension in degrees (for Deep Sky Objects)
  final double? dec;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CelestialObject &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
