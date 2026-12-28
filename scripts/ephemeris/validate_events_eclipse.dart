// Validate the lunar eclipse finder against the independent CSPICE reference and the NASA catalogue
// cross-check in docs/data/events-eclipse-reference.json.
//
// usage: dart run scripts/ephemeris/validate_events_eclipse.dart KERNEL FIXTURE
//
// Checks the kernel identity and that the fixture declared its limits before comparison, then
//   1. like-for-like: every reference eclipse against the finder (classification, greatest eclipse and
//      every contact within lunarLikeForLikeSeconds), failing on a missing or extra eclipse;
//   2. published: the catalogue's greatest eclipse (publishedGreatestSeconds), the contacts it implies
//      (greatest minus and plus half each phase duration, publishedContactSeconds), its magnitudes
//      (publishedMagnitude) and its type, compared with the finder; recorded as not run when the
//      fixture says the catalogue could not be read.
// Prints the largest differences and exits non-zero on any difference above its declared limit.
//
// The span is the fixture's whole reference span. Eclipses after the source's declared coverage
// (LeapSeconds.verifiedUntil) are compared too, as a check of the algorithm on more eclipses, and are
// counted separately: the app never lists them. The comparison is model agreement on one kernel and
// one convention, not an observation of the sky.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/events/data/finders/lunar_eclipse_finder.dart';
import 'package:crypto/crypto.dart';

typedef Json = Map<String, dynamic>;

const int _kernelBytes = 32701440;
const String _kernelSha256 = '54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c';

double _seconds(DateTime a, DateTime b) => a.difference(b).inMicroseconds / 1e6;

DateTime _utc(String value) => DateTime.parse(value);

LunarEclipseKind _kind(String name) => LunarEclipseKind.values.firstWhere((LunarEclipseKind k) => k.name == name);

