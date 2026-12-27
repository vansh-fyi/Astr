// Live satellite element sets from CelesTrak, including an opt-in active group,
// with its catalogue record only when there is no element set
// (docs/orbit-provider-contracts.md). The payloads are live-only: Astr
// publishes none of them.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart' show sha256;
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';

import '../../domain/identity/catalog_object.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/services/i_catalogue_observing.dart';
import '../services/satellite_observing.dart';
import 'catalogue_search_provider_registry.dart';
import 'orbit_provider_transport.dart';

/// One NORAD catalogue number, kept as text. Numbers run to nine digits.
final class NoradCatalogNumber extends Equatable {
  const NoradCatalogNumber._(this.value);

  static final RegExp _pattern = RegExp(r'^[1-9][0-9]{0,8}$');

  static NoradCatalogNumber? tryParse(String text) => _pattern.hasMatch(text) ? NoradCatalogNumber._(text) : null;

  final String value;

  @override
  List<Object?> get props => <Object?>[value];
}

/// One SGP4 element set as CelesTrak states it: TEME mean elements at a UTC
/// epoch.
final class CelestrakSolution extends ProviderOrbit {
  CelestrakSolution({
    required super.identity,
    required super.solutionId,
    required super.fetchedAt,
    required super.payload,
    required this.epochUtc,
    required this.elements,
    this.elementSetNumber,
  });

  final DateTime epochUtc;
  final SatelliteMeanElements elements;

  /// The source's counter; it does not identify a set on its own.
  final String? elementSetNumber;

  @override
  SatelliteOrbitInput inputFor(ObjectId objectId) => SatelliteOrbitInput(
        objectId: objectId,
        source: SatelliteObserving.source,
        solutionId: solutionId,
        schemaVersion: SatelliteObserving.schemaVersion,
        epoch: epochUtc,
        fetchedAt: fetchedAt,
        elements: elements,
      );
}

/// One SATCAT record as CelesTrak states it: the identity of a tracked object,
/// whether or not it has a current element set. Catalogue discovery reads only
/// this; it never asks for the object's elements.
final class CelestrakCatalogueRecord extends Equatable {
  const CelestrakCatalogueRecord({required this.number, required this.name, this.designator, this.decayedOn});

  final NoradCatalogNumber number;

  /// The catalogue name, or `NORAD <number>` for an object that has none.
  final String name;

  /// The international designator (`1998-067A`), when the catalogue gives one.
  final String? designator;

  /// The date the catalogue says the object decayed, in UTC, or null for an
  /// object it lists without one.
  final DateTime? decayedOn;

  @override
  List<Object?> get props => <Object?>[number, name, designator, decayedOn];
}

/// The two queries used, each with the shortest time between two requests for
/// the same object: element sets change every 2 hours at most, the catalogue
/// once or twice a day.
enum CelestrakDataset {
  gp(Duration(hours: 2), '/NORAD/elements/gp.php'),
  satcat(Duration(hours: 12), '/satcat/records.php');

  const CelestrakDataset(this.cadence, this.path);

  final Duration cadence;
  final String path;

  Uri uri(NoradCatalogNumber number) =>
      Uri.https('celestrak.org', path, <String, String>{'CATNR': number.value, 'FORMAT': 'CSV'});
}

/// What may lift a stop besides a written finding.
enum CelestrakRecoveryPolicy {
  /// Nothing. The app's policy.
  investigationOnly,

  /// One attempt about 24 hours after a 500 or 503; any other status holds
  /// until the app has another version (D-04). CelesTrak's usage policy asks
  /// for a person to look first, so only tests may choose this
  /// (docs/orbit-provider-contracts.md).
  @visibleForTesting
  automatic,
}

/// Why all CelesTrak requests are stopped.
final class CelestrakStop extends Equatable {
  const CelestrakStop({required this.status, required this.dataset, required this.at, this.retryFrom, this.app});

  /// The HTTP status, or 0 when the record of requests could not be read.
  final int status;
  final CelestrakDataset dataset;
  final DateTime at;

  /// Where the wait of an automatic attempt runs from. Null when no timed
  /// attempt is due: for every stop of the app's policy, for any status but 500
  /// and 503, and once the attempt has left.
  final DateTime? retryFrom;

  /// The contact string, which carries the app version, of the app whose
  /// request was refused. Kept only under the automatic policy; a stop without
  /// it is not lifted by an update.
  final String? app;

  /// A server under load is left alone for at least this long.
  static const Duration serverPause = Duration(minutes: 15);

  static bool _isServerError(int status) => status == 500 || status == 503;

  DateTime get earliestRecovery => _isServerError(status) || status == 0 ? at.add(serverPause) : at;

  /// This stop after an attempt by [app]: waiting again [from] then, or with
  /// none due.
  CelestrakStop _attemptedBy(String app, {DateTime? from}) =>
      CelestrakStop(status: status, dataset: dataset, at: at, retryFrom: from, app: app);

  @override
  List<Object?> get props => <Object?>[status, dataset, at, retryFrom, app];
}

/// Where the stop and the times of recent requests are kept between runs.
abstract interface class IProviderPolicyStore {
  Future<String?> read();

  /// Must be durable before it completes.
  Future<void> write(String value);
}

/// [IProviderPolicyStore] in a box of strings.
final class HiveProviderPolicyStore implements IProviderPolicyStore {
  const HiveProviderPolicyStore(this._box);

  static const String key = 'celestrak_policy';

  final Box<String> _box;

  @override
  Future<String?> read() async => _box.get(key);

  @override
  Future<void> write(String value) async {
    await _box.put(key, value);
    await _box.flush();
  }
}

/// One disposable, device-local response. The request time lives separately
/// in the policy box, so losing the cache cannot cause a duplicate download.
/// A lazy box keeps the bulk payload out of app startup and the Recents store.
final class HiveActiveGroupCache {
  const HiveActiveGroupCache();

  Future<LazyBox<Uint8List>> _open() => Hive.openLazyBox<Uint8List>('skyMapActiveGpV1');

  Future<Uint8List?> read(DateTime requestedAt) async {
    try {
      return await (await _open()).get(requestedAt.toIso8601String());
    } on Object {
      return null;
    }
  }

