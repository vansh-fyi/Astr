import 'package:flutter/foundation.dart';

import 'zone_release.dart';

/// Represents light pollution data for a specific H3 zone.
///
/// Contains transitional legacy data used by the UI:
/// - [astrZone]: Astr Zone value (1-9)
/// - [ratio]: legacy radiance field; physical ratio migration belongs to B3
/// - [sqm]: Sky Quality Meter value in mag/arcsec²
///
/// **Binary Format (12 bytes total):**
/// ```
/// Byte[0]    : Astr Zone (uint8, values 1-9)
/// Bytes[1-4] : Light Pollution Ratio (float32, little-endian)
/// Bytes[5-8] : SQM value (float32, little-endian)
/// Bytes[9-11]: Reserved/padding
/// ```
///
/// This class is immutable and follows value semantics.
@immutable
class ZoneData {
  /// Creates a ZoneData instance with the given values.
  ///
  /// **Validation:**
  /// - [astrZone] must be between 1 and 9
  /// - [ratio] must be non-negative
  const ZoneData({
    required this.astrZone,
    required this.ratio,
    required this.sqm,
    this.isStale = false,
    this.fetchedAt,
    this.persistenceFailed = false,
    this.release,
    this.r,
    this.implicit = false,
  });

  /// Parses a 12-byte binary buffer into a [ZoneData] instance.
  ///
  /// **Binary Layout:**
  /// - Byte 0: Astr Zone (uint8)
  /// - Bytes 1-4: Ratio (float32, little-endian)
  /// - Bytes 5-8: SQM (float32, little-endian)
  /// - Bytes 9-11: Padding (ignored)
  ///
  /// Throws:
  /// - [ArgumentError] if [bytes] has fewer than 12 elements
  /// - [FormatException] if parsed values fail validation
  factory ZoneData.fromBytes(Uint8List bytes) {
    if (bytes.length < 12) {
      throw ArgumentError(
        'Expected 12 bytes for ZoneData, but received ${bytes.length} bytes',
      );
    }

    // Use ByteData for endianness-safe parsing
    final ByteData buffer = bytes.buffer.asByteData(bytes.offsetInBytes);

    final int bortleClass = bytes[0];
    final double ratio = buffer.getFloat32(1, Endian.little);
    final double sqm = buffer.getFloat32(5, Endian.little);

    // Validate Astr Zone
    if (bortleClass < 1 || bortleClass > 9) {
      throw FormatException(
        'Astr Zone must be between 1 and 9, but got $bortleClass',
      );
    }

    // Validate ratio
    if (!ratio.isFinite || ratio < 0 || !sqm.isFinite || sqm <= 0) {
      throw FormatException(
        'Ratio must be non-negative, but got $ratio',
      );
    }

    return ZoneData(
      astrZone: bortleClass,
      ratio: ratio,
      sqm: sqm,
    );
  }

  /// Astr Zone value (1-9).
  ///
  /// - 1: Excellent dark-sky site
  /// - 2: Typical truly dark site
  /// - 3: Rural sky
  /// - 4: Rural/suburban transition
  /// - 5: Suburban sky
  /// - 6: Bright suburban sky
  /// - 7: Suburban/urban transition
  /// - 8: City sky
  /// - 9: Inner-city sky
  final int astrZone;

  /// Legacy endpoint field: currently radiance, not the model artificial ratio.
  /// B3 will migrate it with the dataset/schema version.
  final double ratio;

  /// Sky Quality Meter reading in magnitudes per square arcsecond (mag/arcsec²).
  ///
  /// Typical range is 15.0 (bright city) to 22.0+ (pristine dark site).
  /// Higher values indicate darker skies.
  final double sqm;
  final bool isStale;
  final DateTime? fetchedAt;
  final bool persistenceFailed;
  final ZoneRelease? release;

  /// Artificial-to-natural zenith brightness when supplied by the release.
  final double? r;
  final bool implicit;

  bool get isValid =>
      astrZone >= 1 &&
      astrZone <= (release?.maxZone ?? 9) &&
      ratio.isFinite &&
      ratio >= 0 &&
      sqm.isFinite &&
      sqm > 0;

  /// Creates a copy of this ZoneData with optional field overrides.
  ZoneData copyWith({
    int? astrZone,
    double? ratio,
    double? sqm,
    bool? isStale,
    DateTime? fetchedAt,
    bool? persistenceFailed,
    ZoneRelease? release,
    double? r,
    bool? implicit,
  }) {
    return ZoneData(
      astrZone: astrZone ?? this.astrZone,
      ratio: ratio ?? this.ratio,
      sqm: sqm ?? this.sqm,
      isStale: isStale ?? this.isStale,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      persistenceFailed: persistenceFailed ?? this.persistenceFailed,
      release: release ?? this.release,
      r: r ?? this.r,
      implicit: implicit ?? this.implicit,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is ZoneData &&
        other.astrZone == astrZone &&
        other.ratio == ratio &&
        other.sqm == sqm &&
        other.release == release &&
        other.r == r &&
        other.implicit == implicit;
  }

  @override
  int get hashCode => Object.hash(astrZone, ratio, sqm, release, r, implicit);

  @override
  String toString() {
    return 'ZoneData(astrZone: $astrZone, ratio: $ratio, sqm: $sqm, '
        'release: $release, r: $r, implicit: $implicit)';
  }
}
