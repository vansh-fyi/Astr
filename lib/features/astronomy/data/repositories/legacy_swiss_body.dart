import 'package:sweph/sweph.dart';

import '../../domain/entities/celestial_body.dart';

/// Temporary backend translation. Remove with the Swiss adapter in B6/D2.
HeavenlyBody legacySwissBody(CelestialBody body) => switch (body) {
  CelestialBody.sun => HeavenlyBody.SE_SUN,
  CelestialBody.moon => HeavenlyBody.SE_MOON,
  CelestialBody.mercury => HeavenlyBody.SE_MERCURY,
  CelestialBody.venus => HeavenlyBody.SE_VENUS,
  CelestialBody.mars => HeavenlyBody.SE_MARS,
  CelestialBody.jupiter => HeavenlyBody.SE_JUPITER,
  CelestialBody.saturn => HeavenlyBody.SE_SATURN,
  CelestialBody.uranus => HeavenlyBody.SE_URANUS,
  CelestialBody.neptune => HeavenlyBody.SE_NEPTUNE,
  CelestialBody.pluto => HeavenlyBody.SE_PLUTO,
};
