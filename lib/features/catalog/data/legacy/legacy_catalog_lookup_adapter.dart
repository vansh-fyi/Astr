import '../../../../core/data/data_envelope.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/identity/capability.dart';
import '../../domain/identity/catalog_lookup.dart';
import '../../domain/identity/catalog_object.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/repositories/i_catalog_lookup.dart';
import '../../domain/repositories/i_catalog_repository.dart';
import 'legacy_id_table.dart';

/// Answers the stable [ICatalogLookup] contract from the existing
/// [ICatalogRepository] (D-13), so the bundled seed catalogue sits behind the
/// new contract without changing a screen or the repository.
///
/// Identity comes from [LegacyIdTable]: an alias or canonical ID is mapped to the
/// seed slug the repository still understands, and the repository's answer is
/// converted to a [CatalogLookup].
final class LegacyCatalogLookupAdapter implements ICatalogLookup {
  LegacyCatalogLookupAdapter(this._repository, {LegacyIdTable? table}) : _table = table ?? LegacyIdTable.genesis;

  final ICatalogRepository _repository;
  final LegacyIdTable _table;

  /// Version of the key normalisation the table's aliases carry.
  static const String _kNormaliserVersion = 'legacy-1';

  @override
  Future<CatalogLookup> resolveAlias(NamespacedAlias alias) async {
    final ObjectId? id = _table.canonicalFor(alias.namespace, alias.key);
    if (id == null) return const CatalogUnavailable(FailureReason.providerUnavailable);
    return resolveId(id);
  }

  @override
  Future<CatalogLookup> resolveId(ObjectId id) async {
    final LegacyIdEntry? entry = _table.entryFor(id);
    final String? slug = _table.seedSlugFor(id);
    if (entry == null || slug == null) return const CatalogUnavailable(FailureReason.providerUnavailable);
    final DataEnvelope<CelestialObject> envelope = await _repository.getObjectData(slug);
    final CelestialObject? payload = envelope.payload;
    if (envelope.availability != Availability.available || payload == null) {
      return const CatalogUnavailable(FailureReason.providerUnavailable);
    }
    return CatalogResolved(
      object: _objectFor(entry, payload),
      provenance: envelope.provenance ?? const Provenance(provider: 'legacy-catalog-repository', schemaVersion: 1),
    );
  }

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

  /// Temporary tracer value: every capability is unsupported until the real
  /// derivation replaces it.
  ObjectCapabilities _capabilitiesFor(LegacyIdEntry entry, CelestialObject payload) {
    const CapabilityStatus notYet = CapabilityUnsupported(reason: CapabilityAbsenceReason.notModelledYet);
    return ObjectCapabilities(<ObjectCapability, CapabilityStatus>{
      for (final ObjectCapability capability in ObjectCapability.values) capability: notYet,
    });
  }
}
