// Shared test helpers for the lookup and redirect contracts: reads the "lookup"
// and "redirects" suites of docs/data/catalogue-identity-vectors.json, the same
// suites scripts/catalogue_identity_check.py replays, and answers through
// ICatalogLookup. Every fixture ID starts with 1FXT and is not a shipped ID.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/catalog/domain/identity/capability.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/identity_redirects.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/identity/source_record.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_lookup.dart';

/// Provenance every vector answer carries.
const Provenance kVectorProvenance = Provenance(provider: 'vector-fixture', schemaVersion: 1);

/// Scope used for an alias no case declares: only a seed was searched.
CoverageScope defaultMissScope() =>
    CoverageScope(sourceReleases: const <String>{'bundled-seed'}, mode: QueryMode.exact, complete: false);

/// The "lookup" suite of the shared identity vectors.
Map<String, dynamic> loadLookupSuite() {
  final File file = File('docs/data/catalogue-identity-vectors.json');
  final Map<String, dynamic> vectors = json.decode(file.readAsStringSync()) as Map<String, dynamic>;
  return vectors['lookup'] as Map<String, dynamic>;
}

/// The "redirects" suite: fixture objects, a redirect table and cases.
Map<String, dynamic> loadRedirectsSuite() {
  final File file = File('docs/data/catalogue-identity-vectors.json');
  final Map<String, dynamic> vectors = json.decode(file.readAsStringSync()) as Map<String, dynamic>;
  return vectors['redirects'] as Map<String, dynamic>;
}

/// The top-level "capability_profiles" suite: named, illustrative capability
/// sets that the fixture objects point at by name.
Map<String, dynamic> loadCapabilityProfilesSuite() {
  final File file = File('docs/data/catalogue-identity-vectors.json');
  final Map<String, dynamic> vectors = json.decode(file.readAsStringSync()) as Map<String, dynamic>;
  return vectors['capability_profiles'] as Map<String, dynamic>;
}

/// Builds a [ValidityLimit] from a vector validity map.
ValidityLimit vectorValidity(Map<String, dynamic> map) => ValidityLimit(
      validFrom: map['valid_from'] == null ? null : DateTime.parse(map['valid_from'] as String),
      validUntil: map['valid_until'] == null ? null : DateTime.parse(map['valid_until'] as String),
      frame: map['frame'] as String?,
      epoch: map['epoch'] as String?,
      note: map['note'] as String?,
    );

/// Builds [ObjectCapabilities] from one named profile of the vectors.
ObjectCapabilities vectorCapabilities(Map<String, dynamic> profile) => ObjectCapabilities(<ObjectCapability, CapabilityStatus>{
      for (final ObjectCapability capability in ObjectCapability.values)
        capability: _vectorStatus(profile[capability.name] as Map<String, dynamic>),
    });

CapabilityStatus _vectorStatus(Map<String, dynamic> map) => switch (map['status'] as String) {
      'supported' => CapabilitySupported(vectorValidity(map['validity'] as Map<String, dynamic>)),
      _ => CapabilityUnsupported(
          reason: CapabilityAbsenceReason.values.byName(map['reason'] as String),
          detail: map['detail'] as String?,
        ),
    };

/// The named profile `name` from the vectors, as [ObjectCapabilities].
ObjectCapabilities profileCapabilities(String name) {
  final Map<String, dynamic> profiles = loadCapabilityProfilesSuite()['profiles'] as Map<String, dynamic>;
  return vectorCapabilities(profiles[name] as Map<String, dynamic>);
}

/// Builds a [NamespacedAlias] from a vector alias or query map.
NamespacedAlias vectorAlias(Map<String, dynamic> map) => NamespacedAlias.tryCreate(
      namespaceWire: map['namespace'] as String,
      text: map['text'] as String,
      key: map['key'] as String,
      normaliserVersion: (map['normaliser_version'] as String?) ?? 'prototype-1',
      language: map['language'] as String?,
    )!;

/// Builds a [CoverageScope] from a vector scope map.
CoverageScope vectorScope(Map<String, dynamic> map) => CoverageScope(
      sourceReleases: <String>{...(map['source_releases'] as List<dynamic>).cast<String>()},
      mode: QueryMode.values.byName(map['mode'] as String),
      complete: map['complete'] as bool,
      truncated: map['truncated'] as bool,
    );

/// Builds a [SourceRecord] from a vector source record, or throws if it is invalid.
SourceRecord vectorSourceRecord(Map<String, dynamic> map) => SourceRecord.tryCreate(
      namespace: AliasNamespace.fromWire(map['namespace'] as String),
      upstreamId: map['upstream_id'] as String,
      release: map['release'] as String,
      url: map['url'] as String?,
      retrievedAt: DateTime.parse(map['retrieved_at'] as String),
      sha256: map['sha256'] as String,
      licenceRef: map['licence_ref'] as String,
      attributionRef: map['attribution_ref'] as String,
    )!;

/// Builds a [CatalogObject] from a vector object map.
CatalogObject vectorObject(Map<String, dynamic> map) => CatalogObject(
      id: ObjectId.parse(map['id'] as String),
      family: ObjectFamily.values.byName(map['family'] as String),
      subtype: map['subtype'] as String?,
      displayName: map['name'] as String,
      aliases: <NamespacedAlias>[
        for (final dynamic alias in map['aliases'] as List<dynamic>) vectorAlias(alias as Map<String, dynamic>),
      ],
      status: ObjectStatus.values.byName(map['status'] as String),
      recordVersion: map['record_version'] as int,
      capabilities: profileCapabilities(map['profile'] as String),
      sources: <SourceRecord>[
        for (final dynamic record in (map['source_records'] as List<dynamic>? ?? <dynamic>[]))
          vectorSourceRecord(record as Map<String, dynamic>),
      ],
    );

