// What this tests: Events of today as the selected member of the night-keyed family, and Upcoming events as
// the seven members after it (Phase 19 plan 15; D-05, D-17; T-19-23). The real providers run; the event
// source, the qualified ephemeris, the weather and the clock are scripted and every payload is made up.
// Nothing opens a connection and no production service is contacted.
//
// London is the place: UTC+1 until 01:00 UTC on 2026-10-25 and UTC+0 after, so the frame of the 24th is 25
// hours long (11:00 UTC to 12:00 UTC) and the frames of the 25th and later start at 12:00 UTC.
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/events/index.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../catalog/presentation/providers/catalogue_visibility_provider_test.dart'
    show VisibilityRig;
import 'events_provider_test.dart'
    show
        EventTargets,
        FakeEventSource,
        informational,
        zoneFollowsPlace;

DateTime _at(int month, int day, [int hour = 22, int minute = 0]) =>
    DateTime.utc(2026, month, day, hour, minute);

DateTime _day(int year, int month, int day) => DateTime.utc(year, month, day);

const GeoLocation _madrid = GeoLocation(latitude: 40, longitude: -3);

/// The UTC start of the frame of [date] in London, which is where the fake source is asked.
DateTime _frameStart(DateTime date) =>
    eventFrameFor(tz.getLocation('Europe/London'), date).startUtc;