Future<void> main(List<String> args) async {
  if (args.length != 2) {
    stderr.writeln('usage: validate_events_eclipse.dart KERNEL FIXTURE');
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
  final double likeForLike = (limits['lunarLikeForLikeSeconds'] as num).toDouble();
  final Json convention = fixture['convention'] as Json;
  stdout.writeln('Convention: ${convention['name']} (${convention['decision']}): '
      '${convention['penumbralRadius']}; ${convention['umbralRadius']}; k ${convention['moonRadiusEarthRadii']}');
  if ((convention['enlargement'] as num) != LunarEclipseFinder.enlargement ||
      (convention['moonRadiusEarthRadii'] as num) != LunarEclipseFinder.moonRadiusEarthRadii ||
      (convention['earthEquatorialRadiusKm'] as num) != LunarEclipseFinder.earthEquatorialRadiusKm ||
      (convention['sunRadiusKm'] as num) != LunarEclipseFinder.sunRadiusKm) {
    stderr.writeln('FAIL: the finder constants differ from the fixture convention');
    exit(1);
  }

  final Json span = (fixture['reference'] as Json)['span'] as Json;
  final DateTime start = _utc(span['startUtc'] as String);
  final DateTime end = _utc(span['endUtc'] as String);
  final List<LunarEclipse> found = await const LunarEclipseFinder().findEclipses(kernel, start, end);
  final List<Json> references = (fixture['lunarEclipses'] as List<dynamic>).cast<Json>();
  final List<String> problems = <String>[];
  final DateTime coverageEnd = LeapSeconds.verifiedUntil;

  // 1. Like for like.
  double largestGreatest = 0;
  double largestContact = 0;
  String largestName = '';
  int compared = 0;
  int insideCoverage = 0;
  final Map<LunarEclipse, Json> matched = <LunarEclipse, Json>{};
  final Set<int> used = <int>{};
  for (final Json reference in references) {
    final DateTime greatest = _utc(reference['greatestUtc'] as String);
    int best = -1;
    double bestDifference = double.infinity;
    for (int i = 0; i < found.length; i++) {
      final double difference = _seconds(found[i].greatestUtc, greatest).abs();
      if (difference < bestDifference) {
        bestDifference = difference;
        best = i;
      }
    }
    // Eclipses are months apart: a match further than a day is a miss.
    if (best < 0 || bestDifference > 86400) {
      problems.add('no eclipse found for the reference at $greatest');
      continue;
    }
    if (!used.add(best)) {
      problems.add('eclipse ${found[best].greatestUtc} matched two references');
      continue;
    }
    final LunarEclipse eclipse = found[best];
    matched[eclipse] = reference;
    compared++;
    if (greatest.isBefore(coverageEnd)) insideCoverage++;
    if (eclipse.kind != _kind(reference['type'] as String)) {
      problems.add('$greatest: type ${eclipse.kind.name}, reference ${reference['type']}');
    }
    if (bestDifference > largestGreatest) largestGreatest = bestDifference;
    if (bestDifference > likeForLike) {
      problems.add('$greatest: greatest eclipse differs by $bestDifference s (limit $likeForLike s)');
    }
    final Json referenceContacts = reference['contacts'] as Json;
    final Map<String, DateTime> foundContacts = <String, DateTime>{
      for (final (String name, DateTime time) in eclipse.contacts) name: time,
    };
    if (foundContacts.keys.toSet().difference(referenceContacts.keys.toSet()).isNotEmpty ||
        referenceContacts.keys.toSet().difference(foundContacts.keys.toSet()).isNotEmpty) {
      problems.add('$greatest: contacts ${foundContacts.keys.toList()} differ from the reference '
          '${referenceContacts.keys.toList()}');
      continue;
    }
    for (final MapEntry<String, DateTime> contact in foundContacts.entries) {
      final double difference = _seconds(contact.value, _utc(referenceContacts[contact.key] as String)).abs();
      if (difference > largestContact) {
        largestContact = difference;
        largestName = '${contact.key} of $greatest';
      }
      if (difference > likeForLike) {
        problems.add('$greatest: ${contact.key} differs by $difference s (limit $likeForLike s)');
      }
    }
  }
  for (int i = 0; i < found.length; i++) {
    if (!used.contains(i)) problems.add('extra eclipse at ${found[i].greatestUtc} with no reference');
  }
  stdout.writeln('Like for like: compared $compared eclipses ($insideCoverage inside the coverage that ends '
      '$coverageEnd), largest greatest-eclipse difference ${largestGreatest.toStringAsFixed(2)} s, '
      'largest contact difference ${largestContact.toStringAsFixed(2)} s ($largestName), '
      'limit ${likeForLike.toStringAsFixed(0)} s');

  // 2. Published.
  final Json published = fixture['published'] as Json;
  if (published['status'] != 'run') {
    stdout.writeln('Published cross-check: not run (${published['reason']})');
  } else {
    final Json publishedLimits = published['limits'] as Json;
    final double contactLimit = (publishedLimits['publishedContactSeconds'] as num).toDouble();
    final double greatestLimit = (publishedLimits['publishedGreatestSeconds'] as num).toDouble();
    final double magnitudeLimit = (publishedLimits['publishedMagnitude'] as num).toDouble();
    stdout.writeln('Published cross-check: ${published['source']}; credit: ${published['creditLine']}');
    double largestPublishedGreatest = 0;
    double largestPublishedContact = 0;
    double largestMagnitude = 0;
    int publishedCompared = 0;
    for (final Json entry in (published['eclipses'] as List<dynamic>).cast<Json>()) {
      final DateTime greatest = _utc(entry['greatestUtcAtAppOffset'] as String);
      LunarEclipse? eclipse;
      for (final LunarEclipse candidate in found) {
        if (_seconds(candidate.greatestUtc, greatest).abs() < 86400) eclipse = candidate;
      }
      if (eclipse == null) {
        problems.add('published row ${entry['catalogueNumber']} (${entry['date']}) has no eclipse in the finder');
        continue;
      }
      publishedCompared++;
      final double greatestDifference = _seconds(eclipse.greatestUtc, greatest).abs();
      if (greatestDifference > largestPublishedGreatest) largestPublishedGreatest = greatestDifference;
      if (greatestDifference > greatestLimit) {
        problems.add('${entry['date']}: greatest eclipse differs from the catalogue by $greatestDifference s '
            '(limit $greatestLimit s)');
      }
      final String publishedKind = switch (entry['type'] as String) {
        'N' => 'penumbral',
        'P' => 'partial',
        _ => 'total',
      };
      if (eclipse.kind.name != publishedKind) {
        problems.add('${entry['date']}: type ${eclipse.kind.name}, catalogue $publishedKind');
      }
      final Json impliedContacts = entry['contacts'] as Json;
      final Map<String, DateTime> foundContacts = <String, DateTime>{
        for (final (String name, DateTime time) in eclipse.contacts) name: time,
      };
      for (final MapEntry<String, dynamic> implied in impliedContacts.entries) {
        final DateTime? ours = foundContacts[implied.key];
        if (ours == null) {
          problems.add('${entry['date']}: the catalogue implies ${implied.key} and the finder has none');
          continue;
        }
        final double difference = _seconds(ours, _utc(implied.value as String)).abs();
        if (difference > largestPublishedContact) largestPublishedContact = difference;
        if (difference > contactLimit) {
          problems.add('${entry['date']}: ${implied.key} differs from the catalogue by $difference s '
              '(limit $contactLimit s)');
        }
      }
      for (final (String, double, double) magnitude in <(String, double, double)>[
        ('penumbral', eclipse.penumbralMagnitude, (entry['penumbralMagnitude'] as num).toDouble()),
        ('umbral', eclipse.umbralMagnitude, (entry['umbralMagnitude'] as num).toDouble()),
      ]) {
        final double difference = (magnitude.$2 - magnitude.$3).abs();
        if (difference > largestMagnitude) largestMagnitude = difference;
        if (difference > magnitudeLimit) {
          problems.add('${entry['date']}: ${magnitude.$1} magnitude differs from the catalogue by $difference '
              '(limit $magnitudeLimit)');
        }
      }
    }
    stdout.writeln('Published: compared $publishedCompared eclipses, largest greatest-eclipse difference '
        '${largestPublishedGreatest.toStringAsFixed(1)} s (limit ${greatestLimit.toStringAsFixed(0)} s), largest implied '
        'contact difference ${largestPublishedContact.toStringAsFixed(1)} s (limit ${contactLimit.toStringAsFixed(0)} s), '
        'largest magnitude difference ${largestMagnitude.toStringAsFixed(4)} (limit $magnitudeLimit)');
  }

  for (final String problem in problems) {
    stderr.writeln('FAIL: $problem');
  }
  exit(problems.isEmpty ? 0 : 1);
}
