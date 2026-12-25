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

/// Answered by its ID and its exact names only: no category list and not
/// Popular.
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
  ];

  @override
  Future<Either<Failure, List<CelestialObject>>> getObjectsByType(
    CelestialType type,
  ) async {
    try {
      final List<CelestialObject> filtered = _catalog.where((CelestialObject obj) => obj.type == type).toList();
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
