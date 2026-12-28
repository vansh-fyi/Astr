// Validate the astronomical event finders (Moon phases, equinoxes, solstices)
// against the independent USNO reference times in
// docs/data/events-usno-moon-seasons.json.
//
// usage: dart run scripts/ephemeris/validate_events_astronomical.dart KERNEL FIXTURE
//
// Checks the kernel identity, then for each type prints the largest difference
// between the finder's time and the reference, and exits non-zero when any
// difference is above the tolerance the fixture declared before comparison, or
// when a reference inside coverage has no event or an event has no reference.
// Reference times outside the source's declared coverage are counted, not
// compared: a finder is not asked about them.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/events/data/finders/moon_phase_finder.dart';
import 'package:astr/features/events/data/finders/season_finder.dart';
import 'package:astr/features/events/domain/entities/celestial_event.dart';
import 'package:crypto/crypto.dart';

typedef Json = Map<String, dynamic>;

const int _kernelBytes = 32701440;
const String _kernelSha256 = '54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c';

class _Result {
  double largest = 0;
  String largestName = '';
  int compared = 0;
  int outsideCoverage = 0;
  final List<String> problems = <String>[];
}

Future<void> main(List<String> args) async {
  if (args.length != 2) {
    stderr.writeln('usage: validate_events_astronomical.dart KERNEL FIXTURE');
    exit(64);
  }
  final Json fixture = jsonDecode(File(args[1]).readAsStringSync()) as Json;
  final Uint8List bytes = File(args[0]).readAsBytesSync();
  if (bytes.length != _kernelBytes || sha256.convert(bytes).toString() != _kernelSha256) {
    stderr.writeln('Kernel identity mismatch');
    exit(65);
  }
  final SpkType2 kernel = SpkType2(bytes);
  final Json tolerances = fixture['tolerances'] as Json;
  if (tolerances['declaredBeforeComparison'] != true) {
    stderr.writeln('The fixture does not declare its tolerances before comparison');
    exit(65);
  }
  final double moonTolerance = (tolerances['moonPhaseSeconds'] as num).toDouble();
  final double seasonTolerance = (tolerances['seasonSeconds'] as num).toDouble();

  // The source's declared coverage (JplEventSource): 2000-01-01 to the leap-second verified limit.
  // The source itself imports Flutter, so the validator drives the finders directly.
  final DateTime start = DateTime.utc(2000);
  final DateTime end = LeapSeconds.verifiedUntil;
  final Map<String, _Result> results = <String, _Result>{};

  Future<void> compare({
    required String label,
    required List<Json> references,
    required String Function(Json) referenceName,
    required List<CelestialEvent> found,
    required double tolerance,
  }) async {
    final _Result result = results.putIfAbsent(label, _Result.new);
    final List<DateTime> times = <DateTime>[for (final Json r in references) DateTime.parse(r['utc'] as String)];
    final List<Json> inside = <Json>[];
    for (int i = 0; i < references.length; i++) {
      if (times[i].isBefore(start) || !times[i].isBefore(end)) {
        result.outsideCoverage++;
      } else {
        inside.add(references[i]);
      }
    }
    if (inside.length != found.length) {
      result.problems.add('$label: ${inside.length} references inside coverage but ${found.length} events found');
      return;
    }
    for (int i = 0; i < inside.length; i++) {
      final DateTime reference = DateTime.parse(inside[i]['utc'] as String);
      final CelestialEvent event = found[i];
      if (event.name != referenceName(inside[i])) {
        result.problems.add('$label: event ${event.name} at ${event.occurrenceUtc} where the reference has '
            '${referenceName(inside[i])} at $reference');
        continue;
      }
      final double difference = event.occurrenceUtc.difference(reference).inMicroseconds.abs() / 1e6;
      result.compared++;
      if (difference > result.largest) {
        result
          ..largest = difference
          ..largestName = '${event.name} $reference';
      }
      if (difference > tolerance) {
        result.problems.add('$label: ${event.name} differs by $difference s (limit $tolerance s) at $reference');
      }
    }
  }

  final List<Json> moon = (fixture['moonPhases'] as List<dynamic>).cast<Json>();
  final List<CelestialEvent> moonEvents = await const MoonPhaseFinder().find(kernel, start, end);
  await compare(
    label: 'Moon phases',
    references: moon,
    referenceName: (Json r) => r['phase'] as String,
    found: moonEvents.where((CelestialEvent e) => !e.occurrenceUtc.isBefore(_firstReference(moon))).toList(),
    tolerance: moonTolerance,
  );

  final List<Json> seasons = (fixture['seasons'] as List<dynamic>).cast<Json>();
  final List<CelestialEvent> seasonEvents = await const SeasonFinder().find(kernel, start, end);
  for (final String type in <String>['equinox', 'solstice']) {
    await compare(
      label: type == 'equinox' ? 'Equinoxes' : 'Solstices',
      references: seasons.where((Json r) => r['type'] == type).toList(),
      referenceName: (Json r) => r['name'] as String,
      found: seasonEvents
          .where((CelestialEvent e) => e.type.name == type && !e.occurrenceUtc.isBefore(_firstReference(seasons)))
          .toList(),
      tolerance: seasonTolerance,
    );
  }

  bool failed = false;
  for (final MapEntry<String, _Result> entry in results.entries) {
    final _Result r = entry.value;
    stdout.writeln('${entry.key}: compared ${r.compared}, largest difference '
        '${r.largest.toStringAsFixed(1)} s (${r.largestName}), '
        '${r.outsideCoverage} references outside coverage not compared');
    for (final String problem in r.problems) {
      stderr.writeln('FAIL: $problem');
      failed = true;
    }
  }
  exit(failed ? 1 : 0);
}

/// The earliest reference instant: events before it have no reference.
DateTime _firstReference(List<Json> references) =>
    DateTime.parse(references.first['utc'] as String).subtract(const Duration(days: 1));