void main() {
  setUpAll(tz_data.initializeTimeZones);

  VisibilityRig rigAt(FakeEventSource source, DateTime selected,
          {List<Override> extra = const <Override>[]}) =>
      VisibilityRig(
        targets: EventTargets(),
        selected: selected,
        isCurrentTime: false,
        extra: <Override>[celestialEventSourceProvider.overrideWithValue(source), ...extra],
      );

  UpcomingEvents upcoming(VisibilityRig rig) => rig.container.read(upcomingEventsStateProvider);

  /// Reads the aggregate, lets every night settle and reads it again.
  Future<UpcomingEvents> settledUpcoming(VisibilityRig rig) async {
    rig.container.listen<UpcomingEvents>(upcomingEventsStateProvider, (_, __) {});
    upcoming(rig);
    await rig.settle();
    return upcoming(rig);
  }

  List<String> idsOf(UpcomingDate date) =>
      <String>[for (final EvaluatedEvent r in date.value!.rows) r.event.id];

  group('seven dates after the selected night', () {
    test('are seven consecutive civil dates across the 2026-10-25 daylight-saving change', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[
        for (int d = 23; d <= 29; d++) informational('night-$d', _at(10, d)),
        // 11:30 UTC on the 25th is 11:30 local after the change: still the frame that began on the 24th.
        informational('noon-25th', _at(10, 25, 11, 30)),
        // 12:00 UTC on the 25th is local noon: the frame of the 25th.
        informational('noon-25th-start', _at(10, 25, 12)),
      ]);
      final VisibilityRig rig = rigAt(source, _at(10, 22, 20));

      final UpcomingEvents result = await settledUpcoming(rig);

      expect(<DateTime>[for (final UpcomingDate d in result.dates) d.frameDate], <DateTime>[
        for (int d = 23; d <= 29; d++) _day(2026, 10, d),
      ]);
      expect(result.hasPending, isFalse);
      final Map<int, List<String>> byDay = <int, List<String>>{
        for (final UpcomingDate d in result.dates) d.frameDate.day: idsOf(d),
      };
      expect(byDay[23], <String>['night-23']);
      expect(byDay[24], <String>['night-24', 'noon-25th'],
          reason: 'the 24th frame is 25 hours long and ends at 12:00 UTC on the 25th; rows are in time order');
      expect(byDay[25], <String>['noon-25th-start', 'night-25']);
      expect(byDay[26], <String>['night-26']);
      // Each frame was asked for exactly once and the 24th really spans the 25 hours.
      expect(source.spans.length, 7);
      expect(source.spans.firstWhere(((DateTime, DateTime) s) => s.$1 == _frameStart(_day(2026, 10, 24))),
          (_at(10, 24, 11), _at(10, 25, 12)));
    });

    test('are seven consecutive civil dates across the year end', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[
        informational('new-year-eve', DateTime.utc(2026, 12, 31, 22)),
        informational('new-year', DateTime.utc(2027, 1, 1, 0, 30)),
        informational('january-5th', DateTime.utc(2027, 1, 5, 22)),
      ]);
      final VisibilityRig rig = rigAt(source, DateTime.utc(2026, 12, 30, 20));

      final UpcomingEvents result = await settledUpcoming(rig);

      expect(<DateTime>[for (final UpcomingDate d in result.dates) d.frameDate], <DateTime>[
        _day(2026, 12, 31),
        _day(2027, 1, 1),
        _day(2027, 1, 2),
        _day(2027, 1, 3),
        _day(2027, 1, 4),
        _day(2027, 1, 5),
        _day(2027, 1, 6),
      ]);
      // 00:30 on 1 January is after midnight: the night that began on 31 December.
      expect(idsOf(result.dates[0]), <String>['new-year-eve', 'new-year']);
      expect(idsOf(result.dates[5]), <String>['january-5th']);
      expect(result.withRows.map((UpcomingDate d) => d.frameDate),
          <DateTime>[_day(2026, 12, 31), _day(2027, 1, 5)]);
    });

    test('rows within a date stay in time order and the dates in date order', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[
        informational('c', _at(10, 24, 23)),
        informational('a', _at(10, 24, 15)),
        informational('b', _at(10, 24, 19)),
      ]);
      final VisibilityRig rig = rigAt(source, _at(10, 22, 20));

      final UpcomingEvents result = await settledUpcoming(rig);

      expect(idsOf(result.dates[1]), <String>['a', 'b', 'c']);
      expect(result.dates.map((UpcomingDate d) => d.frameDate.day), <int>[23, 24, 25, 26, 27, 28, 29]);
    });
  });

  group('the four states in the aggregate', () {
    test('seven computed empty nights are an empty period', () async {
      final VisibilityRig rig = rigAt(FakeEventSource(), _at(10, 22, 20));

      final UpcomingEvents result = await settledUpcoming(rig);

      expect(result.isEmptyPeriod, isTrue);
      expect(result.hasFailure, isFalse);
      expect(result.hasUnsupported, isFalse);
      expect(result.allPending, isFalse);
    });

    test('six empty nights and one failed night are not an empty period', () async {
      final DateTime failing = _frameStart(_day(2026, 10, 26));
      final FakeEventSource source = FakeEventSource()
        ..script = (DateTime start, _, __) => start == failing
            ? const EventsFailure(CalculationFailure('Kernel unavailable'), recoverable: true)
            : null;
      final VisibilityRig rig = rigAt(source, _at(10, 22, 20));

      final UpcomingEvents result = await settledUpcoming(rig);

      expect(result.isEmptyPeriod, isFalse, reason: 'an outage is never an empty period');
      expect(result.hasFailure, isTrue);
      expect(result.dates.where((UpcomingDate d) => d.isEmptyPeriod).length, 6);
      expect(result.dates.where((UpcomingDate d) => d.isFailed).map((UpcomingDate d) => d.frameDate),
          <DateTime>[_day(2026, 10, 26)]);
    });

    test('one unsupported date does not hide the other six and is not an empty period', () async {
      final DateTime unsupported = _frameStart(_day(2026, 10, 27));
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[informational('seen', _at(10, 24, 21))])
        ..script = (DateTime start, _, __) =>
            start == unsupported ? const EventsDateUnsupported(AstronomyCoverageLimit.utcTai) : null;
      final VisibilityRig rig = rigAt(source, _at(10, 22, 20));

      final UpcomingEvents result = await settledUpcoming(rig);

      expect(result.hasUnsupported, isTrue);
      expect(result.isEmptyPeriod, isFalse);
      expect(idsOf(result.dates[1]), <String>['seen']);
      expect(result.dates.where((UpcomingDate d) => d.isUnsupported).length, 1);
      expect(result.dates[4].value!.limit, AstronomyCoverageLimit.utcTai);
      expect(result.hasFailure, isFalse);
    });

    test('while a date is pending the aggregate is never an empty period', () async {
      final VisibilityRig rig = rigAt(FakeEventSource(), _at(10, 22, 20));

      await rig.container.read(astrContextProvider.future);
      final UpcomingEvents first = upcoming(rig);

      expect(first.allPending, isTrue);
      expect(first.isEmptyPeriod, isFalse);
      expect(first.dates.length, 7);
    });
  });

  group('staleness', () {
    test('a place change makes every date pending in the same frame and shows none of the old rows', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[
        for (int d = 23; d <= 29; d++) informational('night-$d', _at(10, d)),
      ]);
      final VisibilityRig rig = rigAt(source, _at(10, 22, 20), extra: <Override>[zoneFollowsPlace]);
      final UpcomingEvents before = await settledUpcoming(rig);
      expect(before.withRows.length, 7);

      rig.move(_at(10, 22, 20), place: _madrid);
      final UpcomingEvents pending = upcoming(rig);

      expect(pending.allPending, isTrue);
      expect(pending.dates.every((UpcomingDate d) => d.value == null), isTrue);
      await rig.settle();
      final UpcomingEvents after = upcoming(rig);
      expect(after.hasPending, isFalse);
      expect(after.dates.every((UpcomingDate d) => d.night.key!.latitude == _madrid.latitude), isTrue);
    });

    test('a distant new selected night changes the seven dates and is pending, not the old rows', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[
        for (int d = 23; d <= 29; d++) informational('night-$d', _at(10, d)),
      ]);
      final VisibilityRig rig = rigAt(source, _at(10, 22, 20));
      await settledUpcoming(rig);

      rig.move(_at(11, 15, 20), isCurrentTime: false);
      final UpcomingEvents pending = upcoming(rig);

      expect(pending.dates.map((UpcomingDate d) => d.frameDate), <DateTime>[
        for (int d = 16; d <= 22; d++) _day(2026, 11, d),
      ]);
      expect(pending.allPending, isTrue);
      expect(pending.dates.every((UpcomingDate d) => d.value == null), isTrue);
      await rig.settle();
      expect(upcoming(rig).isEmptyPeriod, isTrue, reason: 'the old rows are gone, the new nights are empty');
    });

    test('selecting the next night shifts the dates and reuses the nights already settled', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[
        for (int d = 23; d <= 30; d++) informational('night-$d', _at(10, d)),
      ]);
      final VisibilityRig rig = rigAt(source, _at(10, 22, 20));
      final UpcomingEvents first = await settledUpcoming(rig);
      final int asked = source.spans.length;
      expect(first.dates.first.frameDate, _day(2026, 10, 23));

      rig.move(_at(10, 23, 20), isCurrentTime: false);
      final UpcomingEvents shifted = upcoming(rig);

      expect(shifted.dates.first.frameDate, _day(2026, 10, 24));
      // Six of the seven dates are members of the family already settled for this place.
      expect(shifted.dates.where((UpcomingDate d) => !d.isPending).length, 6);
      expect(idsOf(shifted.dates.first), <String>['night-24']);
      expect(shifted.dates.last.isPending, isTrue);
      await rig.settle();
      expect(source.spans.length, asked + 1, reason: 'only the one new night is asked of the source');
      expect(idsOf(upcoming(rig).dates.last), <String>['night-30']);
    });
  });

  group('Retry', () {
    test('refreshes only the date that failed', () async {
      final DateTime failing = _frameStart(_day(2026, 10, 25));
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[informational('back', _at(10, 25))])
        ..script = (DateTime start, _, int attempt) => start == failing && attempt == 1
            ? const EventsFailure(CalculationFailure('Kernel unavailable'), recoverable: true)
            : null;
      final VisibilityRig rig = rigAt(source, _at(10, 22, 20));
      final UpcomingEvents failed = await settledUpcoming(rig);
      expect(failed.hasFailure, isTrue);
      expect(source.spans.length, 7);

      retryEventsOfNightIn(rig.container, _day(2026, 10, 25));
      await rig.settle();

      final UpcomingEvents again = upcoming(rig);
      expect(source.spans.length, 8, reason: 'one date asked again, the other six untouched');
      expect(source.attempts[failing], 2);
      expect(again.hasFailure, isFalse);
      expect(idsOf(again.dates[2]), <String>['back']);
    });

    test('is not offered for an unsupported date', () async {
      final DateTime unsupported = _frameStart(_day(2026, 10, 24));
      final FakeEventSource source = FakeEventSource()
        ..script = (DateTime start, _, __) =>
            start == unsupported ? const EventsDateUnsupported(AstronomyCoverageLimit.earthRotation) : null;
      final VisibilityRig rig = rigAt(source, _at(10, 22, 20));
      final UpcomingEvents result = await settledUpcoming(rig);

      retryEventsOfNightIn(rig.container, _day(2026, 10, 24));
      await rig.settle();

      expect(result.dates[1].value!.canRetry, isFalse);
      expect(source.attempts[unsupported], 1);
    });
  });

  group('one family for Home and Forecast', () {
    test('the selected night listed as Events of today equals the same night read from the family', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[
        informational('first', _at(10, 22, 15)),
        informational('second', _at(10, 23, 2)),
      ]);
      final VisibilityRig rig = rigAt(source, _at(10, 22, 20));
      rig.container.listen<CurrentInput<EventNight>>(eventsOfTodayStateProvider, (_, __) {});
      rig.container.read(eventsOfTodayStateProvider);
      await rig.settle();

      final CurrentInput<EventNight> today = rig.container.read(eventsOfTodayStateProvider);
      final CurrentInput<EventNight> member =
          rig.container.read(eventsOfNightStateFamily(_day(2026, 10, 22)));

      expect(today.isLoading, isFalse);
      expect(today.value!.rows.map((EvaluatedEvent r) => r.event.id), <String>['first', 'second']);
      expect(today.value, member.value);
      expect(today.key, member.key);
      expect(source.spans.length, 1, reason: 'Home adds no second events path');
    });

    test('Events of today is pending, with no rows, in the frame a new place is selected', () async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[informational('first', _at(10, 22, 15))]);
      final VisibilityRig rig = rigAt(source, _at(10, 22, 20), extra: <Override>[zoneFollowsPlace]);
      rig.container.listen<CurrentInput<EventNight>>(eventsOfTodayStateProvider, (_, __) {});
      rig.container.read(eventsOfTodayStateProvider);
      await rig.settle();
      expect(rig.container.read(eventsOfTodayStateProvider).value!.rows.length, 1);

      rig.move(_at(10, 22, 20), place: _madrid);
      final CurrentInput<EventNight> pending = rig.container.read(eventsOfTodayStateProvider);

      expect(pending.isLoading, isTrue);
      expect(pending.value, isNull);
    });
  });
}
