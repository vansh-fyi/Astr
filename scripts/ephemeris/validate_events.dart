// Compares Astr's rise/set search on its own topocentric chain with the
// independent CSPICE-based event reference (same definitions).
// dart run scripts/ephemeris/validate_events.dart /tmp/astr-de442s.bsp test/fixtures/ephemeris/event_reference.json
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:astr/core/engine/ephemeris/ephemeris_time.dart';
import 'package:astr/core/engine/ephemeris/horizon_events.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/engine/ephemeris/topocentric.dart';
import 'package:crypto/crypto.dart';

void main(List<String> args) {
  if (args.length != 2) {
    stderr.writeln('usage: validate_events.dart KERNEL FIXTURE');
    exit(64);
  }
  final Uint8List bytes = File(args[0]).readAsBytesSync();
  final Map<String, dynamic> fixture = jsonDecode(File(args[1]).readAsStringSync()) as Map<String, dynamic>;
  if (sha256.convert(bytes).toString() !=
      ((fixture['sources'] as Map<String, dynamic>)['kernel'] as Map<String, dynamic>)['sha256']) {
    stderr.writeln('kernel hash mismatch');
    exit(65);
  }
  final SpkType2 kernel = SpkType2(bytes);
  final Map<String, dynamic> ellipsoid = fixture['ellipsoid'] as Map<String, dynamic>;
  final double limit = ((fixture['tolerance'] as Map<String, dynamic>)['eventSeconds'] as num).toDouble();
  int windows = 0;
  int events = 0;
  int outcomeMismatches = 0;
  double maxSeconds = 0;
  String worst = '';
  for (final dynamic item in fixture['windows'] as List<dynamic>) {
    final Map<String, dynamic> w = item as Map<String, dynamic>;
    final DateTime start = DateTime.parse(w['startUtc'] as String);
    final int target = w['target'] as int;
    final UtcTaiOffset offset = UtcTaiOffset(
        startUtc: start.subtract(const Duration(days: 1)), endUtc: start.add(const Duration(days: 2)),
        seconds: w['utcTaiSeconds'] as int, source: 'naif0012.tls (fixture)');
    final ObservingSite site = ObservingSite(
      latitudeDegrees: (w['latitude'] as num).toDouble(),
      longitudeDegrees: (w['longitude'] as num).toDouble(),
      ellipsoidHeightMetres: (w['heightMetres'] as num).toDouble(),
      equatorialRadiusKm: (ellipsoid['equatorialRadiusKm'] as num).toDouble(),
      flattening: (ellipsoid['flattening'] as num).toDouble(),
    );
    HorizontalPosition at(DateTime t) => topocentricHorizontal(
        kernel: kernel, target: target, utc: t, utcTaiOffset: offset,
        ut1MinusUtcSeconds: (w['ut1MinusUtc'] as num).toDouble(), site: site);
    final HorizonEvents result = findHorizonEvents(
      altitudeAt: (DateTime t) => at(t).altitudeDegrees,
      eventAltitude: (DateTime t) => switch (target) {
        10 => sunEventAltitudeDegrees,
        301 => moonEventAltitudeDegrees(at(t).distanceKm),
        _ => pointEventAltitudeDegrees,
      },
      start: start,
      end: start.add(const Duration(days: 1)),
    );
    windows++;
    final String label = '${w['site']} ${w['startUtc']} $target';
    final List<dynamic> expected = w['events'] as List<dynamic>;
    final String outcome = switch (result) {
      EventsFound() => 'events',
      AlwaysAbove() => 'alwaysAbove',
      AlwaysBelow() => 'alwaysBelow',
    };
    final List<HorizonEvent> found = result is EventsFound ? result.events : const <HorizonEvent>[];
    if (outcome != w['outcome'] || found.length != expected.length) {
      outcomeMismatches++;
      stderr.writeln('mismatch $label: $outcome ${found.length} vs ${w['outcome']} ${expected.length}');
      continue;
    }
    for (int i = 0; i < found.length; i++) {
      final Map<String, dynamic> e = expected[i] as Map<String, dynamic>;
      if (found[i].kind.name != e['kind']) {
        outcomeMismatches++;
        continue;
      }
      final double seconds =
          found[i].utc.difference(DateTime.parse(e['utc'] as String)).inMicroseconds.abs() / 1e6;
      events++;
      if (seconds > maxSeconds) {
        maxSeconds = seconds;
        worst = '$label ${e['kind']}';
      }
    }
  }
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(<String, Object>{
    'passed': outcomeMismatches == 0 && maxSeconds <= limit,
    'windows': windows,
    'eventsCompared': events,
    'outcomeOrKindMismatches': outcomeMismatches,
    'maxEventDifferenceSeconds': maxSeconds,
    'worst': worst,
    'scope': 'Same event definitions on independent CSPICE altitudes (IERS UT1); not refraction accuracy',
  }));
  if (outcomeMismatches > 0) exitCode = 1;
}