  Future<CelestrakActiveCopy?> latest() async {
    try {
      final LazyBox<Uint8List> box = await _open();
      final List<String> keys = box.keys.whereType<String>().toList()..sort();
      for (final String key in keys.reversed) {
        final DateTime? requestedAt = DateTime.tryParse(key);
        final Uint8List? body = await box.get(key);
        if (requestedAt != null && body != null && body.isNotEmpty && body.length <= _maxActiveGroupBytes) {
          return CelestrakActiveCopy(requestedAt: requestedAt, body: body);
        }
      }
    } on Object {
      return null;
    }
    return null;
  }

  Future<void> write(DateTime requestedAt, Uint8List bytes) async {
    try {
      final LazyBox<Uint8List> box = await _open();
      final String key = requestedAt.toIso8601String();
      await box.put(key, bytes);
      await box.flush();
      await box.deleteAll(box.keys.where((dynamic prior) => prior != key).toList());
    } on Object {
      // The in-memory response is still usable for this process.
    }
  }
}

const int _maxActiveGroupBytes = 8 * 1024 * 1024;

bool _hasActiveOrbit((Uint8List, DateTime) snapshot) {
  try {
    return CelestrakParser.active(snapshot.$1, fetchedAt: snapshot.$2).isNotEmpty;
  } on FormatException {
    return false;
  }
}

/// The map's saved active group together with the request time it belongs to.
final class CelestrakActiveCopy {
  const CelestrakActiveCopy({required this.requestedAt, required this.body});

  /// When the request that fetched [body] was made, by the device's clock.
  final DateTime requestedAt;
  final Uint8List body;
}

/// Read-only access to the Sky Map's saved active group, for a reader that must
/// never cause a download. Neither call sends a request or writes anything.
abstract interface class ISavedActiveGroup {
  /// The request time of the saved copy when it is eligible now (inside the
  /// two-hour interval of that request), else null. Reads the policy record only.
  Future<DateTime?> savedActiveGroupRequestedAt();

  /// The eligible copy itself, or null (see [CelestrakOrbitClient.savedActiveGroup]).
  Future<CelestrakActiveCopy?> savedActiveGroup();
}

/// The exact reading of CelesTrak's CSV answers. The owned cache uses [gp]
/// again on the stored bytes.
abstract final class CelestrakParser {
  // CelesTrak's plain answers for an empty query. Its documentation does not
  // state them; a different text reads as malformed, never as absence.
  static const String noGpData = 'No GP data found';
  static const String noSatcatData = 'No SATCAT records found';

  static const int _nameBytes = 200;

  static final RegExp _number = RegExp(r'^[+-]?([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][+-]?[0-9]+)?$');
  static final RegExp _epoch =
      RegExp(r'^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2}):([0-9]{2})(\.[0-9]{1,6})?$');
  static final RegExp _date = RegExp(r'^([0-9]{4})-([0-9]{2})-([0-9]{2})$');

  /// What the theory, frame and time columns must say when they are present.
  /// CelesTrak leaves them out when they say this.
  static const Map<String, String> _model = <String, String>{
    'CENTER_NAME': 'EARTH',
    'REF_FRAME': 'TEME',
    'TIME_SYSTEM': 'UTC',
    'MEAN_ELEMENT_THEORY': 'SGP4',
  };

  static const List<String> _fields = <String>[
    'OBJECT_NAME',
    'OBJECT_ID',
    'NORAD_CAT_ID',
    'EPOCH',
    'MEAN_MOTION',
    'ECCENTRICITY',
    'INCLINATION',
    'RA_OF_ASC_NODE',
    'ARG_OF_PERICENTER',
    'MEAN_ANOMALY',
    'BSTAR',
    'EPHEMERIS_TYPE',
  ];

  /// The optional map layer needs only the elements, never a cacheable
  /// single-object payload. Reject duplicate identities and skip bad rows.
  static Iterable<CelestrakSolution> active(Uint8List body, {required DateTime fetchedAt}) sync* {
    final List<List<String>> rows = _rows(utf8.decode(body));
    if (rows.isEmpty) return;
    final List<String> header = rows.first;
    if (header.toSet().length != header.length || !_fields.every(header.contains)) return;
    final int id = header.indexOf('NORAD_CAT_ID');
    final Set<String> seen = <String>{};
    final Set<String> duplicate = <String>{};
    for (final List<String> row in rows.skip(1)) {
      if (row.length == header.length && !seen.add(row[id])) duplicate.add(row[id]);
    }
    final Uint8List empty = Uint8List(0);
    for (final List<String> row in rows.skip(1)) {
      if (row.length != header.length || duplicate.contains(row[id])) continue;
      final NoradCatalogNumber? number = NoradCatalogNumber.tryParse(row[id]);
      if (number == null) continue;
      try {
        final OrbitFetchResult parsed =
            _gpRow(Map<String, String>.fromIterables(header, row), empty, number, fetchedAt);
        if (parsed case OrbitFetched(orbit: final CelestrakSolution orbit)) yield orbit;
      } on FormatException {
        continue;
      }
    }
  }

  /// The identity of every row of the saved active group, for the Objects search:
  /// the same header and the same rules about repeats as [active] (a header that
  /// lacks a column, or a number that repeats, excludes what the map excludes),
  /// without reading the elements. A row with the wrong number of columns, a
  /// number that is not a catalogue number or a name or designator past its bound
  /// is skipped. A structurally unreadable body is a [FormatException].
  static List<CelestrakCatalogueRecord> activeIdentities(Uint8List body) {
    final List<List<String>> rows = _rows(utf8.decode(body));
    if (rows.isEmpty) return const <CelestrakCatalogueRecord>[];
    final List<String> header = rows.first;
    if (header.toSet().length != header.length || !_fields.every(header.contains)) throw const FormatException();
    final int nameAt = header.indexOf('OBJECT_NAME');
    final int designatorAt = header.indexOf('OBJECT_ID');
    final int numberAt = header.indexOf('NORAD_CAT_ID');
    final Set<String> seen = <String>{};
    final Set<String> repeated = <String>{};
    for (final List<String> row in rows.skip(1)) {
      if (row.length == header.length && !seen.add(row[numberAt])) repeated.add(row[numberAt]);
    }
    final List<CelestrakCatalogueRecord> records = <CelestrakCatalogueRecord>[];
    for (final List<String> row in rows.skip(1)) {
      if (row.length != header.length || repeated.contains(row[numberAt])) continue;
      final NoradCatalogNumber? number = NoradCatalogNumber.tryParse(row[numberAt]);
      final String name = row[nameAt].trim();
      final String designator = row[designatorAt].trim();
      if (number == null || utf8.encode(name).length > _nameBytes || designator.length > 16) continue;
      records.add(CelestrakCatalogueRecord(
        number: number,
        name: name.isEmpty ? 'NORAD ${number.value}' : name,
        designator: designator.isEmpty ? null : designator,
      ));
    }
    return List<CelestrakCatalogueRecord>.unmodifiable(records);
  }

