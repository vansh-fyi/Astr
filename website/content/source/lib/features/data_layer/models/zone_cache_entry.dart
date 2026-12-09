import 'package:hive_ce/hive.dart';

part 'zone_cache_entry.g.dart';

/// Cache entry for storing light pollution zone data fetched from remote.
///
/// Per Architecture: Zone data is fetched from Cloudflare R2/Worker API
/// and cached locally in Hive for offline access and performance.
///
/// Key format: `zone_explicit_v1_<hex>` for legacy data or
/// `zone_<release>_<hex>` for release-keyed data.
@HiveType(typeId: 5)
class ZoneCacheEntry {
  ZoneCacheEntry({
    required this.h3Index,
    required this.astrZone,
    required this.radiance,
    required this.sqm,
    required this.fetchedAt,
    this.release,
    this.schemaVersion,
    this.modelVersion,
    this.r,
    this.implicit,
  });

  /// H3 index (resolution 8) as hex string
  @HiveField(0)
  final String h3Index;

  /// Astr Zone value (1-9)
  @HiveField(1)
  final int astrZone;

  /// Radiance in nW/cm²/sr.
  @HiveField(2)
  final double? radiance;

  /// Sky Quality Meter value in mag/arcsec²
  @HiveField(3)
  final double? sqm;

  /// Timestamp when this entry was cached
  @HiveField(4)
  final DateTime fetchedAt;

  @HiveField(5)
  final String? release;

  @HiveField(6)
  final int? schemaVersion;

  @HiveField(7)
  final String? modelVersion;

  @HiveField(8)
  final double? r;

  @HiveField(9)
  final bool? implicit;

  @override
  String toString() =>
      'ZoneCacheEntry(h3: $h3Index, zone: $astrZone, fetchedAt: $fetchedAt)';
}
