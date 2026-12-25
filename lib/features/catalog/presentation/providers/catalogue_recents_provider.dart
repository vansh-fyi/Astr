import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hive_ce/hive.dart';

import '../../../../core/error/failure.dart';
import '../../../../hive/hive.dart';
import '../../data/legacy/legacy_id_table.dart';
import '../../data/owned_cache/catalogue_detail_snapshot.dart';
import '../../data/owned_cache/catalogue_owned_cache.dart';
import '../../data/owned_cache/catalogue_recents_store.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/celestial_type.dart';
import '../../domain/identity/catalog_lookup.dart';
import '../../domain/identity/catalog_object.dart';
import '../../domain/identity/identity_record.dart';
import '../../domain/identity/identity_redirects.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/repositories/i_catalog_repository.dart';
import 'catalog_repository_provider.dart';

/// The Recents store, or null when its Hive boxes could not be opened.
///
/// Recents are disposable, so a device whose storage is unavailable still opens
/// every object; it only forgets what was opened. The store is created once in
/// app scope and every detail route shares it.
final Provider<CatalogueRecentsStore?> catalogueRecentsStoreProvider =
    Provider<CatalogueRecentsStore?>((Ref ref) {
  final Box<String>? ledger = catalogueRecentsLedgerBox;
  final Box<String>? payloads = catalogueRecentPayloadBox;
  if (ledger == null || payloads == null) return null;
  final CatalogueRecentsStore store = CatalogueRecentsStore.open(
      ledgerBox: ledger,
      payloadBox: payloads,
      calculationBox: catalogueOwnedCalculationBox);
  ref.onDispose(() => unawaited(store.dispose()));
  // A merge, split or retirement published since the last run is applied once
  // per app session; with no redirects this writes nothing.
  unawaited(store.applyRedirects(
      IdentityRedirectResolver(ref.watch(catalogueRedirectTableProvider))));
  return store;
});

/// Retained fetched, orbit and calculated payloads, or null when the Recents
/// store or either payload box is unavailable (every result is then used once
/// and forgotten).
final Provider<CatalogueOwnedCache?> catalogueOwnedCacheProvider =
    Provider<CatalogueOwnedCache?>((Ref ref) {
  final CatalogueRecentsStore? store = ref.watch(catalogueRecentsStoreProvider);
  final Box<String>? fetched = catalogueRecentPayloadBox;
  final Box<String>? calculations = catalogueOwnedCalculationBox;
  if (store == null || fetched == null || calculations == null) return null;
  return CatalogueOwnedCache(
      store: store, fetchedBox: fetched, calculationBox: calculations);
});

/// The transient search-response cache.
///
/// It is bounded, in memory only and shared by every search surface. When an
/// object loses its Recents ownership the responses that list it are dropped;
/// the installed index and the identity notes are not touched.
final Provider<CatalogueQueryCache> catalogueQueryCacheProvider =
    Provider<CatalogueQueryCache>((Ref ref) {
  final CatalogueQueryCache cache = CatalogueQueryCache();
  final CatalogueRecentsStore? store = ref.watch(catalogueRecentsStoreProvider);
  if (store != null) {
    final StreamSubscription<ObjectId> subscription =
        store.evictions.listen(cache.stripObject);
    ref.onDispose(subscription.cancel);
  }
  return cache;
});

/// The ownership a piece of work captured when it started.
///
/// Work that can outlive the screen that asked for it (a detail load, a
/// calculation) captures this before its first await and asks [stillCurrent]
/// when it is about to commit. A guard with no ticket belongs to an object that
/// is not a recent: its work is current-screen work, bounded and never
/// retained, and it is always current.
final class OwnershipGuard {
  const OwnershipGuard._(this._store, this.ticket);

  /// A guard for work that holds no ownership: always current.
  static const OwnershipGuard untracked = OwnershipGuard._(null, null);

  final CatalogueRecentsStore? _store;

  /// The token the object held when the work started, or null.
  final OwnershipToken? ticket;

