// Live comet and asteroid orbits from the JPL SBDB lookup API, one exact
// object at a time (docs/orbit-provider-contracts.md). The payloads are
// live-only: Astr publishes none of them.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import '../../domain/identity/catalog_object.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/services/i_catalogue_observing.dart';
import '../services/small_body_observing.dart';
import 'catalogue_search_provider_registry.dart';
import 'orbit_provider_transport.dart';

/// One exact SBDB object: an SPK ID or a designation, never a name or a
/// search pattern.
final class SbdbTarget extends Equatable {
  const SbdbTarget._(this.parameter, this.value);

  static final RegExp _spk = RegExp(r'^[1-9][0-9]{6,8}$');

  static final List<RegExp> _designations = <RegExp>[
    // A numbered asteroid.
    RegExp(r'^[1-9][0-9]{0,6}$'),
    // A numbered periodic or interstellar object, or a fragment of one.
    RegExp(r'^[1-9][0-9]{0,3}[PDI](-[A-Z]{1,2})?$'),
    // An unnumbered comet or one of its fragments.
    RegExp(r'^[CPDXI]/[0-9]{4} [A-Z]{1,2}[0-9]{0,4}(-[A-Z]{1,2})?$'),
    // A provisional or survey asteroid designation.
    RegExp(r'^[0-9]{4} ([A-Z]{2}[0-9]{0,4}|P-L|T-[123])$'),
  ];

  static SbdbTarget? spkId(String text) => _spk.hasMatch(text) ? SbdbTarget._('spk', text) : null;

  static SbdbTarget? designation(String text) =>
      _designations.any((RegExp pattern) => pattern.hasMatch(text)) ? SbdbTarget._('des', text) : null;

  /// `spk` or `des`.
  final String parameter;
  final String value;

  Uri get uri => Uri.https('ssd-api.jpl.nasa.gov', '/sbdb.api', <String, String>{
        parameter: value,
        'full-prec': 'true',
        'phys-par': 'true',
        'nv-fmt': 'jd',
      });

  @override
  List<Object?> get props => <Object?>[parameter, value];
}

/// One SBDB orbit solution as JPL states it: heliocentric ecliptic J2000
/// elements, au and degrees, at a TDB osculation epoch.
final class SbdbSolution extends ProviderOrbit {
  SbdbSolution({
    required super.identity,
    required super.solutionId,
    required super.fetchedAt,
    required super.payload,
    required this.kind,
    required this.epochJdTdb,
    required this.elements,
    this.conditionCode,
    this.dataArcDays,
    this.firstObservation,
    this.lastObservation,
    this.solutionDate,
    this.authority,
    this.producer,
    this.notValidBefore,
    this.notValidAfter,
    this.modelParameters = const <String>[],
    this.photometry,
  });

  final SmallBodyKind kind;

  /// The osculation epoch, TDB Julian date.
  final double epochJdTdb;

  final ConicElements elements;
  final int? conditionCode;
  final int? dataArcDays;

  /// Dates as the source writes them; a day or month may be unknown.
  final String? firstObservation;
  final String? lastObservation;

  /// The solution time as the source writes it (US Pacific).
  final String? solutionDate;

  /// Who computed the orbit: `JPL`, `MPC` or `SAO`.
  final String? authority;
  final String? producer;

  /// The source's own limits on the orbit, UTC; usually absent.
  final DateTime? notValidBefore;
  final DateTime? notValidAfter;

  /// Names of the non-gravitational and other fitted model parameters.
  final List<String> modelParameters;

  final SmallBodyPhotometry? photometry;

  @override
  SmallBodyOrbitInput inputFor(ObjectId objectId) => SmallBodyOrbitInput(
        objectId: objectId,
        source: SmallBodyObserving.source,
        solutionId: solutionId,
        schemaVersion: SmallBodyObserving.schemaVersion,
        epoch: julianToUtc(epochJdTdb),
        fetchedAt: fetchedAt,
        kind: kind,
        elements: elements,
        conditionCode: conditionCode,
        dataArcDays: dataArcDays,
        notValidBefore: notValidBefore,
        notValidAfter: notValidAfter,
        photometry: photometry,
      );

