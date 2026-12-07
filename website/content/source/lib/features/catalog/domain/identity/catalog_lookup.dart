import 'package:equatable/equatable.dart';

import '../../../../core/data/data_envelope.dart';
import 'catalog_object.dart';
import 'catalogue_limits.dart';
import 'namespaced_alias.dart';
import 'object_id.dart';

/// How a query was matched, which decides whether a miss can ever be final.
enum QueryMode { exact, name, alias, prefix, typo }

/// Why a lookup produced several candidates instead of one object.
enum AmbiguityReason {
  /// Several objects share one common name, such as "Eagle Nebula".
  sharedCommonName,

  /// One real thing is recorded as several identities, such as comet fragments.
  splitIdentity,

  /// A bare number names no namespace (25544 could be NORAD, PGC or HIP).
  bareNumber,

  /// One key in one namespace maps to more than one object.
  aliasCollision,
}

/// How current a resolved object is.
enum ResolutionFreshness { current, stale, partial }

/// What a lookup actually searched, which decides what a miss means.
///
/// A miss is only [complete] proof of absence when the searched corpus covers
/// the whole catalogue for this query and the answer was not [truncated].
final class CoverageScope extends Equatable {
  /// A typo-mode scope is never complete (a fuzzy search cannot prove absence)
  /// and a complete scope names at least one source release.
  ///
  /// Both rules are explicit checks that throw [ArgumentError], not `assert`,
  /// so they still hold in a release build where asserts are stripped.
  factory CoverageScope({
    required Set<String> sourceReleases,
    required QueryMode mode,
    required bool complete,
    bool truncated = false,
  }) {
    if (complete && sourceReleases.isEmpty) {
      throw ArgumentError.value(sourceReleases, 'sourceReleases', 'A complete scope must name at least one source release');
    }
    if (mode == QueryMode.typo && complete) {
      throw ArgumentError.value(complete, 'complete', 'A typo-mode scope can never be complete');
    }
    return CoverageScope._(
      sourceReleases: Set<String>.unmodifiable(sourceReleases),
      mode: mode,
      complete: complete,
      truncated: truncated,
    );
  }

  const CoverageScope._({
    required this.sourceReleases,
    required this.mode,
    required this.complete,
    required this.truncated,
  });

  /// The source releases that were searched, such as `openngc-v20260501`.
  final Set<String> sourceReleases;

  final QueryMode mode;

  /// The searched corpus covers everything this query could match.
  final bool complete;

  /// The answer was cut short, so a missing object proves nothing.
  final bool truncated;

  @override
  List<Object?> get props => <Object?>[sourceReleases.toList()..sort(), mode, complete, truncated];
}

/// One possible match offered when a lookup is ambiguous. It is a suggestion,
/// never an identity: the person picks one.
final class CatalogCandidate extends Equatable {
  const CatalogCandidate({required this.id, required this.displayName, required this.family, this.matchedAlias});

  final ObjectId id;
  final String displayName;
  final ObjectFamily family;

  /// The alias that matched the query, when there is one.
  final NamespacedAlias? matchedAlias;

  @override
  List<Object?> get props => <Object?>[id, displayName, family, matchedAlias];
}

/// The outcome of resolving an identifier or alias (D-11).
///
/// Four distinct states, so the app never reports a guess or an outage as a
/// fact. There is deliberately no "pending" state: waiting is a UI state, not
/// a lookup result (docs/catalogue-spec.md, section 5).
sealed class CatalogLookup extends Equatable {
  const CatalogLookup();
}

/// Exactly one object matched.
final class CatalogResolved extends CatalogLookup {
  const CatalogResolved({
    required this.object,
    required this.provenance,
    this.freshness = ResolutionFreshness.current,
  });

  final CatalogObject object;
  final Provenance provenance;
  final ResolutionFreshness freshness;

  @override
  List<Object?> get props => <Object?>[object, provenance, freshness];
}

/// More than one object could be meant, so none is chosen.
///
/// Ambiguity is never an identity: there is deliberately no `object` getter.
/// A numeric suggestion needs explicit selection by the person (the typo rule
/// in docs/catalogue-spec.md, section 5).
final class CatalogAmbiguous extends CatalogLookup {
  /// Keeps at most [CatalogueLimits.lookupCandidateCap] candidates and sets
  /// [truncated] when the input had more, so nothing is lost silently.
  ///
  /// A [AmbiguityReason.bareNumber] answer needs at least two
  /// [namespaceChoices] (its candidates may be empty); every other reason
  /// needs at least two [candidates].
  factory CatalogAmbiguous({
    required List<CatalogCandidate> candidates,
    required AmbiguityReason reason,
    List<AliasNamespace> namespaceChoices = const <AliasNamespace>[],
  }) {
    // Explicit throws, not `assert`, so the rules also hold in a release build.
    if (reason == AmbiguityReason.bareNumber && namespaceChoices.length < 2) {
      throw ArgumentError.value(namespaceChoices, 'namespaceChoices', 'A bare-number answer must offer at least two namespace choices');
    }
    if (reason != AmbiguityReason.bareNumber && candidates.length < 2) {
      throw ArgumentError.value(candidates, 'candidates', 'An ambiguous answer needs at least two candidates');
    }
    final bool truncated = candidates.length > CatalogueLimits.lookupCandidateCap;
    return CatalogAmbiguous._(
      candidates: List<CatalogCandidate>.unmodifiable(
        truncated ? candidates.sublist(0, CatalogueLimits.lookupCandidateCap) : candidates,
      ),
      reason: reason,
      namespaceChoices: List<AliasNamespace>.unmodifiable(namespaceChoices),
      truncated: truncated,
    );
  }

  const CatalogAmbiguous._({
    required this.candidates,
    required this.reason,
    required this.namespaceChoices,
    required this.truncated,
  });

  /// At most [CatalogueLimits.lookupCandidateCap] suggestions, never an identity.
  final List<CatalogCandidate> candidates;

  final AmbiguityReason reason;

  /// For a bare number: the namespaces the person can choose between.
  final List<AliasNamespace> namespaceChoices;

  /// More candidates existed than the cap allows.
  final bool truncated;

  @override
  List<Object?> get props => <Object?>[candidates, reason, namespaceChoices, truncated];
}

/// The searched scope contains no match.
///
/// This is proof of absence only when [isConfirmedMiss] is true; otherwise it
/// means "not found in what was searched". An outage is never this state.
final class CatalogNotFound extends CatalogLookup {
  const CatalogNotFound(this.scope);

  final CoverageScope scope;

  /// True only for a complete, untruncated scope. A typo-mode scope or one
  /// that names no source release is never proof, whatever its flags say, so
  /// a scope built by any route cannot turn a fuzzy miss into proof of absence.
  bool get isConfirmedMiss =>
      scope.complete && !scope.truncated && scope.mode != QueryMode.typo && scope.sourceReleases.isNotEmpty;

  @override
  List<Object?> get props => <Object?>[scope];
}

/// The lookup could not be answered: an outage, timeout, rate limit, denial or
/// malformed payload. It is never reported as [CatalogNotFound] (D-11).
final class CatalogUnavailable extends CatalogLookup {
  const CatalogUnavailable(this.reason, {this.message});

  final FailureReason reason;
  final String? message;

  @override
  List<Object?> get props => <Object?>[reason, message];
}
