import 'package:equatable/equatable.dart';

import 'capability.dart';
import 'namespaced_alias.dart';
import 'object_id.dart';
import 'source_record.dart';

/// The kind of thing an object is, at the level the catalogue routes on.
enum ObjectFamily { star, deepSky, solarSystem, smallBody, artificialSatellite, constellation }

/// Whether an identity is still current.
enum ObjectStatus {
  /// A normal, current object.
  active,

  /// Folded into another object; a redirect points at the survivor.
  merged,

  /// The source states the object does not exist (a retired or non-existent
  /// designation). This is a stated fact, not a lookup miss.
  retired,
}

/// The identity facts of one catalogue object (the answer to "what is this?").
///
/// Identity facts plus a typed capability set (D-12). A legacy
/// numeric ephemeris key is deliberately not carried because its values collide
/// across sources; [capabilities] replaces it. Source provenance travels with it in [sources].
final class CatalogObject extends Equatable {
  CatalogObject({
    required this.id,
    required this.family,
    required this.displayName,
    required this.recordVersion,
    required this.capabilities,
    this.subtype,
    List<NamespacedAlias> aliases = const <NamespacedAlias>[],
    this.status = ObjectStatus.active,
    List<SourceRecord> sources = const <SourceRecord>[],
    List<FieldPrecedence> fieldPrecedence = const <FieldPrecedence>[],
  })  : aliases = List<NamespacedAlias>.unmodifiable(aliases),
        sources = List<SourceRecord>.unmodifiable(sources),
        fieldPrecedence = List<FieldPrecedence>.unmodifiable(fieldPrecedence);

  /// The opaque identity; never derived from a source key.
  final ObjectId id;

  final ObjectFamily family;

  /// Finer type inside the family, such as `galaxy` or `comet`.
  final String? subtype;

  /// The name shown to a person.
  final String displayName;

  /// Every way of finding this object, each inside its own namespace.
  final List<NamespacedAlias> aliases;

  final ObjectStatus status;

  /// Increases whenever the identity record changes.
  final int recordVersion;

  /// What this object can be asked to do, each capability stated (D-12).
  /// An unsupported object stays discoverable and says why.
  final ObjectCapabilities capabilities;

  /// Where this object's facts came from, each with its licence and
  /// attribution reference (D-14). May be empty for a synthetic or recorded
  /// identity that has no upstream record.
  final List<SourceRecord> sources;

  /// Which source wins per field where sources disagree (D-14).
  final List<FieldPrecedence> fieldPrecedence;

  @override
  List<Object?> get props => <Object?>[id, family, subtype, displayName, aliases, status, recordVersion, capabilities, sources, fieldPrecedence];
}
