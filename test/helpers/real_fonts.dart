// Loads the app's own Satoshi and Inter files for a widget test.
//
// The default test font draws every letter as wide as it is high, so a label
// such as MOONRISE measures about half as wide again as it does in Satoshi
// Medium. A test that asserts a form, a rectangle or a label on one line has to
// measure with the faces the phone draws, or it decides differently from the
// app. Loaded faces stay for the rest of the test file, so a file puts the
// tests that need them after the ones that do not.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';

/// The files each family needs, under `assets/fonts`.
const Map<String, List<String>> _kFiles = <String, List<String>>{
  'Inter': <String>['Inter-Regular', 'Inter-SemiBold'],
  'Satoshi': <String>['Satoshi-Bold', 'Satoshi-Light', 'Satoshi-Medium', 'Satoshi-Regular'],
};

/// Loads the app's Inter and Satoshi files. Call it before the first
/// `pumpWidget` of a test that asserts a form, a rectangle or a one-line label.
///
/// The files are git-ignored (Satoshi's licence forbids redistributing them).
/// A missing file fails the test with the command that fetches them; the test
/// is never skipped.
Future<void> loadRealFonts(WidgetTester tester) async {
  for (final MapEntry<String, List<String>> family in _kFiles.entries) {
    for (final String file in family.value) {
      if (!File('assets/fonts/$file.ttf').existsSync()) {
        fail('assets/fonts/$file.ttf is missing. Fetch the fonts with '
            '`node website/scripts/fetch-fonts.mjs --app` and never commit them.');
      }
    }
  }
  await tester.runAsync(() async {
    for (final MapEntry<String, List<String>> family in _kFiles.entries) {
      final FontLoader loader = FontLoader(family.key);
      for (final String file in family.value) {
        loader.addFont(Future<ByteData>.value(ByteData.sublistView(File('assets/fonts/$file.ttf').readAsBytesSync())));
      }
      await loader.load();
    }
  });
}