  static OrbitFetchResult gp(Uint8List body, NoradCatalogNumber number, {required DateTime fetchedAt}) {
    try {
      final Map<String, String>? row = _record(body, noGpData, _fields);
      if (row == null) return const OrbitNotFetched(OrbitFetchFailure.noCurrentElements);
      return _gpRow(row, body, number, fetchedAt);
    } on _Ambiguous {
      return const OrbitNotFetched(OrbitFetchFailure.ambiguous);
    } on FormatException {
      return const OrbitNotFetched(OrbitFetchFailure.malformed);
    }
  }

  static OrbitFetchResult _gpRow(
      Map<String, String> row, Uint8List body, NoradCatalogNumber number, DateTime fetchedAt) {
    if (row['NORAD_CAT_ID'] != number.value) return const OrbitNotFetched(OrbitFetchFailure.identityMismatch);
    // Type 4 is SGP4-XP, which SGP4 must not propagate.
    if (row['EPHEMERIS_TYPE'] != '0' ||
        _model.entries.any((MapEntry<String, String> e) => (row[e.key] ?? e.value) != e.value)) {
      return const OrbitNotFetched(OrbitFetchFailure.unsupportedSolution);
    }

    double value(String column, {double min = double.negativeInfinity, double max = double.infinity}) {
      final String text = row[column]!;
      final double? parsed = _number.hasMatch(text) ? double.parse(text) : null;
      if (parsed == null || !parsed.isFinite || parsed < min || parsed > max) throw const FormatException();
      return parsed;
    }

    final SatelliteMeanElements elements = SatelliteMeanElements(
      meanMotionRevolutionsPerDay: value('MEAN_MOTION', min: 0, max: 20),
      eccentricity: value('ECCENTRICITY', min: 0, max: 1),
      inclinationDegrees: value('INCLINATION', min: 0, max: 180),
      ascendingNodeDegrees: value('RA_OF_ASC_NODE', min: 0, max: 360),
      argumentOfPericenterDegrees: value('ARG_OF_PERICENTER', min: 0, max: 360),
      meanAnomalyDegrees: value('MEAN_ANOMALY', min: 0, max: 360),
      bstar: value('BSTAR'),
    );
    if (elements.meanMotionRevolutionsPerDay == 0 || elements.eccentricity == 1) throw const FormatException();
    final String epochText = row['EPOCH']!;
    return OrbitFetched(CelestrakSolution(
      identity: _identity(row, number),
      solutionId: '${number.value}@$epochText',
      fetchedAt: fetchedAt.toUtc(),
      payload: body,
      epochUtc: _utc(_epoch, epochText),
      elements: elements,
      elementSetNumber: row['ELEMENT_SET_NO'],
    ));
  }

  /// What the catalogue record says about an object that has no element set.
  static OrbitNotFetched satcat(Uint8List body, NoradCatalogNumber number) {
    try {
      final Map<String, String>? row =
          _record(body, noSatcatData, const <String>['OBJECT_NAME', 'OBJECT_ID', 'NORAD_CAT_ID', 'DECAY_DATE']);
      if (row == null) return const OrbitNotFetched(OrbitFetchFailure.noRecord);
      if (row['NORAD_CAT_ID'] != number.value) return const OrbitNotFetched(OrbitFetchFailure.identityMismatch);
      final String decay = row['DECAY_DATE']!;
      return OrbitNotFetched(
        decay.isEmpty ? OrbitFetchFailure.noCurrentElements : OrbitFetchFailure.decayed,
        identity: _identity(row, number),
        decayedOn: decay.isEmpty ? null : _utc(_date, decay),
      );
    } on _Ambiguous {
      return const OrbitNotFetched(OrbitFetchFailure.ambiguous);
    } on FormatException {
      return const OrbitNotFetched(OrbitFetchFailure.malformed);
    }
  }

  /// The records of a SATCAT answer to a discovery request: none for the
  /// documented empty text or a header without rows, one record per data row
  /// otherwise. Rows with a repeated number, a number that is not a catalogue
  /// number, a name or designator past its bound, a decay date that is not a
  /// calendar date or the wrong number of columns refuse the whole answer
  /// ([FormatException]): it is unreadable, never an empty one.
  static List<CelestrakCatalogueRecord> satcatRecords(Uint8List body) {
    final String text = utf8.decode(body);
    if (text.trim() == noSatcatData) return const <CelestrakCatalogueRecord>[];
    final List<List<String>> rows = _rows(text);
    if (rows.isEmpty) throw const FormatException();
    final List<String> header = rows.first;
    const List<String> required = <String>['OBJECT_NAME', 'OBJECT_ID', 'NORAD_CAT_ID', 'DECAY_DATE'];
    if (header.toSet().length != header.length || !required.every(header.contains)) throw const FormatException();
    final int nameAt = header.indexOf('OBJECT_NAME');
    final int designatorAt = header.indexOf('OBJECT_ID');
    final int numberAt = header.indexOf('NORAD_CAT_ID');
    final int decayAt = header.indexOf('DECAY_DATE');
    final Set<String> seen = <String>{};
    final List<CelestrakCatalogueRecord> records = <CelestrakCatalogueRecord>[];
    for (final List<String> row in rows.skip(1)) {
      if (row.length != header.length) throw const FormatException();
      final NoradCatalogNumber? number = NoradCatalogNumber.tryParse(row[numberAt]);
      if (number == null || !seen.add(number.value)) throw const FormatException();
      final String name = row[nameAt].trim();
      final String designator = row[designatorAt].trim();
      if (utf8.encode(name).length > _nameBytes || designator.length > 16) throw const FormatException();
      final String decay = row[decayAt];
      records.add(CelestrakCatalogueRecord(
        number: number,
        name: name.isEmpty ? 'NORAD ${number.value}' : name,
        designator: designator.isEmpty ? null : designator,
        decayedOn: decay.isEmpty ? null : _utc(_date, decay),
      ));
    }
    return List<CelestrakCatalogueRecord>.unmodifiable(records);
  }

