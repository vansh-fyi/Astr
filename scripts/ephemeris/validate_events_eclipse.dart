// Validate the lunar and solar eclipse finders against the independent CSPICE reference and the NASA and
// USNO cross-checks in docs/data/events-eclipse-reference.json.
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
// Then the same for solar eclipses (the `solarEclipses` section, plan 19-21): every reference eclipse against
// the finder (type, signed gamma within solarGlobalGamma, greatest eclipse within solarGlobalGreatestSeconds,
// first and last penumbral contact within solarGlobalContactSeconds), failing on a missing or extra eclipse,
// then the NASA Five Millennium Catalog of Solar Eclipses (type, gamma within publishedGamma, greatest
// eclipse within publishedGreatestSeconds) and the USNO list (date and type), each recorded as not run when
// the fixture says it could not be read.
// Then the local circumstances of the solar eclipses (`solarEclipses.localCircumstances`, plan 19-34): at each
// of the fixture's three fixed public sites, every eclipse before the Earth-rotation end, the first, second,
// third and last contact within localContactSeconds, the maximum within localMaximumSeconds, the magnitude
// and the obscuration within localMagnitude and localObscuration; a site with no local eclipse must return no
// eclipse. Published local circumstances for 2026 to 2028 are not available (the USNO API ends in 2024) and
// are recorded as not run.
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
import 'package:astr/core/engine/ephemeris/topocentric.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart' show AstronomyCoverageLimit;
import 'package:astr/features/events/data/finders/lunar_eclipse_finder.dart';
import 'package:astr/features/events/data/finders/solar_eclipse_finder.dart';
import 'package:astr/features/events/data/solar_eclipse_local.dart';
import 'package:astr/features/events/domain/entities/celestial_event.dart';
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

  await _validateSolar(kernel, fixture, problems);
  await _validateLocal(kernel, fixture, problems);

  for (final String problem in problems) {
    stderr.writeln('FAIL: $problem');
  }
  exit(problems.isEmpty ? 0 : 1);
}

SolarEclipseKind _solarKind(String name) => SolarEclipseKind.values.firstWhere((SolarEclipseKind k) => k.name == name);

