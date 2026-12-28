// What this tests: Forecast's Upcoming events (Phase 19 plan 23; CONTEXT D-17, UX-01; T-19-35). The section
// reads upcomingEventsStateProvider and draws the seven nights after the selected night as dated groups, each
// row through the same eventRowContent mapping Home uses. The first group runs the real providers over the
// scripted event source, sky and weather of the events tests (so ownership, the daylight-saving change, the
// per-date Retry and staleness are real); the second scripts the state so every outcome and the narrow,
// large-text backstop can be drawn exactly. Every event, name and time is made up; nothing opens a
// connection and no production service is contacted.
//
// London is the place: UTC+1 until 01:00 UTC on 2026-10-25 and UTC+0 after, so the frame of the 24th is 25
// hours long. The rig's weather covers 9 to 14 October only, so every upcoming date after the 14th has none.
import 'package:astr/core/design/astr_event.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/events/index.dart';
import 'package:astr/features/forecast/presentation/widgets/upcoming_events_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../catalog/presentation/providers/catalogue_visibility_provider_test.dart' show VisibilityRig;
import '../../events/presentation/events_of_today_test.dart' show settle;
import '../../events/presentation/events_provider_test.dart'
    show EventTargets, FakeEventSource, conjunction, informational, zoneFollowsPlace;

DateTime _at(int month, int day, [int hour = 22, int minute = 0]) => DateTime.utc(2026, month, day, hour, minute);

DateTime _day(int month, int day) => DateTime.utc(2026, month, day);

const GeoLocation _madrid = GeoLocation(latitude: 40, longitude: -3);
const GeoLocation _dehradun = GeoLocation(latitude: 30.32, longitude: 78.03, name: 'Dehradun');

/// The UTC start of the frame of [date] in London, which is where the fake source is asked.
DateTime _frameStart(DateTime date) => eventFrameFor(tz.getLocation('Europe/London'), date).startUtc;

class _FixedContext extends AstrContextNotifier {
  _FixedContext(this.initial);
  final AstrContext initial;
  @override
  Future<AstrContext> build() async => initial;
}

/// A scrolling column at a phone width inside the screen's side margin, text scaled as asked.
Widget _host(Widget child, {double width = 390, double scale = 1}) => MaterialApp(
      builder: (BuildContext context, Widget? app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: app!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
              child: SizedBox(
                  width: width, child: Padding(padding: const EdgeInsets.symmetric(horizontal: AstrSpace.f21), child: child))),
        ),
      ),
    );

EvaluatedEvent _informationalRow(String name, DateTime at) => EvaluatedEvent(
      event: CelestialEvent.informational(id: name, type: EventType.equinox, name: name, occurrenceUtc: at),
      role: EventFrameRole.occurrence,
      visibility: CurrentInput<EventVisibility>.ready(null, EventVisibility.informational(reference: at)),
    );

EvaluatedEvent _rateableNoNightRow(String name, DateTime at) => EvaluatedEvent(
      event: CelestialEvent.instantWindow(
          id: name, type: EventType.conjunction, name: name, occurrenceUtc: at),
      role: EventFrameRole.occurrence,
      visibility: CurrentInput<EventVisibility>.ready(null, EventVisibility.noNight(reference: at)),
    );

