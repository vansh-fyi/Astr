import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/celestial_type.dart';
import '../../domain/repositories/i_catalog_repository.dart';
import '../artifacts/catalogue_manifest.dart' show normaliseAliasKey;

/// A source that could not answer a lookup, with the reason it could not.
class CatalogSourceException implements Exception {
  const CatalogSourceException(this.reason, [this.message]);

  final FailureReason reason;
  final String? message;

  @override
  String toString() => message ?? 'Catalogue source failed: ${reason.name}';
}

/// Where one object's identity facts come from, and what a miss means.
///
/// The repository maps a source's answer to a data envelope. It never invents
/// absence: only a source that [isComplete] can turn a miss into evidence.
abstract interface class CatalogObjectSource {
  /// Names the source in the envelope's provenance.
  String get provider;

  int get schemaVersion;

  /// True only when a miss here is validated evidence that the object is not in
  /// the catalogue: a complete, authoritative lookup for this kind of id.
  bool get isComplete;

  /// The object, or null when this source does not list it. Throws
  /// [CatalogSourceException] when the source could not answer and
  /// [FormatException] when its data cannot be read.
  Future<CelestialObject?> find(String id);
}

/// The International Space Station (Phase 17). Its Astr ID was minted once with
/// the ledger tool's `mint_id` and is never derived from the NORAD number
/// (D-08). It is not yet a line of the ledger.
const String kIssObjectId = '3HMYRPXSJMQGP';

/// The NORAD catalogue number bound to [kIssObjectId].
const String kIssNoradNumber = '25544';

/// The station's display name.
const String kIssName = 'International Space Station';

/// Answered by its ID and its exact names, and listed first under Satellites (it is not in the bundled
/// seed list, so no other list or count holds it).
const CelestialObject kIssObject = CelestialObject(
  id: kIssObjectId,
  name: kIssName,
  type: CelestialType.satellite,
  iconPath: 'assets/icons/placeholders/satellite.webp',
);

/// The station's exact names, as `name` keys of [normaliseAliasKey].
const Set<String> _issNameKeys = <String>{'iss', 'international space station', 'norad $kIssNoradNumber'};

/// The station when [query] is one of its three exact names (ISS, International
/// Space Station, NORAD 25544), ignoring ASCII case and runs of ASCII spacing;
/// otherwise null. Nothing is searched or guessed: a part of a
/// name, a longer text and a bare number are not names.
ExactObjectMatch? exactIssMatch(String query) => _issNameKeys.contains(normaliseAliasKey('name', query))
    ? (id: kIssObjectId, name: kIssName, designation: 'NORAD $kIssNoradNumber')
    : null;

/// The bundled starter set. It lists a few dozen objects, so its silence about
/// an id says nothing about the wider catalogue.
class _BundledSeedSource implements CatalogObjectSource {
  const _BundledSeedSource();

  @override
  String get provider => 'bundled-seed';

  @override
  int get schemaVersion => 1;

  @override
  bool get isComplete => false;

  @override
  Future<CelestialObject?> find(String id) async {
    if (id == kIssObjectId) return kIssObject;
    for (final CelestialObject object in CatalogRepositoryImpl._catalog) {
      if (object.id == id) return object;
    }
    return null;
  }
}

/// Implementation of ICatalogRepository using static offline data
class CatalogRepositoryImpl implements ICatalogRepository {
  CatalogRepositoryImpl({CatalogObjectSource? source}) : _source = source ?? const _BundledSeedSource();

  /// Where [getObjectData] looks an object up. Listing and search stay on the
  /// bundled seed.
  final CatalogObjectSource _source;

