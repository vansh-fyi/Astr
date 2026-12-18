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
}