/// A quick object for tests that do not read the vectors.
CatalogObject tObject({
  String id = '1FXT000000M31',
  ObjectFamily family = ObjectFamily.deepSky,
  String displayName = 'Andromeda Galaxy',
  ObjectStatus status = ObjectStatus.active,
  String profile = 'fixed_direction',
}) =>
    CatalogObject(
      id: ObjectId.parse(id),
      family: family,
      displayName: displayName,
      recordVersion: 1,
      status: status,
      capabilities: profileCapabilities(profile),
    );

/// An [ICatalogLookup] answered entirely by the shared vectors.
class VectorCatalogLookup implements ICatalogLookup {
  VectorCatalogLookup(Map<String, dynamic> suite)
      : objects = <CatalogObject>[
          for (final dynamic o in suite['objects'] as List<dynamic>) vectorObject(o as Map<String, dynamic>),
        ],
        _cases = <String, Map<String, dynamic>>{
          for (final dynamic c in suite['cases'] as List<dynamic>)
            if ((c as Map<String, dynamic>)['query'] != null &&
                (c['query'] as Map<String, dynamic>).containsKey('namespace'))
              _aliasKey(c['query'] as Map<String, dynamic>): c,
        },
        _bareCases = <String, Map<String, dynamic>>{
          for (final dynamic c in suite['cases'] as List<dynamic>)
            if ((c as Map<String, dynamic>)['query'] != null &&
                (c['query'] as Map<String, dynamic>).containsKey('bare_number'))
              (c['query'] as Map<String, dynamic>)['bare_number'] as String: c,
        };

  final List<CatalogObject> objects;

  /// Bare-number cases by number text.
  final Map<String, Map<String, dynamic>> _bareCases;

  /// Cases that declare a simulated failure or a miss scope, by namespace and key.
  final Map<String, Map<String, dynamic>> _cases;

  static String _aliasKey(Map<String, dynamic> query) => '${query['namespace']}|${query['key']}';

  @override
  Future<CatalogLookup> resolveId(ObjectId id) async {
    for (final CatalogObject object in objects) {
      if (object.id == id) return CatalogResolved(object: object, provenance: kVectorProvenance);
    }
    return CatalogNotFound(defaultMissScope());
  }

  @override
  Future<CatalogLookup> resolveAlias(NamespacedAlias alias) async {
    final Map<String, dynamic>? declared = _cases['${alias.namespaceWire}|${alias.key}'];
    final String? simulate = declared?['simulate'] as String?;
    if (simulate != null) return CatalogUnavailable(FailureReason.values.byName(simulate), message: 'simulated');

    final List<CatalogObject> matches = <CatalogObject>[
      for (final CatalogObject object in objects)
        if (object.aliases.any((NamespacedAlias a) => a.namespaceWire == alias.namespaceWire && a.key == alias.key))
          object,
    ];
    if (matches.length == 1) return CatalogResolved(object: matches.single, provenance: kVectorProvenance);
    if (matches.length > 1) {
      return CatalogAmbiguous(
        candidates: <CatalogCandidate>[
          for (final CatalogObject object in matches)
            CatalogCandidate(
              id: object.id,
              displayName: object.displayName,
              family: object.family,
              matchedAlias: object.aliases.firstWhere(
                (NamespacedAlias a) => a.namespaceWire == alias.namespaceWire && a.key == alias.key,
              ),
            ),
        ],
        reason: alias.namespace == AliasNamespace.name ? AmbiguityReason.sharedCommonName : AmbiguityReason.aliasCollision,
      );
    }

    final Map<String, dynamic>? scope = declared?['scope'] as Map<String, dynamic>?;
    return CatalogNotFound(scope == null ? defaultMissScope() : vectorScope(scope));
  }

  /// A bare number names no namespace, so the answer is a choice of namespaces,
  /// never an object. Not part of [ICatalogLookup]: only a person can pick.
  Future<CatalogLookup> resolveBareNumber(String number) async {
    final Map<String, dynamic>? declared = _bareCases[number];
    final List<AliasNamespace> choices = <AliasNamespace>[
      for (final dynamic wire in (declared?['namespace_choices'] as List<dynamic>? ?? <dynamic>[]))
        AliasNamespace.fromWire(wire as String),
    ];
    return CatalogAmbiguous(
      candidates: const <CatalogCandidate>[],
      reason: AmbiguityReason.bareNumber,
      namespaceChoices: choices,
    );
  }
}

/// An [IRedirectTable] backed by the "table" list of the redirects suite.
class VectorRedirectTable implements IRedirectTable {
  VectorRedirectTable(Map<String, dynamic> suite)
      : _links = <ObjectId, IdentityRedirect>{
          for (final dynamic entry in suite['table'] as List<dynamic>)
            ObjectId.parse((entry as Map<String, dynamic>)['from'] as String): _vectorRedirect(entry),
        };

  final Map<ObjectId, IdentityRedirect> _links;

  @override
  IdentityRedirect? redirectFor(ObjectId id) => _links[id];
}

IdentityRedirect _vectorRedirect(Map<String, dynamic> entry) => switch (entry['kind'] as String) {
      'merged' => MergedInto(ObjectId.parse(entry['to'] as String)),
      'split' => SplitInto(<ObjectId>[
          for (final dynamic target in entry['to'] as List<dynamic>) ObjectId.parse(target as String),
        ]),
      'retired' => Retired(entry['reason'] as String),
      final String other => throw FormatException('Unknown redirect kind $other'),
    };