  static ProviderIdentity _identity(Map<String, String> row, NoradCatalogNumber number) {
    final String name = row['OBJECT_NAME']!.trim();
    final String designator = row['OBJECT_ID']!.trim();
    if (utf8.encode(name).length > _nameBytes || designator.length > 16) throw const FormatException();
    return ProviderIdentity(
      namespace: AliasNamespace.norad,
      providerId: number.value,
      // Some tracked objects have no name.
      name: name.isEmpty ? 'NORAD ${number.value}' : name,
      family: ObjectFamily.artificialSatellite,
      designation: designator.isEmpty ? null : designator,
    );
  }

  /// A calendar time that exists, read as UTC.
  static DateTime _utc(RegExp pattern, String text) {
    final RegExpMatch? match = pattern.firstMatch(text);
    if (match == null) throw const FormatException();
    final List<int> part = <int>[
      for (int i = 1; i <= 6; i++) i <= match.groupCount ? int.parse(match.group(i) ?? '0') : 0,
    ];
    final String fraction = match.groupCount > 6 ? (match.group(7) ?? '.0').substring(1) : '0';
    // DateTime rolls an out-of-range part over, so each is read back.
    final DateTime whole = DateTime.utc(part[0], part[1], part[2], part[3], part[4], part[5]);
    final List<int> read = <int>[whole.year, whole.month, whole.day, whole.hour, whole.minute, whole.second];
    if (!listEquals(read, part)) throw const FormatException();
    return whole.add(Duration(microseconds: int.parse(fraction.padRight(6, '0'))));
  }

  /// The one data row of a CSV answer by column name, or null when there is
  /// none.
  static Map<String, String>? _record(Uint8List body, String emptyText, List<String> required) {
    final String text = utf8.decode(body);
    if (text.trim() == emptyText) return null;
    final List<List<String>> rows = _rows(text);
    if (rows.isEmpty) throw const FormatException();
    final List<String> header = rows.first;
    if (header.toSet().length != header.length || !required.every(header.contains)) throw const FormatException();
    if (rows.length == 1) return null;
    if (rows.length > 2) throw const _Ambiguous();
    if (rows[1].length != header.length) throw const FormatException();
    return <String, String>{for (int i = 0; i < header.length; i++) header[i]: rows[1][i]};
  }

  /// RFC 4180 rows; blank lines are dropped. A stray quote or carriage return
  /// is refused, not repaired.
  static List<List<String>> _rows(String text) {
    final List<List<String>> rows = <List<String>>[];
    List<String> row = <String>[];
    final StringBuffer field = StringBuffer();
    bool quoted = false;
    // The field was quoted and its closing quote has been read.
    bool closed = false;
    void endField() {
      row.add(field.toString());
      field.clear();
      closed = false;
    }

    void endRow() {
      endField();
      if (row.length > 1 || row.single.isNotEmpty) rows.add(row);
      row = <String>[];
    }

    for (int i = 0; i < text.length; i++) {
      final String char = text[i];
      final String? next = i + 1 < text.length ? text[i + 1] : null;
      if (quoted) {
        if (char != '"') {
          field.write(char);
        } else if (next == '"') {
          field.write(char);
          i++;
        } else {
          quoted = false;
          closed = true;
        }
      } else if (char == ',') {
        endField();
      } else if (char == '\n') {
        endRow();
      } else if (char == '\r') {
        if (next != null && next != '\n') throw const FormatException();
      } else if (closed || (char == '"' && field.isNotEmpty)) {
        throw const FormatException();
      } else if (char == '"') {
        quoted = true;
      } else {
        field.write(char);
      }
    }
    if (quoted) throw const FormatException();
    endRow();
    return rows;
  }
}

final class _Ambiguous implements Exception {
  const _Ambiguous();
}

/// The stop and the request times, as stored.
final class _Policy {
  _Policy({this.stop, Map<String, DateTime>? sent, this.recovery}) : sent = sent ?? <String, DateTime>{};

  factory _Policy.decode(String text) {
    final Map<String, Object?> json = jsonDecode(text) as Map<String, Object?>;
    if (json['v'] != 1) throw const FormatException('Unknown policy record');
    final Map<String, Object?>? stop = json['stop'] as Map<String, Object?>?;
    return _Policy(
      stop: stop == null
          ? null
          : CelestrakStop(
              status: stop['status']! as int,
              dataset: CelestrakDataset.values.byName(stop['dataset']! as String),
              at: DateTime.parse(stop['at']! as String).toUtc(),
              retryFrom: stop['retryFrom'] == null ? null : DateTime.parse(stop['retryFrom']! as String).toUtc(),
              app: stop['app'] as String?,
            ),
      sent: <String, DateTime>{
        for (final MapEntry<String, Object?> e in (json['sent']! as Map<String, Object?>).entries)
          e.key: DateTime.parse(e.value! as String).toUtc(),
      },
      recovery: json['recovery'] as Map<String, Object?>?,
    );
  }

  CelestrakStop? stop;

  /// `gp:<number>`, `satcat:<number>` or `satcat:name:<digest>` to the time of its
  /// last request. A name is only ever here as the digest of CelestrakOrbitClient.nameRecordKey.
  /// An older build reads a name key as one more satcat request time and prunes it
  /// at the same 12 hours, so the record stays version 1.
  final Map<String, DateTime> sent;

  /// The last recovery: when and what was found.
  Map<String, Object?>? recovery;

  String encode() => jsonEncode(<String, Object?>{
        'v': 1,
        'stop': stop == null
            ? null
            : <String, Object?>{
                'status': stop!.status,
                'dataset': stop!.dataset.name,
                'at': stop!.at.toIso8601String(),
                if (stop!.retryFrom != null) 'retryFrom': stop!.retryFrom!.toIso8601String(),
                if (stop!.app != null) 'app': stop!.app,
              },
        'sent': <String, String>{
          for (final MapEntry<String, DateTime> e in sent.entries) e.key: e.value.toIso8601String(),
        },
        'recovery': recovery,
      });
}

/// The last answer for a number; a null `result` records that there is no
/// element set, so the catalogue may still be asked.
typedef _Memo = ({OrbitFetchResult? result});

typedef CelestrakResponse = ({Uint8List? body, OrbitNotFetched? failure});

