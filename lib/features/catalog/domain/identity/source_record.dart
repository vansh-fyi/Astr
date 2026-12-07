import 'package:equatable/equatable.dart';

import 'namespaced_alias.dart';

final RegExp _kSha256 = RegExp(r'^[0-9a-f]{64}$');

bool _hasText(String value) => value.trim().isNotEmpty;

/// Where one fact about an object came from, and under which licence (D-14).
///
/// Licence and attribution travel with every record so a share-alike or
/// non-commercial term cannot be stripped on the way to the screen (T-12-19).
/// Create one with [tryCreate]; it returns null rather than a record that
/// lacks a licence or attribution reference.
///
/// `Provenance` in `lib/core/data/data_envelope.dart` is the per-envelope
/// record and is deliberately not widened here: it is mirrored to the website
/// and consumed by zone and weather code.
final class SourceRecord extends Equatable {
  const SourceRecord._({
    required this.namespace,
    required this.upstreamId,
    required this.release,
    required this.url,
    required this.retrievedAt,
    required this.sha256,
    required this.licenceRef,
    required this.attributionRef,
  });

  /// Validates and builds a record, or returns null.
  ///
  /// Null when [upstreamId], [release], [licenceRef] or [attributionRef] is
  /// empty or blank, or when [sha256] is not exactly 64 lowercase hex
  /// characters. The checks are ordinary code, not `assert`, because asserts
  /// are stripped in release builds. [retrievedAt] is converted to UTC.
  static SourceRecord? tryCreate({
    required AliasNamespace namespace,
    required String upstreamId,
    required String release,
    required DateTime retrievedAt,
    required String sha256,
    required String licenceRef,
    required String attributionRef,
    String? url,
  }) {
    if (!_hasText(upstreamId) || !_hasText(release) || !_hasText(licenceRef) || !_hasText(attributionRef)) return null;
    if (!_kSha256.hasMatch(sha256)) return null;
    return SourceRecord._(
      namespace: namespace,
      upstreamId: upstreamId,
      release: release,
      url: (url != null && _hasText(url)) ? url : null,
      retrievedAt: retrievedAt.toUtc(),
      sha256: sha256,
      licenceRef: licenceRef,
      attributionRef: attributionRef,
    );
  }

  /// The namespace of the upstream identifier.
  final AliasNamespace namespace;

  /// The identifier the source itself uses, such as `NGC0224`.
  final String upstreamId;

  /// The source release, such as `v20260501`.
  final String release;

  /// Where the release file was fetched from, when known.
  final String? url;

  /// When the file was retrieved, in UTC.
  final DateTime retrievedAt;

  /// SHA-256 of the retrieved file: 64 lowercase hex characters.
  final String sha256;

  /// The SPDX-style licence identifier the source states, such as `CC-BY-SA-4.0`.
  final String licenceRef;

  /// The id of the rights-matrix row that holds the attribution text
  /// (`docs/data/catalogue-source-matrix.json`), such as `openngc`.
  final String attributionRef;

  @override
  List<Object?> get props => <Object?>[namespace, upstreamId, release, url, retrievedAt, sha256, licenceRef, attributionRef];
}

/// Which source wins for one field when sources disagree (D-14).
///
/// The first source in [sourceOrder] that holds a value wins. Precedence says
/// which value a reader gets; it makes no claim about which source is more
/// accurate. Create one with [tryCreate].
final class FieldPrecedence extends Equatable {
  const FieldPrecedence._({required this.field, required this.sourceOrder});

  /// Validates and builds a precedence, or returns null.
  ///
  /// Null when [field] is empty, [sourceOrder] is empty, a source is empty or
  /// a source appears twice.
  static FieldPrecedence? tryCreate({required String field, required List<String> sourceOrder}) {
    if (!_hasText(field) || sourceOrder.isEmpty) return null;
    if (sourceOrder.any((String source) => !_hasText(source))) return null;
    if (sourceOrder.toSet().length != sourceOrder.length) return null;
    return FieldPrecedence._(field: field, sourceOrder: List<String>.unmodifiable(sourceOrder));
  }

  /// The field name the precedence applies to, such as `dec`.
  final String field;

  /// Source identifiers (alias namespace wire strings or rights-matrix ids),
  /// most trusted first.
  final List<String> sourceOrder;

  /// The first source in [sourceOrder] that is in [available], or null when
  /// none is.
  String? winnerAmong(Iterable<String> available) {
    final Set<String> present = available.toSet();
    for (final String source in sourceOrder) {
      if (present.contains(source)) return source;
    }
    return null;
  }

  @override
  List<Object?> get props => <Object?>[field, sourceOrder];
}