  /// False once the object was evicted, merged away or reopened under a new
  /// token since the work started.
  bool get stillCurrent {
    final OwnershipToken? held = ticket;
    final CatalogueRecentsStore? store = _store;
    return held == null || store == null || store.isCurrent(held);
  }
}

/// Captures the ownership of the object [routeKey] names, before any await.
OwnershipGuard captureOwnership(Ref ref, String routeKey) {
  final CatalogueRecentsStore? store = ref.read(catalogueRecentsStoreProvider);
  final ObjectId? id =
      ref.read(catalogueVisitRecorderProvider).canonicalIdFor(routeKey);
  return OwnershipGuard._(store, id == null ? null : store?.tokenFor(id));
}

/// Invalidates the calling provider when the object [routeKey] names loses its
/// ownership, so a copy kept in memory for a past screen cannot outlive the
/// object's eviction and a reopened object fetches again.
void invalidateWhenEvicted(Ref ref, String routeKey) {
  final CatalogueRecentsStore? store = ref.read(catalogueRecentsStoreProvider);
  final ObjectId? id =
      ref.read(catalogueVisitRecorderProvider).canonicalIdFor(routeKey);
  if (store == null || id == null) return;
  final StreamSubscription<ObjectId> subscription = store.evictions
      .where((ObjectId evicted) => evicted == id)
      .listen((ObjectId _) => ref.invalidateSelf());
  ref.onDispose(subscription.cancel);
}

/// The saved-reference IDs whose identity notes must never be evicted.
///
/// No object reference is persisted yet (docs/catalogue-spec.md, "Identity
/// record"), so none are protected until the saved-objects feature supplies them.
final Provider<Set<ObjectId> Function()> catalogueProtectedIdsProvider =
    Provider<Set<ObjectId> Function()>((Ref ref) => () => const <ObjectId>{});

/// The per-device identity notes, or null when their box could not be opened.
final Provider<CatalogueIdentityNotes?> catalogueIdentityNotesProvider =
    Provider<CatalogueIdentityNotes?>((Ref ref) {
  final Box<String>? box = catalogueIdentityNotesBox;
  if (box == null) return null;
  return CatalogueIdentityNotes.open(
      box: box, protectedIds: ref.watch(catalogueProtectedIdsProvider));
});

/// The permanent redirects the app currently knows.
///
/// None ship yet: the redirect table is a projection of the ID ledger that a
/// later release publishes. An empty table follows no merge, split or
/// retirement, so every canonical ID is its own final identity.
final Provider<IRedirectTable> catalogueRedirectTableProvider =
    Provider<IRedirectTable>((Ref ref) => const _NoRedirects());

final class _NoRedirects implements IRedirectTable {
  const _NoRedirects();

  @override
  IdentityRedirect? redirectFor(ObjectId id) => null;
}

/// One visible detail route's claim to record one visit.
///
/// It is created when the route is entered and carries the order the person
/// opened it in. It settles at most once; a cancelled intent never settles.
final class CatalogueVisitIntent {
  CatalogueVisitIntent._(this.routeKey, this.sequence);

  /// The route parameter the person opened, such as a seed slug or a canonical ID.
  final String routeKey;

  /// Position in the order routes were entered, not the order they resolved.
  final int sequence;

  bool _closed = false;

  /// True once the intent settled or was cancelled.
  bool get closed => _closed;
}

/// Turns a real route entry into at most one Recents visit.
///
/// A rebuild, a Retry, a reload, a search query and a background refresh never
/// reach here: the screen begins an intent when its route is entered and
/// settles it when the object is first identified. Reopening the same object in
/// a new route is a new intent, so it counts as a new visit.
final class CatalogueVisitRecorder {
  CatalogueVisitRecorder({
    required CatalogueRecentsStore? store,
    CatalogueIdentityNotes? notes,
    IRedirectTable? redirects,
    LegacyIdTable? table,
    CatalogueOwnedCache? cache,
  })  : _store = store,
        _notes = notes,
        _cache = cache,
        _redirects =
            IdentityRedirectResolver(redirects ?? const _NoRedirects()),
        _table = table ?? LegacyIdTable.genesis;

