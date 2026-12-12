// The words the AURORA cell, its statement pill and its info dialog use (Phase 14.1, D-24, D-25, D-31,
// D-32, D-33): the four level words and the integer Kp, the blocker notes and the unavailable notes in
// short plain words, the fixed NOAA credit, and the honest limits. Pure, offline, no percent anywhere.
import 'dart:io';

import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/utils/astr_aurora_model.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/dashboard/domain/entities/space_weather.dart';
import 'package:astr/features/dashboard/presentation/providers/space_weather_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/aurora_words.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

void main() {
  setUpAll(tz_data.initializeTimeZones);

  // Tromso is UTC+1 in December.
  const GeoLocation tromso = GeoLocation(latitude: 69.65, longitude: 18.96);
  final DateTime selected = DateTime.utc(2026, 12, 12, 20);

  AuroraReading reading({
    double kp = 4.67,
    AuroraLevel level = AuroraLevel.possible,
    AuroraBlocker blocker = AuroraBlocker.none,
    KpStatus status = KpStatus.predicted,
    DateTime? binStart,
  }) =>
      AuroraReading(
        binStart: binStart ?? DateTime.utc(2026, 12, 12, 18),
        kp: kp,
        status: status,
        level: level,
        blocker: blocker,
        fetchedAt: DateTime.utc(2026, 12, 12, 6),
      );

  CurrentInput<AuroraReading> ready(AuroraReading r) => CurrentInput<AuroraReading>.ready(null, r);
  CurrentInput<AuroraReading> failed(Object? error) => CurrentInput<AuroraReading>.failed(null, error);

  group('value and detail', () {
    test('the four level words are the only words', () {
      expect(AuroraWords.value(reading(level: AuroraLevel.likely)), 'Likely');
      expect(AuroraWords.value(reading()), 'Possible');
      expect(AuroraWords.value(reading(level: AuroraLevel.unlikely)), 'Unlikely');
      expect(AuroraWords.value(reading(level: AuroraLevel.veryUnlikely)), 'Very unlikely');
    });

    test('the detail is the integer Kp, rounded half up from the thirds', () {
      expect(AuroraWords.detail(reading()), 'Kp 5');
      expect(AuroraWords.detail(reading(kp: 4.33)), 'Kp 4');
      expect(AuroraWords.detail(reading(kp: 4.5)), 'Kp 5');
      expect(AuroraWords.detail(reading(kp: 0)), 'Kp 0');
      expect(AuroraWords.detail(reading(kp: 9)), 'Kp 9');
    });

    test('the blocker never changes the value or the detail', () {
      final String value = AuroraWords.value(reading());
      final String detail = AuroraWords.detail(reading());
      for (final AuroraBlocker b in AuroraBlocker.values) {
        expect(AuroraWords.value(reading(blocker: b)), value);
        expect(AuroraWords.detail(reading(blocker: b)), detail);
      }
    });
  });

  group('statement', () {
    test('each blocker has its own short words, and none says nothing', () {
      expect(AuroraWords.statement(ready(reading()))?.text, isNull);
      expect(AuroraWords.statement(ready(reading(blocker: AuroraBlocker.daylight)))?.text, 'Daylight hides it');
      expect(AuroraWords.statement(ready(reading(blocker: AuroraBlocker.cloud)))?.text, 'Cloud covers it');
      expect(AuroraWords.statement(ready(reading(blocker: AuroraBlocker.moon)))?.text, 'Bright Moon dims it');
      expect(AuroraWords.statement(ready(reading(blocker: AuroraBlocker.zone)))?.text, 'City lights dim it');
    });

    test('a blocker is a note on a reading and never offers Retry', () {
      for (final AuroraBlocker b in AuroraBlocker.values.where((AuroraBlocker b) => b != AuroraBlocker.none)) {
        expect(AuroraWords.statement(ready(reading(blocker: b)))!.canRetry, isFalse);
      }
    });

    test('a recoverable failure says space weather is not available and offers Retry', () {
      final AuroraStatement? s = AuroraWords.statement(failed(const AuroraUnavailableFailure()));
      expect(s!.text, 'Space weather not available');
      expect(s.canRetry, isTrue);
    });

    test('an hour past the coverage says so and never offers Retry', () {
      final AuroraStatement? s =
          AuroraWords.statement(failed(const AuroraUnavailableFailure(unsupported: true, retryable: false, beyondCoverage: true)));
      expect(s!.text, 'No space weather that far ahead');
      expect(s.canRetry, isFalse);
    });

    test('an hour before the coverage is not "ahead" and never offers Retry', () {
      final AuroraStatement? s =
          AuroraWords.statement(failed(const AuroraUnavailableFailure(unsupported: true, retryable: false)));
      expect(s!.text, 'Space weather not available');
      expect(s.canRetry, isFalse);
    });

    test('any other error is the plain unavailable words with Retry', () {
      final AuroraStatement? s = AuroraWords.statement(failed(StateError('boom')));
      expect(s!.text, 'Space weather not available');
      expect(s.canRetry, isTrue);
    });

    test('loading says nothing', () {
      expect(AuroraWords.statement(const CurrentInput<AuroraReading>.pending(null)), isNull);
    });
  });

  group('about and credit', () {
    test('the credit is the fixed sentence', () {
      expect(
          AuroraWords.creditText,
          "Space weather data: NOAA Space Weather Prediction Center (spaceweather.gov). The aurora chance is Astr's own "
          'estimate based on NOAA SWPC data. It is not a NOAA product and NOAA does not endorse it.');
      expect(AuroraWords.creditText, contains('not a NOAA product'));
      expect(AuroraWords.creditText, contains('does not endorse it'));
    });

    test('the dialog says whether the bin is observed, estimated or forecast', () {
      expect(AuroraWords.aboutText(reading(status: KpStatus.observed), tromso, selectedDate: selected), contains('observed'));
      expect(AuroraWords.aboutText(reading(status: KpStatus.estimated), tromso, selectedDate: selected), contains('estimated'));
      expect(AuroraWords.aboutText(reading(), tromso, selectedDate: selected), contains('forecast'));
    });

    test('the bin is valid in the place zone, not UTC: 18:00 to 21:00 UTC is 19:00 to 22:00 in Tromso', () {
      expect(AuroraWords.aboutText(reading(), tromso, selectedDate: selected), contains('19:00 to 22:00'));
      expect(AuroraWords.aboutText(reading(), tromso, selectedDate: selected), isNot(contains('18:00')));
    });

    test('a bin that crosses local midnight ends on the next hour clock', () {
      expect(AuroraWords.aboutText(reading(binStart: DateTime.utc(2026, 12, 12, 21)), tromso, selectedDate: selected),
          contains('22:00 to 01:00'));
    });

    test('a bin on another local date than the selected one carries its date', () {
      expect(
          AuroraWords.aboutText(reading(binStart: DateTime.utc(2026, 12, 13, 3)), tromso, selectedDate: selected),
          contains('13 Dec, 04:00 to 07:00'));
    });

    test('the honest limits are in the text and nothing promises a sighting', () {
      final String text = AuroraWords.aboutText(reading(), tromso, selectedDate: selected);
      expect(text, contains('can be wrong'));
      expect(text, contains('short'));
      expect(text, contains('approximate'));
      for (final String banned in <String>['guarantee', 'will see', 'certain']) {
        expect(text.toLowerCase(), isNot(contains(banned)));
      }
    });

    test('the unavailable dialog explains why in plain words', () {
      expect(AuroraWords.unavailableAboutText(beyondCoverage: false), contains('not available'));
      expect(AuroraWords.unavailableAboutText(beyondCoverage: true), contains('three days'));
    });
  });

  test('no produced string carries a percent sign or the word probability', () {
    final List<String> produced = <String>[AuroraWords.creditText];
    for (final AuroraLevel level in AuroraLevel.values) {
      for (final AuroraBlocker blocker in AuroraBlocker.values) {
        for (final KpStatus status in KpStatus.values) {
          final AuroraReading r = reading(level: level, blocker: blocker, status: status);
          produced
            ..add(AuroraWords.value(r))
            ..add(AuroraWords.detail(r))
            ..add(AuroraWords.aboutText(r, tromso, selectedDate: selected));
          final AuroraStatement? s = AuroraWords.statement(ready(r));
          if (s != null) produced.add(s.text);
        }
      }
    }
    for (final bool ahead in <bool>[true, false]) {
      produced
        ..add(AuroraWords.unavailableAboutText(beyondCoverage: ahead))
        ..add(AuroraWords.statement(failed(AuroraUnavailableFailure(unsupported: true, retryable: false, beyondCoverage: ahead)))!.text);
    }
    produced.add(AuroraWords.statement(failed(const AuroraUnavailableFailure()))!.text);
    for (final String text in produced) {
      expect(text, isNot(contains('%')), reason: text);
      expect(text.toLowerCase(), isNot(contains('probab')), reason: text);
    }
  });

  test('the words file imports neither the sky model nor the verdict (D-34)', () {
    final List<String> imports = File('lib/features/dashboard/presentation/widgets/aurora_words.dart')
        .readAsLinesSync()
        .where((String l) => l.trimLeft().startsWith('import ') || l.trimLeft().startsWith('export '))
        .toList();
    expect(imports, isNotEmpty);
    for (final String line in imports) {
      expect(line, isNot(contains('astr_sky_model')));
      expect(line, isNot(contains('sky_verdict')));
    }
  });
}
