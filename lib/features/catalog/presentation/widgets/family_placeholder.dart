import '../../domain/identity/catalog_object.dart' show ObjectFamily;
import '../../domain/identity/small_body_kind.dart';

/// The bundled picture an identity shows when it has none of its own: one per family, and for a small body
/// a comet's or an asteroid's. Rows and the detail page read it from here, so the same object looks the
/// same everywhere.
String catalogueFamilyPlaceholder(ObjectFamily family, {String? subtype, String? name}) => switch (family) {
      ObjectFamily.star => 'assets/icons/stars/star.webp',
      ObjectFamily.deepSky => 'assets/icons/placeholders/galaxy.webp',
      ObjectFamily.solarSystem =>
        subtype == 'naturalSatellite' ? 'assets/icons/placeholders/moon.webp' : 'assets/icons/placeholders/dwarf_planet.webp',
      ObjectFamily.smallBody => name != null && smallBodyKindLabel(name) == 'Asteroid'
          ? 'assets/icons/placeholders/asteroid.webp'
          : 'assets/icons/placeholders/comet.webp',
      ObjectFamily.artificialSatellite => 'assets/icons/placeholders/satellite.webp',
      ObjectFamily.constellation => 'assets/icons/constellations/orion.webp',
    };
