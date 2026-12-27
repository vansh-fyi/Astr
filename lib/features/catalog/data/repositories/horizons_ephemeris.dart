// A comet or asteroid's sky position for one place and an interval, from JPL Horizons.
//
// The device's own two-body model (SmallBodyObserving) is qualified within 365 days of an orbit's epoch and
// refuses beyond it, which leaves distant or long-unobserved objects with no position. Horizons computes
// the position itself, with the planets' pull included, for any date, so it answers those. It goes through the
// same registry as every other live request: cleared operation, contact string, JPL's one serial queue and its
// waits.
import 'dart:convert';
import 'dart:typed_data';

import 'catalogue_search_provider_registry.dart';
import '../../domain/identity/catalogue_search.dart' show CatalogueCancelToken;

/// One row of the table: the object's apparent azimuth (from north through east) and geometric elevation.
final class HorizonsRow {
  const HorizonsRow(this.utc, this.azimuthDegrees, this.elevationDegrees);

  final DateTime utc;
  final double azimuthDegrees;
  final double elevationDegrees;
}

enum HorizonsAnswerKind {
  /// A table of rows.
  table,

  /// JPL knows no small body under that designation.
  notFound,

  /// The designation matches more than one body, so none was chosen.
  ambiguous,

  /// The service did not answer, or answered with a document this reader does not accept.
  unavailable,
}

final class HorizonsAnswer {
  const HorizonsAnswer(this.kind, [this.rows = const <HorizonsRow>[]]);

  final HorizonsAnswerKind kind;
  final List<HorizonsRow> rows;
}

const List<String> _months = <String>['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Reads Horizons' JSON answer for one OBSERVER table with `QUANTITIES=4` and CSV output. Rows sit between
/// `$$SOE` and `$$EOE`: ` 2026-Dec-27 12:00,C, ,  85.203653,    32.122825,`. Anything that is not exactly that is
/// unreadable, never an empty table.
HorizonsAnswer parseHorizonsTable(Uint8List body) {
  const HorizonsAnswer unreadable = HorizonsAnswer(HorizonsAnswerKind.unavailable);
  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(body));
  } on FormatException {
    return unreadable;
  }
  if (decoded is! Map<String, Object?>) return unreadable;
  final Object? result = decoded['result'];
  if (result is! String) return unreadable;
  final int start = result.indexOf(r'$$SOE');
  final int end = result.indexOf(r'$$EOE');
  if (start < 0 || end < start) {
    if (result.contains('No matches found')) return const HorizonsAnswer(HorizonsAnswerKind.notFound);
    if (result.contains('Multiple') || result.contains('Matching small-bodies')) {
      return const HorizonsAnswer(HorizonsAnswerKind.ambiguous);
    }
    return unreadable;
  }
  final List<HorizonsRow> rows = <HorizonsRow>[];
  final RegExp date = RegExp(r'^(\d{4})-([A-Za-z]{3})-(\d{2}) (\d{2}):(\d{2})$');
  for (final String line in result.substring(start + 5, end).split('\n')) {
    final String text = line.trim();
    if (text.isEmpty) continue;
    final List<String> fields = text.split(',').map((String f) => f.trim()).toList();
    if (fields.length < 5) return unreadable;
    final RegExpMatch? m = date.firstMatch(fields[0]);
    final int month = m == null ? -1 : _months.indexOf(m[2]!);
    final double? azimuth = double.tryParse(fields[3]);
    final double? elevation = double.tryParse(fields[4]);
    if (m == null || month < 0 || azimuth == null || elevation == null) return unreadable;
    rows.add(HorizonsRow(
      DateTime.utc(int.parse(m[1]!), month + 1, int.parse(m[3]!), int.parse(m[4]!), int.parse(m[5]!)),
      azimuth,
      elevation,
    ));
  }
  return rows.isEmpty ? unreadable : HorizonsAnswer(HorizonsAnswerKind.table, rows);
}

/// Rise, set and highest point of a day, found in a table of elevations. A crossing is placed by linear
/// interpolation between the two rows that straddle [horizonDegrees], the standard event altitude of a point
/// source (-34 arc minutes).
final class HorizonsDay {
  const HorizonsDay({required this.rises, required this.sets, required this.peakUtc, required this.wholeDay});

