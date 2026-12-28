// The meteor shower table: a read-only data file that is validated whole on load (Phase 19 plan 22; owner
// decision D-03, `19-OWNER-DECISIONS.md`; docs/celestial-events.md, "Meteor showers").
//
// A shower cannot be derived from the ephemeris, so it comes from a fixed table with recorded provenance and
// redistribution terms. No such table is cleared yet (D-03-SOURCE: not cleared), so no asset ships and
// `kMeteorShowersShipped` is false; this loader, the finder and the rule are tested on a synthetic table that
// is never bundled. The shipped asset is added only by plan 19-35 and only when a cleared source is recorded.
//
// The file is data only: JSON with no executable content. One violation rejects the whole file, so a table is
// never offered half checked. No value in this file's tests or defaults comes from a real shower list.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The only equinox convention the finder converts: the Sun's apparent ecliptic longitude of the date (true
/// equinox of date), the same quantity `SeasonFinder` crosses. A source that states another equinox (for
/// example J2000.0) needs a conversion that is not written yet, so such a table is rejected on load rather
/// than converted wrongly.
const String kMeteorEquinoxApparentOfDate = 'apparent-of-date';

/// The schema version this loader reads.
const int kMeteorShowerSchemaVersion = 1;

/// The largest file read, in bytes (64 KiB). A larger file is rejected before it is decoded.
const int kMeteorShowerMaxBytes = 64 * 1024;

/// The largest number of showers in one table.
const int kMeteorShowerMaxCount = 200;

/// A month and a day, with no year: a shower's activity window repeats every year.
@immutable
final class MeteorMonthDay {
  const MeteorMonthDay(this.month, this.day);

  final int month;
  final int day;

  @override
  bool operator ==(Object other) => other is MeteorMonthDay && other.month == month && other.day == day;

  @override
  int get hashCode => Object.hash(month, day);

  @override
  String toString() => '$month-$day';
}

/// One meteor shower. Only the fields the app uses are held; the radiant is a fixed direction in degrees.
@immutable
final class MeteorShower {
  const MeteorShower({
    required this.code,
    required this.name,
    required this.activityStart,
    required this.activityEnd,
    required this.peakSolarLongitudeDegrees,
    required this.radiantRaDegrees,
    required this.radiantDecDegrees,
    this.zenithalHourlyRate,
    this.populationIndex,
  });

  /// The unique shower code (the IAU three-letter code for a real table).
  final String code;
  final String name;

  /// The activity window, as month and day. The end may be earlier in the calendar than the start: the window
  /// then wraps the new year.
  final MeteorMonthDay activityStart;
  final MeteorMonthDay activityEnd;

  /// The peak as the Sun's ecliptic longitude, in [0, 360), on the table's stated equinox
  /// ([MeteorShowerProvenance.equinoxConvention]). A longitude, not a date, so the peak is found for any year.
  final double peakSolarLongitudeDegrees;

  /// The radiant, right ascension in [0, 360) and declination in [-90, 90], in degrees.
  final double radiantRaDegrees;
  final double radiantDecDegrees;

  /// The zenithal hourly rate and the population index, when the source gives them.
  final double? zenithalHourlyRate;
  final double? populationIndex;
}

/// Where a table came from and under what terms it may be redistributed. Every text field is required.
@immutable
final class MeteorShowerProvenance {
  const MeteorShowerProvenance({
    required this.source,
    required this.url,
    required this.terms,
    required this.retrievedOn,
    required this.sha256,
    required this.equinoxConvention,
    this.synthetic = false,
  });

  final String source;
  final String url;

  /// The identifier of the recorded terms in `docs/catalogue-owner-gates.md`.
  final String terms;

  /// The date the original was retrieved, as `YYYY-MM-DD`.
  final String retrievedOn;

  /// The SHA-256 of the original file or page as retrieved, in lower-case hexadecimal.
  final String sha256;

  /// The equinox the peak solar longitudes are on; see [kMeteorEquinoxApparentOfDate].
  final String equinoxConvention;

  /// True for the invented table the tests use. A shipped table must not be synthetic.
  final bool synthetic;
}

