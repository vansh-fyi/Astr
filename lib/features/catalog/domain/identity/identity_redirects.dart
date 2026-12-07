import 'package:equatable/equatable.dart';

import '../../../../core/data/data_envelope.dart';
import '../repositories/i_catalog_lookup.dart';
import 'catalog_lookup.dart';
import 'catalog_object.dart';
import 'catalogue_limits.dart';
import 'namespaced_alias.dart';
import 'object_id.dart';

/// What happened to an identity after it was first minted (D-08).
///
/// Identity outlives renames, source upgrades and merges because an old ID
/// keeps a permanent redirect. There are exactly three kinds: [MergedInto],
/// [SplitInto] and [Retired].
sealed class IdentityRedirect extends Equatable {
  const IdentityRedirect();
}

/// This identity was folded into [target]; the target is the survivor.
final class MergedInto extends IdentityRedirect {
  const MergedInto(this.target);

  final ObjectId target;

  @override
  List<Object?> get props => <Object?>[target];
}

/// One identity turned out to be several, so no single target is right.
///
/// A split is never resolved to one of its [targets]: the person chooses
/// (the lookup answers [CatalogAmbiguous] with [AmbiguityReason.splitIdentity]).
final class SplitInto extends IdentityRedirect {
  /// Needs at least two targets, else throws [ArgumentError] (an explicit
  /// check, not `assert`, so it holds in a release build). The list is stored
  /// unmodifiable.
  factory SplitInto(List<ObjectId> targets) {
    if (targets.length < 2) {
      throw ArgumentError.value(targets, 'targets', 'A split needs at least two targets');
    }
    return SplitInto._(List<ObjectId>.unmodifiable(targets));
  }

  const SplitInto._(this.targets);

  final List<ObjectId> targets;

  @override
  List<Object?> get props => <Object?>[targets];
}

/// The source states this identity does not exist (a retired or non-existent
/// designation). Retirement is a stated fact, not a lookup miss (D-08).
final class Retired extends IdentityRedirect {
  const Retired(this.reason);

  /// Why the source retired it, such as "source states: does not exist".
  final String reason;

  @override
  List<Object?> get props => <Object?>[reason];
}

/// Read access to the permanent redirect table.
///
/// The table is the projection of the ID ledger (D-08); a published or cached
/// copy may be tampered with or malformed, so the resolver treats it as
/// untrusted input.
// A one-method seam on purpose: the table is injected so tests and the ledger
// projection can supply their own.
// ignore: one_member_abstracts
abstract interface class IRedirectTable {
  /// The redirect recorded for [id], or null when the identity is current.
  IdentityRedirect? redirectFor(ObjectId id);
}

/// Why a redirect chain could not be followed.
enum RedirectFault {
  /// The chain returns to an identity it already visited.
  cycle,

  /// The chain needs more than [CatalogueLimits.redirectMaxDepth] hops.
  depthExceeded,
}

/// The outcome of following the redirects of one identity.
sealed class RedirectResolution extends Equatable {
  const RedirectResolution();
}

/// The chain ended at a current identity (possibly the one asked for).
final class RedirectFinal extends RedirectResolution {
  RedirectFinal({required this.id, required List<ObjectId> path}) : path = List<ObjectId>.unmodifiable(path);

  final ObjectId id;

  /// Every identity visited, the one asked for first and [id] last.
  final List<ObjectId> path;

  /// Merge links followed to reach [id].
  int get hops => path.length - 1;

  @override
  List<Object?> get props => <Object?>[id, path];
}

/// The chain reached an identity that was split, so there is no single answer.
final class RedirectSplit extends RedirectResolution {
  RedirectSplit({required this.from, required List<ObjectId> targets}) : targets = List<ObjectId>.unmodifiable(targets);

  final ObjectId from;
  final List<ObjectId> targets;

  @override
  List<Object?> get props => <Object?>[from, targets];
}

/// The chain reached an identity the source states is retired.
final class RedirectRetired extends RedirectResolution {
  const RedirectRetired({required this.id, required this.reason});

  final ObjectId id;
  final String reason;

  @override
  List<Object?> get props => <Object?>[id, reason];
}

/// The chain is malformed: a cycle or too long. Never a miss (V12, T-12-21).
final class RedirectInvalid extends RedirectResolution {
  const RedirectInvalid({required this.fault, required this.at});

  final RedirectFault fault;

  /// The identity at which the fault was detected.
  final ObjectId at;

  @override
  List<Object?> get props => <Object?>[fault, at];
}

/// Follows [MergedInto] links with a depth cap and cycle detection (D-08, V12).
///
/// Pure and offline. At most [maxDepth] hops are followed (8 allowed, 9 fail),
/// and a repeated identity is a [RedirectFault.cycle], so a tampered table
/// cannot hang resolution.
final class IdentityRedirectResolver {
  IdentityRedirectResolver(this._table, {this.maxDepth = CatalogueLimits.redirectMaxDepth});

  final IRedirectTable _table;

  /// Most merge hops followed before the chain is rejected.
  final int maxDepth;

