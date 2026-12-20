import '../../../../core/data/data_envelope.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/identity/capability.dart';
import '../../domain/identity/catalog_lookup.dart';
import '../../domain/identity/catalog_object.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/repositories/i_catalog_lookup.dart';
import '../../domain/repositories/i_catalog_repository.dart';
import '../repositories/catalog_repository_impl.dart' show kIssName, kIssNoradNumber, kIssObjectId;
import 'legacy_id_table.dart';

/// Answers the stable [ICatalogLookup] contract from the existing
/// [ICatalogRepository] (D-13), so the bundled seed catalogue sits behind the
/// new contract without changing a screen or the repository.
///
/// Identity comes from [LegacyIdTable]: an alias or canonical ID is mapped to the
/// seed slug the repository still understands, and the repository's
/// [DataEnvelope] is converted to a [CatalogLookup] by an exhaustive switch over
/// [Availability] (D-11). A seed miss, an outage or an unreadable payload is
/// never reported as a confirmed miss: the seed is not a complete source, so a
/// miss in it is an incomplete [CoverageScope].
///
/// The capability set is derived from what the seed states about each object.
/// It is a placeholder for the per-family models of Phase 16 and carries no
/// legacy numeric ephemeris key (D-12).
final class LegacyCatalogLookupAdapter implements ICatalogLookup {
  LegacyCatalogLookupAdapter(this._repository, {LegacyIdTable? table}) : _table = table ?? LegacyIdTable.genesis;

  final ICatalogRepository _repository;
  final LegacyIdTable _table;

  /// Version of the key normalisation the table's aliases carry.
  static const String _kNormaliserVersion = 'legacy-1';

  /// The source release named by a scope when the repository sent no provenance
  /// or the table answered without asking it.
  static const String _kSeedRelease = 'bundled-seed-v1';

  /// The one bundled identity the ledger does not hold yet: the International
  /// Space Station, NORAD 25544 (Phase 17). It holds no orbit; position and
  /// passes come from the observing contract.
  static final CatalogResolved _iss = CatalogResolved(
    object: CatalogObject(
      id: ObjectId.parse(kIssObjectId),
      family: ObjectFamily.artificialSatellite,
      subtype: 'satellite',
      displayName: kIssName,
      aliases: <NamespacedAlias>[
        NamespacedAlias.tryCreate(
          namespaceWire: AliasNamespace.norad.wire,
          text: kIssNoradNumber,
          key: kIssNoradNumber,
          normaliserVersion: _kNormaliserVersion,
        )!,
      ],
      recordVersion: 1,
      capabilities: ObjectCapabilities(<ObjectCapability, CapabilityStatus>{
        for (final ObjectCapability capability in ObjectCapability.values)
          capability: const CapabilityUnsupported(reason: CapabilityAbsenceReason.noOrbitSolution),
      }),
    ),
    provenance: const Provenance(provider: 'bundled-seed', schemaVersion: 1),
  );

  @override
  Future<CatalogLookup> resolveAlias(NamespacedAlias alias) async {
    if (alias.namespace == AliasNamespace.norad && alias.key == kIssNoradNumber) return _iss;
    final ObjectId? id = _table.canonicalFor(alias.namespace, alias.key);
    final QueryMode mode = alias.namespace == AliasNamespace.unknown ? QueryMode.alias : QueryMode.exact;
    if (id == null) return CatalogNotFound(_seedScope(mode: mode));
    return _resolve(id, mode);
  }

  @override
  Future<CatalogLookup> resolveId(ObjectId id) async {
    if (id == _iss.object.id) return _iss;
    return _resolve(id, QueryMode.exact);
  }

  Future<CatalogLookup> _resolve(ObjectId id, QueryMode mode) async {
    final LegacyIdEntry? entry = _table.entryFor(id);
    final String? slug = _table.seedSlugFor(id);
    // The table knows no such identity, or the object has no seed slug (a star
    // only the SQLite file lists): the seed was not asked, so this is not a
    // confirmed miss.
    if (entry == null || slug == null) return CatalogNotFound(_seedScope(mode: mode));
    final DataEnvelope<CelestialObject> envelope = await _repository.getObjectData(slug);
    // No default arm: a new Availability value must fail compilation here.
    return switch (envelope.availability) {
      Availability.available => _resolved(entry, envelope, ResolutionFreshness.current),
      Availability.partial => _resolved(entry, envelope, ResolutionFreshness.partial),
      Availability.stale => _resolved(entry, envelope, ResolutionFreshness.stale),
      Availability.missingCoverage => CatalogNotFound(_scopeOf(envelope, mode: mode, complete: false)),
      Availability.confirmedAbsence => CatalogNotFound(_scopeOf(envelope, mode: mode, complete: true)),
      Availability.unavailable => CatalogUnavailable(envelope.reason ?? FailureReason.providerUnavailable, message: envelope.message),
      Availability.corrupt => CatalogUnavailable(FailureReason.malformedResponse, message: envelope.message),
    };
  }