/// Fetches one element set. One request is open at a time, equal requests
/// share one answer, an object is asked for at most once per update interval,
/// and any HTTP status but 200 stops every request until someone has looked
/// into it, or, under [CelestrakRecoveryPolicy.automatic], until a later
/// request is allowed to try once. Nothing is retried on a timer: a request
/// leaves only when a caller asks.
///
/// The app holds one instance per store. Recents owns individual object
/// retention. The active map group has one separate response cache.
///
/// With `sharedWith`, the catalogue discovery of SATCAT records and this client
/// are one client of CelesTrak (plan 18-07): their requests take turns in the
/// registry's `celestrak_satcat` queue, a stop or wait that either one meets
/// holds the other back, and the registry asks this client's own durable record
/// ([ICatalogueServicePolicy]) before every discovery request, so the stop and
/// the 12-hour catalogue interval hold across a restart for both. The interval
/// is kept per number and per name: a name search is counted under the SHA-256
/// digest of its normalised text ([nameRecordKey]), at most [maxNameRecords] at a
/// time, and the record never holds the text (WR-06). Discovery
/// never takes the recovery attempt of [CelestrakRecoveryPolicy.automatic]: a
/// stop is a stop to it.
final class CelestrakOrbitClient implements ICatalogueServicePolicy, ISavedActiveGroup {
  CelestrakOrbitClient({
    required IOrbitProviderTransport transport,
    required OrbitProviderAccess access,
    required IProviderPolicyStore store,
    this.groupCache,
    DateTime Function()? now,
    CelestrakRecoveryPolicy recovery = CelestrakRecoveryPolicy.investigationOnly,
    CatalogueSearchProviderRegistry? sharedWith,
  })  : _transport = transport,
        _access = access,
        _store = store,
        _now = now ?? DateTime.now,
        _recovery = recovery,
        _shared = sharedWith;

  static const Duration timeout = Duration(seconds: 20);

  /// The wait before the automatic attempt after a server error.
  static const Duration serverRetryWait = Duration(hours: 24);

  /// One record is a few hundred bytes.
  static const int maxBytes = 16 * 1024;

  static const Duration _firstTransportWait = Duration(seconds: 5);
  static const Duration _longestTransportWait = Duration(minutes: 15);
  static const int _memos = 64;
  static const int _noteLength = 200;

  /// The maximum number of active name deadlines (a proposal). A new name
  /// waits when every slot is occupied.
  static const int maxNameRecords = 64;

  /// The key prefix of a name record.
  static const String _nameKeyPrefix = 'satcat:name:';

  /// The key a SATCAT name search is counted under in the durable record:
  /// `satcat:name:` and the lowercase hex SHA-256 of the name, trimmed, with runs
  /// of whitespace collapsed to one space and lowercased, as UTF-8. The record
  /// holds this digest and never the text a person typed, so two spellings of
  /// one name share a key and the record reveals nothing about what was searched.
  static String nameRecordKey(String name) {
    final String normal = name.trim().split(RegExp(r'\s+')).join(' ').toLowerCase();
    return '$_nameKeyPrefix${sha256.convert(utf8.encode(normal))}';
  }

  /// What a catalogue record can add to an empty element query.
  static const Set<OrbitFetchFailure> _catalogueStatements = <OrbitFetchFailure>{
    OrbitFetchFailure.decayed,
    OrbitFetchFailure.noCurrentElements,
    OrbitFetchFailure.noRecord,
  };

  final IOrbitProviderTransport _transport;
  final OrbitProviderAccess _access;
  final IProviderPolicyStore _store;
  final HiveActiveGroupCache? groupCache;
  final DateTime Function() _now;
  final CelestrakRecoveryPolicy _recovery;
  final CatalogueSearchProviderRegistry? _shared;

  /// The operation this client reports to the registry under: any CelesTrak one
  /// names the same service queue, stop and wait.
  static const CatalogueSearchOperation _operation = CatalogueSearchProviderRegistry.celestrakSatcatExact;

  final Map<NoradCatalogNumber, Future<OrbitFetchResult>> _inFlight = <NoradCatalogNumber, Future<OrbitFetchResult>>{};
  final Map<NoradCatalogNumber, _Memo> _elements = <NoradCatalogNumber, _Memo>{};
  final Map<NoradCatalogNumber, _Memo> _entries = <NoradCatalogNumber, _Memo>{};
  Future<void> _tail = Future<void>.value();

  /// The stop set by this process, held in case it could not be written.
  CelestrakStop? _stop;
  DateTime? _offlineUntil;
  int _transportFailures = 0;

  static const String _activeKey = 'gp:active';
  CelestrakActiveCopy? _active;
  Future<CelestrakActiveCopy?>? _openingActive;

  /// Opens the last successful snapshot regardless of the request cadence.
  /// The caller checks each orbit against the selected sky time.
  Future<CelestrakActiveCopy?> latestActiveGroup() async {
    if (_active != null) return _active;
    final Future<CelestrakActiveCopy?> read = _openingActive ??=
        groupCache?.latest() ?? Future<CelestrakActiveCopy?>.value();
    try {
      final CelestrakActiveCopy? saved = await read;
      return _active ??= saved;
    } finally {
      if (identical(_openingActive, read)) _openingActive = null;
    }
  }

  /// A map request uses the same durable cadence and stop as the catalogue.
  /// Only the response corresponding to the recorded request can be reused.
  Future<CelestrakResponse> activeGroup() => _turn(() async {
        CelestrakResponse refused(OrbitFetchFailure cause, {DateTime? retryAt}) =>
            (body: null, failure: OrbitNotFetched(cause, retryAt: retryAt));

        final String? agent = _access.userAgent;
        if (!_transport.isSupported) return refused(OrbitFetchFailure.unsupportedPlatform);
        if (agent == null) return refused(OrbitFetchFailure.notApproved);
        final _Policy policy;
        try {
          policy = await _load();
        } on Object {
          return refused(OrbitFetchFailure.policyStateUnavailable);
        }
        final CelestrakStop? stop = _stop ?? policy.stop;
        if (stop != null) return (body: null, failure: _stopped(stop));
        final DateTime? sent = policy.sent[_activeKey];
        if (sent != null && _within(sent, _now().toUtc(), CelestrakDataset.gp.cadence)) {
          final CelestrakActiveCopy? saved = await latestActiveGroup();
          final Uint8List? bytes = saved?.requestedAt == sent ? saved?.body : null;
          if (bytes != null) {
            return (body: bytes, failure: null);
          }
          return refused(OrbitFetchFailure.cadenceWait, retryAt: sent.add(CelestrakDataset.gp.cadence));
        }
        final CelestrakResponse answer = await _send(policy, CelestrakDataset.gp, null, agent);
        final Uint8List? body = answer.body;
        if (body == null) return answer;
        final DateTime requestedAt = policy.sent[_activeKey]!;
        if (body.isEmpty || !await compute(_hasActiveOrbit, (body, requestedAt))) {
          return refused(OrbitFetchFailure.malformed);
        }
        _active = CelestrakActiveCopy(requestedAt: requestedAt, body: body);
        await groupCache?.write(requestedAt, body);
        return answer;
      });