  // Static catalog data - offline, no external dependencies
  static final List<CelestialObject> _catalog = <CelestialObject>[
    // Solar System
    const CelestialObject(
      id: 'sun',
      name: 'Sun',
      type: CelestialType.star,
      iconPath: 'assets/icons/stars/sun.webp',
      magnitude: -26.74,
      ephemerisId: 0, // SE_SUN
    ),
    const CelestialObject(
      id: 'moon',
      name: 'Moon',
      type: CelestialType.satellite,
      iconPath: 'assets/img/moon_full.webp', // Moon uses phase images
      magnitude: -12.74,
      ephemerisId: 1, // SE_MOON
    ),

    // Planets
    const CelestialObject(
      id: 'mercury',
      name: 'Mercury',
      type: CelestialType.planet,
      iconPath: 'assets/icons/planets/mercury.webp',
      magnitude: -1.9,
      ephemerisId: 1, // SE_MERCURY
    ),
    const CelestialObject(
      id: 'venus',
      name: 'Venus',
      type: CelestialType.planet,
      iconPath: 'assets/icons/planets/venus.webp',
      magnitude: -4.6,
      ephemerisId: 2, // SE_VENUS
    ),
    const CelestialObject(
      id: 'mars',
      name: 'Mars',
      type: CelestialType.planet,
      iconPath: 'assets/icons/planets/mars.webp',
      magnitude: -2.9,
      ephemerisId: 4, // SE_MARS
    ),
    const CelestialObject(
      id: 'jupiter',
      name: 'Jupiter',
      type: CelestialType.planet,
      iconPath: 'assets/icons/planets/jupiter.webp',
      magnitude: -2.9,
      ephemerisId: 5, // SE_JUPITER
    ),
    const CelestialObject(
      id: 'saturn',
      name: 'Saturn',
      type: CelestialType.planet,
      iconPath: 'assets/icons/planets/saturn.webp',
      magnitude: 0.7,
      ephemerisId: 6, // SE_SATURN
    ),
    const CelestialObject(
      id: 'uranus',
      name: 'Uranus',
      type: CelestialType.planet,
      iconPath: 'assets/icons/planets/uranus.webp',
      magnitude: 5.7,
      ephemerisId: 7, // SE_URANUS
    ),
    const CelestialObject(
      id: 'neptune',
      name: 'Neptune',
      type: CelestialType.planet,
      iconPath: 'assets/icons/planets/neptune.webp',
      magnitude: 7.8,
      ephemerisId: 8, // SE_NEPTUNE
    ),

    // Major Stars
    // Major Stars
    const CelestialObject(
      id: 'sirius',
      name: 'Sirius',
      type: CelestialType.star,
      iconPath: 'assets/icons/stars/star.webp',
      magnitude: -1.46,
      ra: 101.287, // 06h 45m 09s
      dec: -16.716, // -16° 42′ 58″
    ),
    const CelestialObject(
      id: 'canopus',
      name: 'Canopus',
      type: CelestialType.star,
      iconPath: 'assets/icons/stars/star.webp',
      magnitude: -0.74,
      ra: 95.988, // 06h 23m 57s
      dec: -52.696, // -52° 41′ 44″
    ),
    const CelestialObject(
      id: 'arcturus',
      name: 'Arcturus',
      type: CelestialType.star,
      iconPath: 'assets/icons/stars/star.webp',
      magnitude: -0.05,
      ra: 213.915, // 14h 15m 40s
      dec: 19.183, // +19° 10′ 57″
    ),
    const CelestialObject(
      id: 'vega',
      name: 'Vega',
      type: CelestialType.star,
      iconPath: 'assets/icons/stars/star.webp',
      magnitude: 0.03,
      ra: 279.234, // 18h 36m 56s
      dec: 38.784, // +38° 47′ 01″
    ),
    const CelestialObject(
      id: 'capella',
      name: 'Capella',
      type: CelestialType.star,
      iconPath: 'assets/icons/stars/star.webp',
      magnitude: 0.08,
      ra: 79.172, // 05h 16m 41s
      dec: 45.998, // +45° 59′ 53″
    ),
    const CelestialObject(
      id: 'rigel',
      name: 'Rigel',
      type: CelestialType.star,
      iconPath: 'assets/icons/stars/star.webp',
      magnitude: 0.13,
      ra: 78.634, // 05h 14m 32s
      dec: -8.202, // -08° 12′ 06″
    ),
    const CelestialObject(
      id: 'procyon',
      name: 'Procyon',
      type: CelestialType.star,
      iconPath: 'assets/icons/stars/star.webp',
      magnitude: 0.34,
      ra: 114.825, // 07h 39m 18s
      dec: 5.225, // +05° 13′ 30″
    ),
    const CelestialObject(
      id: 'betelgeuse',
      name: 'Betelgeuse',
      type: CelestialType.star,
      iconPath: 'assets/icons/stars/star.webp',
      magnitude: 0.50,
      ra: 88.793, // 05h 55m 10s
      dec: 7.407, // +07° 24′ 25″
    ),
    const CelestialObject(
      id: 'altair',
      name: 'Altair',
      type: CelestialType.star,
      iconPath: 'assets/icons/stars/star.webp',
      magnitude: 0.76,
      ra: 297.696, // 19h 50m 47s
      dec: 8.868, // +08° 52′ 06″
    ),
    const CelestialObject(
      id: 'aldebaran',
      name: 'Aldebaran',
      type: CelestialType.star,
      iconPath: 'assets/icons/stars/star.webp',
      magnitude: 0.85,
      ra: 68.980, // 04h 35m 55s
      dec: 16.509, // +16° 30′ 33″
    ),

    // Constellations
    const CelestialObject(
      id: 'orion',
      name: 'Orion',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/orion.webp',
      ra: 83.5,
      dec: 3,
    ),
    const CelestialObject(
      id: 'ursa-major',
      name: 'Ursa Major',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/ursa_major.webp',
      ra: 160,
      dec: 55,
    ),
    const CelestialObject(
      id: 'cassiopeia',
      name: 'Cassiopeia',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/cassiopeia.webp',
      ra: 15,
      dec: 60,
    ),
    const CelestialObject(
      id: 'crux',
      name: 'Crux (Southern Cross)',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/crux.webp',
      ra: 187.5,
      dec: -60,
    ),
    const CelestialObject(
      id: 'scorpius',
      name: 'Scorpius',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/scorpius.webp',
      ra: 253,
      dec: -30,
    ),
    const CelestialObject(
      id: 'leo',
      name: 'Leo',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/leo.webp',
      ra: 165,
      dec: 15,
    ),
    const CelestialObject(
      id: 'gemini',
      name: 'Gemini',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/gemini.webp',
      ra: 105,
      dec: 20,
    ),
    const CelestialObject(
      id: 'andromeda',
      name: 'Andromeda',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/andromeda.webp',
      ra: 12,
      dec: 37,
    ),
    const CelestialObject(
      id: 'cygnus',
      name: 'Cygnus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/cygnus.webp',
      ra: 307.5,
      dec: 40,
    ),
    const CelestialObject(
      id: 'lyra',
      name: 'Lyra',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/lyra.webp',
      ra: 282.5,
      dec: 36,
    ),

    // Deep Sky Objects
    // J2000 centres from OpenNGC v20260501 by Mattia Verga, CC BY-SA 4.0 (credit
    // in NOTICE): NGC0224 and NGC1976 of NGC.csv, Mel022 of addendum.csv, in
    // degrees to six places. A centre is one point, not an edge or a size. Only
    // the centres come from that release, not the magnitudes.
    const CelestialObject(
      id: 'andromeda-galaxy',
      name: 'Andromeda Galaxy (M31)',
      type: CelestialType.galaxy,
      iconPath: 'assets/icons/galaxy/andromeda.webp',
      magnitude: 3.44,
      ra: 10.684792, // 00h 42m 44.35s
      dec: 41.269056, // +41° 16′ 08.6″
    ),
    const CelestialObject(
      id: 'orion-nebula',
      name: 'Orion Nebula (M42)',
      type: CelestialType.nebula,
      iconPath: 'assets/icons/nebula/orion_nebula.webp',
      magnitude: 4,
      ra: 83.818667, // 05h 35m 16.48s
      dec: -5.389667, // -05° 23′ 22.8″
    ),
    const CelestialObject(
      id: 'pleiades',
      name: 'Pleiades (M45)',
      type: CelestialType.cluster,
      iconPath: 'assets/icons/cluster/pleidas.webp',
      magnitude: 1.6,
      ra: 56.869167, // 03h 47m 28.6s
      dec: 24.105278, // +24° 06′ 19″
    ),

    // More constellations: every IAU constellation has its artwork. Centres are the mean direction of each
    // pattern's stars (assets/sky_map), one point, not an outline.
    const CelestialObject(
      id: 'aquila',
      name: 'Aquila',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/aquila.webp',
      ra: 293.7,
      dec: 6.0,
    ),
    const CelestialObject(
      id: 'sculptor',
      name: 'Sculptor',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/sculptor.webp',
      ra: 359.5,
      dec: -33.7,
    ),
    const CelestialObject(
      id: 'ara',
      name: 'Ara',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/ara.webp',
      ra: 261.3,
      dec: -55.5,
    ),
    const CelestialObject(
      id: 'libra',
      name: 'Libra',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/libra.webp',
      ra: 230.1,
      dec: -16.5,
    ),
    const CelestialObject(
      id: 'cetus',
      name: 'Cetus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/cetus.webp',
      ra: 32.8,
      dec: -4.2,
    ),
    const CelestialObject(
      id: 'aries',
      name: 'Aries',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/aries.webp',
      ra: 32.7,
      dec: 22.8,
    ),
    const CelestialObject(
      id: 'scutum',
      name: 'Scutum',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/scutum.webp',
      ra: 280.7,
      dec: -9.8,
    ),
    const CelestialObject(
      id: 'pyxis',
      name: 'Pyxis',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/pyxis.webp',
      ra: 131.2,
      dec: -32.1,
    ),
    const CelestialObject(
      id: 'bootes',
      name: 'Bootes',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/bootes.webp',
      ra: 217.6,
      dec: 26.4,
    ),
    const CelestialObject(
      id: 'caelum',
      name: 'Caelum',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/caelum.webp',
      ra: 69.5,
      dec: -41.3,
    ),
    const CelestialObject(
      id: 'chamaeleon',
      name: 'Chamaeleon',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/chamaeleon.webp',
      ra: 154.0,
      dec: -79.3,
    ),
    const CelestialObject(
      id: 'cancer',
      name: 'Cancer',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/cancer.webp',
      ra: 129.6,
      dec: 19.5,
    ),
    const CelestialObject(
      id: 'capricornus',
      name: 'Capricornus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/capricornus.webp',
      ra: 316.1,
      dec: -18.9,
    ),
    const CelestialObject(
      id: 'carina',
      name: 'Carina',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/carina.webp',
      ra: 137.8,
      dec: -60.5,
    ),
    const CelestialObject(
      id: 'centaurus',
      name: 'Centaurus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/centaurus.webp',
      ra: 203.0,
      dec: -48.8,
    ),
    const CelestialObject(
      id: 'cepheus',
      name: 'Cepheus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/cepheus.webp',
      ra: 332.2,
      dec: 67.4,
    ),
    const CelestialObject(
      id: 'coma-berenices',
      name: 'Coma Berenices',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/coma_berenices.webp',
      ra: 194.2,
      dec: 24.6,
    ),
    const CelestialObject(
      id: 'canes-venatici',
      name: 'Canes Venatici',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/canes_venatici.webp',
      ra: 191.3,
      dec: 39.9,
    ),
    const CelestialObject(
      id: 'auriga',
      name: 'Auriga',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/auriga.webp',
      ra: 81.6,
      dec: 38.7,
    ),
    const CelestialObject(
      id: 'columba',
      name: 'Columba',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/columba.webp',
      ra: 89.2,
      dec: -36.1,
    ),
    const CelestialObject(
      id: 'circinus',
      name: 'Circinus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/circinus.webp',
      ra: 227.3,
      dec: -61.1,
    ),
    const CelestialObject(
      id: 'crater',
      name: 'Crater',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/crater.webp',
      ra: 171.8,
      dec: -16.3,
    ),
    const CelestialObject(
      id: 'corona-australis',
      name: 'Corona Australis',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/corona_australis.webp',
      ra: 284.6,
      dec: -39.2,
    ),
    const CelestialObject(
      id: 'corona-borealis',
      name: 'Corona Borealis',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/corona_borealis.webp',
      ra: 236.0,
      dec: 28.1,
    ),
    const CelestialObject(
      id: 'corvus',
      name: 'Corvus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/corvus.webp',
      ra: 185.5,
      dec: -20.2,
    ),
    const CelestialObject(
      id: 'delphinus',
      name: 'Delphinus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/delphinus.webp',
      ra: 310.0,
      dec: 14.6,
    ),
    const CelestialObject(
      id: 'dorado',
      name: 'Dorado',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/dorado.webp',
      ra: 76.6,
      dec: -60.0,
    ),
    const CelestialObject(
      id: 'draco',
      name: 'Draco',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/draco.webp',
      ra: 252.7,
      dec: 66.6,
    ),
    const CelestialObject(
      id: 'norma',
      name: 'Norma',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/norma.webp',
      ra: 244.0,
      dec: -50.4,
    ),
    const CelestialObject(
      id: 'eridanus',
      name: 'Eridanus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/eridanus.webp',
      ra: 55.1,
      dec: -26.8,
    ),
    const CelestialObject(
      id: 'sagitta',
      name: 'Sagitta',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/sagitta.webp',
      ra: 297.6,
      dec: 18.7,
    ),
    const CelestialObject(
      id: 'fornax',
      name: 'Fornax',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/fornax.webp',
      ra: 45.2,
      dec: -30.7,
    ),
    const CelestialObject(
      id: 'camelopardalis',
      name: 'Camelopardalis',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/camelopardalis.webp',
      ra: 62.3,
      dec: 68.3,
    ),
    const CelestialObject(
      id: 'canis-major',
      name: 'Canis Major',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/canis_major.webp',
      ra: 103.3,
      dec: -22.7,
    ),
    const CelestialObject(
      id: 'grus',
      name: 'Grus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/grus.webp',
      ra: 338.8,
      dec: -45.4,
    ),
    const CelestialObject(
      id: 'hercules',
      name: 'Hercules',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/hercules.webp',
      ra: 257.1,
      dec: 32.9,
    ),
    const CelestialObject(
      id: 'horologium',
      name: 'Horologium',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/horologium.webp',
      ra: 51.2,
      dec: -52.7,
    ),
    const CelestialObject(
      id: 'hydra',
      name: 'Hydra',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/hydra.webp',
      ra: 149.7,
      dec: -9.0,
    ),
    const CelestialObject(
      id: 'hydrus',
      name: 'Hydrus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/hydrus.webp',
      ra: 34.5,
      dec: -70.5,
    ),
    const CelestialObject(
      id: 'indus',
      name: 'Indus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/indus.webp',
      ra: 314.1,
      dec: -53.1,
    ),
    const CelestialObject(
      id: 'lacerta',
      name: 'Lacerta',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/lacerta.webp',
      ra: 336.4,
      dec: 46.8,
    ),
    const CelestialObject(
      id: 'monoceros',
      name: 'Monoceros',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/monoceros.webp',
      ra: 103.5,
      dec: -2.8,
    ),
    const CelestialObject(
      id: 'lepus',
      name: 'Lepus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/lepus.webp',
      ra: 82.9,
      dec: -16.6,
    ),
    const CelestialObject(
      id: 'lupus',
      name: 'Lupus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/lupus.webp',
      ra: 230.3,
      dec: -42.5,
    ),
    const CelestialObject(
      id: 'lynx',
      name: 'Lynx',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/lynx.webp',
      ra: 126.3,
      dec: 46.2,
    ),
    const CelestialObject(
      id: 'antlia',
      name: 'Antlia',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/antlia.webp',
      ra: 153.4,
      dec: -33.5,
    ),
    const CelestialObject(
      id: 'microscopium',
      name: 'Microscopium',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/microscopium.webp',
      ra: 315.8,
      dec: -32.8,
    ),
    const CelestialObject(
      id: 'musca',
      name: 'Musca',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/musca.webp',
      ra: 186.1,
      dec: -69.1,
    ),
    const CelestialObject(
      id: 'octans',
      name: 'Octans',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/octans.webp',
      ra: 314.5,
      dec: -83.6,
    ),
    const CelestialObject(
      id: 'apus',
      name: 'Apus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/apus.webp',
      ra: 240.9,
      dec: -78.8,
    ),
    const CelestialObject(
      id: 'ophiuchus',
      name: 'Ophiuchus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/ophiuchus.webp',
      ra: 256.8,
      dec: -4.1,
    ),
    const CelestialObject(
      id: 'pavo',
      name: 'Pavo',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/pavo.webp',
      ra: 291.1,
      dec: -66.3,
    ),
    const CelestialObject(
      id: 'pegasus',
      name: 'Pegasus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/pegasus.webp',
      ra: 340.9,
      dec: 21.0,
    ),
    const CelestialObject(
      id: 'pictor',
      name: 'Pictor',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/pictor.webp',
      ra: 91.3,
      dec: -56.6,
    ),
    const CelestialObject(
      id: 'perseus',
      name: 'Perseus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/perseus.webp',
      ra: 51.8,
      dec: 42.5,
    ),
    const CelestialObject(
      id: 'equuleus',
      name: 'Equuleus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/equuleus.webp',
      ra: 319.0,
      dec: 8.1,
    ),
    const CelestialObject(
      id: 'canis-minor',
      name: 'Canis Minor',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/canis_minor.webp',
      ra: 113.3,
      dec: 6.8,
    ),
    const CelestialObject(
      id: 'leo-minor',
      name: 'Leo Minor',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/leo_minor.webp',
      ra: 154.0,
      dec: 35.9,
    ),
    const CelestialObject(
      id: 'vulpecula',
      name: 'Vulpecula',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/vulpecula.webp',
      ra: 296.2,
      dec: 26.3,
    ),
    const CelestialObject(
      id: 'ursa-minor',
      name: 'Ursa Minor',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/ursa_minor.webp',
      ra: 236.4,
      dec: 80.0,
    ),
    const CelestialObject(
      id: 'phoenix',
      name: 'Phoenix',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/phoenix.webp',
      ra: 15.1,
      dec: -46.9,
    ),
    const CelestialObject(
      id: 'pisces',
      name: 'Pisces',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/pisces.webp',
      ra: 11.4,
      dec: 9.9,
    ),
    const CelestialObject(
      id: 'piscis-austrinus',
      name: 'Piscis Austrinus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/piscis_austrinus.webp',
      ra: 336.6,
      dec: -30.6,
    ),
    const CelestialObject(
      id: 'volans',
      name: 'Volans',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/volans.webp',
      ra: 119.9,
      dec: -69.0,
    ),
    const CelestialObject(
      id: 'puppis',
      name: 'Puppis',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/puppis.webp',
      ra: 112.6,
      dec: -37.9,
    ),
    const CelestialObject(
      id: 'reticulum',
      name: 'Reticulum',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/reticulum.webp',
      ra: 61.0,
      dec: -62.0,
    ),
    const CelestialObject(
      id: 'sagittarius',
      name: 'Sagittarius',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/sagittarius.webp',
      ra: 284.5,
      dec: -29.4,
    ),
    const CelestialObject(
      id: 'serpens',
      name: 'Serpens',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/serpens.webp',
      ra: 250.5,
      dec: 2.4,
    ),
    const CelestialObject(
      id: 'sextans',
      name: 'Sextans',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/sextans.webp',
      ra: 154.8,
      dec: -0.5,
    ),
    const CelestialObject(
      id: 'mensa',
      name: 'Mensa',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/mensa.webp',
      ra: 75.9,
      dec: -73.7,
    ),
    const CelestialObject(
      id: 'taurus',
      name: 'Taurus',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/taurus.webp',
      ra: 67.0,
      dec: 18.6,
    ),
    const CelestialObject(
      id: 'telescopium',
      name: 'Telescopium',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/telescopium.webp',
      ra: 277.0,
      dec: -47.5,
    ),
    const CelestialObject(
      id: 'tucana',
      name: 'Tucana',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/tucana.webp',
      ra: 353.5,
      dec: -62.2,
    ),
    const CelestialObject(
      id: 'triangulum',
      name: 'Triangulum',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/triangulum.webp',
      ra: 31.6,
      dec: 32.8,
    ),
    const CelestialObject(
      id: 'triangulum-australe',
      name: 'Triangulum Australe',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/triangulum_australe.webp',
      ra: 240.1,
      dec: -67.3,
    ),
    const CelestialObject(
      id: 'aquarius',
      name: 'Aquarius',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/aquarius.webp',
      ra: 337.1,
      dec: -9.2,
    ),
    const CelestialObject(
      id: 'virgo',
      name: 'Virgo',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/virgo.webp',
      ra: 202.2,
      dec: -1.0,
    ),
    const CelestialObject(
      id: 'vela',
      name: 'Vela',
      type: CelestialType.constellation,
      iconPath: 'assets/icons/constellations/vela.webp',
      ra: 143.0,
      dec: -49.5,
    ),

    // More deep-sky objects. J2000 centres and V magnitudes from OpenNGC (Mattia Verga, CC BY-SA 4.0, credit in
    // NOTICE). A centre is one point, not an edge or a size.
    const CelestialObject(
      id: 'triangulum-galaxy',
      name: 'Triangulum Galaxy (M33)',
      type: CelestialType.galaxy,
      iconPath: 'assets/icons/placeholders/galaxy.webp',
      magnitude: 5.79,
      ra: 23.462042,
      dec: 30.660222,
    ),
    const CelestialObject(
      id: 'whirlpool-galaxy',
      name: 'Whirlpool Galaxy (M51)',
      type: CelestialType.galaxy,
      iconPath: 'assets/icons/placeholders/galaxy.webp',
      magnitude: 8.36,
      ra: 202.469625,
      dec: 47.195167,
    ),
    const CelestialObject(
      id: 'bodes-galaxy',
      name: 'Bode’s Galaxy (M81)',
      type: CelestialType.galaxy,
      iconPath: 'assets/icons/placeholders/galaxy.webp',
      magnitude: 6.92,
      ra: 148.888208,
      dec: 69.065306,
    ),
    const CelestialObject(
      id: 'cigar-galaxy',
      name: 'Cigar Galaxy (M82)',
      type: CelestialType.galaxy,
      iconPath: 'assets/icons/placeholders/galaxy.webp',
      magnitude: 8.3,
      ra: 148.969708,
      dec: 69.679389,
    ),
    const CelestialObject(
      id: 'pinwheel-galaxy',
      name: 'Pinwheel Galaxy (M101)',
      type: CelestialType.galaxy,
      iconPath: 'assets/icons/placeholders/galaxy.webp',
      magnitude: 7.9,
      ra: 210.80225,
      dec: 54.348944,
    ),
    const CelestialObject(
      id: 'sombrero-galaxy',
      name: 'Sombrero Galaxy (M104)',
      type: CelestialType.galaxy,
      iconPath: 'assets/icons/placeholders/galaxy.webp',
      magnitude: 8.59,
      ra: 189.997625,
      dec: -11.623056,
    ),
    const CelestialObject(
      id: 'virgo-a',
      name: 'Virgo A (M87)',
      type: CelestialType.galaxy,
      iconPath: 'assets/icons/placeholders/galaxy.webp',
      magnitude: 9.0,
      ra: 187.705917,
      dec: 12.391111,
    ),
    const CelestialObject(
      id: 'sunflower-galaxy',
      name: 'Sunflower Galaxy (M63)',
      type: CelestialType.galaxy,
      iconPath: 'assets/icons/placeholders/galaxy.webp',
      magnitude: 8.61,
      ra: 198.955542,
      dec: 42.029278,
    ),
    const CelestialObject(
      id: 'crab-nebula',
      name: 'Crab Nebula (M1)',
      type: CelestialType.nebula,
      iconPath: 'assets/icons/placeholders/nebula.webp',
      magnitude: 8.4,
      ra: 83.633208,
      dec: 22.014472,
    ),
    const CelestialObject(
      id: 'lagoon-nebula',
      name: 'Lagoon Nebula (M8)',
      type: CelestialType.nebula,
      iconPath: 'assets/icons/placeholders/nebula.webp',
      magnitude: 5.8,
      ra: 270.921958,
      dec: -24.380167,
    ),
    const CelestialObject(
      id: 'eagle-nebula',
      name: 'Eagle Nebula (M16)',
      type: CelestialType.nebula,
      iconPath: 'assets/icons/placeholders/nebula.webp',
      magnitude: 6.0,
      ra: 274.700708,
      dec: -13.807222,
    ),
    const CelestialObject(
      id: 'omega-nebula',
      name: 'Omega Nebula (M17)',
      type: CelestialType.nebula,
      iconPath: 'assets/icons/placeholders/nebula.webp',
      magnitude: 7.0,
      ra: 275.196292,
      dec: -16.171528,
    ),
    const CelestialObject(
      id: 'trifid-nebula',
      name: 'Trifid Nebula (M20)',
      type: CelestialType.nebula,
      iconPath: 'assets/icons/placeholders/nebula.webp',
      magnitude: 8.5,
      ra: 270.675458,
      dec: -22.971889,
    ),
    const CelestialObject(
      id: 'dumbbell-nebula',
      name: 'Dumbbell Nebula (M27)',
      type: CelestialType.nebula,
      iconPath: 'assets/icons/placeholders/nebula.webp',
      magnitude: 7.4,
      ra: 299.901583,
      dec: 22.721028,
    ),
    const CelestialObject(
      id: 'ring-nebula',
      name: 'Ring Nebula (M57)',
      type: CelestialType.nebula,
      iconPath: 'assets/icons/placeholders/nebula.webp',
      magnitude: 8.8,
      ra: 283.395875,
      dec: 33.028583,
    ),
    const CelestialObject(
      id: 'owl-nebula',
      name: 'Owl Nebula (M97)',
      type: CelestialType.nebula,
      iconPath: 'assets/icons/placeholders/nebula.webp',
      magnitude: 9.9,
      ra: 168.698792,
      dec: 55.019028,
    ),
    const CelestialObject(
      id: 'hercules-cluster',
      name: 'Hercules Cluster (M13)',
      type: CelestialType.cluster,
      iconPath: 'assets/icons/placeholders/cluster.webp',
      magnitude: 5.8,
      ra: 250.423458,
      dec: 36.461306,
    ),
    const CelestialObject(
      id: 'm3-cluster',
      name: 'Messier 3 (M3)',
      type: CelestialType.cluster,
      iconPath: 'assets/icons/placeholders/cluster.webp',
      magnitude: 6.39,
      ra: 205.546792,
      dec: 28.375444,
    ),
    const CelestialObject(
      id: 'm5-cluster',
      name: 'Messier 5 (M5)',
      type: CelestialType.cluster,
      iconPath: 'assets/icons/placeholders/cluster.webp',
      magnitude: 5.95,
      ra: 229.640625,
      dec: 2.082694,
    ),
    const CelestialObject(
      id: 'sagittarius-cluster',
      name: 'Sagittarius Cluster (M22)',
      type: CelestialType.cluster,
      iconPath: 'assets/icons/placeholders/cluster.webp',
      magnitude: 5.1,
      ra: 279.100833,
      dec: -23.903417,
    ),
    const CelestialObject(
      id: 'beehive-cluster',
      name: 'Beehive Cluster (M44)',
      type: CelestialType.cluster,
      iconPath: 'assets/icons/placeholders/cluster.webp',
      magnitude: 3.1,
      ra: 130.0925,
      dec: 19.672056,
    ),
    const CelestialObject(
      id: 'ptolemy-cluster',
      name: 'Ptolemy’s Cluster (M7)',
      type: CelestialType.cluster,
      iconPath: 'assets/icons/placeholders/cluster.webp',
      magnitude: 3.3,
      ra: 268.46325,
      dec: -34.792833,
    ),
    const CelestialObject(
      id: 'butterfly-cluster',
      name: 'Butterfly Cluster (M6)',
      type: CelestialType.cluster,
      iconPath: 'assets/icons/placeholders/cluster.webp',
      magnitude: 4.2,
      ra: 265.086458,
      dec: -32.254167,
    ),
    const CelestialObject(
      id: 'wild-duck-cluster',
      name: 'Wild Duck Cluster (M11)',
      type: CelestialType.cluster,
      iconPath: 'assets/icons/placeholders/cluster.webp',
      magnitude: 5.8,
      ra: 282.774958,
      dec: -6.270028,
    ),

    // Artificial satellites. NORAD numbers checked against the CelesTrak SATCAT on 2026-12-27. Identity only: no orbit
    // is verified for them yet.
    const CelestialObject(
      id: 'hubble-space-telescope',
      name: 'Hubble Space Telescope',
      type: CelestialType.satellite,
      iconPath: 'assets/icons/placeholders/satellite.webp',
    ),
    const CelestialObject(
      id: 'tiangong-space-station',
      name: 'Tiangong Space Station',
      type: CelestialType.satellite,
      iconPath: 'assets/icons/placeholders/satellite.webp',
    ),
    const CelestialObject(
      id: 'chandra-x-ray-observatory',
      name: 'Chandra X-ray Observatory',
      type: CelestialType.satellite,
      iconPath: 'assets/icons/placeholders/satellite.webp',
    ),
    const CelestialObject(
      id: 'aqua',
      name: 'Aqua',
      type: CelestialType.satellite,
      iconPath: 'assets/icons/placeholders/satellite.webp',
    ),
  ];

