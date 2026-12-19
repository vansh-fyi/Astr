import '../../../../core/data/data_envelope.dart';
import '../../domain/identity/capability.dart';
import '../../domain/identity/catalog_lookup.dart';
import '../../domain/identity/catalog_object.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/identity/source_record.dart';
import '../../domain/repositories/i_catalog_lookup.dart';
import '../../domain/repositories/i_natural_satellite_directory.dart';
import '../artifacts/catalogue_manifest.dart';
import 'legacy_id_table.dart';
import 'natural_satellite_data.dart';

/// Adds the listed moons of other planets to an exact [ICatalogLookup] (D-01).
///
/// The bundled listing is the dated JPL Solar System Dynamics snapshot of names
/// and identifiers (docs/natural-satellite-directory.md). Every moon keeps its
/// own identity and states that no position, rise or set is supported.
///
/// The inner lookup is always asked. A name it also knows is ambiguous, so
/// neither object is chosen; a name it cannot answer is answered from the
/// bundled listing. Moon aliases live in the `name` namespace only.
final class NaturalSatelliteLookup implements ICatalogLookup, INaturalSatelliteDirectory {
  /// A null or empty [records] is an unavailable listing.
  NaturalSatelliteLookup(this._inner,
      {List<NaturalSatelliteData>? records = naturalSatelliteData, LegacyIdTable? table})
      : _records = records ?? const <NaturalSatelliteData>[],
        _table = table ?? LegacyIdTable.genesis;

  final ICatalogLookup _inner;
  final List<NaturalSatelliteData> _records;
  final LegacyIdTable _table;

  /// The name a source release goes by in a coverage scope.
  static const String sourceRelease = 'jpl-ssd-satellites-$naturalSatelliteRelease';

  static final Provenance _provenance = Provenance(
    provider: 'jpl-ssd-satellites',
    schemaVersion: 1,
    release: naturalSatelliteRelease,
    fetchedAt: DateTime.parse(naturalSatelliteDiscoveryRetrievedUtc),
    hash: naturalSatelliteDiscoverySha256,
  );

  late final List<NaturalSatellite> _satellites = List<NaturalSatellite>.unmodifiable(_records.map(_satellite));

  late final Map<ObjectId, NaturalSatellite> _byId = <ObjectId, NaturalSatellite>{
    for (final NaturalSatellite moon in _satellites) moon.object.id: moon,
  };

  late final Map<String, List<NaturalSatellite>> _byName = _indexNames();

  Map<String, List<NaturalSatellite>> _indexNames() {
    final Map<String, List<NaturalSatellite>> index = <String, List<NaturalSatellite>>{};
    for (final NaturalSatellite moon in _satellites) {
      for (final String key in <String>{for (final NamespacedAlias a in moon.object.aliases) a.key}) {
        (index[key] ??= <NaturalSatellite>[]).add(moon);
      }
    }
    return index;
  }

  List<NaturalSatellite> _named(String text) =>
      _byName[normaliseAliasKey(AliasNamespace.name.wire, text)] ?? const <NaturalSatellite>[];

  @override
  NaturalSatelliteListing list() => _records.isEmpty
      ? const NaturalSatellitesUnresolved(FailureReason.providerUnavailable)
      : NaturalSatellitesListed(satellites: _satellites, scope: _scope(QueryMode.exact), provenance: _provenance);

  @override
  CatalogLookup findByName(String query) {
    if (_records.isEmpty) {
      return const CatalogUnavailable(FailureReason.providerUnavailable, message: 'No natural-satellite listing');
    }
    final List<NaturalSatellite> moons = _named(query);
    if (moons.isEmpty) return CatalogNotFound(_scope(QueryMode.name));
    if (moons.length == 1) return _resolved(moons.single);
    return CatalogAmbiguous(
      candidates: <CatalogCandidate>[for (final NaturalSatellite moon in moons) _candidate(moon, null)],
      reason: AmbiguityReason.sharedCommonName,
    );
  }

  @override
  Future<CatalogLookup> resolveId(ObjectId id) async {
    final CatalogLookup inner = await _inner.resolveId(id);
    final NaturalSatellite? moon = _byId[id];
    if (moon == null) return inner;
    return switch (inner) {
      CatalogResolved() || CatalogAmbiguous() => inner,
      CatalogNotFound() => inner.isConfirmedMiss ? inner : _resolved(moon),
      CatalogUnavailable() => _resolved(moon),
    };
  }