  Future<OrbitFetchResult> fetch(NoradCatalogNumber number) {
    if (!_transport.isSupported) return _refuse(OrbitFetchFailure.unsupportedPlatform);
    final String? userAgent = _access.userAgent;
    if (userAgent == null) return _refuse(OrbitFetchFailure.notApproved);
    final Future<OrbitFetchResult>? running = _inFlight[number];
    if (running != null) return running;
    final Future<OrbitFetchResult> request = _turn(() => _exchange(number, userAgent));
    _inFlight[number] = request;
    unawaited(request.whenComplete(() {
      if (identical(_inFlight[number], request)) unawaited(_inFlight.remove(number));
    }));
    return request;
  }

  /// The stop in force, or null. Throws when the record cannot be read.
  Future<CelestrakStop?> currentStop() async => _stop ?? (await _load()).stop;

  /// The map's saved active group, for a reader that must never cause a
  /// download (Objects search, D-08). It reads the one lazy-box copy under the
  /// request time the policy record holds, only inside the two-hour interval
  /// of that request and the 8 MiB bound, and returns null for anything else: no
  /// record, an expired or missing copy, an empty or oversize one, an unreadable
  /// record or box. It sends no request, writes nothing, takes no turn in the
  /// queue, leaves the map's in-memory copy, cadence and history as they were,
  /// and does not look at a stop: a copy already on the device is not a request.
  @override
  Future<CelestrakActiveCopy?> savedActiveGroup() async {
    final DateTime? sent = await savedActiveGroupRequestedAt();
    if (sent == null) return null;
    final CelestrakActiveCopy? active = _active;
    final Uint8List? bytes = active?.requestedAt == sent ? active?.body : await groupCache?.read(sent);
    if (bytes == null || bytes.isEmpty || bytes.length > _maxActiveGroupBytes) return null;
    return CelestrakActiveCopy(requestedAt: sent, body: bytes);
  }

  @override
  Future<DateTime?> savedActiveGroupRequestedAt() async {
    final _Policy policy;
    try {
      policy = await _load();
    } on Object {
      return null;
    }
    final DateTime? sent = policy.sent[_activeKey];
    return sent == null || !_within(sent, _now().toUtc(), CelestrakDataset.gp.cadence) ? null : sent;
  }

  @override
  Future<CatalogueServiceAdmission> admit(CatalogueSearchOperation operation, Map<String, String> parameters) =>
      _serial(() async {
        final _Policy policy;
        try {
          policy = await _load();
        } on Object {
          return CatalogueServiceAdmission.policyUnavailable;
        }
        final CelestrakStop? stop = _stop ?? policy.stop;
        if (stop != null) {
          if (policy.stop != stop) {
            // Its write failed; without one a restart would forget it.
            policy.stop = stop;
            await _trySave(policy);
          }
          // Discovery never takes the recovery attempt: a stop is a stop.
          return CatalogueServiceAdmission.stopped(stop.status);
        }
        final DateTime now = _now().toUtc();
        final DateTime? wait = _offlineUntil;
        if (wait != null && now.isBefore(wait)) return CatalogueServiceAdmission.backingOff;
        // A number and a name are counted the same way, each under its own key.
        // A request that names neither cannot be counted, so it is never sent.
        final String? key = _countedKey(parameters);
        if (key == null) return CatalogueServiceAdmission.policyUnavailable;
        final DateTime? sent = policy.sent[key];
        if (sent != null && _within(sent, now, CelestrakDataset.satcat.cadence)) return CatalogueServiceAdmission.cadenceWait;
        // Keep every active deadline when the name record is full. Expired
        // entries no longer occupy a slot and are pruned by the write below.
        if (key.startsWith(_nameKeyPrefix) &&
            policy.sent.entries.where((entry) =>
                entry.key.startsWith(_nameKeyPrefix) &&
                _within(entry.value, now, CelestrakDataset.satcat.cadence)).length >= maxNameRecords) {
          return CatalogueServiceAdmission.cadenceWait;
        }
        // Counted before it leaves, as for every other request.
        policy.sent[key] = now;
        try {
          await _save(policy);
        } on Object {
          return CatalogueServiceAdmission.policyUnavailable;
        }
        return CatalogueServiceAdmission.proceed;
      });

  @override
  Future<void> reportStatus(CatalogueSearchOperation operation, Map<String, String> parameters, int status) =>
      _serial(() async {
        _transportFailures = 0;
        _offlineUntil = null;
        if (status == 200 || operation.answerStatuses.contains(status)) return;
        final String? agent = _access.userAgent;
        final _Policy policy;
        try {
          policy = await _load();
        } on Object {
          // An unreadable record may hold a stop already; this one is kept in memory.
          _stop ??= _stopFor(status, CelestrakDataset.satcat, _now().toUtc(), agent ?? '');
          return;
        }
        // A stop that is already there stays as it is: its first status is the finding.
        final CelestrakStop stop = _stop ?? policy.stop ?? _stopFor(status, CelestrakDataset.satcat, _now().toUtc(), agent ?? '');
        _stop = stop;
        policy.stop = stop;
        // [_stop] holds it in memory if this write fails.
        await _trySave(policy);
      });

  /// A request that got no status. Only an offline or unsupported discovery
  /// transport confirms the request never reached the network. A timeout or
  /// interruption stays counted and starts a wait. For pre-send cancellation,
  /// see [reportNotSent].
  @override
  Future<void> reportNoAnswer(
          CatalogueSearchOperation operation, Map<String, String> parameters, OrbitTransportFault fault) =>
      _serial(() async {
        final bool neverReached = fault == OrbitTransportFault.offline || fault == OrbitTransportFault.unsupported;
        if (fault == OrbitTransportFault.offline || fault == OrbitTransportFault.interrupted || fault == OrbitTransportFault.timeout) {
          _backOff();
        }
        final String? key = _countedKey(parameters);
        if (!neverReached || key == null) return;
        try {
          final _Policy policy = await _load();
          policy.sent.remove(key);
          await _save(policy);
        } on Object {
          // If this write fails the request stays counted, which only delays the next one.
        }
      });

