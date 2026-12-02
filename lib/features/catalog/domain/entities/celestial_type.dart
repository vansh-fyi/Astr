/// Enum defining types of celestial objects in the catalog
enum CelestialType {
  planet,
  satellite,
  star,
  constellation,
  galaxy,
  nebula,
  cluster;

  String get singularName => switch (this) {
        CelestialType.planet => 'Planet',
        CelestialType.satellite => 'Satellite',
        CelestialType.star => 'Star',
        CelestialType.constellation => 'Constellation',
        CelestialType.galaxy => 'Galaxy',
        CelestialType.nebula => 'Nebula',
        CelestialType.cluster => 'Cluster',
      };

  String get displayName {
    switch (this)  {
      case CelestialType.planet:
        return 'Planets';
      case CelestialType.satellite:
        return 'Satellites';
      case CelestialType.star:
        return 'Stars';
      case CelestialType.constellation:
        return 'Constellations';
      case CelestialType.galaxy:
        return 'Galaxies';
      case CelestialType.nebula:
        return 'Nebulae';
      case CelestialType.cluster:
        return 'Clusters';
    }
  }
}