/// A validated meteor shower table.
@immutable
final class MeteorShowerTable {
  MeteorShowerTable._(this.provenance, List<MeteorShower> showers) : showers = List<MeteorShower>.unmodifiable(showers);

  /// Parses and validates the whole document. Throws a [FormatException] naming the first violation; nothing
  /// partial is returned.
  factory MeteorShowerTable.parse(String json) {
    if (utf8.encode(json).length > kMeteorShowerMaxBytes) {
      throw const FormatException('The meteor shower table is larger than $kMeteorShowerMaxBytes bytes.');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException catch (error) {
      throw FormatException('The meteor shower table is not valid JSON: ${error.message}');
    }
    final Map<String, Object?> root = _object(decoded, 'the table', const <String>{'schemaVersion', 'provenance', 'showers'});
    if (root['schemaVersion'] != kMeteorShowerSchemaVersion) {
      throw const FormatException('The meteor shower table has an unsupported schemaVersion.');
    }
    final MeteorShowerProvenance provenance = _provenance(root['provenance']);
    final Object? list = root['showers'];
    if (list is! List<Object?>) throw const FormatException('The meteor shower table needs a showers list.');
    if (list.length > kMeteorShowerMaxCount) {
      throw const FormatException('The meteor shower table has more than $kMeteorShowerMaxCount showers.');
    }
    final Set<String> codes = <String>{};
    final List<MeteorShower> showers = <MeteorShower>[];
    for (int i = 0; i < list.length; i++) {
      final MeteorShower shower = _shower(list[i], i);
      if (!codes.add(shower.code)) {
        throw FormatException('The meteor shower code ${shower.code} appears more than once.');
      }
      showers.add(shower);
    }
    return MeteorShowerTable._(provenance, showers);
  }

  final MeteorShowerProvenance provenance;
  final List<MeteorShower> showers;

  /// The asset path of the shipped table. Absent until a source is cleared (plan 19-35).
  static const String asset = 'assets/events/meteor_showers.json';

  /// Reads and validates the table at [path] from [bundle]. The size is checked before the bytes are decoded.
  static Future<MeteorShowerTable> load(AssetBundle bundle, {String path = asset}) async {
    final ByteData data = await bundle.load(path);
    if (data.lengthInBytes > kMeteorShowerMaxBytes) {
      throw const FormatException('The meteor shower table is larger than $kMeteorShowerMaxBytes bytes.');
    }
    return MeteorShowerTable.parse(utf8.decode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes)));
  }

  static Future<MeteorShowerTable>? _shared;

  /// One table for the whole app, read once from the bundle. A failed load is not cached, so the next caller
  /// retries.
  static Future<MeteorShowerTable> shared() => _shared ??= _loadShared();

  static Future<MeteorShowerTable> _loadShared() async {
    try {
      return await load(rootBundle);
    } catch (_) {
      _shared = null;
      rethrow;
    }
  }

  /// Forgets the shared table, so a test starts clean.
  @visibleForTesting
  static void resetShared() => _shared = null;
}

Map<String, Object?> _object(Object? value, String what, Set<String> keys) {
  if (value is! Map<String, Object?>) throw FormatException('$what must be an object.');
  for (final String key in value.keys) {
    if (!keys.contains(key)) throw FormatException('$what has an unknown field "$key".');
  }
  return value;
}

String _text(Map<String, Object?> object, String key, String what, {int maxLength = 256}) {
  final Object? value = object[key];
  if (value is! String || value.trim().isEmpty) throw FormatException('$what needs a non-empty "$key".');
  if (value.length > maxLength || value.runes.any((int r) => r < 0x20 || r == 0x7f)) {
    throw FormatException('$what has an invalid "$key".');
  }
  return value;
}

double _number(Map<String, Object?> object, String key, String what, double min, double max,
    {bool maxExclusive = false}) {
  final Object? value = object[key];
  if (value is! num || !value.isFinite) throw FormatException('$what needs a finite number "$key".');
  final double d = value.toDouble();
  if (d < min || (maxExclusive ? d >= max : d > max)) throw FormatException('$what has "$key" out of range.');
  return d;
}