  /// A request counted at [admit] was cancelled before it left. The record
  /// forgets the count and nothing else: no transport back-off starts and no
  /// failure is recorded, because nothing reached the network. If the record
  /// cannot be read or written the request stays counted, which only delays the
  /// next one, as for [reportNoAnswer].
  @override
  Future<void> reportNotSent(CatalogueSearchOperation operation, Map<String, String> parameters) => _serial(() async {
        final String? key = _countedKey(parameters);
        if (key == null) return; // nothing was counted for it
        try {
          final _Policy policy = await _load();
          policy.sent.remove(key);
          await _save(policy);
        } on Object {
          // If this write fails the request stays counted, which only delays the next one.
        }
      });

  /// Lifts a stop once someone has found out why it happened; [investigation]
  /// says what was found. False when there is nothing to lift, no finding, or
  /// a server error is less than 15 minutes old. Nothing in the app calls it.
  Future<bool> resumeAfterInvestigation(String investigation) => _serial(() async {
        final String note = investigation.trim();
        if (note.isEmpty) return false;
        final DateTime now = _now().toUtc();
        final _Policy policy;
        try {
          policy = await _load();
        } on Object {
          // An unreadable record may have held a server error, so it becomes a
          // stop that waits as long as one.
          _stop = CelestrakStop(status: 0, dataset: CelestrakDataset.gp, at: now);
          await _save(_Policy(stop: _stop));
          return false;
        }
        final CelestrakStop? stop = _stop ?? policy.stop;
        if (stop == null || now.isBefore(stop.earliestRecovery)) return false;
        policy
          ..stop = null
          ..recovery = <String, Object?>{
            'at': now.toIso8601String(),
            'note': note.substring(0, math.min(note.length, _noteLength)),
          };
        await _save(policy);
        _stop = null;
        _shared?.liftStop(_operation.sourceId);
        return true;
      });

  static Future<OrbitFetchResult> _refuse(OrbitFetchFailure failure) =>
      Future<OrbitFetchResult>.value(OrbitNotFetched(failure));