  /// The calendar reading of a Julian date, in the date's own time scale.
  static DateTime julianToUtc(double julianDate) => DateTime.utc(2000, 1, 1, 12)
      .add(Duration(microseconds: ((julianDate - 2451545) * Duration.microsecondsPerDay).round()));
}

/// A response that fails one check, carried out of the parser.
final class _Rejected implements Exception {
  const _Rejected([this.failure = OrbitFetchFailure.malformed]);

  final OrbitFetchFailure failure;
}

/// The exact reading of an SBDB lookup response, API version [apiVersion].
/// The owned cache uses it again on the stored bytes.
abstract final class SbdbOrbitParser {
  static const String apiVersion = '1.3';
  static const String apiSource = 'NASA/JPL Small-Body Database (SBDB) API';
  static const String _noMatch = 'specified object was not found';
  static const int _nameBytes = 200;

  static final RegExp _number = RegExp(r'^[+-]?([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][+-]?[0-9]+)?$');
  static final RegExp _digits = RegExp(r'^[0-9]{1,9}$');
  static final RegExp _provisional = RegExp(r'^[0-9]{4} [A-Z]{1,2}[0-9]{0,4}(-[A-Z]{1,2})?$');
  static final RegExp _fragment = RegExp(r'-([A-Z]{1,2})$');

  static OrbitFetchResult parse(Uint8List body, SbdbTarget target, {required DateTime fetchedAt}) {
    try {
      return _read(body, target, fetchedAt.toUtc());
    } on _Rejected catch (rejected) {
      return OrbitNotFetched(rejected.failure);
    } on FormatException {
      return const OrbitNotFetched(OrbitFetchFailure.malformed);
    }
  }