  @override
  Future<CatalogLookup> resolveAlias(NamespacedAlias alias) async {
    final CatalogLookup inner = await _inner.resolveAlias(alias);
    if (alias.namespace != AliasNamespace.name) return inner;
    final List<NaturalSatellite> moons = _named(alias.text);
    if (moons.isEmpty) return inner;
    switch (inner) {
      case CatalogResolved(:final CatalogObject object):
        final List<NaturalSatellite> others = <NaturalSatellite>[
          for (final NaturalSatellite moon in moons)
            if (moon.object.id != object.id) moon,
        ];
        if (others.isEmpty) return inner;
        return CatalogAmbiguous(
          candidates: <CatalogCandidate>[
            CatalogCandidate(
                id: object.id, displayName: object.displayName, family: object.family, matchedAlias: alias),
            for (final NaturalSatellite moon in others) _candidate(moon, alias),
          ],
          reason: AmbiguityReason.aliasCollision,
        );
      case CatalogAmbiguous(:final List<CatalogCandidate> candidates):
        return CatalogAmbiguous(
          candidates: <CatalogCandidate>[
            ...candidates,
            for (final NaturalSatellite moon in moons)
              if (!candidates.any((CatalogCandidate c) => c.id == moon.object.id)) _candidate(moon, alias),
          ],
          reason: inner.reason,
          namespaceChoices: inner.namespaceChoices,
        );
      case CatalogNotFound() || CatalogUnavailable():
        if (moons.length == 1) return _resolved(moons.single);
        return CatalogAmbiguous(
          candidates: <CatalogCandidate>[for (final NaturalSatellite moon in moons) _candidate(moon, alias)],
          reason: AmbiguityReason.aliasCollision,
        );
    }
  }

  static CoverageScope _scope(QueryMode mode) =>
      CoverageScope(sourceReleases: const <String>{sourceRelease}, mode: mode, complete: false);

  static CatalogResolved _resolved(NaturalSatellite moon) =>
      CatalogResolved(object: moon.object, provenance: _provenance);

  static CatalogCandidate _candidate(NaturalSatellite moon, NamespacedAlias? matched) => CatalogCandidate(
        id: moon.object.id,
        displayName: moon.object.displayName,
        family: moon.object.family,
        matchedAlias: matched,
      );

  NaturalSatellite _satellite(NaturalSatelliteData record) {
    final String parent = '${record.planet[0].toUpperCase()}${record.planet.substring(1)}';
    final List<String> names = <String>[
      if (record.name case final String name) name,
      ...record.designations,
      if (record.numeral case final String numeral) '$parent $numeral',
    ];
    return NaturalSatellite(
      parentId: _table.canonicalFor(AliasNamespace.legacySeed, record.planet)!,
      parentName: parent,
      naifCode: record.naif,
      object: CatalogObject(
        id: ObjectId.parse(record.idText),
        family: ObjectFamily.solarSystem,
        subtype: 'naturalSatellite',
        displayName: names.first,
        recordVersion: 1,
        capabilities: _capabilities,
        aliases: <NamespacedAlias>[
          for (final String text in names)
            NamespacedAlias.tryCreate(
              namespaceWire: AliasNamespace.name.wire,
              text: text,
              key: normaliseAliasKey(AliasNamespace.name.wire, text),
              normaliserVersion: kCatalogueNormaliserVersion,
            )!,
        ],
        sources: <SourceRecord>[
          _source(record, naturalSatelliteDiscoveryUrl, naturalSatelliteDiscoverySha256,
              naturalSatelliteDiscoveryRetrievedUtc),
          if (record.naif != null)
            _source(record, naturalSatelliteElementsUrl, naturalSatelliteElementsSha256,
                naturalSatelliteElementsRetrievedUtc),
        ],
      ),
    );
  }

  static SourceRecord _source(NaturalSatelliteData record, String url, String sha256, String retrievedUtc) =>
      SourceRecord.tryCreate(
        namespace: AliasNamespace.unknown,
        // Without a code the source knows the moon by designation or name.
        upstreamId: record.naif?.toString() ?? (record.designations.isEmpty ? record.name! : record.designations.first),
        release: naturalSatelliteRelease,
        url: url,
        retrievedAt: DateTime.parse(retrievedUtc),
        sha256: sha256,
        licenceRef: 'LicenseRef-JPL-SSD-public-domain',
        attributionRef: 'jpl-ssd-satellites',
      )!;

  static const CapabilityUnsupported _noModel = CapabilityUnsupported(
    reason: CapabilityAbsenceReason.noEphemeris,
    detail: 'No satellite kernel or model is bundled. The parent planet is a different object.',
  );

  static final ObjectCapabilities _capabilities = ObjectCapabilities(const <ObjectCapability, CapabilityStatus>{
    ObjectCapability.position: _noModel,
    ObjectCapability.riseSet: _noModel,
    ObjectCapability.orbit: CapabilityUnsupported(reason: CapabilityAbsenceReason.noOrbitSolution),
    ObjectCapability.photometry: CapabilityUnsupported(reason: CapabilityAbsenceReason.noPhotometry),
    ObjectCapability.observingWindow: CapabilityUnsupported(reason: CapabilityAbsenceReason.noPosition),
  });
}