  Future<T> _serial<T>(Future<T> Function() action) {
    final Future<T> next = _tail.then((_) => action());
    _tail = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  /// A request of this client: a turn in the shared CelesTrak queue when there
  /// is one, so a discovery request and a GP request are never open together.
  Future<T> _turn<T>(Future<T> Function() action) {
    final CatalogueSearchProviderRegistry? shared = _shared;
    return shared == null ? _serial(action) : shared.runExclusive<T>(_operation, () => _serial(action));
  }

  Future<_Policy> _load() async {
    final String? stored = await _store.read();
    return stored == null ? _Policy() : _Policy.decode(stored);
  }

  /// Each write drops the request times whose interval has passed, so the
  /// record does not grow into a history of what was looked at.
  Future<void> _save(_Policy policy) {
    final DateTime now = _now().toUtc();
    policy.sent.removeWhere((String key, DateTime at) => !_within(
        at,
        now,
        key.startsWith('${CelestrakDataset.satcat.name}:')
            ? CelestrakDataset.satcat.cadence
            : CelestrakDataset.gp.cadence));
    return _store.write(policy.encode());
  }

  /// [_save] where a failed write is already safe.
  Future<void> _trySave(_Policy policy) async {
    try {
      await _save(policy);
    } on Object {
      // The caller says why.
    }
  }

  /// A time far ahead of the clock, left by a wrong clock, does not count.
  static bool _within(DateTime sent, DateTime now, Duration cadence) => now.difference(sent).abs() < cadence;

  static String _key(CelestrakDataset dataset, NoradCatalogNumber number) => '${dataset.name}:${number.value}';

  /// The key a discovery request is counted under: its number when it carries
  /// `CATNR` (an invalid one has none), else its name when it carries `NAME`
  /// (digest only, see [nameRecordKey]), else null.
  static String? _countedKey(Map<String, String> parameters) {
    final String? catalogue = parameters['CATNR'];
    if (catalogue != null) {
      final NoradCatalogNumber? number = NoradCatalogNumber.tryParse(catalogue);
      return number == null ? null : _key(CelestrakDataset.satcat, number);
    }
    final String? name = parameters['NAME'];
    return name == null || name.trim().isEmpty ? null : nameRecordKey(name);
  }

  OrbitNotFetched _stopped(CelestrakStop stop) => OrbitNotFetched(
        OrbitFetchFailure.providerStopped,
        httpStatus: stop.status == 0 ? null : stop.status,
        retryAt: _recovery == CelestrakRecoveryPolicy.automatic ? stop.retryFrom?.add(serverRetryWait) : null,
      );

  /// Whether one request may now try a stopped provider: after a server
  /// error's wait, or once the app has another version. An update does not
  /// shorten a wait.
  bool _mayResume(CelestrakStop stop) {
    if (_recovery != CelestrakRecoveryPolicy.automatic) return false;
    final DateTime now = _now().toUtc();
    final DateTime? from = stop.retryFrom;
    if (from != null) {
      return CelestrakStop._isServerError(stop.status) && !now.isBefore(from.add(serverRetryWait));
    }
    return stop.app != null && stop.app != _access.userAgent && !now.isBefore(stop.earliestRecovery);
  }

  static void _remember(Map<NoradCatalogNumber, _Memo> memos, NoradCatalogNumber number, OrbitFetchResult? result) {
    if (memos.length >= _memos && !memos.containsKey(number)) memos.remove(memos.keys.first);
    memos[number] = (result: result);
  }

  Future<OrbitFetchResult> _exchange(NoradCatalogNumber number, String userAgent) async {
    final _Policy policy;
    try {
      policy = await _load();
    } on Object {
      return const OrbitNotFetched(OrbitFetchFailure.policyStateUnavailable);
    }
    final CelestrakStop? stop = _stop ?? policy.stop;
    if (stop != null) {
      if (policy.stop != stop) {
        // Its write failed; without one a restart would forget it.
        policy.stop = stop;
        await _trySave(policy);
      }
      if (!_mayResume(stop)) return _stopped(stop);
    }

    final DateTime? sent = policy.sent[_key(CelestrakDataset.gp, number)];
    if (sent != null && _within(sent, _now().toUtc(), CelestrakDataset.gp.cadence)) {
      final _Memo? memo = _elements[number];
      if (memo == null) {
        return OrbitNotFetched(OrbitFetchFailure.cadenceWait, retryAt: sent.add(CelestrakDataset.gp.cadence));
      }
      final OrbitFetchResult? result = memo.result;
      if (result != null) return result;
    } else {
      _elements.remove(number);
      final CelestrakResponse answer = await _send(policy, CelestrakDataset.gp, number, userAgent);
      if (answer.failure != null) return answer.failure!;
      final OrbitFetchResult result = CelestrakParser.gp(answer.body!, number, fetchedAt: _now());
      final bool empty = result is OrbitNotFetched && result.failure == OrbitFetchFailure.noCurrentElements;
      _remember(_elements, number, empty ? null : result);
      if (!empty) return result;
    }
    return _catalogueEntry(policy, number, userAgent);
  }

  /// Asked only when there is no element set, to tell a decayed object from
  /// one whose elements are merely missing. A request that fails, or an answer
  /// that cannot be read exactly, costs that detail and nothing else: the
  /// element query's statement stands. A stop is still recorded.
  Future<OrbitFetchResult> _catalogueEntry(_Policy policy, NoradCatalogNumber number, String userAgent) async {
    const OrbitNotFetched withoutDetail = OrbitNotFetched(OrbitFetchFailure.noCurrentElements);
    final DateTime? sent = policy.sent[_key(CelestrakDataset.satcat, number)];
    if (sent != null && _within(sent, _now().toUtc(), CelestrakDataset.satcat.cadence)) {
      return _entries[number]?.result ?? withoutDetail;
    }
    _entries.remove(number);
    final CelestrakResponse answer = await _send(policy, CelestrakDataset.satcat, number, userAgent);
    if (answer.failure != null) return withoutDetail;
    OrbitNotFetched result = CelestrakParser.satcat(answer.body!, number);
    if (!_catalogueStatements.contains(result.failure)) result = withoutDetail;
    _remember(_entries, number, result);
    return result;
  }

  /// The next wait after a request that got no answer: 5 seconds, doubling to 15 minutes.
  DateTime _backOff() {
    _transportFailures++;
    Duration delay = _firstTransportWait * math.pow(2, math.min(_transportFailures - 1, 16)).toInt();
    if (delay > _longestTransportWait) delay = _longestTransportWait;
    return _offlineUntil = _now().toUtc().add(delay);
  }

  /// The stop a refused request makes. Under the app's policy it carries no
  /// retry and no version, so nothing lifts it but a written finding.
  CelestrakStop _stopFor(int status, CelestrakDataset dataset, DateTime at, String userAgent) => CelestrakStop(
        status: status,
        dataset: dataset,
        at: at,
        retryFrom: _recovery == CelestrakRecoveryPolicy.automatic && CelestrakStop._isServerError(status) ? at : null,
        app: _recovery == CelestrakRecoveryPolicy.automatic ? userAgent : null,
      );

  /// The one place a request leaves. Its time is stored first, so that a
  /// request the app does not live to see answered is still counted. A stop
  /// left in [policy] here is one [_mayResume] allowed.
  Future<CelestrakResponse> _send(
      _Policy policy, CelestrakDataset dataset, NoradCatalogNumber? number, String userAgent) async {
    CelestrakResponse failed(OrbitFetchFailure failure, {DateTime? retryAt}) =>
        (body: null, failure: OrbitNotFetched(failure, retryAt: retryAt));

    // A wait a discovery request met was recorded here too ([reportNoAnswer]).
    final DateTime? wait = _offlineUntil;
    if (wait != null && _now().toUtc().isBefore(wait)) return failed(OrbitFetchFailure.backingOff, retryAt: wait);
    final String key = number == null ? _activeKey : _key(dataset, number);
    // An update has ended its stop. A server error's wait buys one attempt,
    // spent in the same write, so one whose outcome is never recorded leaves
    // the provider stopped.
    final CelestrakStop? held = policy.stop;
    final CelestrakStop? attempted = held?.retryFrom == null ? null : held!._attemptedBy(userAgent);
    if (held != null) policy.stop = attempted;
    policy.sent[key] = _now().toUtc();
    try {
      await _save(policy);
    } on Object {
      return failed(OrbitFetchFailure.policyStateUnavailable);
    }
    if (held != null) _stop = attempted;

    /// For a request that got no answer at all. If this write fails the
    /// request stays counted, which only delays the next one.
    Future<void> uncount() async {
      policy.sent.remove(key);
      await _trySave(policy);
    }

    DateTime backOff() {
      final DateTime until = _backOff();
      _shared?.recordTransportFailure(_operation, at: _now().toUtc());
      return until;
    }

    final OrbitHttpResponse response;
    try {
      final Uri uri = number == null
          ? Uri.https('celestrak.org', dataset.path, <String, String>{'GROUP': 'active', 'FORMAT': 'CSV'})
          : dataset.uri(number);
      response = await _transport.get(uri,
          userAgent: userAgent, timeout: timeout, maxBytes: number == null ? _maxActiveGroupBytes : maxBytes);
    } on OrbitTransportException catch (error) {
      if (attempted != null) {
        // No complete answer: the stop stands and waits again from here.
        _stop = policy.stop = attempted._attemptedBy(userAgent, from: _now().toUtc());
        await _trySave(policy);
      }
      switch (error.fault) {
        case OrbitTransportFault.unsupported:
          await uncount();
          return failed(OrbitFetchFailure.unsupportedPlatform);
        case OrbitTransportFault.offline:
          await uncount();
          return failed(OrbitFetchFailure.offline, retryAt: backOff());
        case OrbitTransportFault.interrupted:
          return failed(OrbitFetchFailure.offline, retryAt: backOff());
        case OrbitTransportFault.timeout:
          return failed(OrbitFetchFailure.timeout, retryAt: backOff());
        case OrbitTransportFault.tooLarge:
          return failed(OrbitFetchFailure.tooLarge);
      }
    }
    _transportFailures = 0;
    _offlineUntil = null;
    _shared?.recordStatus(_operation, response.status, at: _now().toUtc());
    if (response.status != 200) {
      final CelestrakStop stop = _stopFor(response.status, dataset, _now().toUtc(), userAgent);
      _stop = stop;
      policy.stop = stop;
      // [_stop] holds it in memory if this write fails.
      await _trySave(policy);
      return (body: null, failure: _stopped(stop));
    }
    if (attempted != null) {
      policy.stop = _stop = null;
      // If this write fails the record still holds the spent stop.
      await _trySave(policy);
    }
    return (body: response.body ?? Uint8List(0), failure: null);
  }
}