  static OrbitFetchResult _read(Uint8List body, SbdbTarget target, DateTime fetchedAt) {
    final Map<String, Object?> root = _map(jsonDecode(utf8.decode(body)));
    final Map<String, Object?> signature = _map(root['signature']);
    if (signature['version'] != apiVersion || signature['source'] != apiSource) {
      throw const _Rejected(OrbitFetchFailure.unsupportedVersion);
    }
    if (root.containsKey('list')) throw const _Rejected(OrbitFetchFailure.ambiguous);
    if (!root.containsKey('object')) {
      if (root['message'] == _noMatch && !root.containsKey('orbit')) {
        return const OrbitNotFetched(OrbitFetchFailure.noRecord);
      }
      throw const _Rejected();
    }

    final Map<String, Object?> object = _map(root['object']);
    final Map<String, Object?> orbit = _map(root['orbit']);
    final String spkId = _text(object['spkid']);
    final String primary = _text(object['des']);
    final String name = _text(object['fullname']).trim();
    final String kindCode = _text(object['kind']);
    final SmallBodyKind kind = switch (kindCode) {
      'an' || 'au' => SmallBodyKind.asteroid,
      'cn' || 'cu' => SmallBodyKind.comet,
      _ => throw const _Rejected(),
    };
    if (!_digits.hasMatch(spkId) || name.isEmpty || utf8.encode(name).length > _nameBytes) throw const _Rejected();

    // JPL leaves the letter off an unnumbered comet's designation.
    final Object? prefix = object['prefix'];
    final String designation =
        kindCode == 'cu' && prefix is String && _provisional.hasMatch(primary) ? '$prefix/$primary' : primary;
    if (target.value != (target.parameter == 'spk' ? spkId : designation)) {
      throw const _Rejected(OrbitFetchFailure.identityMismatch);
    }

    final String orbitId = _text(orbit['orbit_id']);
    if (orbitId != object['orbit_id']) throw const _Rejected(OrbitFetchFailure.identityMismatch);
    if (orbit['equinox'] != 'J2000') throw const _Rejected(OrbitFetchFailure.unsupportedSolution);

    final Map<String, Map<String, Object?>> byName = _named(orbit['elements']);
    double element(String key, String? units) {
      final Map<String, Object?>? found = byName[key];
      if (found == null) throw const _Rejected();
      if (found['units'] != units) throw const _Rejected(OrbitFetchFailure.unsupportedSolution);
      return _value(found['value']);
    }

    final ConicElements elements = ConicElements(
      perihelionDistanceAu: element('q', 'au'),
      eccentricity: element('e', null),
      inclinationDegrees: element('i', 'deg'),
      ascendingNodeDegrees: element('om', 'deg'),
      argumentOfPerihelionDegrees: element('w', 'deg'),
      perihelionTimeJdTdb: _julian(element('tp', 'TDB')),
    );
    if (elements.perihelionDistanceAu <= 0 ||
        elements.eccentricity < 0 ||
        elements.inclinationDegrees < 0 ||
        elements.inclinationDegrees > 180 ||
        elements.ascendingNodeDegrees.abs() > 360 ||
        elements.argumentOfPerihelionDegrees.abs() > 360) {
      throw const _Rejected();
    }

    final int? conditionCode = _count(orbit['condition_code']);
    if (conditionCode != null && conditionCode > 9) throw const _Rejected();

    DateTime? limit(Object? raw) => raw == null ? null : SbdbSolution.julianToUtc(_julian(_value(raw)));

    return OrbitFetched(SbdbSolution(
      identity: ProviderIdentity(
        namespace: AliasNamespace.sbdb,
        providerId: spkId,
        name: name,
        family: ObjectFamily.smallBody,
        designation: designation,
        fragment: kind == SmallBodyKind.comet ? _fragment.firstMatch(designation)?.group(1) : null,
      ),
      solutionId: orbitId,
      fetchedAt: fetchedAt,
      payload: body,
      kind: kind,
      epochJdTdb: _julian(_value(orbit['epoch'])),
      elements: elements,
      conditionCode: conditionCode,
      dataArcDays: _count(orbit['data_arc']),
      firstObservation: _optional(orbit['first_obs']),
      lastObservation: _optional(orbit['last_obs']),
      solutionDate: _optional(orbit['soln_date']),
      authority: _optional(orbit['source']),
      producer: _optional(orbit['producer']),
      notValidBefore: limit(orbit['not_valid_before']),
      notValidAfter: limit(orbit['not_valid_after']),
      modelParameters: List<String>.unmodifiable(_named(orbit['model_pars'] ?? <Object?>[]).keys),
      photometry: _photometry(root['phys_par'], kind),
    ));
  }

  /// Only what the source states, both numbers or nothing.
  static SmallBodyPhotometry? _photometry(Object? raw, SmallBodyKind kind) {
    if (raw == null) return null;
    final Map<String, Map<String, Object?>> byName = _named(raw);
    double? value(String key) {
      final Object? text = byName[key]?['value'];
      final double? parsed = text is String && _number.hasMatch(text) ? double.parse(text) : null;
      return parsed != null && parsed.isFinite ? parsed : null;
    }

    final bool asteroid = kind == SmallBodyKind.asteroid;
    final double? magnitude = value(asteroid ? 'H' : 'M1');
    final double? slope = value(asteroid ? 'G' : 'K1');
    if (magnitude == null || slope == null) return null;
    return asteroid
        ? AsteroidPhotometry(absoluteMagnitude: magnitude, slope: slope)
        : CometPhotometry(totalMagnitude: magnitude, slope: slope);
  }

  static Map<String, Object?> _map(Object? value) =>
      value is Map<String, Object?> ? value : throw const _Rejected();

  /// A list of `{name, value, ...}` records, each name once.
  static Map<String, Map<String, Object?>> _named(Object? value) {
    if (value is! List<Object?>) throw const _Rejected();
    final Map<String, Map<String, Object?>> byName = <String, Map<String, Object?>>{};
    for (final Object? item in value) {
      final Map<String, Object?> record = _map(item);
      final String name = _text(record['name']);
      if (byName.containsKey(name)) throw const _Rejected();
      byName[name] = record;
    }
    return byName;
  }

  static String _text(Object? value) => value is String && value.isNotEmpty ? value : throw const _Rejected();

