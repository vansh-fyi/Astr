import 'package:equatable/equatable.dart';

import 'catalog_object.dart';
import 'identity_redirects.dart';
import 'object_id.dart';

/// One alias a person typed or opened, as kept in an [IdentityRecord].
final class IdentityAlias extends Equatable {
  const IdentityAlias({required this.namespaceWire, required this.text});

  final String namespaceWire;
  final String text;

  @override
  List<Object?> get props => <Object?>[namespaceWire, text];
}

/// RED stub: compiles, does nothing yet.
final class IdentityRecord extends Equatable {
  const IdentityRecord._(this.id, this.family, this.name, this.aliases);

  static const int schemaVersion = 1;

  static IdentityRecord? tryCreate({
    required ObjectId id,
    required ObjectFamily family,
    required String name,
    List<IdentityAlias> aliases = const <IdentityAlias>[],
  }) =>
      null;

  static IdentityRecord? fromJson(Object? json) => null;

  final ObjectId id;
  final ObjectFamily family;
  final String name;
  final List<IdentityAlias> aliases;

  int get serialisedBytes => 0;

  Map<String, Object?> toJson() => const <String, Object?>{};

  @override
  List<Object?> get props => <Object?>[id, family, name, aliases];
}

sealed class IdentityRecordReadResult extends Equatable {
  const IdentityRecordReadResult();
}

final class IdentityRecordCurrent extends IdentityRecordReadResult {
  const IdentityRecordCurrent(this.record);

  final IdentityRecord record;

  @override
  List<Object?> get props => <Object?>[record];
}

final class IdentityRecordRewritten extends IdentityRecordReadResult {
  const IdentityRecordRewritten({required this.record, required this.from});

  final IdentityRecord record;
  final ObjectId from;

  @override
  List<Object?> get props => <Object?>[record, from];
}

final class IdentityRecordSplit extends IdentityRecordReadResult {
  const IdentityRecordSplit({required this.record, required this.targets});

  final IdentityRecord record;
  final List<ObjectId> targets;

  @override
  List<Object?> get props => <Object?>[record, targets];
}

final class IdentityRecordRetired extends IdentityRecordReadResult {
  const IdentityRecordRetired({required this.record, required this.reason});

  final IdentityRecord record;
  final String reason;

  @override
  List<Object?> get props => <Object?>[record, reason];
}

final class IdentityRecordUnreadable extends IdentityRecordReadResult {
  const IdentityRecordUnreadable({required this.reason, this.fault});

  final String reason;
  final RedirectFault? fault;

  @override
  List<Object?> get props => <Object?>[reason, fault];
}

final class IdentityRecordResolver {
  const IdentityRecordResolver(this._redirects);

  final IdentityRedirectResolver _redirects;

  IdentityRecordReadResult read(IdentityRecord record, {IdentityRecord? survivor}) {
    return IdentityRecordUnreadable(reason: 'not implemented (cap ${_redirects.maxDepth})');
  }
}