  @override
  Future<Either<Failure, List<CelestialObject>>> getObjectsByType(
    CelestialType type,
  ) async {
    try {
      final List<CelestialObject> listed = _catalog.where((CelestialObject obj) => obj.type == type).toList();
      // Satellites open with the Moon, then the station, then the man-made satellites in the seed's order.
      final List<CelestialObject> filtered = type == CelestialType.satellite
          ? <CelestialObject>[
              ...listed.where((CelestialObject obj) => obj.id == 'moon'),
              kIssObject,
              ...listed.where((CelestialObject obj) => obj.id != 'moon'),
            ]
          : listed;
      return right(filtered);
    } catch (e) {
      return left(CacheFailure('Failed to filter catalog: $e'));
    }
  }

  @override
  Future<DataEnvelope<CelestialObject>> getObjectData(String id) async {
    if (id.trim().isEmpty) {
      return const DataEnvelope<CelestialObject>.failed(FailureReason.unsupportedRequest, message: 'An object id is required.');
    }
    final Provenance provenance = Provenance(provider: _source.provider, schemaVersion: _source.schemaVersion);
    try {
      final CelestialObject? object = await _source.find(id);
      if (object == null) {
        return DataEnvelope<CelestialObject>(
          availability: _source.isComplete ? Availability.confirmedAbsence : Availability.missingCoverage,
          provenance: provenance,
          message: 'Object not found: $id',
        );
      }
      // A payload that is not the object asked for, or has no name, is bad data.
      if (object.id != id || object.name.trim().isEmpty) {
        return DataEnvelope<CelestialObject>(
          availability: Availability.corrupt,
          reason: FailureReason.malformedResponse,
          provenance: provenance,
          message: 'Object data could not be read: $id',
        );
      }
      return DataEnvelope<CelestialObject>(availability: Availability.available, payload: object, provenance: provenance);
    } on CatalogSourceException catch (e) {
      return DataEnvelope<CelestialObject>.failed(e.reason, message: e.message ?? 'Object unavailable: $id');
    } on FormatException catch (e) {
      return DataEnvelope<CelestialObject>(
        availability: Availability.corrupt,
        reason: FailureReason.malformedResponse,
        provenance: provenance,
        message: 'Object data could not be read: ${e.message}',
      );
    } on Object {
      return DataEnvelope<CelestialObject>.failed(FailureReason.providerUnavailable, message: 'Object unavailable: $id');
    }
  }

  @override
  Future<Either<Failure, CelestialObject>> getObjectById(String id) async {
    final DataEnvelope<CelestialObject> envelope = await getObjectData(id);
    final CelestialObject? object = envelope.payload;
    if (object != null) return right(object);
    return left(switch (envelope.availability) {
      Availability.missingCoverage || Availability.confirmedAbsence => CacheFailure('Object not found: $id'),
      Availability.corrupt => DatabaseFailure(envelope.message ?? 'Object data could not be read: $id'),
      _ => CacheFailure(envelope.message ?? 'Object unavailable: $id'),
    });
  }

  @override
  Future<Either<Failure, List<CelestialObject>>> getAllObjects() async {
    try {
      return right(List<CelestialObject>.unmodifiable(_catalog));
    } catch (e) {
      return left(CacheFailure('Failed to load catalog: $e'));
    }
  }
}