  static String? _optional(Object? value) => value is String && value.isNotEmpty ? value : null;

  /// JPL states numbers as text.
  static double _value(Object? value) {
    if (value is! String || !_number.hasMatch(value)) throw const _Rejected();
    final double parsed = double.parse(value);
    return parsed.isFinite ? parsed : throw const _Rejected();
  }

  static double _julian(double value) => value > 2000000 && value < 3000000 ? value : throw const _Rejected();

  static int? _count(Object? value) {
    if (value == null) return null;
    return value is String && _digits.hasMatch(value) ? int.parse(value) : throw const _Rejected();
  }
}

typedef _Held = ({OrbitFetchResult result, DateTime until});

/// Fetches one SBDB solution. One request is open at a time across all
/// objects, equal requests share one answer, and nothing is retried: after a
/// failure the client waits and the next call is the caller's.
///
/// It keeps no solution. Retention belongs to the owned cache.
///
/// With `sharedWith`, the catalogue discovery adapters and this client are one
/// client of JPL: their requests take turns in one queue (one SBDB request is
/// open at a time, whoever asked), a wait that either one starts holds the other
/// back, and a status or failure seen here is reported to the same record. The
/// owner's approval stays this client's own: nothing here asks the registry's
/// clearance, which governs the search operations only.
final class SbdbOrbitClient {
  SbdbOrbitClient({
    required IOrbitProviderTransport transport,
    required OrbitProviderAccess access,
    DateTime Function()? now,
    CatalogueSearchProviderRegistry? sharedWith,
  })  : _transport = transport,
        _access = access,
        _now = now ?? DateTime.now,
        _shared = sharedWith;

  static const Duration timeout = Duration(seconds: 20);

  /// A lookup with physical parameters is a few kilobytes.
  static const int maxBytes = 256 * 1024;

  static const Duration _firstServerWait = Duration(minutes: 1);
  static const Duration _firstTransportWait = Duration(seconds: 5);
  static const Duration _longestServerWait = Duration(hours: 1);
  static const Duration _longestTransportWait = Duration(minutes: 15);
  static const Duration _longestStatedWait = Duration(hours: 24);

  /// How long an answer that would not change is repeated without asking.
  static const Duration _keyHold = Duration(hours: 1);
  static const int _heldKeys = 128;

  final IOrbitProviderTransport _transport;
  final OrbitProviderAccess _access;
  final DateTime Function() _now;
  final CatalogueSearchProviderRegistry? _shared;

  static const CatalogueSearchOperation _operation = CatalogueSearchProviderRegistry.jplSbdbExact;

  final Map<SbdbTarget, Future<OrbitFetchResult>> _inFlight = <SbdbTarget, Future<OrbitFetchResult>>{};
  final Map<SbdbTarget, _Held> _held = <SbdbTarget, _Held>{};
  Future<void> _tail = Future<void>.value();
  DateTime? _blockedUntil;
  int _serverFailures = 0;
  int _transportFailures = 0;

  Future<OrbitFetchResult> fetch(SbdbTarget target) {
    if (!_transport.isSupported) return _refuse(OrbitFetchFailure.unsupportedPlatform);
    final String? userAgent = _access.userAgent;
    if (userAgent == null) return _refuse(OrbitFetchFailure.notApproved);
    final Future<OrbitFetchResult>? running = _inFlight[target];
    if (running != null) return running;
    final CatalogueSearchProviderRegistry? shared = _shared;
    final Future<OrbitFetchResult> request = shared == null
        ? _tail.then((_) => _exchange(target, userAgent))
        : shared.runExclusive<OrbitFetchResult>(_operation, () => _exchange(target, userAgent));
    _tail = request.then<void>((_) {}, onError: (Object _) {});
    _inFlight[target] = request;
    unawaited(request.whenComplete(() {
      if (identical(_inFlight[target], request)) unawaited(_inFlight.remove(target));
    }));
    return request;
  }

  static Future<OrbitFetchResult> _refuse(OrbitFetchFailure failure) =>
      Future<OrbitFetchResult>.value(OrbitNotFetched(failure));

