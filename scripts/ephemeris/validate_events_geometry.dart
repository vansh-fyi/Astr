// Validate the planet-geometry event finders (oppositions, greatest
// elongations, conjunctions) against the
// independent CSPICE reference in docs/data/events-geometry-reference.json.
//
// usage: dart run scripts/ephemeris/validate_events_geometry.dart KERNEL FIXTURE
//
// Checks the kernel identity and that the fixture declared its limits before
// comparison, then for each type prints the largest difference between the
// finder's time and the reference. Exits non-zero when any difference is above
// the declared limit, or when a reference inside coverage has no event or an
// event has no reference. Reference events outside the source's declared
// coverage (2000-01-01 to the leap-second verified limit) are counted, not
// compared. The comparison is model agreement on one kernel, not an
// observation.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/events/data/finders/conjunction_finder.dart';
import 'package:astr/features/events/data/finders/elongation_finder.dart';
import 'package:astr/features/events/data/finders/opposition_finder.dart';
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
    stderr.writeln('usage: validate_events_geometry.dart KERNEL FIXTURE');
    exit(64);
  }
  final Json fixture = jsonDecode(File(args[1]).readAsStringSync()) as Json;
  final Uint8List bytes = File(args[0]).readAsBytesSync();
  if (bytes.length != _kernelBytes || sha256.convert(bytes).toString() != _kernelSha256) {
    stderr.writeln('Kernel identity mismatch');
    exit(65);
  }
  final SpkType2 kernel = SpkType2(bytes);
  final Json limits = fixture['limits'] as Json;
  if (limits['declaredBeforeComparison'] != true) {
    stderr.writeln('The fixture does not declare its limits before comparison');
    exit(65);
  }
  final Json span = (fixture['reference'] as Json)['span'] as Json;
  final DateTime spanStart = DateTime.parse(span['startUtc'] as String);
  final DateTime start = spanStart.isAfter(DateTime.utc(2000)) ? spanStart : DateTime.utc(2000);
  final DateTime end = LeapSeconds.verifiedUntil;
  final Map<String, _Result> results = <String, _Result>{};

  /// Matches every reference to the nearest found event of the same body and
  /// every found event to exactly one reference.
  void compare({
    required String label,
    required List<Json> references,
    required String Function(Json) bodyOf,
    required String Function(CelestialEvent) foundBodyOf,
    required List<CelestialEvent> found,
    required double limit,
  }) {
    final _Result result = results.putIfAbsent(label, _Result.new);
    final List<Json> inside = <Json>[];
    for (final Json reference in references) {
      final DateTime time = DateTime.parse(reference['utc'] as String);
      if (time.isBefore(start) || !time.isBefore(end)) {
        result.outsideCoverage++;
      } else {
        inside.add(reference);
      }
    }
    final Set<int> used = <int>{};
    for (final Json reference in inside) {
      final DateTime time = DateTime.parse(reference['utc'] as String);
      int best = -1;
      double bestDifference = double.infinity;
      for (int i = 0; i < found.length; i++) {
        if (foundBodyOf(found[i]) != bodyOf(reference)) continue;
        final double difference = found[i].occurrenceUtc.difference(time).inMicroseconds.abs() / 1e6;
        if (difference < bestDifference) {
          bestDifference = difference;
          best = i;
        }
      }
      // Events of one body are months apart: a match further than a day is a miss.
      if (best < 0 || bestDifference > 86400) {
        result.problems.add('$label: no event for ${bodyOf(reference)} at $time');
        continue;
      }
      if (!used.add(best)) {
        result.problems.add('$label: event ${found[best].id} matched two references');
        continue;
      }
      result.compared++;
      if (bestDifference > result.largest) {
        result
          ..largest = bestDifference
          ..largestName = '${bodyOf(reference)} $time';
      }
      if (bestDifference > limit) {
        result.problems.add('$label: ${found[best].name} differs by $bestDifference s (limit $limit s) at $time');
      }
    }
    for (int i = 0; i < found.length; i++) {
      if (!used.contains(i)) {
        result.problems.add('$label: extra event ${found[i].id} with no reference');
      }
    }
  }

  final List<CelestialEvent> oppositions = await const OppositionFinder().find(kernel, start, end);
  compare(
    label: 'Oppositions',
    references: (fixture['oppositions'] as List<dynamic>).cast<Json>(),
    bodyOf: (Json r) => r['planet'] as String,
    foundBodyOf: (CelestialEvent e) => e.name.split(' ').first,
    found: oppositions,
    limit: (limits['oppositionLikeForLikeSeconds'] as num).toDouble(),
  );

  final List<CelestialEvent> elongations = await const GreatestElongationFinder().find(kernel, start, end);
  compare(
    label: 'Greatest elongations',
    references: <Json>[
      for (final Json r in (fixture['elongations'] as List<dynamic>).cast<Json>())
        // The side is part of the identity: eastern and western alternate per planet.
        <String, dynamic>{'utc': r['utc'], 'planet': '${r['planet']} ${r['side']}'},
    ],
    bodyOf: (Json r) => r['planet'] as String,
    foundBodyOf: (CelestialEvent e) {
      final List<String> words = e.name.split(' ');
      return '${words.first} ${words[3]}';
    },
    found: elongations,
    limit: (limits['elongationLikeForLikeSeconds'] as num).toDouble(),
  );

  // Conjunctions (owner decision OQ-5, equal ecliptic longitude, geocentric).
  // A Moon pair and a planet pair have their own declared limits, the second
  // longer because a planet pair's relative motion is slow: an arcsecond of
  // frame difference is minutes of time.
  final Json convention = fixture['conjunctionConvention'] as Json;
  final List<Json> conjunctionReferences = (fixture['conjunctions'] as List<dynamic>).cast<Json>();
  final List<CelestialEvent> conjunctions = await const ConjunctionFinder().find(kernel, start, end);
  bool isMoonPair(CelestialEvent e) => e.name.startsWith('Moon ');
  stdout.writeln('Conjunction convention: ${convention['name']} (${convention['decision']}), '
      'qualifying separation ${convention['qualifyingSeparationDegrees']}');
  for (final (String label, String pairClass, String limitKey, bool Function(CelestialEvent) isClass) in <(
    String,
    String,
    String,
    bool Function(CelestialEvent)
  )>[
    ('Moon conjunctions', 'moon', 'moonPairLikeForLikeSeconds', isMoonPair),
    ('Planet conjunctions', 'planet', 'planetPairLikeForLikeSeconds', (CelestialEvent e) => !isMoonPair(e)),
  ]) {
    compare(
      label: label,
      references: <Json>[
        for (final Json r in conjunctionReferences)
          if (r['class'] == pairClass) <String, dynamic>{'utc': r['utc'], 'planet': '${r['first']} and ${r['second']}'},
      ],
      bodyOf: (Json r) => r['planet'] as String,
      foundBodyOf: (CelestialEvent e) => e.name.replaceFirst(' conjunction', ''),
      found: conjunctions.where(isClass).toList(),
      limit: (limits[limitKey] as num).toDouble(),
    );
  }

  bool failed = false;
  // The Horizons spot check: a different convention (annual aberration), with
  // its own declared limit. The comparison is the Horizons estimate minus the
  // CSPICE estimate from the same estimator at the same instants.
  final Json spot = fixture['horizonsSpotCheck'] as Json;
  final double spotLimit = (limits['publishedConventionSeconds'] as num).toDouble();
  for (final Json event in (spot['events'] as List<dynamic>).cast<Json>()) {
    final String name = '${event['planet']} ${event['type']} ${event['referenceUtc']}';
    if (event['status'] != 'run') {
      stdout.writeln('Horizons spot check: $name not run (${event['reason']})');
      continue;
    }
    final double difference = (event['horizonsMinusCspiceSeconds'] as num).toDouble();
    final bool within = difference.abs() <= spotLimit;
    stdout.writeln('Horizons spot check: $name differs by ${difference.toStringAsFixed(1)} s '
        '(limit ${spotLimit.toStringAsFixed(0)} s)${within ? '' : ' EXCEEDS'}');
    if (!within) {
      stderr.writeln('FAIL: Horizons spot check $name differs by $difference s (limit $spotLimit s)');
      failed = true;
    }
  }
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