/// Solar eclipses: finder against the reference, the NASA catalogue and the USNO list.
Future<void> _validateSolar(SpkType2 kernel, Json fixture, List<String> problems) async {
  final Json? solar = fixture['solarEclipses'] as Json?;
  if (solar == null) {
    problems.add('the fixture has no solarEclipses section');
    return;
  }
  final Json limits = fixture['limits'] as Json;
  final double greatestLimit = (limits['solarGlobalGreatestSeconds'] as num).toDouble();
  final double contactLimit = (limits['solarGlobalContactSeconds'] as num).toDouble();
  final double gammaLimit = (limits['solarGlobalGamma'] as num).toDouble();
  final Json convention = solar['convention'] as Json;
  if ((convention['moonRadiusEarthRadii'] as num) != LunarEclipseFinder.moonRadiusEarthRadii ||
      (convention['earthEquatorialRadiusKm'] as num) != LunarEclipseFinder.earthEquatorialRadiusKm ||
      (convention['sunRadiusKm'] as num) != LunarEclipseFinder.sunRadiusKm) {
    problems.add('the solar finder constants differ from the fixture convention');
    return;
  }
  final Json span = solar['span'] as Json;
  final List<SolarEclipse> found =
      await const SolarEclipseFinder().findEclipses(kernel, _utc(span['startUtc'] as String), _utc(span['endUtc'] as String));
  final List<Json> references = (solar['eclipses'] as List<dynamic>).cast<Json>();
  final Set<int> used = <int>{};
  double largestGreatest = 0;
  double largestGamma = 0;
  double largestContact = 0;
  double widestHalf = 0;
  final Map<SolarEclipseKind, int> kinds = <SolarEclipseKind, int>{};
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
    if (best < 0 || bestDifference > 86400) {
      problems.add('no solar eclipse found for the reference at $greatest');
      continue;
    }
    if (!used.add(best)) {
      problems.add('solar eclipse ${found[best].greatestUtc} matched two references');
      continue;
    }
    final SolarEclipse eclipse = found[best];
    kinds[eclipse.kind] = (kinds[eclipse.kind] ?? 0) + 1;
    if (eclipse.kind != _solarKind(reference['type'] as String)) {
      problems.add('$greatest: solar type ${eclipse.kind.name}, reference ${reference['type']}');
    }
    if (bestDifference > largestGreatest) largestGreatest = bestDifference;
    if (bestDifference > greatestLimit) {
      problems.add('$greatest: solar greatest eclipse differs by $bestDifference s (limit $greatestLimit s)');
    }
    final double gammaDifference = (eclipse.gamma - (reference['gamma'] as num).toDouble()).abs();
    if (gammaDifference > largestGamma) largestGamma = gammaDifference;
    if (gammaDifference > gammaLimit) {
      problems.add('$greatest: solar gamma differs by $gammaDifference (limit $gammaLimit)');
    }
    for (final (String, DateTime, String) contact in <(String, DateTime, String)>[
      ('first penumbral contact', eclipse.firstPenumbralContactUtc, 'penumbralFirstContactUtc'),
      ('last penumbral contact', eclipse.lastPenumbralContactUtc, 'penumbralLastContactUtc'),
    ]) {
      final double difference = _seconds(contact.$2, _utc(reference[contact.$3] as String)).abs();
      if (difference > largestContact) largestContact = difference;
      if (difference > contactLimit) {
        problems.add('$greatest: ${contact.$1} differs by $difference s (limit $contactLimit s)');
      }
    }
    final double half =
        _seconds(eclipse.lastPenumbralContactUtc, eclipse.firstPenumbralContactUtc) / 2 / 3600;
    if (half > widestHalf) widestHalf = half;
  }
  for (int i = 0; i < found.length; i++) {
    if (!used.contains(i)) problems.add('extra solar eclipse at ${found[i].greatestUtc} with no reference');
  }
  if (widestHalf * 3600 >= const SolarEclipseFinder().windowMargin.inSeconds) {
    problems.add('a penumbral half-span of $widestHalf h reaches the finder window margin');
  }
  stdout.writeln('Solar like for like: compared ${references.length} eclipses '
      '(${kinds.entries.map((MapEntry<SolarEclipseKind, int> e) => '${e.value} ${e.key.name}').join(', ')}), '
      'largest greatest-eclipse difference ${largestGreatest.toStringAsFixed(2)} s '
      '(limit ${greatestLimit.toStringAsFixed(0)} s), largest gamma difference ${largestGamma.toStringAsFixed(5)} '
      '(limit $gammaLimit), largest penumbral contact difference ${largestContact.toStringAsFixed(2)} s '
      '(limit ${contactLimit.toStringAsFixed(0)} s), widest penumbral half-span ${widestHalf.toStringAsFixed(2)} h');

  final Json published = solar['published'] as Json;
  final Json publishedLimits = published['limits'] as Json;
  final double publishedGreatest = (publishedLimits['publishedGreatestSeconds'] as num).toDouble();
  final double publishedGamma = (publishedLimits['publishedGamma'] as num).toDouble();
  SolarEclipse? nearest(DateTime instant) {
    SolarEclipse? match;
    for (final SolarEclipse candidate in found) {
      if (_seconds(candidate.greatestUtc, instant).abs() < 86400) match = candidate;
    }
    return match;
  }

  final Json nasa = published['nasa'] as Json;
  if (nasa['status'] != 'run') {
    stdout.writeln('Solar NASA catalogue: not run (${nasa['reason']})');
  } else {
    double worstGreatest = 0;
    double worstGamma = 0;
    int compared = 0;
    for (final Json entry in (nasa['eclipses'] as List<dynamic>).cast<Json>()) {
      final DateTime at = _utc(entry['greatestUtcAtAppOffset'] as String);
      final SolarEclipse? eclipse = nearest(at);
      if (eclipse == null) {
        problems.add('NASA solar row ${entry['catalogueNumber']} (${entry['date']}) has no eclipse in the finder');
        continue;
      }
      compared++;
      final double greatestDifference = _seconds(eclipse.greatestUtc, at).abs();
      final double gammaDifference = (eclipse.gamma - (entry['gamma'] as num).toDouble()).abs();
      if (greatestDifference > worstGreatest) worstGreatest = greatestDifference;
      if (gammaDifference > worstGamma) worstGamma = gammaDifference;
      if (eclipse.kind.name != entry['type']) {
        problems.add('${entry['date']}: solar type ${eclipse.kind.name}, NASA ${entry['type']}');
      }
      if (greatestDifference > publishedGreatest) {
        problems.add('${entry['date']}: solar greatest eclipse differs from NASA by $greatestDifference s '
            '(limit $publishedGreatest s)');
      }
      if (gammaDifference > publishedGamma) {
        problems.add('${entry['date']}: solar gamma differs from NASA by $gammaDifference (limit $publishedGamma)');
      }
    }
    for (final Object? missing in nasa['referenceEclipsesWithoutRow'] as List<dynamic>) {
      problems.add('reference solar eclipse $missing has no NASA row');
    }
    stdout.writeln('Solar NASA catalogue: ${nasa['source']}; credit: ${nasa['creditLine']}; compared $compared eclipses, '
        'largest greatest-eclipse difference ${worstGreatest.toStringAsFixed(1)} s '
        '(limit ${publishedGreatest.toStringAsFixed(0)} s), largest gamma difference ${worstGamma.toStringAsFixed(5)} '
        '(limit $publishedGamma)');
  }

  final Json usno = published['usno'] as Json;
  if (usno['status'] != 'run') {
    stdout.writeln('Solar USNO list: not run (${usno['reason']})');
  } else {
    int compared = 0;
    for (final Json entry in (usno['eclipses'] as List<dynamic>).cast<Json>()) {
      final DateTime day = DateTime.utc(entry['year'] as int, entry['month'] as int, entry['day'] as int, 12);
      final SolarEclipse? eclipse = nearest(day);
      if (eclipse == null) {
        problems.add('USNO lists ${entry['event']} and the finder has no eclipse that day');
        continue;
      }
      compared++;
      final String finderDay = eclipse.greatestUtc.toIso8601String().substring(0, 10);
      final String listedDay = '${entry['year']}-${(entry['month'] as int).toString().padLeft(2, '0')}-'
          '${(entry['day'] as int).toString().padLeft(2, '0')}';
      if (finderDay != listedDay) problems.add('USNO ${entry['event']}: the finder has $finderDay');
      if (eclipse.kind.name != entry['type']) {
        problems.add('USNO ${entry['event']}: the finder has ${eclipse.kind.name}');
      }
    }
    for (final Object? missing in usno['referenceEclipsesNotListed'] as List<dynamic>) {
      problems.add('reference solar eclipse $missing is not in the USNO list');
    }
    stdout.writeln('Solar USNO list: ${usno['source']}; compared $compared eclipses by date and type '
        '(${usno['note']})');
  }
}