double? _optionalNumber(Map<String, Object?> object, String key, String what, double min, double max) {
  if (!object.containsKey(key) || object[key] == null) return null;
  return _number(object, key, what, min, max);
}

final RegExp _sha256 = RegExp(r'^[0-9a-f]{64}$');
final RegExp _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// A real calendar date: the date round-trips through a UTC [DateTime], which would roll 13-45 over.
bool _isIsoDate(String text) {
  if (!_isoDate.hasMatch(text)) return false;
  final DateTime date = DateTime.utc(int.parse(text.substring(0, 4)), int.parse(text.substring(5, 7)), int.parse(text.substring(8, 10)));
  return date.toIso8601String().startsWith(text);
}

MeteorShowerProvenance _provenance(Object? value) {
  const String what = 'The provenance';
  final Map<String, Object?> map = _object(
      value, what, const <String>{'source', 'url', 'terms', 'retrievedOn', 'sha256', 'equinoxConvention', 'synthetic'});
  final String hash = _text(map, 'sha256', what);
  if (!_sha256.hasMatch(hash)) throw const FormatException('The provenance "sha256" is not 64 lower-case hex digits.');
  final String retrieved = _text(map, 'retrievedOn', what);
  if (!_isIsoDate(retrieved)) throw const FormatException('The provenance "retrievedOn" is not a YYYY-MM-DD date.');
  final String convention = _text(map, 'equinoxConvention', what);
  if (convention != kMeteorEquinoxApparentOfDate) {
    throw FormatException('The provenance equinoxConvention "$convention" is not one the finder converts.');
  }
  final Object? synthetic = map['synthetic'];
  if (synthetic != null && synthetic is! bool) throw const FormatException('The provenance "synthetic" must be true or false.');
  return MeteorShowerProvenance(
    source: _text(map, 'source', what),
    url: _text(map, 'url', what),
    terms: _text(map, 'terms', what),
    retrievedOn: retrieved,
    sha256: hash,
    equinoxConvention: convention,
    synthetic: synthetic == true,
  );
}

/// A leap year, so 29 February is a valid day of an activity window.
const List<int> _daysInMonth = <int>[31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];

MeteorMonthDay _monthDay(Map<String, Object?> shower, String key, String what) {
  final Map<String, Object?> map = _object(shower[key], '$what "$key"', const <String>{'month', 'day'});
  final Object? month = map['month'];
  final Object? day = map['day'];
  if (month is! int || month < 1 || month > 12 || day is! int || day < 1 || day > _daysInMonth[month - 1]) {
    throw FormatException('$what has an invalid "$key" date.');
  }
  return MeteorMonthDay(month, day);
}

MeteorShower _shower(Object? value, int index) {
  final String what = 'Shower ${index + 1}';
  final Map<String, Object?> map = _object(value, what, const <String>{
    'code',
    'name',
    'activityStart',
    'activityEnd',
    'peakSolarLongitudeDegrees',
    'radiantRaDegrees',
    'radiantDecDegrees',
    'zenithalHourlyRate',
    'populationIndex',
  });
  final MeteorMonthDay start = _monthDay(map, 'activityStart', what);
  final MeteorMonthDay end = _monthDay(map, 'activityEnd', what);
  // The window may wrap the new year, so the end is any day other than the start.
  if (start == end) throw FormatException('$what has an activity window of no length.');
  return MeteorShower(
    code: _text(map, 'code', what, maxLength: 16),
    name: _text(map, 'name', what, maxLength: 64),
    activityStart: start,
    activityEnd: end,
    peakSolarLongitudeDegrees: _number(map, 'peakSolarLongitudeDegrees', what, 0, 360, maxExclusive: true),
    radiantRaDegrees: _number(map, 'radiantRaDegrees', what, 0, 360, maxExclusive: true),
    radiantDecDegrees: _number(map, 'radiantDecDegrees', what, -90, 90),
    zenithalHourlyRate: _optionalNumber(map, 'zenithalHourlyRate', what, 0, 100000),
    populationIndex: _optionalNumber(map, 'populationIndex', what, 0, 10),
  );
}