  /// A usable payload becomes [CatalogResolved]. An envelope that claims data
  /// but carries none is contradictory, so it is unavailable and malformed,
  /// never a miss.
  CatalogLookup _resolved(LegacyIdEntry entry, DataEnvelope<CelestialObject> envelope, ResolutionFreshness freshness) {
    final CelestialObject? payload = envelope.payload;
    if (payload == null) {
      return CatalogUnavailable(envelope.reason ?? FailureReason.malformedResponse, message: envelope.message);
    }
    return CatalogResolved(
      object: _objectFor(entry, payload),
      provenance: envelope.provenance ?? const Provenance(provider: 'legacy-catalog-repository', schemaVersion: 1),
      freshness: freshness,
    );
  }

  CoverageScope _scopeOf(DataEnvelope<CelestialObject> envelope, {required QueryMode mode, required bool complete}) {
    final Provenance? provenance = envelope.provenance;
    final String release = provenance == null ? _kSeedRelease : '${provenance.provider}-v${provenance.schemaVersion}';
    return CoverageScope(sourceReleases: <String>{release}, mode: mode, complete: complete);
  }

  CoverageScope _seedScope({required QueryMode mode}) =>
      CoverageScope(sourceReleases: const <String>{_kSeedRelease}, mode: mode, complete: false);

  CatalogObject _objectFor(LegacyIdEntry entry, CelestialObject payload) {
    return CatalogObject(
      id: entry.id,
      family: entry.family,
      subtype: payload.type.name,
      displayName: payload.name,
      aliases: <NamespacedAlias>[
        for (final LegacyKey key in entry.keys)
          if (NamespacedAlias.tryCreate(
                namespaceWire: key.namespace.wire,
                text: key.key,
                key: key.key,
                normaliserVersion: _kNormaliserVersion,
              )
              case final NamespacedAlias alias)
            alias,
      ],
      recordVersion: 1,
      capabilities: _capabilitiesFor(entry, payload),
    );
  }

  /// What the seed lets this object do.
  ///
  /// Position and rise/set come from an ephemeris body (the seed marks a
  /// solar-system body by the presence of its legacy Swiss identifier, whose
  /// value is never copied) or from a fixed direction. A constellation is a
  /// centre point only. Photometry needs the seed magnitude. No seed object has
  /// an orbit solution. An observing window needs both position and photometry.
  ObjectCapabilities _capabilitiesFor(LegacyIdEntry entry, CelestialObject payload) {
    final bool ephemerisBody = payload.ephemerisId != null;
    final bool fixedDirection = payload.ra != null && payload.dec != null;
    final CapabilityStatus position;
    if (ephemerisBody) {
      position = const CapabilitySupported(ValidityLimit(note: 'computed from the ephemeris'));
    } else if (fixedDirection) {
      final String note = entry.family == ObjectFamily.constellation ? 'centre point only' : 'direction as stated by the bundled seed';
      position = CapabilitySupported(ValidityLimit(note: note));
    } else {
      position = const CapabilityUnsupported(reason: CapabilityAbsenceReason.noPosition);
    }
    final CapabilityStatus photometry = payload.magnitude == null
        ? const CapabilityUnsupported(reason: CapabilityAbsenceReason.noPhotometry)
        : const CapabilitySupported(ValidityLimit(note: 'visual magnitude from the bundled seed'));
    final CapabilityStatus observingWindow;
    if (position is! CapabilitySupported) {
      observingWindow = const CapabilityUnsupported(reason: CapabilityAbsenceReason.noPosition);
    } else if (photometry is! CapabilitySupported) {
      observingWindow = const CapabilityUnsupported(reason: CapabilityAbsenceReason.noPhotometry);
    } else {
      observingWindow = const CapabilitySupported(ValidityLimit(note: 'derived from position and photometry'));
    }
    return ObjectCapabilities(<ObjectCapability, CapabilityStatus>{
      ObjectCapability.position: position,
      ObjectCapability.riseSet: position,
      ObjectCapability.orbit: const CapabilityUnsupported(reason: CapabilityAbsenceReason.noOrbitSolution),
      ObjectCapability.photometry: photometry,
      ObjectCapability.observingWindow: observingWindow,
    });
  }
}
