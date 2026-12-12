import 'dart:convert';

import 'package:equatable/equatable.dart';

/// One month of the bundled predicted solar cycle.
class SolarCycleMonth extends Equatable {
  /// Creates a month from its `YYYY-MM` key and its predicted 10.7 cm flux in sfu.
  const SolarCycleMonth({required this.month, required this.f107});

  /// The month as `YYYY-MM`.
  final String month;

  /// The predicted 10.7 cm flux in sfu.
  final double f107;

  @override
  List<Object?> get props => <Object?>[month, f107];
}

/// The predicted solar-cycle table bundled with the app, the fallback when the live flux is missing
/// (D-22). This class only parses and answers; the asset is read by the provider and this file does
/// no I/O.
///
/// Schema (written by the release-time builder): an object with `issued`, `sourceUrl`,
/// `sourceSha256` and `months`, a list of objects with `month` (`YYYY-MM`) and a numeric `f107`.
class SolarCycleTable extends Equatable {
  const SolarCycleTable._({
    required this.issued,
    required this.sourceUrl,
    required this.sourceSha256,
    required this.months,
  });

  /// Parses [json] in the builder's schema.
  ///
  /// Throws [FormatException] for a body that is not that shape, a month that is not `YYYY-MM`,
  /// months that are not strictly ascending (unsorted or duplicate) or a flux that is not a number
  /// from [fluxMin] to [fluxMax]. An empty month list is accepted and answers null for every month.
  factory SolarCycleTable.parse(String json) {
    final Object? decoded = jsonDecode(json);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Solar cycle table is not an object');
    }
    final Object? issued = decoded['issued'];
    final Object? sourceUrl = decoded['sourceUrl'];
    final Object? sourceSha256 = decoded['sourceSha256'];
    final Object? rawMonths = decoded['months'];
    if (issued is! String || sourceUrl is! String || sourceSha256 is! String || rawMonths is! List<dynamic>) {
      throw const FormatException('Solar cycle table lacks its header fields');
    }
    final List<SolarCycleMonth> months = <SolarCycleMonth>[];
    String? previous;
    for (final Object? row in rawMonths) {
      if (row is! Map<String, dynamic>) throw const FormatException('Solar cycle row is not an object');
      final Object? month = row['month'];
      final Object? f107 = row['f107'];
      if (month is! String || !_monthKey.hasMatch(month)) {
        throw const FormatException('Solar cycle month is not YYYY-MM');
      }
      if (f107 is! num || !f107.isFinite || f107 < fluxMin || f107 > fluxMax) {
        throw FormatException('Solar cycle flux for $month is outside $fluxMin to $fluxMax');
      }
      // Fixed-width keys compare correctly as strings; equal or lower means unsorted or duplicate.
      if (previous != null && month.compareTo(previous) <= 0) {
        throw FormatException('Solar cycle months are not strictly ascending at $month');
      }
      previous = month;
      months.add(SolarCycleMonth(month: month, f107: f107.toDouble()));
    }
    return SolarCycleTable._(
      issued: issued,
      sourceUrl: sourceUrl,
      sourceSha256: sourceSha256,
      months: List<SolarCycleMonth>.unmodifiable(months),
    );
  }

  /// Lowest flux accepted in the table, in sfu. A proposal (reversible: this one constant).
  static const double fluxMin = 50;

  /// Highest flux accepted in the table, in sfu. A proposal (reversible: this one constant).
  static const double fluxMax = 400;

  static final RegExp _monthKey = RegExp(r'^(\d{4})-(0[1-9]|1[0-2])$');

  /// The release the table was issued in, as written by the builder.
  final String issued;

  /// The public source the builder read.
  final String sourceUrl;

  /// SHA-256 of the source file the builder read.
  final String sourceSha256;

  /// The months in ascending order.
  final List<SolarCycleMonth> months;

  /// The predicted flux for the UTC month containing [utc], or null when the table has no row for
  /// it (before the first month, beyond the last, or empty). Never a guess.
  double? fluxForMonth(DateTime utc) {
    final DateTime t = utc.toUtc();
    final String key = '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}';
    for (final SolarCycleMonth m in months) {
      if (m.month == key) return m.f107;
    }
    return null;
  }

  @override
  List<Object?> get props => <Object?>[issued, sourceUrl, sourceSha256, months];
}
