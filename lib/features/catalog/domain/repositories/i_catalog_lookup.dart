import '../identity/catalog_lookup.dart';
import '../identity/namespaced_alias.dart';
import '../identity/object_id.dart';

/// The single contract every local, static and live lookup path implements.
///
/// It deliberately does not return `Either<Failure, T>`: a failure is one of
/// the four [CatalogLookup] variants ([CatalogUnavailable]), so the caller
/// handles resolved, ambiguous, not found and unavailable with one exhaustive
/// switch and an outage cannot be mistaken for a miss (D-11).
///
/// Candidate search by free text arrives in Phase 18 (CAT-03, CAT-04) and is
/// not declared here. This interface does not replace `ICatalogRepository`.
abstract interface class ICatalogLookup {
  /// Resolves an opaque identity, following merge redirects.
  Future<CatalogLookup> resolveId(ObjectId id);

  /// Resolves one alias inside its own namespace.
  ///
  /// A bare number is never an alias: it needs an explicit namespace first.
  Future<CatalogLookup> resolveAlias(NamespacedAlias alias);
}