void main() {
  setUpAll(tz_data.initializeTimeZones);

  group('with the real providers', () {
    late VisibilityRig rig;
    tearDown(() => rig.dispose());

    VisibilityRig rigAt(FakeEventSource source, DateTime selected, {List<Override> extra = const <Override>[]}) =>
        VisibilityRig(
          targets: EventTargets(),
          selected: selected,
          isCurrentTime: false,
          extra: <Override>[celestialEventSourceProvider.overrideWithValue(source), ...extra],
        );

    Future<void> pumpSection(WidgetTester tester, VisibilityRig made, {double width = 390}) async {
      rig = made;
      await tester.pumpWidget(UncontrolledProviderScope(
        container: rig.container,
        child: _host(const UpcomingEventsSection(), width: width),
      ));
      await settle(tester);
    }

    Finder rows() => find.byType(AstrEventRow);

    testWidgets('seven consecutive dates in order across the 2026-10-25 daylight-saving change, one date column each',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await pumpSection(
          tester,
          rigAt(
              FakeEventSource(<CelestialEvent>[
                for (int d = 23; d <= 29; d++) informational('night-$d', _at(10, d)),
                // 11:30 UTC on the 25th is 11:30 local after the change: still the frame of the 24th.
                informational('late-24th', _at(10, 25, 11, 30)),
              ]),
              _at(10, 22, 20),
              extra: <Override>[zoneFollowsPlace]));

      expect(find.text('Upcoming events'), findsOneWidget);
      expect(rows(), findsNWidgets(8));
      // The date column once per date, even for the 24th that holds two rows.
      for (final String day in <String>['23', '24', '25', '26', '27', '28', '29']) {
        expect(find.text(day), findsOneWidget, reason: 'the date column of $day');
      }
      expect(find.text('Oct'), findsNWidgets(7));
      for (final String weekday in <String>['Fri', 'Sat', 'Sun', 'Mon', 'Tue', 'Wed', 'Thu']) {
        expect(find.text(weekday), findsOneWidget);
      }
      // Date order, top to bottom.
      final List<double> tops = <double>[
        for (final String day in <String>['23', '24', '25', '26', '27', '28', '29']) tester.getTopLeft(find.text(day)).dy,
      ];
      expect(tops, <double>[...tops]..sort(), reason: 'the dates run in date order');
      expect(find.bySemanticsLabel('Sunday 25 October'), findsOneWidget, reason: 'the group is named by its date');
      // The same 22:00 UTC is 23:00 before the change and 22:00 after it: each date is in the place's zone.
      expect(find.text('23:00'), findsNWidgets(2), reason: '23 and 24 October (summer time)');
      expect(find.text('22:00'), findsNWidgets(5), reason: '25 to 29 October');
      expect(find.text('late-24th'), findsOneWidget);
      expect(find.text('11:30'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('an empty period, a failure, an unsupported date and a no-night date are four distinct states',
        (WidgetTester tester) async {
      // A valid empty period first.
      await pumpSection(tester, rigAt(FakeEventSource(), _at(10, 22, 20)));
      expect(find.text(UpcomingEventsSection.emptyCaption), findsOneWidget);
      expect(rows(), findsNothing);
      expect(find.text(AstrEventList.failureWords), findsNothing);
      expect(find.text(AstrEventList.unsupportedWords), findsNothing);
      expect(find.byType(AstrPill), findsNothing);
      rig.dispose();

      // One unsupported date and one outage among rows: neither hides the others and neither is an empty period.
      final DateTime failing = _frameStart(_day(10, 26));
      final DateTime unsupported = _frameStart(_day(10, 27));
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[informational('seen', _at(10, 24, 21))])
        ..script = (DateTime start, _, __) => start == failing
            ? const EventsFailure(CalculationFailure('Kernel unavailable'), recoverable: false)
            : start == unsupported
                ? const EventsDateUnsupported(AstronomyCoverageLimit.utcTai)
                : null;
      await pumpSection(tester, rigAt(source, _at(10, 22, 20)));

      expect(find.text('seen'), findsOneWidget, reason: 'the other dates keep their rows');
      expect(find.text(AstrEventList.failureWords), findsOneWidget);
      expect(find.text(AstrEventList.unsupportedWords), findsOneWidget);
      expect(find.text(UpcomingEventsSection.emptyCaption), findsNothing, reason: 'an outage is never an empty period');
      expect(find.byType(AstrBusyAction), findsNothing, reason: 'neither state can recover');
      expect(find.text('26'), findsOneWidget, reason: 'each state sits in its own dated group');
      expect(find.text('27'), findsOneWidget);
    });

    testWidgets('a recoverable failure offers Retry for that date only and asks that date again',
        (WidgetTester tester) async {
      final DateTime failing = _frameStart(_day(10, 25));
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[informational('back again', _at(10, 25))])
        ..script = (DateTime start, _, int attempt) => start == failing && attempt == 1
            ? const EventsFailure(CalculationFailure('Kernel unavailable'), recoverable: true)
            : null;
      await pumpSection(tester, rigAt(source, _at(10, 22, 20)));

      expect(find.text(AstrEventList.failureWords), findsOneWidget);
      expect(find.byType(AstrBusyAction), findsOneWidget);
      expect(rows(), findsNothing);
      expect(source.spans.length, 7);

      await tester.tap(find.byType(AstrBusyAction));
      await tester.pump();
      // A same-key reload is quiet (settledForKey), exactly as on Home: the failure stays until the answer.
      expect(find.text(AstrEventList.failureWords), findsOneWidget);
      await settle(tester);

      expect(source.spans.length, 8, reason: 'one date asked again, the other six untouched');
      expect(source.attempts[failing], 2);
      expect(find.text('back again'), findsOneWidget);
      expect(find.text(AstrEventList.failureWords), findsNothing);
    });

    testWidgets('a place change is loading in the same frame and none of the old rows are drawn',
        (WidgetTester tester) async {
      await pumpSection(
          tester,
          rigAt(
              FakeEventSource(<CelestialEvent>[for (int d = 23; d <= 29; d++) informational('night-$d', _at(10, d))]),
              _at(10, 22, 20),
              extra: <Override>[zoneFollowsPlace]));
      expect(rows(), findsNWidgets(7));

      rig.move(_at(10, 22, 20), place: _madrid);
      await tester.pump();

      expect(rows(), findsNothing);
      expect(find.textContaining('night-'), findsNothing);
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.text('Upcoming events'), findsOneWidget);
      await settle(tester);
      expect(rows(), findsNWidgets(7), reason: 'the new place answers for its own dates');
    });

    testWidgets('a new date is loading in the same frame and the new dates answer for themselves',
        (WidgetTester tester) async {
      await pumpSection(
          tester,
          rigAt(
              FakeEventSource(<CelestialEvent>[for (int d = 23; d <= 31; d++) informational('night-$d', _at(10, d))]),
              _at(10, 22, 20)));
      expect(find.text('night-23'), findsOneWidget);
      expect(find.text('night-29'), findsOneWidget);

      rig.move(_at(10, 23, 20), isCurrentTime: false);
      await tester.pump();

      expect(rows(), findsNothing, reason: 'the date that enters the window is not answered yet');
      expect(find.byType(AstrSpinner), findsOneWidget);
      await settle(tester);
      expect(find.text('night-23'), findsNothing, reason: 'the night that left the window is gone');
      expect(find.text('night-24'), findsOneWidget);
      expect(find.text('night-30'), findsOneWidget, reason: 'the date that entered is its own');
    });

    testWidgets('a date past the weather keeps its events with Clouds not included, not an empty list',
        (WidgetTester tester) async {
      // The rig has weather for 9 to 14 October. The 16th and 17th are the upcoming dates 5 and 6.
      await pumpSection(
          tester,
          rigAt(
              FakeEventSource(<CelestialEvent>[
                conjunction(
                    id: 'late', occurrence: _at(10, 16, 23), notBefore: _at(10, 16), notAfter: _at(10, 17, 3)),
              ]),
              _at(10, 11, 20)));

      expect(find.text('Mars and Jupiter'), findsOneWidget);
      expect(find.text('Clouds not included'), findsOneWidget, reason: 'the existing per-row note (OPEN-8)');
      expect(find.text(UpcomingEventsSection.emptyCaption), findsNothing);
    });

    testWidgets('the same event on Home and in the Forecast group reads equal words and has the same map control',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final List<CelestialEvent> events = <CelestialEvent>[
        conjunction(),
        informational('September equinox', _at(10, 11, 21)),
      ];

      // Home: the selected night is the 11th.
      rig = VisibilityRig(
        targets: EventTargets(),
        extra: <Override>[celestialEventSourceProvider.overrideWithValue(FakeEventSource(events))],
      );
      await tester.pumpWidget(UncontrolledProviderScope(
        container: rig.container,
        child: _host(const EventsOfToday()),
      ));
      await settle(tester);
      final List<AstrEventRow> home = tester.widgetList<AstrEventRow>(find.byType(AstrEventRow)).toList();
      expect(home.length, 2);
      expect(find.bySemanticsLabel('Show on Sky Map, Mars and Jupiter'), findsOneWidget);
      rig.dispose();

      // Forecast: the selected night is the 10th, so its first upcoming date is the 11th.
      rig = VisibilityRig(
        targets: EventTargets(),
        selected: _at(10, 10, 20),
        isCurrentTime: false,
        clock: _at(10, 11, 20, 30),
        extra: <Override>[celestialEventSourceProvider.overrideWithValue(FakeEventSource(events))],
      );
      await tester.pumpWidget(UncontrolledProviderScope(
        container: rig.container,
        child: _host(const UpcomingEventsSection()),
      ));
      await settle(tester);
      final List<AstrEventRow> forecast = tester.widgetList<AstrEventRow>(find.byType(AstrEventRow)).toList();
      expect(find.bySemanticsLabel('Show on Sky Map, Mars and Jupiter'), findsOneWidget);

      expect(forecast.length, home.length);
      for (int i = 0; i < home.length; i++) {
        expect(forecast[i].name, home[i].name);
        expect(forecast[i].glyph, home[i].glyph);
        expect(forecast[i].time, home[i].time);
        expect(forecast[i].visibility?.label, home[i].visibility?.label);
        // The window words count days from the selected night (the Objects projection both screens share),
        // so the same event one night after the selected one reads the same words and adds `tomorrow`.
        expect(forecast[i].visibility?.window,
            home[i].visibility?.window == null ? isNull : '${home[i].visibility!.window} tomorrow');
        expect(forecast[i].visibility?.note, home[i].visibility?.note);
        expect(forecast[i].visibility?.tone, home[i].visibility?.tone);
        expect(forecast[i].onShowOnMap != null, home[i].onShowOnMap != null, reason: forecast[i].name);
      }
      handle.dispose();
    });
  });

  group('with a scripted state', () {
    final AstrContext dehradun = AstrContext(selectedDate: _at(10, 22, 20), location: _dehradun);

    UpcomingEvents seven(EventNight Function(DateTime day) night) => UpcomingEvents(<UpcomingDate>[
          for (int d = 23; d <= 29; d++)
            UpcomingDate(
                frameDate: _day(10, d), night: CurrentInput<EventNight>.ready(null, night(_day(10, d)))),
        ]);

    Future<void> pumpState(WidgetTester tester, UpcomingEvents state, {double width = 390, double scale = 1}) async {
      await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => _FixedContext(dehradun)),
          upcomingEventsStateProvider.overrideWithValue(state),
          observerClockProvider.overrideWithValue(() => _at(10, 22, 20)),
        ],
        child: _host(const UpcomingEventsSection(), width: width, scale: scale),
      ));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('a date with no darkness keeps its informational rows under one pill; other dates have none',
        (WidgetTester tester) async {
      await pumpState(
          tester,
          seven((DateTime day) => day.day == 25
              ? EventNight.computed(
                  frameDate: day,
                  noNight: true,
                  rows: <EvaluatedEvent>[_informationalRow('Solstice', _at(10, 25, 21, 30)), _rateableNoNightRow('Mars and Jupiter', _at(10, 25, 23))])
              : EventNight.computed(frameDate: day, rows: const <EvaluatedEvent>[])));

      expect(find.text(UpcomingEventsSection.noNightCaption), findsOneWidget);
      expect(find.text('Solstice'), findsOneWidget);
      expect(find.text('03:00'), findsOneWidget, reason: '21:30 UTC is 03:00 in Dehradun');
      expect(find.text('Mars and Jupiter'), findsOneWidget, reason: 'listed with no verdict');
      expect(find.byType(AstrPill), findsOneWidget, reason: 'only the one no-night pill');
      expect(find.text(UpcomingEventsSection.emptyCaption), findsNothing, reason: 'the no-night date is not an empty period');
    });

    testWidgets('while any date is pending the section is the header with a spinner and no rows',
        (WidgetTester tester) async {
      await pumpState(
          tester,
          UpcomingEvents(<UpcomingDate>[
            UpcomingDate(
                frameDate: _day(10, 23),
                night: CurrentInput<EventNight>.ready(
                    null, EventNight.computed(frameDate: _day(10, 23), rows: <EvaluatedEvent>[_informationalRow('Equinox', _at(10, 23))]))),
            UpcomingDate(frameDate: _day(10, 24), night: const CurrentInput<EventNight>.pending(null)),
          ]));

      expect(find.text('Upcoming events'), findsOneWidget);
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.byType(AstrEventRow), findsNothing);
      expect(find.text(UpcomingEventsSection.emptyCaption), findsNothing);
    });

    testWidgets('no dates yet is loading and never an empty period', (WidgetTester tester) async {
      await pumpState(tester, UpcomingEvents(const <UpcomingDate>[]));

      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.text(UpcomingEventsSection.emptyCaption), findsNothing);
    });

    testWidgets('a night that could not be built at all is that date failing, with Retry only when retryable',
        (WidgetTester tester) async {
      await pumpState(
          tester,
          UpcomingEvents(<UpcomingDate>[
            UpcomingDate(
                frameDate: _day(10, 23),
                night: CurrentInput<EventNight>.ready(
                    null, EventNight.computed(frameDate: _day(10, 23), rows: <EvaluatedEvent>[_informationalRow('Equinox', _at(10, 23))]))),
            UpcomingDate(frameDate: _day(10, 24), night: CurrentInput<EventNight>.failed(null, StateError('x'))),
          ]));

      expect(find.text('Equinox'), findsOneWidget);
      expect(find.text(AstrEventList.failureWords), findsOneWidget);
      expect(find.text(UpcomingEventsSection.emptyCaption), findsNothing);
    });

    testWidgets('seven dates of long names at 320 wide and text scale 2.0 overflow nowhere and drop no row',
        (WidgetTester tester) async {
      await pumpState(
          tester,
          seven((DateTime day) => EventNight.computed(frameDate: day, rows: <EvaluatedEvent>[
                for (int i = 0; i < 3; i++)
                  _informationalRow('Event ${day.day}-$i with a long enough name to wrap on a narrow screen', _at(10, day.day, 12 + i)),
              ])),
          width: 320,
          scale: 2);

      expect(tester.takeException(), isNull);
      expect(find.byType(AstrEventRow), findsNWidgets(21));
      expect(find.textContaining('more'), findsNothing, reason: 'no cap and so no words about one');
    });

    testWidgets('at a wide phone the date sits beside its rows and at 320 it moves above them',
        (WidgetTester tester) async {
      final UpcomingEvents state = seven((DateTime day) =>
          EventNight.computed(frameDate: day, rows: <EvaluatedEvent>[_informationalRow('Equinox ${day.day}', _at(10, day.day))]));
      await pumpState(tester, state);
      final Offset wideDay = tester.getTopLeft(find.text('23'));
      final Offset wideRow = tester.getTopLeft(find.text('Equinox 23'));
      expect(wideRow.dx, greaterThan(wideDay.dx + 40), reason: 'beside: the row starts after the 55 column');

      await pumpState(tester, state, width: 320);
      await tester.pump();
      final Offset narrowDay = tester.getTopLeft(find.text('23'));
      final Offset narrowRow = tester.getTopLeft(find.text('Equinox 23'));
      expect(narrowRow.dy, greaterThan(narrowDay.dy), reason: 'stacked: the date line is above the rows');
    });
  });
}