  RedirectResolution resolve(ObjectId start) {
    final List<ObjectId> path = <ObjectId>[start];
    final Set<ObjectId> visited = <ObjectId>{start};
    ObjectId current = start;
    while (true) {
      final IdentityRedirect? link = _table.redirectFor(current);
      switch (link) {
        case null:
          return RedirectFinal(id: current, path: path);
        case Retired(:final String reason):
          return RedirectRetired(id: current, reason: reason);
        case SplitInto(:final List<ObjectId> targets):
          return RedirectSplit(from: current, targets: targets);
        case MergedInto(:final ObjectId target):
          if (visited.contains(target)) return RedirectInvalid(fault: RedirectFault.cycle, at: target);
          if (path.length - 1 >= maxDepth) return RedirectInvalid(fault: RedirectFault.depthExceeded, at: current);
          visited.add(target);
          path.add(target);
          current = target;
      }
    }
  }
}

/// Decorates any [ICatalogLookup] so every identity is resolved through the
/// permanent redirects first (D-08).
///
/// - A merged identity answers with its target.
/// - A split identity answers [CatalogAmbiguous] ([AmbiguityReason.splitIdentity]),
///   never one guessed target.
/// - A retired identity answers its object with status retired: retirement is a
///   source-stated fact, not a miss.
/// - A cycle or an over-long chain answers [CatalogUnavailable]
///   ([FailureReason.malformedResponse]), never [CatalogNotFound].
final class RedirectingCatalogLookup implements ICatalogLookup {
  const RedirectingCatalogLookup(this._inner, this._resolver);

  final ICatalogLookup _inner;
  final IdentityRedirectResolver _resolver;

  @override
  Future<CatalogLookup> resolveId(ObjectId id) => _resolveId(id, 0);

  /// [splitDepth] counts how many splits were entered to reach [id], so a split
  /// that (directly or through a merge) lists itself cannot recurse forever.
  Future<CatalogLookup> _resolveId(ObjectId id, int splitDepth) async {
    final RedirectResolution resolution = _resolver.resolve(id);
    switch (resolution) {
      case RedirectFinal(id: final ObjectId finalId):
        return _inner.resolveId(finalId);
      case RedirectSplit(:final List<ObjectId> targets):
        return _splitAnswer(targets, splitDepth + 1);
      case RedirectRetired(id: final ObjectId retiredId):
        final CatalogLookup answer = await _inner.resolveId(retiredId);
        // Retirement is a stated fact, never a miss: only a resolved retired
        // record answers it. An inner outage is passed on as the outage it is;
        // anything else (a missing record, a record that is not retired) means
        // the table and the catalogue disagree.
        if (answer is CatalogResolved && answer.object.status == ObjectStatus.retired) return answer;
        if (answer is CatalogUnavailable) return answer;
        return const CatalogUnavailable(
          FailureReason.malformedResponse,
          message: 'redirect table retires an identity with no retired record',
        );
      case RedirectInvalid(:final RedirectFault fault):
        return CatalogUnavailable(FailureReason.malformedResponse, message: fault.name);
    }
  }

  @override
  Future<CatalogLookup> resolveAlias(NamespacedAlias alias) async {
    final CatalogLookup answer = await _inner.resolveAlias(alias);
    if (answer is! CatalogResolved) return answer;
    final ObjectId found = answer.object.id;
    final RedirectResolution resolution = _resolver.resolve(found);
    if (resolution is RedirectFinal && resolution.id == found) return answer;
    return resolveId(found);
  }

  /// Resolves every split target through the redirects, so a target that was
  /// merged, split again or retired since the split is followed. Candidates
  /// carry the identity each target resolved to, and an inner outage for any
  /// target is the answer (a transient failure is never a malformed table).
  Future<CatalogLookup> _splitAnswer(List<ObjectId> targets, int splitDepth) async {
    if (splitDepth > CatalogueLimits.redirectMaxDepth) {
      return CatalogUnavailable(FailureReason.malformedResponse, message: RedirectFault.depthExceeded.name);
    }
    final Map<ObjectId, CatalogCandidate> candidates = <ObjectId, CatalogCandidate>{};
    for (final ObjectId target in targets) {
      final CatalogLookup answer = await _resolveId(target, splitDepth);
      switch (answer) {
        case CatalogResolved(:final CatalogObject object):
          candidates.putIfAbsent(
            object.id,
            () => CatalogCandidate(id: object.id, displayName: object.displayName, family: object.family),
          );
        case CatalogAmbiguous(reason: AmbiguityReason.splitIdentity, candidates: final List<CatalogCandidate> nested):
          for (final CatalogCandidate candidate in nested) {
            candidates.putIfAbsent(candidate.id, () => candidate);
          }
        case CatalogUnavailable():
          return answer;
        case CatalogAmbiguous():
        case CatalogNotFound():
          break;
      }
    }
    if (candidates.length < 2) {
      return const CatalogUnavailable(
        FailureReason.malformedResponse,
        message: 'a split identity needs at least two resolvable targets',
      );
    }
    return CatalogAmbiguous(candidates: candidates.values.toList(), reason: AmbiguityReason.splitIdentity);
  }
}
