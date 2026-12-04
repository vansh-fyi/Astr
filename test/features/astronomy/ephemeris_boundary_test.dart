// Swiss Ephemeris (AGPL) was replaced by the bundled JPL DE442s chain
// (docs/astronomy-replacement.md). It must not come back through code or
// dependencies. Since 11-07 the one typed observing interface is the only
// observing entry: the coordinate-only methods that answered with raw maps,
// raw curves or untyped nights must not return either, and the bundled
// kernel identity and target mapping stay as qualified.
import 'dart:io';

import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every Dart file under the app, test, integration and script folders.
Iterable<File> _dartFiles() => <String>['lib', 'test', 'integration_test', 'scripts']
    .map(Directory.new)
    .where((Directory dir) => dir.existsSync())
    .expand((Directory dir) => dir.listSync(recursive: true))
    .whereType<File>()
    .where((File file) => file.path.endsWith('.dart'));

void main() {
  test('no Dart file imports Swiss Ephemeris', () {
    final RegExp swissImport = RegExp(r'''^\s*(import|export)\s+['"]package:sweph/''', multiLine: true);
    final List<String> leaked = _dartFiles()
        .where((File file) => swissImport.hasMatch(file.readAsStringSync()))
        .map((File file) => file.path)
        .toList();
    expect(leaked, isEmpty);
  });

  test('sweph is not a dependency', () {
    expect(File('pubspec.yaml').readAsStringSync(), isNot(contains('sweph')));
    // The lockfile is git-ignored; check it when a resolve has produced one.
    final File lock = File('pubspec.lock');
    if (lock.existsSync()) expect(lock.readAsStringSync(), isNot(contains('sweph')));
  });

  test('no Dart file declares or calls a retired coordinate-only observing method', () {
    // The site-insensitive entries removed in 11-07. Each answered without a
    // typed outcome, so an unsupported date or a failure could read as an
    // absent event, an empty curve or a thrown error.
    final RegExp retired = RegExp(
        r'\b(calculateRiseSetTransit|calculateAltitudeTrajectory|calculateFixedObjectTrajectory'
        r'|calculateMoonTrajectory|getObservingNight|observingNightFor|getMoonPhase)\s*\(');
    final List<String> callers = <String>[
      for (final File file in _dartFiles())
        for (final RegExpMatch match in retired.allMatches(file.readAsStringSync())) '${file.path}: ${match[1]}',
    ];
    expect(callers, isEmpty);
  });

  test('the bundled kernel keeps its qualified identity and target mapping', () {
    expect(BundledKernel.asset, 'assets/ephemeris/de442s.bsp');
    expect(BundledKernel.sha256, '54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c');
    expect(BundledKernel.bytes, 32701440);
    expect(File(BundledKernel.asset).lengthSync(), BundledKernel.bytes);
    expect(File('pubspec.yaml').readAsStringSync(), contains('- ${BundledKernel.asset}'));
    // Mars to Pluto are their system barycentres; DE442s holds no centres.
    expect(<CelestialBody, int>{for (final CelestialBody body in CelestialBody.values) body: JplObservingEphemeris.naifId(body)},
        <CelestialBody, int>{
          CelestialBody.sun: 10,
          CelestialBody.moon: 301,
          CelestialBody.mercury: 199,
          CelestialBody.venus: 299,
          CelestialBody.mars: 4,
          CelestialBody.jupiter: 5,
          CelestialBody.saturn: 6,
          CelestialBody.uranus: 7,
          CelestialBody.neptune: 8,
          CelestialBody.pluto: 9,
        });
  });
}
