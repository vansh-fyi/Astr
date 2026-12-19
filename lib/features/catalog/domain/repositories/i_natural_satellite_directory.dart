import 'package:equatable/equatable.dart';

import '../../../../core/data/data_envelope.dart';
import '../identity/catalog_lookup.dart';
import '../identity/catalog_object.dart';
import '../identity/object_id.dart';

/// One listed moon of another planet: its own identity, and the body it orbits
/// as a separate object. The parent's position is never the moon's (D-01).
final class NaturalSatellite extends Equatable {
  const NaturalSatellite({required this.object, required this.parentId, required this.parentName, this.naifCode});

  /// The moon's catalogue identity, with every capability stated.
  final CatalogObject object;

  /// The planet or dwarf planet it orbits, a different object.
  final ObjectId parentId;

  final String parentName;

  /// The JPL identifier, or null when the source lists none.
  final int? naifCode;

  @override
  List<Object?> get props => <Object?>[object, parentId, parentName, naifCode];
}

/// The answer to "which moons are listed?". A listing that cannot be read is
/// unresolved, never an empty list.
sealed class NaturalSatelliteListing extends Equatable {
  const NaturalSatelliteListing();
}

final class NaturalSatellitesListed extends NaturalSatelliteListing {
  const NaturalSatellitesListed({required this.satellites, required this.scope, required this.provenance});

  /// In the source's own order: by parent planet, then as the source lists them.
  final List<NaturalSatellite> satellites;

  /// A dated listing, so never complete proof that no other moon exists.
  final CoverageScope scope;

  final Provenance provenance;

  @override
  List<Object?> get props => <Object?>[satellites, scope, provenance];
}

final class NaturalSatellitesUnresolved extends NaturalSatelliteListing {
  const NaturalSatellitesUnresolved(this.reason);

  final FailureReason reason;

  @override
  List<Object?> get props => <Object?>[reason];
}

/// Listing and exact name search over the qualified natural-satellite corpus.
/// Free-text, prefix and typo search belong to Phase 18.
abstract interface class INaturalSatelliteDirectory {
  NaturalSatelliteListing list();

  /// Matches a whole name or designation; ASCII case and space runs are folded.
  /// Several matches are ambiguous and none is chosen.
  CatalogLookup findByName(String query);
}
