// Replays the app's own SGP4 propagator for one ISS element set at the instants
// given by qualify_iss_orbit.py and writes the TEME states, nothing else.
//
//   dart run scripts/ephemeris/validate_iss_orbit.dart request.json states.json
//
// The request holds an element set from the git-ignored cache. The output is
// local only: element values and states derived from a live capture are never
// committed (docs/iss-orbit-qualification.md). Validation tooling; nothing here
// ships in the app. It reads and writes the two files named and sends nothing.
//
// request: {"epochUtc": "...Z", "elements": {"meanMotion", "eccentricity",
//           "inclination", "ascendingNode", "argumentOfPericenter",
//           "meanAnomaly", "bstar"}, "secondsFromEpoch": [..]}
// states:  {"states": [[seconds, x, y, z, vx, vy, vz] | [seconds, null, "reason"]]}
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/sgp4_propagator.dart';

double _number(Map<String, dynamic> map, String key) {
  final Object? value = map[key];
  if (value is! num || !value.isFinite) {
    throw FormatException('request: $key is not a finite number');
  }
  return value.toDouble();
}

void main(List<String> args) {
  if (args.length != 2) {
    stderr.writeln('usage: dart run scripts/ephemeris/validate_iss_orbit.dart request.json states.json');
    exit(64);
  }
  final Map<String, dynamic> request = jsonDecode(File(args[0]).readAsStringSync()) as Map<String, dynamic>;
  final Map<String, dynamic> elements = request['elements'] as Map<String, dynamic>;
  final DateTime epoch = DateTime.parse(request['epochUtc'] as String);
  if (!epoch.isUtc) {
    stderr.writeln('request: epochUtc must be UTC');
    exit(65);
  }
  final Sgp4Propagator propagator = Sgp4Propagator(
    epochUtc: epoch,
    meanMotionRevolutionsPerDay: _number(elements, 'meanMotion'),
    eccentricity: _number(elements, 'eccentricity'),
    inclinationDegrees: _number(elements, 'inclination'),
    ascendingNodeDegrees: _number(elements, 'ascendingNode'),
    argumentOfPericenterDegrees: _number(elements, 'argumentOfPericenter'),
    meanAnomalyDegrees: _number(elements, 'meanAnomaly'),
    bstar: _number(elements, 'bstar'),
  );
  final List<List<Object?>> states = <List<Object?>>[];
  for (final Object? entry in request['secondsFromEpoch'] as List<dynamic>) {
    final double seconds = (entry! as num).toDouble();
    try {
      final Sgp4State state = propagator.propagate(seconds / 60);
      states.add(<Object?>[seconds, ...state.positionKm, ...state.velocityKmPerSecond]);
    } on Sgp4Exception catch (error) {
      states.add(<Object?>[seconds, null, error.failure.name]);
    }
  }
  File(args[1]).writeAsStringSync(jsonEncode(<String, Object?>{'states': states}));
}
