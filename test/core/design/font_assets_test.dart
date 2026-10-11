// Verifies the bundled fonts and their notices (docs/execution-readiness.md, Fonts):
// Inter is the unmodified v4.1 release with its OFL text bundled; Satoshi is
// declared but fetched by website/scripts/fetch-fonts.mjs --app, never committed.
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final String pubspec = File('pubspec.yaml').readAsStringSync();

  const Map<String, String> interHashes = <String, String>{
    'assets/fonts/Inter-Regular.ttf': '40d692fce188e4471e2b3cba937be967878f631ad3ebbbdcd587687c7ebe0c82',
    'assets/fonts/Inter-SemiBold.ttf': '78a843fade9d4612a5567302fb595b56976eb5fcebf4fea5a5912d638bafcde3',
  };

  test('Inter files are the unmodified release and are declared at 400 and 600', () {
    for (final MapEntry<String, String> font in interHashes.entries) {
      expect(sha256.convert(File(font.key).readAsBytesSync()).toString(), font.value, reason: font.key);
      expect(pubspec, contains('asset: ${font.key}'));
    }
    expect(pubspec, contains('family: Inter'));
    expect(RegExp(r'Inter-Regular\.ttf\s+weight: 400').hasMatch(pubspec), isTrue);
    expect(RegExp(r'Inter-SemiBold\.ttf\s+weight: 600').hasMatch(pubspec), isTrue);
  });

  test('the Inter licence ships with the app', () {
    expect(File('assets/fonts/Inter-OFL.txt').readAsStringSync(), contains('SIL Open Font License, Version 1.1'));
    expect(pubspec, contains('- assets/fonts/Inter-OFL.txt'));
    expect(File('lib/main.dart').readAsStringSync(), contains("'assets/fonts/Inter-OFL.txt'"));
  });

  test('Satoshi is declared but never committed', () {
    expect(pubspec, contains('family: Satoshi'));
    final ProcessResult tracked = Process.runSync('git', <String>['ls-files', 'assets/fonts']);
    expect((tracked.stdout as String).contains('Satoshi'), isFalse);
  });
}