  final CatalogueRecentsStore? _store;
  final CatalogueIdentityNotes? _notes;
  final CatalogueOwnedCache? _cache;
  final IdentityRedirectResolver _redirects;
  final LegacyIdTable _table;

  /// Claims the order position for a route that was just entered.
  CatalogueVisitIntent begin(String routeKey) =>
      CatalogueVisitIntent._(routeKey, _store?.nextVisitSequence() ?? 0);

  /// Drops [intent]: a route dismissed before its object resolved records nothing.
  void cancel(CatalogueVisitIntent intent) => intent._closed = true;

  /// Records the visit for [intent] now that [object] was identified.
  ///
  /// Settles once. The identity is the object's canonical ID followed through
  /// the permanent redirects; text that names no canonical identity, and a
  /// split, retired or malformed redirect chain, records nothing.
  Future<RecentsVisitOutcome?> settle(
      CatalogueVisitIntent intent, CelestialObject object) async {
    if (intent._closed) return null;
    intent._closed = true;
    final CatalogueRecentsStore? store = _store;
    if (store == null) return null;
    final ObjectId? canonical =
        canonicalIdFor(object.id) ?? canonicalIdFor(intent.routeKey);
    if (canonical == null) return null;
    final RedirectResolution resolution = _redirects.resolve(canonical);
    if (resolution is! RedirectFinal) return null;
    final RecentsVisitOutcome outcome =
        await store.visit(resolution.id, sequence: intent.sequence);
    if (outcome is RecentsVisited) await _keepNote(resolution.id, object);
    return outcome;
  }

  /// Records the visit for [intent] now that [found] was resolved: an identity
  /// the catalogue holds no object for, such as a star or satellite chosen from
  /// an online search or a published identity chosen from a portion.
  ///
  /// The identity facts, the validated namespaced aliases and the provenance
  /// come from [found]; nothing is rebuilt from the legacy ID table. The
  /// sequence, the one exact redirect read and the single settlement are those
  /// of [settle]. [snapshot] is kept under the visit's owner only when the visit
  /// is retained, so a refused or failed visit leaves no payload behind.
  Future<RecentsVisitOutcome?> settleResolved(CatalogueVisitIntent intent, CatalogResolved found,
      {CatalogueDetailSnapshot? snapshot}) async {
    if (intent._closed) return null;
    intent._closed = true;
    final CatalogueRecentsStore? store = _store;
    if (store == null) return null;
    final RedirectResolution resolution = _redirects.resolve(found.object.id);
    if (resolution is! RedirectFinal) return null;
    final RecentsVisitOutcome outcome = await store.visit(resolution.id, sequence: intent.sequence);
    if (outcome is! RecentsVisited) return outcome;
    await _keepResolvedNote(resolution.id, found);
    if (snapshot != null && snapshot.id == resolution.id) await _keepSnapshot(resolution.id, snapshot);
    return outcome;
  }

  /// Writes the note from the resolved record: its name, its family, and its
  /// own aliases with the provider's first. A device identity whose record
  /// holds no provider alias writes none (it would not be valid).
  Future<void> _keepResolvedNote(ObjectId id, CatalogResolved found) async {
    final CatalogueIdentityNotes? notes = _notes;
    if (notes == null) return;
    const Set<String> providers = <String>{'sbdb', 'gaia_dr3', 'norad', 'satcat'};
    final List<IdentityAlias> held = <IdentityAlias>[
      for (final NamespacedAlias alias in found.object.aliases)
        if (!alias.namespaceWire.startsWith('legacy_'))
          IdentityAlias(namespaceWire: alias.namespaceWire, text: alias.text),
    ];
    // Only the first eight aliases are kept, so the provider's go first.
    final List<IdentityAlias> aliases = <IdentityAlias>[
      ...held.where((IdentityAlias a) => providers.contains(a.namespaceWire)),
      ...held.where((IdentityAlias a) => !providers.contains(a.namespaceWire)),
    ];
    final IdentityRecord? record =
        IdentityRecord.tryCreate(id: id, family: found.object.family, name: found.object.displayName, aliases: aliases);
    if (record != null) await notes.write(record);
  }