/// Local circumstances at the fixture's fixed public sites against the CSPICE and ERFA reference.
Future<void> _validateLocal(SpkType2 kernel, Json fixture, List<String> problems) async {
  final Json solar = fixture['solarEclipses'] as Json;
  final Json? local = solar['localCircumstances'] as Json?;
  if (local == null) {
    problems.add('the fixture has no solarEclipses.localCircumstances section');
    return;
  }
  final Json limits = fixture['limits'] as Json;
  final double contactLimit = (limits['localContactSeconds'] as num).toDouble();
  final double maximumLimit = (limits['localMaximumSeconds'] as num).toDouble();
  final double magnitudeLimit = (limits['localMagnitude'] as num).toDouble();
  final double obscurationLimit = (limits['localObscuration'] as num).toDouble();
  // The fixture's declared Earth-rotation end (a test asserts it equals JplOperationCoverage.rotationEndUtc, which
  // a plain `dart run` cannot import).
  final DateTime rotationEnd = _utc(local['rotationEndUtc'] as String);
  final Json span = solar['span'] as Json;
  final List<CelestialEvent> events = await const SolarEclipseFinder()
      .find(kernel, _utc(span['startUtc'] as String), _utc(span['endUtc'] as String));
  final Map<String, ObservingSite> sites = <String, ObservingSite>{
    for (final Json site in (local['sites'] as List<dynamic>).cast<Json>())
      site['name'] as String: ObservingSite(
        latitudeDegrees: (site['latitudeDegrees'] as num).toDouble(),
        longitudeDegrees: (site['longitudeDegrees'] as num).toDouble(),
        ellipsoidHeightMetres: (site['heightMetres'] as num).toDouble(),
        equatorialRadiusKm: 6378.137,
        flattening: 1 / 298.257223563,
      ),
  };
  double worstContact = 0;
  double worstMaximum = 0;
  double worstMagnitude = 0;
  double worstObscuration = 0;
  int visible = 0;
  int absent = 0;
  for (final Json c in (local['cases'] as List<dynamic>).cast<Json>()) {
    final String name = '${c['site']} ${c['greatestUtc']}';
    final DateTime greatest = _utc(c['greatestUtc'] as String);
    CelestialEvent? event;
    for (final CelestialEvent e in events) {
      if (_seconds(e.occurrenceUtc, greatest).abs() < 30) event = e;
    }
    if (event == null) {
      problems.add('$name: the finder has no eclipse');
      continue;
    }
    final SolarEclipseLocalOutcome outcome = solarEclipseLocal(kernel, event, sites[c['site'] as String]!,
        timeLimit: (DateTime from, DateTime to) => to.isBefore(rotationEnd) ? null : AstronomyCoverageLimit.earthRotation);
    if (c['visible'] == false) {
      absent++;
      if (outcome is! SolarEclipseLocalAbsent) problems.add('$name: reference has no local eclipse, the app has one');
      continue;
    }
    if (outcome is! SolarEclipseLocalFound) {
      problems.add('$name: reference has a local eclipse, the app says ${outcome.runtimeType}');
      continue;
    }
    visible++;
    final SolarEclipseLocal app = outcome.local;
    void contact(String label, DateTime? actual, String? expected, double limit, {bool maximum = false}) {
      if (expected == null) {
        if (actual != null) problems.add('$name: $label exists in the app only');
        return;
      }
      if (actual == null) {
        problems.add('$name: $label is missing in the app');
        return;
      }
      final double difference = _seconds(actual, _utc(expected)).abs();
      if (maximum) {
        if (difference > worstMaximum) worstMaximum = difference;
      } else if (difference > worstContact) {
        worstContact = difference;
      }
      if (difference > limit) problems.add('$name: $label differs by $difference s (limit $limit s)');
    }

    contact('C1', app.firstContactUtc, c['firstContactUtc'] as String?, contactLimit);
    contact('C2', app.secondContactUtc, c['secondContactUtc'] as String?, contactLimit);
    contact('maximum', app.maximumUtc, c['maximumUtc'] as String?, maximumLimit, maximum: true);
    contact('C3', app.thirdContactUtc, c['thirdContactUtc'] as String?, contactLimit);
    contact('C4', app.lastContactUtc, c['lastContactUtc'] as String?, contactLimit);
    final double magnitude = (app.magnitude - (c['magnitude'] as num)).abs();
    final double obscuration = (app.obscuration - (c['obscuration'] as num)).abs();
    if (magnitude > worstMagnitude) worstMagnitude = magnitude;
    if (obscuration > worstObscuration) worstObscuration = obscuration;
    if (magnitude > magnitudeLimit) problems.add('$name: magnitude differs by $magnitude (limit $magnitudeLimit)');
    if (obscuration > obscurationLimit) {
      problems.add('$name: obscuration differs by $obscuration (limit $obscurationLimit)');
    }
  }
  stdout
    ..writeln('Solar local circumstances: compared $visible visible cases and $absent sites with no eclipse at '
      '${sites.length} fixed public sites; largest contact difference ${worstContact.toStringAsFixed(3)} s '
      '(limit ${contactLimit.toStringAsFixed(0)} s), maximum ${worstMaximum.toStringAsFixed(3)} s '
      '(limit ${maximumLimit.toStringAsFixed(0)} s), magnitude ${worstMagnitude.toStringAsFixed(6)} '
      '(limit $magnitudeLimit), obscuration ${worstObscuration.toStringAsFixed(6)} (limit $obscurationLimit)')
    ..writeln('Solar local published circumstances: not run (${(local['published'] as Json)['reason']})');
}