  Future<OrbitFetchResult> _exchange(SbdbTarget target, String userAgent) async {
    final DateTime started = _now().toUtc();
    final _Held? held = _held[target];
    if (held != null && started.isBefore(held.until)) return held.result;
    DateTime? blocked = _blockedUntil;
    // A wait the discovery adapters started holds this client back too.
    final DateTime? sharedWait = _shared?.blockedUntilOf(_operation.sourceId, at: started);
    if (sharedWait != null && (blocked == null || sharedWait.isAfter(blocked))) blocked = sharedWait;
    if (blocked != null && started.isBefore(blocked)) {
      return OrbitNotFetched(OrbitFetchFailure.backingOff, retryAt: blocked);
    }
    final OrbitHttpResponse response;
    try {
      response = await _transport.get(target.uri, userAgent: userAgent, timeout: timeout, maxBytes: maxBytes);
    } on OrbitTransportException catch (error) {
      switch (error.fault) {
        case OrbitTransportFault.unsupported:
          return const OrbitNotFetched(OrbitFetchFailure.unsupportedPlatform);
        case OrbitTransportFault.tooLarge:
          return _hold(target, const OrbitNotFetched(OrbitFetchFailure.tooLarge));
        case OrbitTransportFault.timeout:
          return _transportFailed(OrbitFetchFailure.timeout);
        case OrbitTransportFault.offline || OrbitTransportFault.interrupted:
          return _transportFailed(OrbitFetchFailure.offline);
      }
    }
    _transportFailures = 0;
    final int status = response.status;
    if (status == 200) {
      _serverFailures = 0;
      _blockedUntil = null;
      _shared?.recordStatus(_operation, status, at: _now().toUtc());
      final OrbitFetchResult result =
          SbdbOrbitParser.parse(response.body ?? Uint8List(0), target, fetchedAt: _now());
      if (result is! OrbitNotFetched) return result;
      // A changed format concerns every object, not only this one.
      if (result.failure == OrbitFetchFailure.unsupportedVersion) _blockedUntil = _now().toUtc().add(_keyHold);
      return _hold(target, result);
    }
    if (status == 300) {
      return _hold(target, const OrbitNotFetched(OrbitFetchFailure.ambiguous, httpStatus: 300));
    }
    if (status == 400 || status == 405) {
      return _hold(target, OrbitNotFetched(OrbitFetchFailure.rejected, httpStatus: status));
    }
    _serverFailures++;
    _shared?.recordStatus(_operation, status, retryAfter: response.retryAfter, at: _now().toUtc());
    Duration wait = status == 403 ? _longestServerWait : _grow(_firstServerWait, _serverFailures, _longestServerWait);
    final Duration? stated = response.retryAfter;
    if (stated != null && stated > wait) wait = stated < _longestStatedWait ? stated : _longestStatedWait;
    _blockedUntil = _now().toUtc().add(wait);
    return OrbitNotFetched(OrbitFetchFailure.providerError, httpStatus: status, retryAt: _blockedUntil);
  }

  OrbitFetchResult _transportFailed(OrbitFetchFailure failure) {
    _transportFailures++;
    _shared?.recordTransportFailure(_operation, at: _now().toUtc());
    _blockedUntil = _now().toUtc().add(_grow(_firstTransportWait, _transportFailures, _longestTransportWait));
    return OrbitNotFetched(failure, retryAt: _blockedUntil);
  }

  OrbitFetchResult _hold(SbdbTarget target, OrbitFetchResult result) {
    final DateTime now = _now().toUtc();
    _held.removeWhere((_, _Held entry) => !now.isBefore(entry.until));
    if (_held.length >= _heldKeys) _held.remove(_held.keys.first);
    _held[target] = (result: result, until: now.add(_keyHold));
    return result;
  }

  static Duration _grow(Duration first, int attempts, Duration longest) {
    final Duration wait = first * math.pow(2, math.min(attempts - 1, 16)).toInt();
    return wait < longest ? wait : longest;
  }
}