  final List<DateTime> rises;
  final List<DateTime> sets;
  final DateTime? peakUtc;

  /// `above` or `below` when the object never crosses the horizon in the table; null otherwise.
  final String? wholeDay;
}

const double kStandardEventAltitudeDegrees = -34 / 60;

HorizonsDay deriveHorizonsDay(List<HorizonsRow> rows, {double horizonDegrees = kStandardEventAltitudeDegrees}) {
  final List<DateTime> rises = <DateTime>[];
  final List<DateTime> sets = <DateTime>[];
  HorizonsRow? peak;
  for (int i = 0; i < rows.length; i++) {
    if (peak == null || rows[i].elevationDegrees > peak.elevationDegrees) peak = rows[i];
    if (i == 0) continue;
    final HorizonsRow a = rows[i - 1];
    final HorizonsRow b = rows[i];
    final double da = a.elevationDegrees - horizonDegrees;
    final double db = b.elevationDegrees - horizonDegrees;
    if ((da < 0) == (db < 0)) continue;
    final double fraction = da / (da - db);
    final DateTime at = a.utc.add(Duration(milliseconds: (b.utc.difference(a.utc).inMilliseconds * fraction).round()));
    (db >= 0 ? rises : sets).add(at);
  }
  final bool allAbove = rows.every((HorizonsRow r) => r.elevationDegrees >= horizonDegrees);
  final bool allBelow = rows.every((HorizonsRow r) => r.elevationDegrees < horizonDegrees);
  return HorizonsDay(
    rises: rises,
    sets: sets,
    peakUtc: peak?.utc,
    wholeDay: rows.isEmpty ? null : allAbove ? 'above' : allBelow ? 'below' : null,
  );
}

/// Asks Horizons for a small body's table through the registry.
final class HorizonsEphemeris {
  HorizonsEphemeris(this._registry);

  final CatalogueSearchProviderRegistry _registry;

  static final RegExp _cometLike = RegExp(r'^([CPDXI]/|[1-9][0-9]{0,3}[PDI](-[A-Z]{1,2})?$)');

  static String _stamp(DateTime utc) {
    final DateTime t = utc.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year.toString().padLeft(4, '0')}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
  }

  /// The table for [designation] (JPL's own form, such as `C/2014 OE4` or `433`) at one place.
  Future<HorizonsAnswer> table({
    required String designation,
    required double latitudeDegrees,
    required double longitudeDegrees,
    required double heightMetres,
    required DateTime startUtc,
    required DateTime stopUtc,
    required Duration step,
    CatalogueCancelToken? cancel,
  }) async {
    final bool comet = _cometLike.hasMatch(designation);
    final CatalogueSearchExchange exchange = await _registry.exchange(
      CatalogueSearchProviderRegistry.jplHorizons,
      <String, String>{
        'format': 'json',
        // A comet is asked for its closest apparition; an asteroid has one record.
        'COMMAND': "'DES=$designation;${comet ? 'CAP' : ''}'",
        'OBJ_DATA': "'NO'",
        'MAKE_EPHEM': "'YES'",
        'EPHEM_TYPE': "'OBSERVER'",
        'CENTER': "'coord@399'",
        'SITE_COORD': "'${longitudeDegrees.toStringAsFixed(6)},${latitudeDegrees.toStringAsFixed(6)},"
            "${(heightMetres / 1000).toStringAsFixed(3)}'",
        'START_TIME': "'${_stamp(startUtc)}'",
        'STOP_TIME': "'${_stamp(stopUtc)}'",
        'STEP_SIZE': "'${step.inMinutes}m'",
        'QUANTITIES': "'4'",
        'ANG_FORMAT': "'DEG'",
        'CSV_FORMAT': "'YES'",
      },
      cancellation: CatalogueSearchCancellation.of(cancel ?? CatalogueCancelToken()),
    );
    final Uint8List? body = exchange.body;
    if (exchange.outcome != CatalogueSearchExchangeOutcome.answered || exchange.status != 200 || body == null) {
      return const HorizonsAnswer(HorizonsAnswerKind.unavailable);
    }
    return parseHorizonsTable(body);
  }
}
