// Swiss Ephemeris (AGPL) was replaced by the bundled JPL DE442s chain
// (docs/astronomy-replacement.md). It must not come back through code or
// dependencies.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no Dart file imports Swiss Ephemeris', () {
    final RegExp swissImport = RegExp(r'''^\s*(import|export)\s+['"]package:sweph/''', multiLine: true);
    final List<String> leaked = <String>['lib', 'test', 'integration_test', 'scripts']
        .map(Directory.new)
        .where((Directory dir) => dir.existsSync())
        .expand((Directory dir) => dir.listSync(recursive: true))
        .whereType<File>()
        .where((File file) => file.path.endsWith('.dart'))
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
}