  /// Keeps [snapshot] in the visit's owner slot. Best effort, and never over a
  /// newer or other-release snapshot the owner's slot replaces by arrival.
  Future<void> _keepSnapshot(ObjectId id, CatalogueDetailSnapshot snapshot) async {
    final CatalogueOwnedCache? cache = _cache;
    final FetchedPayloadKey? key = snapshot.key;
    if (cache == null || key == null) return;
    final OwnershipToken? ticket = cache.ticketFor(_store?.tokenFor(id));
    if (ticket == null) return;
    await cache.putFetched(ticket, key, snapshot.encode());
  }

  /// Keeps the identity note that lets a recent keep its name after eviction.
  /// Best effort: no note is written for an ID whose record would not be valid
  /// (a device-scope ID needs a provider alias), and a full container of saved
  /// notes only counts the overflow.
  Future<void> _keepNote(ObjectId id, CelestialObject object) async {
    final CatalogueIdentityNotes? notes = _notes;
    if (notes == null) return;
    final LegacyIdEntry? entry = _table.entryFor(id);
    final IdentityRecord? record = IdentityRecord.tryCreate(
      id: id,
      family: entry?.family ?? _familyOf(object.type),
      name: object.name,
      aliases: <IdentityAlias>[
        for (final LegacyKey key in entry?.keys ?? const <LegacyKey>[])
          if (!key.namespace.wire.startsWith('legacy_'))
            IdentityAlias(namespaceWire: key.namespace.wire, text: key.key),
      ],
    );
    if (record != null) await notes.write(record);
  }

  static ObjectFamily _familyOf(CelestialType type) => switch (type) {
        CelestialType.planet => ObjectFamily.solarSystem,
        CelestialType.star => ObjectFamily.star,
        CelestialType.galaxy ||
        CelestialType.nebula ||
        CelestialType.cluster =>
          ObjectFamily.deepSky,
        CelestialType.satellite => ObjectFamily.artificialSatellite,
        CelestialType.constellation => ObjectFamily.constellation,
      };

  /// The canonical ID a route key names: a canonical ID itself, or a seed slug
  /// the genesis table binds to one. Null for anything else; an identity is
  /// never guessed from a name.
  ObjectId? canonicalIdFor(String key) =>
      ObjectId.tryParse(key) ??
      _table.canonicalFor(AliasNamespace.legacySeed, key);
}

/// The recorder every detail route shares.
final Provider<CatalogueVisitRecorder> catalogueVisitRecorderProvider =
    Provider<CatalogueVisitRecorder>((Ref ref) {
  return CatalogueVisitRecorder(
    store: ref.watch(catalogueRecentsStoreProvider),
    notes: ref.watch(catalogueIdentityNotesProvider),
    redirects: ref.watch(catalogueRedirectTableProvider),
    cache: ref.watch(catalogueOwnedCacheProvider),
  );
});

/// The recents, newest first, as canonical IDs. Empty when storage is unavailable.
final StreamProvider<List<ObjectId>> catalogueRecentIdsProvider =
    StreamProvider<List<ObjectId>>((Ref ref) async* {
  final CatalogueRecentsStore? store = ref.watch(catalogueRecentsStoreProvider);
  if (store == null) {
    yield const <ObjectId>[];
    return;
  }
  yield store.recents;
  yield* store.changes;
});

/// Popular objects: the bundled catalogue, never the visits.
///
/// It reads the repository's bundled metadata only, so it is the same after a
/// restart, with no storage and with no connection. A failure to read it is an
/// error, never an empty list that looks like "nothing is popular".
final FutureProvider<List<CelestialObject>> cataloguePopularProvider =
    FutureProvider<List<CelestialObject>>((Ref ref) async {
  final ICatalogRepository repository = ref.watch(catalogRepositoryProvider);
  final Either<Failure, List<CelestialObject>> result =
      await repository.getAllObjects();
  return result.fold(
    (Failure failure) => throw StateError(failure.message),
    (List<CelestialObject> objects) => objects,
  );
});
