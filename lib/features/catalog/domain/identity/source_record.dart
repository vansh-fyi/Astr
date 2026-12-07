import 'package:equatable/equatable.dart';

import 'namespaced_alias.dart';

/// Where one fact about an object came from, and under which licence (D-14).
///
/// Skeleton: validation arrives in the next commit.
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

  final AliasNamespace namespace;
  final String upstreamId;
  final String release;
  final String? url;
  final DateTime retrievedAt;
  final String sha256;
  final String licenceRef;
  final String attributionRef;

  static SourceRecord? tryCreate({
    required AliasNamespace namespace,
    required String upstreamId,
    required String release,
    required DateTime retrievedAt,
    required String sha256,
    required String licenceRef,
    required String attributionRef,
    String? url,
  }) =>
      SourceRecord._(
        namespace: namespace,
        upstreamId: upstreamId,
        release: release,
        url: url,
        retrievedAt: retrievedAt,
        sha256: sha256,
        licenceRef: licenceRef,
        attributionRef: attributionRef,
      );

  @override
  List<Object?> get props => <Object?>[namespace, upstreamId, release, url, retrievedAt, sha256, licenceRef, attributionRef];
}

/// Which source wins for one field when sources disagree.
///
/// Skeleton: validation arrives in the next commit.
final class FieldPrecedence extends Equatable {
  const FieldPrecedence._({required this.field, required this.sourceOrder});

  final String field;
  final List<String> sourceOrder;

  static FieldPrecedence? tryCreate({required String field, required List<String> sourceOrder}) =>
      FieldPrecedence._(field: field, sourceOrder: sourceOrder);

  String? winnerAmong(Iterable<String> available) => null;

  @override
  List<Object?> get props => <Object?>[field, sourceOrder];
}
