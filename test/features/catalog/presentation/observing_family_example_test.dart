// The observing-family example (Phase 16, CAT-07). Each case in
// docs/data/observing-family-vectors.json is computed again here by the app's
// own typed operations and shown by the Flutter example; the web port is held
// to the same file by website/scripts/check-observing-families.mjs.
//
// Inputs are public fixtures or made up: no provider payload, no network.
// After a deliberate change to a case, rewrite the file with
//   WRITE_OBSERVING_VECTORS=1 flutter test <this file>
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/earth_orientation.dart';
import 'package:astr/core/engine/ephemeris/ephemeris_time.dart';
import 'package:astr/core/engine/ephemeris/fixed_sky_astrometry.dart';
import 'package:astr/core/engine/ephemeris/geodetic_site.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/astronomy/data/jpl_astro_engine.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/data/jpl_operation_coverage.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/catalog/data/legacy/legacy_id_table.dart';
import 'package:astr/features/catalog/data/legacy/natural_satellite_lookup.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_owned_cache.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_recents_store.dart';
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/data/repositories/orbit_solution_repository.dart';
import 'package:astr/features/catalog/data/services/catalogue_observing_impl.dart';
import 'package:astr/features/catalog/data/services/satellite_observing.dart';
import 'package:astr/features/catalog/data/services/small_body_observing.dart';
import 'package:astr/features/catalog/domain/identity/capability.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_lookup.dart';
import 'package:astr/features/catalog/domain/services/i_catalogue_observing.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_artifacts_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_observing_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_recents_provider.dart';
import 'package:astr/hive/hive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

import '../../../../website/content/flutter/astr_list.dart';
import '../../../../website/content/flutter/astr_widgets.dart';
import '../../../../website/content/flutter/observing_family_example.dart';

const String _vectorsPath = 'docs/data/observing-family-vectors.json';
final bool _write = Platform.environment.containsKey('WRITE_OBSERVING_VECTORS');

const String _sofa = 'test/fixtures/ephemeris/fixed_sky_sofa_reference.json';
const String _phase11 = 'test/fixtures/ephemeris/phase11_topocentric_reference.json';
const String _conics = 'test/fixtures/ephemeris/small_body_conics_reference.json';
const String _passes = 'test/fixtures/ephemeris/satellite_pass_reference.json';
const String _moons = 'docs/data/natural-satellite-directory.json';

