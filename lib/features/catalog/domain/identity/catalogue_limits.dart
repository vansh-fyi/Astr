/// Every catalogue bound in one place, mirrored by the "limits" suite of
/// `docs/data/catalogue-identity-vectors.json` so Dart and Python fail together
/// if one drifts.
abstract final class CatalogueLimits {
  /// Distinct opened objects kept in Recents; the 41st open evicts the oldest
  /// owned payloads (owner decision D-16, 2026-12-06).
  ///
  /// This is the only place the number appears in Dart code.
  static const int recentsCap = 40;

  /// Largest identity record, in bytes, a device keeps per object.
  static const int identityRecordMaxBytes = 512;

  /// Most aliases kept in one identity record.
  static const int identityRecordMaxAliases = 8;

  /// Largest single alias, in UTF-8 bytes, inside an identity record.
  static const int identityRecordAliasMaxBytes = 48;

  /// Largest display name, in UTF-8 bytes, inside an identity record.
  static const int identityRecordNameMaxBytes = 64;

  /// Most identity records in one container.
  ///
  /// Confirmed with the Recents store in Phase 15 as a count of records, not
  /// bytes. A new note evicts the least recently written note no saved reference
  /// points at; when every note is protected the write is refused and counted
  /// (`CatalogueIdentityNotes.overflowCount`). The number itself is still an
  /// unmeasured proposal for the owner to adjust after the device runs.
  static const int identityRecordContainerCap = 1000;

  /// Most merge redirects followed before a lookup gives up.
  static const int redirectMaxDepth = 8;

  /// Most candidates one lookup page returns (the 50-result page rule).
  static const int lookupCandidateCap = 50;

  /// Largest alias text, in UTF-8 bytes.
  static const int aliasTextMaxBytes = 128;

  /// Largest alias key, in UTF-8 bytes.
  static const int aliasKeyMaxBytes = 128;

  // ---- Owned payload and query-response budgets (Phase 15, D-11) ----------
  //
  // PROVISIONAL, UNMEASURED proposals. No number below was measured on a device;
  // they are conservative starting points that keep Recents from becoming an
  // unbounded hidden cache, and the owner locks or changes them after the device
  // runs (Phase 12 D-07, Phase 20). Unlike the limits above they are not in the
  // shared identity vectors: they have no Python twin, and
  // `catalogue_limits_test.dart` checks them against docs/catalogue-spec.md
  // instead. Each bound counts the total encoded UTF-8 bytes of what it covers
  // (keys and payloads of every entry together), not each fragment.

  /// Most encoded bytes of fetched and orbit payloads one owner keeps.
  static const int ownedFetchedMaxBytes = 64 * 1024;

  /// Most encoded bytes of retained calculations one owner keeps.
  static const int ownedCalculationMaxBytes = 128 * 1024;

  /// Longest UTC interval, in elapsed hours, one retained calculation covers.
  static const int calculationMaxIntervalHours = 48;

  /// Most retained calculation entries one owner keeps; the least recently used
  /// is dropped first.
  static const int calculationMaxEntries = 4;

  /// Most responses the transient search-query cache holds.
  static const int queryCacheMaxEntries = 32;

  /// Most encoded bytes one cached query response may take.
  static const int queryResponseMaxBytes = 24 * 1024;

  /// How long a cached query response is served, in seconds (five minutes).
  static const int queryResponseTtlSeconds = 5 * 60;

  /// Most metadata candidates one cached query response holds.
  static const int queryResponseMaxCandidates = lookupCandidateCap;
}
