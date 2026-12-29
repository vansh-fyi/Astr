// The words and the foot the screens share for air quality (AIR-04, AIR-05, D-02 to D-05):
// updated and valid labels in the observed place's zone, the haze detail, the one
// statement under the Atmospherics readouts, and the cloud bar's AQI foot per state.
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/utils/astr_sky_model.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/dashboard/presentation/providers/air_quality_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/air_quality_words.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

void main() {
  setUpAll(tz_data.initializeTimeZones);

  const GeoLocation london = GeoLocation(latitude: 51.5, longitude: 0);
  // A half-hour zone: India is UTC+5:30 all year.
  const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);
  final DateTime now = DateTime.utc(2025, 1, 5, 10);
  // Fetched 5 hours ago: outside the 3 hour fresh window, so a refresh can make a request.
  final DateTime old = DateTime.utc(2025, 1, 5, 5);

  AirQualityReading reading({int? aqi = 42, double? aod = 0.1, bool stale = false, DateTime? fetchedAt}) =>
      AirQualityReading(
        hourStart: DateTime.utc(2025, 1, 5, 21),
        usAqi: aqi,
        aod550: aod,
        fetchedAt: fetchedAt ?? DateTime.utc(2025, 1, 5, 9),
        stale: stale,
      );

  CurrentInput<AirQualityReading> ready(AirQualityReading r) => CurrentInput<AirQualityReading>.ready(null, r);
  CurrentInput<AirQualityReading> failed({bool unsupported = false, bool retryable = true}) =>
      CurrentInput<AirQualityReading>.failed(
          null, AirQualityUnavailableFailure(unsupported: unsupported, retryable: retryable));

  group('updatedLabel', () {
    test('is the hour and minute in the place when the fetch was on its current date', () {
      expect(AirQualityWords.updatedLabel(london, DateTime.utc(2025, 1, 5, 9), now), '09:00');
    });

    test('adds the date when the fetch was on another local date', () {
      expect(AirQualityWords.updatedLabel(london, DateTime.utc(2025, 1, 4, 23), now), '4 Jan, 23:00');
    });

    test('reads a half-hour zone in its own zone, not UTC', () {
      expect(AirQualityWords.updatedLabel(delhi, DateTime.utc(2025, 1, 5, 3, 30), now), '09:00');
    });

    test('compares the local dates, not the UTC dates', () {
      // 19:00 UTC on 4 Jan is 00:30 on 5 Jan in Delhi, the same local date as now.
      expect(AirQualityWords.updatedLabel(delhi, DateTime.utc(2025, 1, 4, 19), now), '00:30');
    });
  });

  group('validLabel', () {
    final DateTime selected = DateTime.utc(2025, 1, 5, 20);

    test('is the hour alone when it is on the selected local date', () {
      expect(AirQualityWords.validLabel(london, DateTime.utc(2025, 1, 5, 21), selected), '21:00');
    });

    test('adds the date when the hour is on another local date', () {
      expect(AirQualityWords.validLabel(london, DateTime.utc(2025, 1, 6, 1), selected), '6 Jan, 01:00');
    });

    test('keeps a half-hour zone stored hour at its own minute', () {
      expect(AirQualityWords.validLabel(delhi, DateTime.utc(2025, 1, 5, 3, 30), DateTime.utc(2025, 1, 5, 10)), '09:00');
    });

    test('compares the local dates in the place, so 20:00 UTC is already the next day in Delhi', () {
      expect(AirQualityWords.validLabel(delhi, DateTime.utc(2025, 1, 5, 3, 30), selected), '5 Jan, 09:00');
    });
  });

  group('hazeDetail', () {
    double aodForLoss(double loss) => AstrSkyModel.aodReference + loss / AstrSkyModel.aerosolLossMag(AstrSkyModel.aodReference + 1);

    test('says there is no dimming at and just above the clear-air reference', () {
      expect(AirQualityWords.hazeDetail(0), 'No dimming');
      expect(AirQualityWords.hazeDetail(AstrSkyModel.aodReference), 'No dimming');
    });

    test('says no dimming for a loss that rounds to zero at one decimal', () {
      expect(AirQualityWords.hazeDetail(aodForLoss(0.04)), 'No dimming');
    });

    test('words the loss to one decimal from the model', () {
      expect(AirQualityWords.hazeDetail(aodForLoss(0.1)), 'Stars dimmed 0.1 mag');
      expect(AirQualityWords.hazeDetail(0.15), 'Stars dimmed 0.1 mag');
      expect(AirQualityWords.hazeDetail(0.3), 'Stars dimmed 0.3 mag');
    });

    test('is exact at the tested maximum and above it says it is beyond the tested range', () {
      expect(AirQualityWords.hazeDetail(AstrSkyModel.aodTestedMax), startsWith('Stars dimmed'));
      expect(AirQualityWords.hazeDetail(AstrSkyModel.aodTestedMax + 0.01), 'Above tested range');
      expect(AirQualityWords.hazeDetail(1.2), 'Above tested range');
    });
  });

  group('aodUsable', () {
    test('accepts a finite value of at least zero, as the verdict does', () {
      expect(AirQualityWords.aodUsable(0), isTrue);
      expect(AirQualityWords.aodUsable(0.12), isTrue);
      expect(AirQualityWords.aodUsable(null), isFalse);
      expect(AirQualityWords.aodUsable(-0.1), isFalse);
      expect(AirQualityWords.aodUsable(double.nan), isFalse);
      expect(AirQualityWords.aodUsable(double.infinity), isFalse);
    });
  });

  group('foot', () {
    AstrCloudAqi foot(CurrentInput<AirQualityReading> input, {VoidCallback? onRetry, bool busy = false}) =>
        AirQualityWords.foot(input, location: london, now: now, onRetry: onRetry, retryBusy: busy);

    test('pending is loading', () {
      expect(foot(const CurrentInput<AirQualityReading>.pending(null)).state, AstrDataState.loading);
    });

    test('a covered hour with a US AQI is data with the value and no note', () {
      final AstrCloudAqi f = foot(ready(reading()));
      expect(f.state, AstrDataState.data);
      expect(f.value, 42);
      expect(f.note, isNull);
      expect(f.onRetry, isNull);
    });

    test('a stale reading keeps its value and says when it was updated', () {
      final AstrCloudAqi f = foot(ready(reading(stale: true)));
      expect(f.state, AstrDataState.stale);
      expect(f.value, 42);
      expect(f.note, 'Air quality updated 09:00');
    });

    test('a stale reading from another local date carries the date', () {
      final AstrCloudAqi f = foot(ready(reading(stale: true, fetchedAt: DateTime.utc(2025, 1, 4, 9))));
      expect(f.note, 'Air quality updated 4 Jan, 09:00');
    });

    test('a stale reading with no fetch time still says it is out of date, never a UTC time', () {
      final AstrCloudAqi f = foot(ready(
          AirQualityReading(hourStart: DateTime.utc(2025, 1, 5, 21), usAqi: 42, stale: true)));
      expect(f.state, AstrDataState.stale);
      expect(f.note, 'Air quality is out of date');
    });

    test('a missing US AQI is unavailable with the note and the Retry it was given', () {
      bool pressed = false;
      final AstrCloudAqi f = foot(ready(reading(aqi: null)), onRetry: () => pressed = true);
      expect(f.state, AstrDataState.unavailable);
      expect(f.note, 'Air quality unavailable');
      f.onRetry!();
      expect(pressed, isTrue);
    });

    test('a recoverable failure is unavailable with the note and the Retry', () {
      final AstrCloudAqi f = foot(failed(), onRetry: () {});
      expect(f.state, AstrDataState.unavailable);
      expect(f.note, 'Air quality unavailable');
      expect(f.onRetry, isNotNull);
    });

    test('a failure of an unknown kind is treated as recoverable', () {
      final AstrCloudAqi f = foot(CurrentInput<AirQualityReading>.failed(null, Exception('boom')), onRetry: () {});
      expect(f.note, 'Air quality unavailable');
      expect(f.onRetry, isNotNull);
    });

    test('an unsupported date has its own note and never a Retry', () {
      final AstrCloudAqi f = foot(failed(unsupported: true, retryable: false), onRetry: () {});
      expect(f.state, AstrDataState.unavailable);
      expect(f.note, 'Air quality not supported for this date');
      expect(f.onRetry, isNull);
    });

    test('a failure that cannot be retried offers no Retry', () {
      final AstrCloudAqi f = foot(failed(retryable: false), onRetry: () {});
      expect(f.onRetry, isNull);
    });

    test('while Retry runs the unavailable foot is marked busy', () {
      expect(foot(failed(), onRetry: () {}, busy: true).retryBusy, isTrue);
      expect(foot(ready(reading(aqi: null)), onRetry: () {}, busy: true).retryBusy, isTrue);
    });

    test('a data foot is not affected by a Retry running elsewhere', () {
      final AstrCloudAqi f = foot(ready(reading()), busy: true);
      expect(f.state, AstrDataState.data);
      expect(f.retryBusy, isFalse);
    });

    test('the AQI is independent of a missing AOD', () {
      final AstrCloudAqi f = foot(ready(reading(aod: null)));
      expect(f.state, AstrDataState.data);
      expect(f.value, 42);
    });
  });

  group('statement', () {
    AirQualityStatement? say(CurrentInput<AirQualityReading> input, {int defaulted = 0}) =>
        AirQualityWords.statement(input, location: london, now: now, defaultedDarkHours: defaulted);

    test('a covered fresh hour has nothing to say', () {
      expect(say(ready(reading())), isNull);
    });

    test('loading says nothing and offers no Retry', () {
      expect(say(const CurrentInput<AirQualityReading>.pending(null)), isNull);
    });

    test('a stale reading states when it was updated, with no Retry', () {
      final AirQualityStatement s = say(ready(reading(stale: true)))!;
      expect(s.text, 'Air quality updated 09:00');
      expect(s.canRetry, isFalse);
    });

    test('a missing AQI alone says air quality is unavailable and offers Retry', () {
      final AirQualityStatement s = say(ready(reading(aqi: null, fetchedAt: old)))!;
      expect(s.text, 'Air quality unavailable');
      expect(s.canRetry, isTrue);
    });

    test('a hole in data inside the 3 hour fresh window offers no Retry, which would do nothing (WR-02)', () {
      expect(say(ready(reading(aqi: null)))!.canRetry, isFalse);
      expect(say(ready(reading(aod: null)))!.canRetry, isFalse);
      expect(say(ready(reading()), defaulted: 2)!.canRetry, isFalse);
    });

    test('a missing AOD alone says haze is unavailable and names the assumed reference', () {
      final AirQualityStatement s = say(ready(reading(aod: null, fetchedAt: old)))!;
      expect(s.text, 'Haze unavailable, assuming clear air (AOD 0.05) for the selected hour');
      expect(s.canRetry, isTrue);
    });

    test('a negative or non-finite AOD counts as missing', () {
      expect(say(ready(reading(aod: -0.2)))!.text, startsWith('Haze unavailable, assuming clear air'));
      expect(say(ready(reading(aod: double.nan)))!.text, startsWith('Haze unavailable, assuming clear air'));
    });

    test('a present AOD with some dark hours defaulted discloses those hours', () {
      final AirQualityStatement s = say(ready(reading(fetchedAt: old)), defaulted: 2)!;
      expect(s.text, 'Haze unavailable for some hours, assuming clear air');
      expect(s.canRetry, isTrue);
    });

    // Plan 19-38 (finding 3.2): the defaulted dark hours offer a Retry only when a request can fill the first.
    test('defaulted dark hours whose first one is before the end offer Retry, at or after it the same words do not', () {
      final DateTime end = DateTime.utc(2025, 1, 6);
      AirQualityStatement? at(DateTime first) => AirQualityWords.statement(ready(reading(fetchedAt: old)),
          location: london, now: now, defaultedDarkHours: 4, firstDefaulted: first, requestableEnd: end);
      final AirQualityStatement before = at(DateTime.utc(2025, 1, 5, 23))!;
      final AirQualityStatement atEnd = at(end)!;
      final AirQualityStatement after = at(DateTime.utc(2025, 1, 6, 3))!;
      expect(before.text, 'Haze unavailable for some hours, assuming clear air');
      expect(atEnd.text, before.text);
      expect(after.text, before.text);
      expect(before.canRetry, isTrue);
      expect(atEnd.canRetry, isFalse);
      expect(after.canRetry, isFalse);
    });

    test('without the two new arguments, or with only one, the statement is as before', () {
      final CurrentInput<AirQualityReading> input = ready(reading(fetchedAt: old));
      expect(say(input, defaulted: 2)!.canRetry, isTrue);
      final AirQualityStatement onlyFirst = AirQualityWords.statement(input,
          location: london, now: now, defaultedDarkHours: 2, firstDefaulted: DateTime.utc(2030))!;
      final AirQualityStatement onlyEnd = AirQualityWords.statement(input,
          location: london, now: now, defaultedDarkHours: 2, requestableEnd: DateTime.utc(2020))!;
      expect((onlyFirst.canRetry, onlyEnd.canRetry), (true, true));
    });

    test('a missing AOD for the selected hour keeps its Retry whatever the end of the request says', () {
      final AirQualityStatement s = AirQualityWords.statement(ready(reading(aod: null, fetchedAt: old)),
          location: london,
          now: now,
          defaultedDarkHours: 2,
          firstDefaulted: DateTime.utc(2025, 1, 7),
          requestableEnd: DateTime.utc(2025, 1, 6))!;
      expect(s.canRetry, isTrue, reason: 'the rule concerns the later defaulted hours, not a missing value for the selected hour');
    });

    test('the parts join in order with a middle dot', () {
      final AirQualityStatement s = say(ready(reading(stale: true, aqi: null, aod: null)))!;
      expect(
        s.text,
        'Air quality updated 09:00 · Air quality unavailable · '
        'Haze unavailable, assuming clear air (AOD 0.05) for the selected hour',
      );
    });

    test('a missing AOD for the hour covers the other defaulted hours, never both', () {
      final AirQualityStatement s = say(ready(reading(aod: null)), defaulted: 3)!;
      expect(s.text, isNot(contains('some hours')));
    });

    test('a recoverable failure names both missing values and offers Retry', () {
      final AirQualityStatement s = say(failed())!;
      expect(s.text,
          'Air quality unavailable · Haze unavailable, assuming clear air (AOD 0.05) for the selected hour');
      expect(s.canRetry, isTrue);
    });

    test('an unsupported date says only that, with no Retry', () {
      final AirQualityStatement s = say(failed(unsupported: true, retryable: false))!;
      expect(s.text, 'Air quality not supported for this date');
      expect(s.canRetry, isFalse);
    });
  });

  // 14.1-07 (D-35, D-36): one short part joins the existing statement when the solar flux was
  // estimated by more than the model can resolve. It is the last part and it never offers a Retry.
  group('statement with the estimated solar activity part', () {
    const String part = 'Solar activity estimated';
    AirQualityStatement? say(CurrentInput<AirQualityReading> input, {bool estimated = false, int defaulted = 0}) =>
        AirQualityWords.statement(input,
            location: london, now: now, defaultedDarkHours: defaulted, airglowEstimated: estimated);

    test('false is byte-identical to the statement without the argument, for every existing case', () {
      final List<CurrentInput<AirQualityReading>> inputs = <CurrentInput<AirQualityReading>>[
        ready(reading()),
        ready(reading(stale: true)),
        ready(reading(aqi: null, fetchedAt: old)),
        ready(reading(aod: null)),
        ready(reading(stale: true, aqi: null, aod: null, fetchedAt: old)),
        failed(),
        failed(unsupported: true, retryable: false),
        const CurrentInput<AirQualityReading>.pending(null),
      ];
      for (final CurrentInput<AirQualityReading> input in inputs) {
        for (final int defaulted in <int>[0, 3]) {
          final AirQualityStatement? plain =
              AirQualityWords.statement(input, location: london, now: now, defaultedDarkHours: defaulted);
          final AirQualityStatement? flagged = say(input, defaulted: defaulted);
          expect(flagged?.text, plain?.text);
          expect(flagged?.canRetry, plain?.canRetry);
        }
      }
    });

    test('with nothing else to say it is the single part and offers no Retry', () {
      final AirQualityStatement s = say(ready(reading()), estimated: true)!;
      expect(s.text, part);
      expect(s.canRetry, isFalse);
    });

    test('it is appended last, joined with the middle dot, and does not touch Retry', () {
      final AirQualityStatement plain = say(ready(reading(aqi: null, fetchedAt: old)))!;
      final AirQualityStatement s = say(ready(reading(aqi: null, fetchedAt: old)), estimated: true)!;
      expect(s.text, '${plain.text} · $part');
      expect(s.canRetry, plain.canRetry);

      final AirQualityStatement all = say(ready(reading(stale: true, aqi: null)), estimated: true, defaulted: 2)!;
      expect(
        all.text,
        'Air quality updated 09:00 · Air quality unavailable · Haze unavailable for some hours, assuming clear air · $part',
      );
    });

    test('an unsupported date keeps its own statement and gains the part last, with no Retry', () {
      final AirQualityStatement s = say(failed(unsupported: true, retryable: false), estimated: true)!;
      expect(s.text, 'Air quality not supported for this date · $part');
      expect(s.canRetry, isFalse);
    });

    test('while air quality loads there is still nothing to say', () {
      expect(say(const CurrentInput<AirQualityReading>.pending(null), estimated: true), isNull);
    });
  });
}