Map<String, dynamic> _json(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

double _double(Object? value) => (value! as num).toDouble();

Map<String, Object?> _fixture(String id, String path, String rights) => <String, Object?>{
      'id': id,
      'path': path,
      'sha256': sha256.convert(File(path).readAsBytesSync()).toString(),
      'rights': rights,
    };

typedef _Place = ({String name, AstronomyObserverSite site});

/// A reference site of the SOFA fixture.
_Place _place(String id) {
  final Map<String, dynamic> m = (_json(_sofa)['sites'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .firstWhere((Map<String, dynamic> s) => s['id'] == id);
  return (
    name: '${id[0].toUpperCase()}${id.substring(1)}',
    site: AstronomyObserverSite(
      latitudeDegrees: _double(m['latitude']),
      longitudeDegrees: _double(m['longitude']),
      timeZoneId: m['timeZone'] as String,
      verifiedHeight: VerifiedEllipsoidalHeight(metres: _double(m['heightMetres']), source: 'reference site'),
    ),
  );
}

Map<String, Object?> _siteJson(_Place place) => <String, Object?>{
      'name': place.name,
      'latitudeDegrees': place.site.latitudeDegrees,
      'longitudeDegrees': place.site.longitudeDegrees,
      'heightMetres': place.site.verifiedHeight!.metres,
    };

const List<String> _months = <String>['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _when(DateTime utc) => '${utc.day} ${_months[utc.month - 1]} ${utc.year} '
    '${'${utc.hour}'.padLeft(2, '0')}:${'${utc.minute}'.padLeft(2, '0')} UTC';

/// The inputs the web port takes from the app instead of computing them: the
/// Earth rotation matrix and the observer's and the Sun's states at [utc].
Map<String, Object?> _chain(SpkType2 kernel, AstronomyObserverSite site, DateTime utc) {
  final UtcTaiOffset offset = LeapSeconds.at(utc).offset;
  final double tdb = EphemerisTime.utcToTdbSeconds(utc, offset);
  final double seconds = utc.difference(DateTime.utc(2000, 1, 1, 12)).inMicroseconds / 1e6;
  final Matrix3 c = celestialToTerrestrial(
      2451545, seconds / 86400, 2451545, (seconds + offset.seconds + 32.184) / 86400);
  final List<double> body = geodeticToBodyFixed(
    latitudeDegrees: site.latitudeDegrees,
    longitudeDegrees: site.longitudeDegrees,
    ellipsoidHeightMetres: site.verifiedHeight!.metres,
    equatorialRadiusKm: 6378.137,
    flattening: 1 / 298.257223563,
  );
  const double rate = 2 * math.pi * 1.00273781191135448 / 86400;
  List<double> celestial(List<double> v) =>
      <double>[for (int i = 0; i < 3; i++) c[0][i] * v[0] + c[1][i] * v[1] + c[2][i] * v[2]];
  final List<double> at = celestial(body);
  final List<double> moving = celestial(<double>[-rate * body[1], rate * body[0], 0]);
  final List<double> earth = kernel.state(399, 0, tdb);
  final List<double> sun = kernel.state(10, 0, tdb);
  return <String, Object?>{
    'tdbSeconds': tdb,
    'celestialToTerrestrial': c,
    'observerKm': <double>[for (int i = 0; i < 3; i++) earth[i] + at[i]],
    'observerVelocityKmPerSecond': <double>[for (int i = 0; i < 3; i++) earth[i + 3] + moving[i]],
    'sunKm': sun.sublist(0, 3),
    'sunVelocityKmPerSecond': sun.sublist(3, 6),
  };
}

Map<String, Object?> _readingJson(ObservingReading reading) => <String, Object?>{
      'values': <Object?>[
        for (final ObservingValue cell in reading.values) <String, Object?>{'label': cell.label, 'value': cell.value},
      ],
      'note': reading.note,
    };

/// One case: what the page shows and what both ports read.
typedef _Case = ({Map<String, Object?> json, ObservingReading reading});

_Case _case({
  required String key,
  required String group,
  required String label,
  required String name,
  required String identifier,
  required String inputs,
  required String operation,
  required ObservingReading reading,
  Map<String, Object?> extra = const <String, Object?>{},
}) =>
    (
      json: <String, Object?>{
        'key': key,
        'group': group,
        'label': label,
        'name': name,
        'identifier': identifier,
        'inputs': inputs,
        'operation': operation,
        ...extra,
        'reading': _readingJson(reading),
      },
      reading: reading,
    );

/// A catalogue record of the SOFA fixture, computed by the app at [utc] and
/// compared with SOFA's answer where the fixture holds one.
Future<_Case> _fixedSky(
  JplObservingEphemeris sut,
  SpkType2 kernel, {
  required String key,
  required String label,
  required String name,
  required String star,
  required String placeId,
  required DateTime utc,
}) async {
  final Map<String, dynamic> record = (_json(_sofa)['stars'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .firstWhere((Map<String, dynamic> s) => s['id'] == star);
  final bool moves = record['pmRaCosDecMasPerYear'] != null;
  final FixedSkyInput input = moves
      ? FixedSkyInput(
          sourceId: 'HIP ${record['hip']}',
          source: 'Hipparcos (CDS I/239); Credit: ESA',
          raDegrees: _double(record['raDegrees']),
          decDegrees: _double(record['decDegrees']),
          epochJulianYear: _double(record['epochJulianYear']),
          properMotion: ProperMotion(
            raCosDecMasPerYear: _double(record['pmRaCosDecMasPerYear']),
            decMasPerYear: _double(record['pmDecMasPerYear']),
          ),
        )
      : FixedSkyInput.stationary(
          raDegrees: _double(record['raDegrees']), decDegrees: _double(record['decDegrees']));
  final _Place place = _place(placeId);
  final AstronomyOutcome<AstronomySkyPosition> outcome =
      await sut.fixedSkyPosition(input: input, instant: utc, site: place.site);
  final Map<String, dynamic>? sofa = (_json(_sofa)['positions'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .where((Map<String, dynamic> p) =>
          p['star'] == star && p['site'] == placeId && DateTime.parse(p['utc'] as String) == utc)
      .firstOrNull;
  final bool computed = outcome is AstronomyComputed<AstronomySkyPosition>;
  final String identifier = moves ? input.sourceId : 'OpenNGC ${record['entry']}';
  final String frame = moves ? 'ICRS · epoch J1991.25' : 'J2000 · no motion';
  return _case(
    key: key,
    group: 'fixed',
    label: label,
    name: name,
    identifier: identifier,
    inputs: '$frame · ${_when(utc)} · ${place.name}',
    operation: 'fixedSky',
    reading: readFixedSky(outcome),
    extra: <String, Object?>{
      'fixture': 'fixed-sky-sofa',
      'utc': utc.toIso8601String(),
      'site': _siteJson(place),
      'record': <String, Object?>{
        'raDegrees': input.raDegrees,
        'decDegrees': input.decDegrees,
        'epochJulianYear': input.epochJulianYear,
        'pmRaCosDecMasPerYear': input.properMotion?.raCosDecMasPerYear,
        'pmDecMasPerYear': input.properMotion?.decMasPerYear,
      },
      'chain': computed ? _chain(kernel, place.site, utc) : null,
      'computed': computed
          ? <String, Object?>{
              'altitudeDegrees': outcome.value.altitudeDegrees,
              'azimuthDegrees': outcome.value.azimuthDegrees,
            }
          : null,
      'reference': sofa == null
          ? null
          : <String, Object?>{
              'source': 'IAU SOFA 2023-10-11',
              'agreement': 'model',
              'altitudeDegrees': sofa['altitudeDegrees'],
              'azimuthDegrees': sofa['azimuthDegrees'],
              'limitArcseconds': 0.1,
            },
    },
  );
}

const Provenance _identity = Provenance(provider: 'fixture', schemaVersion: 1);

/// Identities of the made-up and published cases. A moon is answered by the
/// app's own listing over this lookup.
class _Identities extends Fake implements ICatalogLookup {
  _Identities(this.objects);

  final Map<ObjectId, (ObjectFamily, String)> objects;

  @override
  Future<CatalogLookup> resolveId(ObjectId id) async {
    final (ObjectFamily, String)? known = objects[id];
    if (known == null) {
      return CatalogNotFound(
          CoverageScope(sourceReleases: const <String>{}, mode: QueryMode.exact, complete: false));
    }
    return CatalogResolved(
      provenance: _identity,
      object: CatalogObject(
        id: id,
        family: known.$1,
        displayName: known.$2,
        recordVersion: 1,
        capabilities: ObjectCapabilities(<ObjectCapability, CapabilityStatus>{
          for (final ObjectCapability c in ObjectCapability.values)
            c: const CapabilityUnsupported(reason: CapabilityAbsenceReason.noOrbitSolution),
        }),
      ),
    );
  }
}

final ObjectId _asteroidId = ObjectId.parse('1FXT000000001');
final ObjectId _cometId = ObjectId.parse('1FXT000000002');
final ObjectId _satelliteId = ObjectId.parse('1FXT000000003');

/// One solar-system body through `ICatalogueObserving`, compared with CSPICE.
Future<_Case> _body(
  CatalogueObservingImpl observing,
  SpkType2 kernel, {
  required String key,
  required String label,
  required String name,
  required String slug,
  required int target,
  required String identifier,
}) async {
  final DateTime utc = DateTime.utc(2026, 7, 15, 12);
  final _Place place = _place('greenwich');
  final Map<String, dynamic> row = (_json(_phase11)['cases'] as List<dynamic>).cast<Map<String, dynamic>>().firstWhere(
      (Map<String, dynamic> c) =>
          c['site'] == 'Greenwich' && c['target'] == target && DateTime.parse(c['utc'] as String) == utc);
  final CatalogueObservation<CelestialPosition> answer = await observing.position(CatalogueObservationRequest(
      objectId: LegacyIdTable.genesis.canonicalFor(AliasNamespace.legacySeed, slug)!, site: place.site, instant: utc));
  final CelestialPosition at = answer.computation!;
  final Map<String, Object?> chain = _chain(kernel, place.site, utc);
  final List<double> observer = chain['observerKm']! as List<double>;
  // The planet's vector from the observer, at the time its light left it.
  double delay = 0;
  late List<double> relative;
  for (int i = 0; i < 10; i++) {
    final List<double> then = kernel.state(target, 0, (chain['tdbSeconds']! as double) - delay);
    relative = <double>[for (int k = 0; k < 3; k++) then[k] - observer[k]];
    delay = math.sqrt(relative.fold<double>(0, (double sum, double v) => sum + v * v)) / 299792.458;
  }
  return _case(
    key: key,
    group: 'planets',
    label: label,
    name: name,
    identifier: identifier,
    inputs: 'DE442s · ${_when(utc)} · ${place.name}',
    operation: 'body',
    reading: readPosition(answer),
    extra: <String, Object?>{
      'fixture': 'phase11-position',
      'utc': utc.toIso8601String(),
      'site': _siteJson(place),
      'observerToBodyKm': relative,
      'chain': chain,
      'computed': <String, Object?>{'altitudeDegrees': at.altitude, 'azimuthDegrees': at.azimuth},
      'reference': <String, Object?>{
        'source': 'CSPICE azlcpo on DE442s',
        'agreement': 'model',
        'altitudeDegrees': row['altitudeDegrees'],
        'azimuthDegrees': row['azimuthDegrees'],
        'limitArcseconds': 20,
      },
    },
  );
}

/// Perihelion elements of the conics fixture, its synthetic orbits.
Map<String, dynamic> _elements(String name) => (_json(_conics)['orbits'] as List<dynamic>)
    .cast<Map<String, dynamic>>()
    .firstWhere((Map<String, dynamic> o) => o['name'] == name);

DateTime _fromJd(double jd) =>
    DateTime.utc(2000, 1, 1, 12).add(Duration(microseconds: ((jd - 2451545) * Duration.microsecondsPerDay).round()));

SmallBodyOrbitInput _orbit(
  ObjectId id,
  String name, {
  required DateTime fetchedAt,
  SmallBodyKind kind = SmallBodyKind.asteroid,
  int conditionCode = 0,
  SmallBodyPhotometry? photometry,
}) {
  final Map<String, dynamic> el = _elements(name);
  return SmallBodyOrbitInput(
    objectId: id,
    source: SmallBodyObserving.source,
    solutionId: 'made-up',
    schemaVersion: SmallBodyObserving.schemaVersion,
    epoch: _fromJd(_double(el['tp'])),
    fetchedAt: fetchedAt,
    kind: kind,
    elements: ConicElements(
      perihelionDistanceAu: _double(el['q']),
      eccentricity: _double(el['e']),
      inclinationDegrees: _double(el['i']),
      ascendingNodeDegrees: _double(el['om']),
      argumentOfPerihelionDegrees: _double(el['w']),
      perihelionTimeJdTdb: _double(el['tp']),
    ),
    conditionCode: conditionCode,
    photometry: photometry,
  );
}

const AsteroidPhotometry _photometry = AsteroidPhotometry(absoluteMagnitude: 7.5, slope: 0.15);

/// A comet or asteroid through `ICatalogueObserving`, at a site and instant of
/// the conics fixture, compared with CSPICE where it holds that instant.
Future<_Case> _smallBody(
  ICatalogueObserving observing,
  SpkType2 kernel, {
  required String key,
  required String label,
  required String name,
  required String identifier,
  required SmallBodyOrbitInput orbit,
  required String orbitName,
  required DateTime utc,
  String group = 'small',
  bool saved = false,
}) async {
  final Map<String, dynamic> reference = (_json(_conics)['topocentric'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .firstWhere((Map<String, dynamic> t) => t['orbit'] == orbitName);
  final _Place place = (
    name: reference['site'] as String,
    site: AstronomyObserverSite(
      latitudeDegrees: _double(reference['latitude']),
      longitudeDegrees: _double(reference['longitude']),
      timeZoneId: reference['timeZone'] as String,
      verifiedHeight: VerifiedEllipsoidalHeight(metres: _double(reference['heightMetres']), source: 'reference site'),
    ),
  );
  final CatalogueObservationRequest request =
      CatalogueObservationRequest(objectId: orbit.objectId, site: place.site, instant: utc, orbit: orbit);
  final CatalogueObservation<CelestialPosition> position = await observing.position(request);
  final CatalogueObservation<EstimatedMagnitude> magnitude = await observing.estimatedMagnitude(request);
  final CelestialPosition? at = position.computation;
  final Map<String, dynamic>? sample = (reference['samples'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .where((Map<String, dynamic> s) => DateTime.parse(s['utc'] as String) == utc)
      .firstOrNull;
  final ConicElements el = orbit.elements;
  final SmallBodyPhotometry? law = orbit.photometry;
  return _case(
    key: key,
    group: group,
    label: label,
    name: name,
    identifier: identifier,
    inputs: 'Made-up orbit · epoch ${_when(orbit.epoch)} · ${_when(utc)} · ${place.name}',
    operation: 'smallBody',
    reading: readPosition(position, magnitude: magnitude, saved: saved),
    extra: <String, Object?>{
      'fixture': 'small-body-conics',
      'utc': utc.toIso8601String(),
      'site': _siteJson(place),
      'saved': saved,
      'orbit': <String, Object?>{
        'source': orbit.source,
        'schemaVersion': orbit.schemaVersion,
        'kind': orbit.kind.name,
        'epochUtc': orbit.epoch.toIso8601String(),
        'fetchedAtUtc': orbit.fetchedAt.toIso8601String(),
        'perihelionDistanceAu': el.perihelionDistanceAu,
        'eccentricity': el.eccentricity,
        'inclinationDegrees': el.inclinationDegrees,
        'ascendingNodeDegrees': el.ascendingNodeDegrees,
        'argumentOfPerihelionDegrees': el.argumentOfPerihelionDegrees,
        'perihelionTimeJdTdb': el.perihelionTimeJdTdb,
        'conditionCode': orbit.conditionCode,
        'dataArcDays': orbit.dataArcDays,
        'absoluteMagnitude': law is AsteroidPhotometry ? law.absoluteMagnitude : null,
        'slope': law is AsteroidPhotometry ? law.slope : null,
      },
      'chain': _chain(kernel, place.site, utc),
      'computed': at == null
          ? null
          : <String, Object?>{
              'altitudeDegrees': at.altitude,
              'azimuthDegrees': at.azimuth,
              'magnitude': magnitude.computation?.value,
            },
      'reference': at == null || sample == null
          ? null
          : <String, Object?>{
              'source': 'CSPICE two-body motion and azlcpo',
              'agreement': 'model',
              'altitudeDegrees': sample['altitudeDegrees'],
              'azimuthDegrees': sample['azimuthDegrees'],
              'limitArcseconds': 60,
            },
    },
  );
}

/// The published element set and pass interval of one reference case.
(CatalogueObservationRequest, SatelliteOrbitInput, Map<String, dynamic>) _satellite(DateTime fetchedAt) {
  final Map<String, dynamic> found = (_json(_passes)['cases'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .firstWhere((Map<String, dynamic> c) => c['name'] == 'near-earth-06251');
  final Map<String, dynamic> el = found['elements'] as Map<String, dynamic>;
  final Map<String, dynamic> at = found['site'] as Map<String, dynamic>;
  final SatelliteOrbitInput orbit = SatelliteOrbitInput(
    objectId: _satelliteId,
    source: SatelliteObserving.source,
    solutionId: 'case',
    schemaVersion: SatelliteObserving.schemaVersion,
    epoch: DateTime.parse(el['epochUtc'] as String),
    fetchedAt: fetchedAt,
    elements: SatelliteMeanElements(
      meanMotionRevolutionsPerDay: _double(el['meanMotion']),
      eccentricity: _double(el['eccentricity']),
      inclinationDegrees: _double(el['inclination']),
      ascendingNodeDegrees: _double(el['ascendingNode']),
      argumentOfPericenterDegrees: _double(el['argumentOfPericenter']),
      meanAnomalyDegrees: _double(el['meanAnomaly']),
      bstar: _double(el['bstar']),
    ),
  );
  final AstronomyObserverSite site = AstronomyObserverSite(
    latitudeDegrees: _double(at['latitude']),
    longitudeDegrees: _double(at['longitude']),
    timeZoneId: 'UTC',
    verifiedHeight: VerifiedEllipsoidalHeight(metres: _double(at['heightMetres']), source: 'reference site'),
  );
  return (
    CatalogueObservationRequest(
        objectId: _satelliteId,
        site: site,
        instant: DateTime.parse(found['start'] as String),
        until: DateTime.parse(found['end'] as String),
        orbit: orbit),
    orbit,
    found,
  );
}

/// Answers from a queue, so no connection is ever opened.
class _Transport implements IOrbitProviderTransport {
  final List<Object> answers = <Object>[];

  @override
  bool get isSupported => true;

  @override
  Future<OrbitHttpResponse> get(Uri uri,
      {required String userAgent, required Duration timeout, required int maxBytes}) async {
    final Object answer = answers.removeAt(0);
    if (answer is OrbitTransportFault) throw OrbitTransportException(answer);
    return answer as OrbitHttpResponse;
  }

  void body(String text) => answers.add(OrbitHttpResponse(200, body: utf8.encode(text)));
}

/// A made-up SBDB answer that holds the conics fixture's elliptic orbit.
String _madeUpSbdb() {
  final Map<String, dynamic> el = _elements('elliptic');
  return jsonEncode(<String, Object?>{
    'signature': <String, Object?>{'version': '1.3', 'source': 'NASA/JPL Small-Body Database (SBDB) API'},
    'object': <String, Object?>{
      'spkid': '20999999',
      'des': '999999',
      'fullname': '999999 Testoid',
      'kind': 'an',
      'prefix': null,
      'orbit_id': '1',
    },
    'orbit': <String, Object?>{
      'orbit_id': '1',
      'epoch': '${el['tp']}',
      'equinox': 'J2000',
      'condition_code': '0',
      'data_arc': '4000',
      'not_valid_before': null,
      'not_valid_after': null,
      'model_pars': <Object?>[],
      'elements': <Object?>[
        for (final (String name, String? units) in <(String, String?)>[
          ('e', null),
          ('q', 'au'),
          ('i', 'deg'),
          ('om', 'deg'),
          ('w', 'deg'),
          ('tp', 'TDB'),
        ])
          <String, Object?>{'name': name, 'value': '${el[name]}', 'units': units},
      ],
    },
    'phys_par': <Object?>[
      <String, Object?>{'name': 'H', 'value': '${_photometry.absoluteMagnitude}'},
      <String, Object?>{'name': 'G', 'value': '${_photometry.slope}'},
    ],
  });
}

String _csv(Map<String, String> row) => '${row.keys.join(',')}\r\n${row.values.join(',')}\r\n';

/// The three states of a saved orbit, produced by the app's own repository
/// over made-up provider answers: reopened offline, offline with nothing
/// saved, and a catalogue decay date.
typedef _Saved = ({OrbitSolutionFound reopened, OrbitSolutionUnavailable offline, OrbitSolutionUnavailable decayed});

Future<_Saved> _savedStates() async {
  final Directory directory = await Directory.systemTemp.createTemp('astr-observing-example-');
  addTearDown(() => directory.delete(recursive: true));
  Hive.init(directory.path);
  await openCatalogueOwnedBoxes();
  await openOrbitProviderPolicyBox();
  addTearDown(Hive.close);
  final _Transport transport = _Transport();
  DateTime now = DateTime.utc(2025, 11, 24, 9);
  final ProviderContainer container = ProviderContainer(overrides: <Override>[
    catalogueRootResolverProvider.overrideWithValue(() async => directory),
    orbitProviderTransportProvider.overrideWithValue(transport),
    orbitClockProvider.overrideWithValue(() => now),
    orbitAppVersionProvider.overrideWithValue(() async => '1.0.0'),
  ]);
  addTearDown(container.dispose);
  final CatalogueDeviceObserving observing = container.read(catalogueObservingProvider);
  final CatalogueRecentsStore store = container.read(catalogueRecentsStoreProvider)!;
  NamespacedAlias alias(String namespace, String id) =>
      NamespacedAlias.tryCreate(namespaceWire: namespace, text: id, key: id, normaliserVersion: 'alias-1')!;
  Future<OrbitLookup> look(NamespacedAlias of) => observing.resolveExactProviderOrbit(of);

  // Looked up while online, never opened: a name is kept and no orbit.
  final NamespacedAlias unsaved = alias('sbdb', '20999999');
  transport.body(_madeUpSbdb());
  await look(unsaved);
  transport.answers.add(OrbitTransportFault.offline);
  final OrbitSolutionUnavailable offline = await look(unsaved) as OrbitSolutionUnavailable;

  // Opened and saved, then asked again two days later with no connection.
  now = DateTime.utc(2025, 11, 24, 12);
  transport.body(_madeUpSbdb());
  final OrbitSolutionFound found = await look(unsaved) as OrbitSolutionFound;
  await store.visit(found.objectId, sequence: store.nextVisitSequence());
  expect(await observing.retainOrbit(store.tokenFor(found.objectId)!, found), RetainOutcome.retained);
  now = DateTime.utc(2025, 11, 26, 5);
  transport.answers.add(OrbitTransportFault.offline);
  final OrbitSolutionFound reopened = await look(unsaved) as OrbitSolutionFound;

  // The catalogue states that this satellite decayed.
  transport
    ..body('No GP data found\r\n')
    ..body(_csv(<String, String>{
      'OBJECT_NAME': 'TESTSAT 1',
      'OBJECT_ID': '2099-001A',
      'NORAD_CAT_ID': '999999001',
      'DECAY_DATE': '2025-11-03',
    }));
  final OrbitSolutionUnavailable decayed = await look(alias('norad', '999999001')) as OrbitSolutionUnavailable;
  await store.flush();
  return (reopened: reopened, offline: offline, decayed: decayed);
}

_Case _lookupCase(OrbitSolutionUnavailable lookup,
        {required String key, required String label, required String identifier, required String inputs}) =>
    _case(
      key: key,
      group: 'saved',
      label: label,
      name: lookup.name!,
      identifier: identifier,
      inputs: inputs,
      operation: 'lookup',
      reading: readLookup(lookup),
      extra: <String, Object?>{
        'fixture': 'made-up',
        'lookup': <String, Object?>{
          'namespace': lookup.alias.namespaceWire,
          'failure': lookup.failure.name,
          'decayedOn': lookup.decayedOn?.toUtc().toIso8601String(),
        },
        'computed': null,
      },
    );

/// Great-circle separation of two horizontal directions, arcseconds.
double _separation(double altitude1, double azimuth1, double altitude2, double azimuth2) {
  const double d = math.pi / 180;
  final double h = math.pow(math.sin((altitude2 - altitude1) * d / 2), 2) +
      math.cos(altitude1 * d) * math.cos(altitude2 * d) * math.pow(math.sin((azimuth2 - azimuth1) * d / 2), 2);
  return 2 * math.asin(math.sqrt(h.clamp(0.0, 1.0))) / d * 3600;
}

/// Equal in shape and text; numbers to a part in 10^9.
void _expectSame(Object? actual, Object? expected, String where) {
  if (expected is Map) {
    expect(actual, isA<Map<dynamic, dynamic>>(), reason: where);
    final Map<dynamic, dynamic> map = actual! as Map<dynamic, dynamic>;
    expect(map.keys.toSet(), expected.keys.toSet(), reason: where);
    for (final Object? key in expected.keys) {
      _expectSame(map[key], expected[key], '$where.$key');
    }
  } else if (expected is List) {
    expect(actual, hasLength(expected.length), reason: where);
    for (int i = 0; i < expected.length; i++) {
      _expectSame((actual! as List<dynamic>)[i], expected[i], '$where[$i]');
    }
  } else if (expected is num) {
    expect(actual, isA<num>(), reason: where);
    expect((actual! as num).toDouble(),
        closeTo(expected.toDouble(), 1e-9 * math.max(1, expected.abs().toDouble())), reason: where);
  } else {
    expect(actual, expected, reason: where);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();

  final Map<String, _Case> cases = <String, _Case>{};
  late Map<String, Object?> vectors;

  setUpAll(() async {
    final SpkType2 kernel = await BundledKernel.load(rootBundle);
    final JplObservingEphemeris sut = JplObservingEphemeris(loadKernel: () async => kernel);
    final CatalogueObservingImpl observing = CatalogueObservingImpl(
      lookup: NaturalSatelliteLookup(_Identities(<ObjectId, (ObjectFamily, String)>{
        _asteroidId: (ObjectFamily.smallBody, 'Made-up asteroid'),
        _cometId: (ObjectFamily.smallBody, 'Made-up comet'),
        _satelliteId: (ObjectFamily.artificialSatellite, 'Published test case 06251'),
      })),
      events: sut,
      positions: JplAstroEngine(loadKernel: () async => kernel),
      smallBodies: SmallBodyObserving(ephemeris: sut, loadKernel: () async => kernel),
      satellites: SatelliteObserving(),
    );
    final _Saved saved = await _savedStates();

    final DateTime asteroidAt = DateTime.utc(2025, 11, 26, 6);
    final DateTime fetched = DateTime.utc(2025, 11, 24, 9);
    final SmallBodyOrbitInput asteroid =
        _orbit(_asteroidId, 'elliptic', fetchedAt: fetched, photometry: _photometry);
    final DateTime cometAt = DateTime.utc(2025, 11, 17);
    SmallBodyOrbitInput comet({int conditionCode = 0}) => _orbit(_cometId, 'near-parabolic-above',
        fetchedAt: DateTime.utc(2025, 11, 15, 8), kind: SmallBodyKind.comet, conditionCode: conditionCode);

    final ObjectId io = ObjectId.parse('0NH6Y97EFK3NJ');
    final _Place greenwich = _place('greenwich');
    final DateTime noon = DateTime.utc(2026, 7, 15, 12);
    final CatalogueObservation<CelestialPosition> moonOfJupiter =
        await observing.position(CatalogueObservationRequest(objectId: io, site: greenwich.site, instant: noon));

    final (CatalogueObservationRequest passRequest, SatelliteOrbitInput elements, _) =
        _satellite(DateTime.utc(2006, 6, 25, 20));
    final CatalogueObservation<List<GeometricPass>> passes = await observing.geometricPasses(passRequest);
    final List<_Case> built = <_Case>[
      await _fixedSky(sut, kernel,
          key: 'star',
          label: 'Star',
          name: 'Arcturus',
          star: 'arcturus',
          placeId: 'sydney',
          utc: DateTime.utc(2026, 12, 19, 22)),
      await _fixedSky(sut, kernel,
          key: 'date-limit',
          label: 'Unsupported date',
          name: 'Arcturus',
          star: 'arcturus',
          placeId: 'sydney',
          // Two days past the end of the Earth-rotation dates, as before.
          utc: JplOperationCoverage.rotationEndUtc.add(const Duration(days: 2, hours: 22))),
      await _fixedSky(sut, kernel,
          key: 'deep-sky',
          label: 'Deep sky',
          name: 'Andromeda Galaxy (M31)',
          star: 'andromeda-galaxy',
          placeId: 'greenwich',
          utc: DateTime.utc(2026, 12, 19, 22)),
      await _body(observing, kernel,
          key: 'moon', label: 'Moon', name: 'Moon', slug: 'moon', target: 301, identifier: 'NAIF 301'),
      await _body(observing, kernel,
          key: 'planet',
          label: 'Planet',
          name: 'Jupiter',
          slug: 'jupiter',
          target: 5,
          identifier: 'NAIF 5, system barycentre'),
      _case(
        key: 'natural-satellite',
        group: 'planets',
        label: 'Other moon',
        name: 'Io',
        identifier: 'Jupiter I, NAIF 501',
        inputs: '${_when(noon)} · ${greenwich.name}',
        operation: 'naturalSatellite',
        reading: readPosition(moonOfJupiter),
        extra: <String, Object?>{'fixture': 'natural-satellites', 'utc': noon.toIso8601String(), 'computed': null},
      ),
      await _smallBody(observing, kernel,
          key: 'asteroid',
          label: 'Asteroid',
          name: 'Made-up asteroid',
          identifier: 'No provider identifier',
          orbit: asteroid,
          orbitName: 'elliptic',
          utc: asteroidAt),
      await _smallBody(observing, kernel,
          key: 'comet',
          label: 'Comet',
          name: 'Made-up comet',
          identifier: 'No provider identifier',
          orbit: comet(),
          orbitName: 'near-parabolic-above',
          utc: cometAt),
      await _smallBody(observing, kernel,
          key: 'stale-orbit',
          label: 'Old orbit',
          name: 'Made-up asteroid',
          identifier: 'No provider identifier',
          orbit: asteroid,
          orbitName: 'elliptic',
          utc: DateTime.utc(2026, 12, 31, 6)),
      await _smallBody(observing, kernel,
          key: 'weak-orbit',
          label: 'Weak orbit',
          name: 'Made-up comet',
          identifier: 'No provider identifier',
          orbit: comet(conditionCode: 8),
          orbitName: 'near-parabolic-above',
          utc: cometAt),
      _case(
        key: 'satellite-pass',
        group: 'satellite',
        label: 'Satellite pass',
        name: 'Published test case 06251',
        identifier: 'NORAD 06251',
        inputs: 'SGP4 elements · epoch ${_when(elements.epoch)} · 24 hours from ${_when(passRequest.instant)} · '
            '${greenwich.name}',
        operation: 'passes',
        reading: readPasses(passes),
        extra: <String, Object?>{
          'fixture': 'satellite-passes',
          'utc': passRequest.instant.toIso8601String(),
          'orbit': <String, Object?>{
            'fetchedAtUtc': elements.fetchedAt.toIso8601String(),
            'meanMotionRevolutionsPerDay': elements.elements.meanMotionRevolutionsPerDay,
          },
          'computed': null,
        },
      ),
      await _smallBody(
          CatalogueObservingImpl(
            lookup: _Identities(<ObjectId, (ObjectFamily, String)>{
              saved.reopened.objectId: (ObjectFamily.smallBody, saved.reopened.name),
            }),
            events: sut,
            positions: JplAstroEngine(loadKernel: () async => kernel),
            smallBodies: SmallBodyObserving(ephemeris: sut, loadKernel: () async => kernel),
          ),
          kernel,
          key: 'saved-offline',
          group: 'saved',
          label: 'Saved, offline',
          name: saved.reopened.name,
          identifier: 'Made-up SPK ID ${saved.reopened.alias.text}',
          orbit: saved.reopened.input as SmallBodyOrbitInput,
          orbitName: 'elliptic',
          utc: asteroidAt,
          saved: saved.reopened.reopened),
      _lookupCase(saved.offline,
          key: 'offline-unsaved',
          label: 'Offline, none saved',
          identifier: 'Made-up SPK ID 20999999',
          inputs: 'SBDB lookup with no connection'),
      _lookupCase(saved.decayed,
          key: 'decayed',
          label: 'Decayed',
          identifier: 'Made-up NORAD 999999001',
          inputs: 'CelesTrak element and catalogue lookup'),
    ];
    for (final _Case built_ in built) {
      cases[built_.json['key']! as String] = built_;
    }
    vectors = <String, Object?>{
      'schema': 1,
      'scope': 'Public and made-up inputs only. Agreement with a reference is agreement between models, '
          'not accuracy on the sky. Written by test/features/catalog/presentation/observing_family_example_test.dart.',
      'fixtures': <Object?>[
        _fixture('fixed-sky-sofa', _sofa,
            'Hipparcos (CDS I/239), Credit: ESA, CC BY-NC 3.0 IGO; OpenNGC v20260501 by Mattia Verga, '
                'CC BY-SA 4.0; IAU SOFA reference values'),
        _fixture('phase11-position', _phase11, 'CSPICE on unmodified NAIF kernels (Phase 11 acceptance record)'),
        _fixture('small-body-conics', _conics, 'Synthetic orbits computed with CSPICE; NAIF rules'),
        _fixture('satellite-passes', _passes,
            'Published case of Vallado, Crawford, Hujsak and Kelso, AIAA 2006-6753; CSPICE and ERFA reference'),
        _fixture('natural-satellites', _moons,
            'Names and identifiers: NASA/JPL Solar System Dynamics, 2026-12-19; no endorsement implied'),
        <String, Object?>{
          'id': 'made-up',
          'path': null,
          'sha256': null,
          'rights': 'Written for these examples; no provider data',
        },
      ],
      'cases': <Object?>[for (final _Case built_ in built) built_.json],
    };
    if (_write) {
      File(_vectorsPath).writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(vectors)}\n');
    }
  });

  test('the committed vectors are what the app computes today', () {
    _expectSame(jsonDecode(jsonEncode(vectors)), _json(_vectorsPath), 'vectors');
  });

  test('every computed value agrees with its independent reference', () {
    int compared = 0;
    for (final _Case built in cases.values) {
      final Object? reference = built.json['reference'];
      if (reference == null) continue;
      final Map<String, Object?> expected = reference as Map<String, Object?>;
      final Map<String, Object?> actual = built.json['computed']! as Map<String, Object?>;
      expect(
          _separation(_double(actual['altitudeDegrees']), _double(actual['azimuthDegrees']),
              _double(expected['altitudeDegrees']), _double(expected['azimuthDegrees'])),
          lessThanOrEqualTo(_double(expected['limitArcseconds'])),
          reason: built.json['key']! as String);
      compared++;
    }
    expect(compared, 7);
  });

  test('every family has a case and every unavailable one says why', () {
    expect(cases.keys, <String>[
      'star',
      'date-limit',
      'deep-sky',
      'moon',
      'planet',
      'natural-satellite',
      'asteroid',
      'comet',
      'stale-orbit',
      'weak-orbit',
      'satellite-pass',
      'saved-offline',
      'offline-unsaved',
      'decayed',
    ]);
    String? note(String key) => cases[key]!.reading.note;
    expect(note('natural-satellite'), 'No position model for this body');
    expect(note('asteroid'), 'Orbit fetched 24 Nov 2025');
    expect(note('comet'), 'Brightness unknown · Orbit fetched 15 Nov 2025');
    expect(note('stale-orbit'), 'Orbit too far from this date · Orbit fetched 24 Nov 2025');
    expect(note('weak-orbit'), 'Orbit not known well enough · Orbit fetched 15 Nov 2025');
    expect(note('satellite-pass'), 'Element age limit not measured · Orbit fetched 25 Jun 2006');
    expect(note('saved-offline'), 'Saved orbit fetched 24 Nov 2025');
    expect(note('offline-unsaved'), 'Offline · no saved orbit');
    expect(note('decayed'), 'Decayed on 3 Nov 2025');
    expect(cases['asteroid']!.reading.values.last.value, isNotNull);
    expect(cases['comet']!.reading.values.last.value, isNull);
  });

  // The pass calculation itself, as a method check only: the age window is a
  // test value, the app refuses this request, and the page shows no pass.
  test('inside a test-only age window a pass reads as times in UTC', () async {
    final (CatalogueObservationRequest request, SatelliteOrbitInput orbit, Map<String, dynamic> reference) =
        _satellite(DateTime.utc(2006, 6, 25, 20));
    final ObservingReading reading = readPasses(await SatelliteObserving.withElementAge(
            <SatelliteOrbitClass, Duration>{SatelliteOrbitClass.nearEarth: const Duration(days: 30)})
        .geometricPasses(request, orbit, identity: _identity));
    final Map<String, dynamic> first = (reference['passes'] as List<dynamic>).first as Map<String, dynamic>;
    expect(reading.values.map((ObservingValue v) => v.label), <String>['RISE', 'PEAK', 'SET']);
    for (final (int i, String key) in <(int, String)>[(0, 'rise'), (1, 'peak'), (2, 'set')]) {
      expect(reading.values[i].value, _when(DateTime.parse(first[key] as String)).split(' ')[3], reason: key);
    }
    expect(reading.note, 'UTC · geometric, not visibility · Orbit fetched 25 Jun 2006');
  });

  /// Pumps one case as the page draws it.
  Future<void> show(WidgetTester tester, String key, {double width = 610, double textScale = 1}) async {
    final _Case built = cases[key]!;
    tester.view.physicalSize = Size(width, 987);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: Size(width, 987), textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: SingleChildScrollView(
            child: ObservingFamilyExample(
              name: built.json['name']! as String,
              identifier: built.json['identifier']! as String,
              inputs: built.json['inputs']! as String,
              reading: built.reading,
            ),
          ),
        ),
      ),
    ));
  }

  /// The card holds the name, the identifier, every cell and at most one pill.
  void expectCard(WidgetTester tester, String key) {
    final _Case built = cases[key]!;
    expect(find.text(built.json['name']! as String), findsOneWidget);
    expect(find.text(built.json['identifier']! as String), findsOneWidget);
    expect(find.byType(AstrReadout), findsNWidgets(built.reading.values.length));
    final int missing = built.reading.values.where((ObservingValue v) => v.value == null).length;
    expect(find.text(observingPlaceholder), findsNWidgets(missing));
    for (final ObservingValue cell in built.reading.values) {
      if (cell.value != null) expect(find.text(cell.value!), findsOneWidget);
    }
    final String? note = built.reading.note;
    expect(find.byType(AstrPill), note == null ? findsNothing : findsOneWidget);
    if (note != null) expect(find.text(note), findsOneWidget);
    if (missing > 0) expect(note, isNotNull, reason: '$key: an unavailable value needs its reason');
  }

  testWidgets('a computed case shows the corrected direction and no pill', (WidgetTester tester) async {
    await show(tester, 'star');
    expectCard(tester, 'star');
    expect(cases['star']!.reading.values.every((ObservingValue v) => v.value != null), isTrue);
  });

  testWidgets('an unavailable case keeps its identity and says why once', (WidgetTester tester) async {
    await show(tester, 'date-limit');
    expectCard(tester, 'date-limit');
    expect(cases['date-limit']!.reading.note, 'Date not supported');
  });

  testWidgets('every case fits a narrow screen at double text size', (WidgetTester tester) async {
    for (final String key in cases.keys) {
      await show(tester, key, width: 320, textScale: 2);
      expect(tester.takeException(), isNull, reason: key);
    }
  });
}
