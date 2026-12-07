import 'package:equatable/equatable.dart';

import 'capability.dart';
import 'namespaced_alias.dart';
import 'object_id.dart';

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
/// across sources; [capabilities] replaces it. Source provenance is added alongside it.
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
  }) : aliases = List<NamespacedAlias>.unmodifiable(aliases);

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

  @override
  List<Object?> get props => <Object?>[id, family, subtype, displayName, aliases, status, recordVersion, capabilities];
}
