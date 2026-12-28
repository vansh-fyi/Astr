// What this tests: Home's Events of today (Phase 19 plan 16; CONTEXT D-14, UX-02; T-19-25). The section reads the
// keyed events provider and puts it into the shared events list and row: informational rows give a time in the
// observed place's zone and nothing else, rateable rows give the Objects tag, tone and window read from the one
// projection, and every provider state has its own words. The first group runs the real providers over the
// scripted source, sky and weather of the events provider tests (so ownership, staleness and Retry are real);
// the second scripts the state so each outcome and the overflow backstop can be drawn exactly. Every event,
// name and time is made up; nothing opens a connection.
import 'package:astr/core/design/astr_event.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_visibility_provider.dart'
    show CatalogueVisibilityTag, kCatalogueNotVisibleTag;
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/events/index.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../catalog/presentation/providers/catalogue_visibility_provider_test.dart' show VisibilityRig;
import 'events_provider_test.dart'
    show EventTargets, FakeEventSource, conjunction, down, frame11, informational, rigFor, zoneFollowsPlace;

DateTime _utc(int day, int hour, [int minute = 0]) => DateTime.utc(2026, 10, day, hour, minute);

/// Dehradun, India: UTC+5:30 all year, a zone no test host is likely to share.
const GeoLocation _dehradun = GeoLocation(latitude: 30.32, longitude: 78.03, name: 'Dehradun');
const GeoLocation _paris = GeoLocation(latitude: 48.85, longitude: 2.35, name: 'Paris');

class _FixedContext extends AstrContextNotifier {
  _FixedContext(this.initial);
  final AstrContext initial;
  @override
  Future<AstrContext> build() async => initial;
}

/// The shared test host: a scrolling column at a phone width, with text scaled as asked.
Widget _host(Widget child, {double width = 390, double scale = 1}) => MaterialApp(
      builder: (BuildContext context, Widget? app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: app!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(child: SizedBox(width: width, child: child)),
        ),
      ),
    );

EvaluatedEvent _informationalRow(String name, DateTime at, {EventType type = EventType.equinox}) => EvaluatedEvent(
      event: CelestialEvent.informational(id: name, type: type, name: name, occurrenceUtc: at),
      role: EventFrameRole.occurrence,
      visibility: CurrentInput<EventVisibility>.ready(
          null, EventVisibility.informational(reference: at)),
    );

void main() {
  setUpAll(tz_data.initializeTimeZones);

  group('with the real providers', () {
    late VisibilityRig rig;
    tearDown(() => rig.dispose());

    Future<void> pumpHome(WidgetTester tester, VisibilityRig made) async {
      rig = made;
      await tester.pumpWidget(UncontrolledProviderScope(
        container: rig.container,
        child: _host(const EventsOfToday()),
      ));
      await settle(tester);
    }

    Finder rows() => find.byType(AstrEventRow);

    testWidgets('an informational event shows its name and its time in the observed zone, nothing else',
        (WidgetTester tester) async {
      // 00:30 UTC on the 12th is 01:30 in London (UTC+1): after midnight, under the night of the 11th.
      await pumpHome(
          tester,
          rigFor(FakeEventSource(<CelestialEvent>[informational('September equinox', _utc(12, 0, 30))]),
              extra: <Override>[zoneFollowsPlace]));

      expect(find.text('Events of today'), findsOneWidget);
      expect(rows(), findsOneWidget);
      expect(find.text('September equinox'), findsOneWidget);
      expect(find.text('01:30'), findsOneWidget, reason: 'London time, not UTC and not the host zone');
      expect(find.text('00:30'), findsNothing);
      expect(find.byType(AstrPill), findsNothing, reason: 'an informational row has no tag');
      expect(find.text('See all'), findsNothing);
    });

    testWidgets('a rateable event shows the Objects tag, its tone from the one mapping, and its window',
        (WidgetTester tester) async {
      await pumpHome(
          tester,
          rigFor(FakeEventSource(<CelestialEvent>[conjunction()]),
              extra: <Override>[zoneFollowsPlace]));

      expect(find.text('Mars and Jupiter'), findsOneWidget);
      final AstrPill pill = tester.widget<AstrPill>(find.byType(AstrPill));
      expect(pill.quiet, isFalse);
      expect(pill.tone, isNotNull);
      expect(pill.tone, CatalogueVisibilityTag(pill.text).tone,
          reason: 'the tone is the one Objects word-to-tone mapping');
      expect(<String>['Excellent', 'Good', 'Fair', 'Poor', 'Very poor'], contains(pill.text));
      expect(find.textContaining(RegExp(r'^(from|until) \d\d:\d\d')), findsOneWidget);
      expect(find.text('23:00'), findsNothing, reason: 'the occurrence time is not repeated on a rateable row');
    });

    testWidgets('a row with an object has the map control and a row with none has no control (D-15)',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await pumpHome(
          tester,
          rigFor(
              FakeEventSource(<CelestialEvent>[conjunction(), informational('September equinox', _utc(11, 22))]),
              extra: <Override>[zoneFollowsPlace]));

      expect(rows(), findsNWidgets(2));
      expect(find.bySemanticsLabel('Show on Sky Map, Mars and Jupiter'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Show on Sky Map, September equinox')), findsNothing,
          reason: 'an event with no associated object draws no control');
      handle.dispose();
    });

    testWidgets('a night with no opportunity reads Not visible with its mapped tone', (WidgetTester tester) async {
      await pumpHome(
          tester,
          rigFor(FakeEventSource(<CelestialEvent>[conjunction()]),
              targets: EventTargets(profile: down), extra: <Override>[zoneFollowsPlace]));

      final AstrPill pill = tester.widget<AstrPill>(find.byType(AstrPill));
      expect(pill.text, kCatalogueNotVisibleTag.label);
      expect(pill.tone, kCatalogueNotVisibleTag.tone);
    });

    testWidgets('a valid empty period is one caption and no rows, never a failure',
        (WidgetTester tester) async {
      await pumpHome(tester, rigFor(FakeEventSource(), extra: <Override>[zoneFollowsPlace]));

      expect(find.text(EventsOfToday.emptyCaption), findsOneWidget);
      expect(rows(), findsNothing);
      expect(find.text(AstrEventList.failureWords), findsNothing);
    });

    testWidgets('a recoverable failure shows its pill and Retry asks the source again',
        (WidgetTester tester) async {
      final FakeEventSource source = FakeEventSource(<CelestialEvent>[informational('Back again', _utc(11, 22))])
        ..script = (_, __, int attempt) => attempt == 1
            ? const EventsFailure(CalculationFailure('Kernel unavailable'), recoverable: true)
            : null;
      await pumpHome(tester, rigFor(source, extra: <Override>[zoneFollowsPlace]));

      expect(find.text(AstrEventList.failureWords), findsOneWidget);
      expect(rows(), findsNothing, reason: 'an outage is never a quiet night');
      expect(find.text(EventsOfToday.emptyCaption), findsNothing);
      expect(find.byType(AstrBusyAction), findsOneWidget);

      await tester.tap(find.byType(AstrBusyAction));
      await settle(tester);

      expect(source.spans.length, 2);
      expect(find.text('Back again'), findsOneWidget);
      expect(find.text(AstrEventList.failureWords), findsNothing);
    });

    testWidgets('a new place or date is loading in the same frame and the old rows are not drawn',
        (WidgetTester tester) async {
      final VisibilityRig made = rigFor(
          FakeEventSource(<CelestialEvent>[informational('Only here', _utc(11, 22))]),
          extra: <Override>[zoneFollowsPlace]);
      await pumpHome(tester, made);
      expect(find.text('Only here'), findsOneWidget);

      // Another place: the very next frame has no old rows, only the header and its spinner.
      made.move(_utc(11, 21), place: _paris);
      await tester.pump();
      expect(find.text('Only here'), findsNothing);
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.text('Events of today'), findsOneWidget);
      await settle(tester);

      // Another night: loading again, and the previous night's rows are never shown under it.
      made.move(_utc(15, 21));
      await tester.pump();
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(rows(), findsNothing);
      await settle(tester);
    });
  });

  group('with a scripted state', () {
    final AstrContext dehradun = AstrContext(selectedDate: _utc(11, 20), location: _dehradun);

    Future<void> pumpState(
      WidgetTester tester,
      CurrentInput<EventNight> state, {
      double width = 390,
      double scale = 1,
    }) async {
      await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => _FixedContext(dehradun)),
          eventsOfTodayStateProvider.overrideWithValue(state),
          observerClockProvider.overrideWithValue(() => _utc(11, 20)),
        ],
        child: _host(const EventsOfToday(), width: width, scale: scale),
      ));
      await tester.pump();
      await tester.pump();
    }

    CurrentInput<EventNight> ready(EventNight night) => CurrentInput<EventNight>.ready(null, night);
    final DateTime frame = frame11;

    testWidgets('the time is the observed place zone, not UTC and not the host', (WidgetTester tester) async {
      await pumpState(
          tester, ready(EventNight.computed(frameDate: frame, rows: <EvaluatedEvent>[_informationalRow('Equinox', _utc(11, 21, 30))])));

      expect(find.text('03:00'), findsOneWidget, reason: '21:30 UTC is 03:00 in Dehradun');
      expect(find.text('21:30'), findsNothing);
    });

    testWidgets('loading is the header with a spinner and no rows', (WidgetTester tester) async {
      await pumpState(tester, const CurrentInput<EventNight>.pending(null));

      expect(find.text('Events of today'), findsOneWidget);
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.byType(AstrEventRow), findsNothing);
      expect(find.byType(AstrPill), findsNothing);
    });

    testWidgets('empty is the caption alone', (WidgetTester tester) async {
      await pumpState(tester, ready(EventNight.computed(frameDate: frame, rows: const <EvaluatedEvent>[])));

      expect(find.text('No events tonight'), findsOneWidget);
      expect(find.byType(AstrEventRow), findsNothing);
      expect(find.byType(AstrSpinner), findsNothing);
    });

    testWidgets('a non-recoverable failure has its pill and no Retry', (WidgetTester tester) async {
      await pumpState(
          tester,
          ready(EventNight.sourceFailure(
              frameDate: frame, failure: const CalculationFailure('x'), recoverable: false)));

      expect(find.text(AstrEventList.failureWords), findsOneWidget);
      expect(find.byType(AstrBusyAction), findsNothing);
      expect(find.text('No events tonight'), findsNothing);
    });

    testWidgets('a recoverable failure has its pill and a Retry', (WidgetTester tester) async {
      await pumpState(
          tester,
          ready(EventNight.sourceFailure(
              frameDate: frame, failure: const CalculationFailure('x'), recoverable: true)));

      expect(find.text(AstrEventList.failureWords), findsOneWidget);
      expect(find.byType(AstrBusyAction), findsOneWidget);
    });

    testWidgets('an unsupported date reads Date not supported and nothing else', (WidgetTester tester) async {
      await pumpState(
          tester,
          ready(EventNight.dateUnsupported(frameDate: frame, limit: AstronomyCoverageLimit.utcTai)));

      expect(find.text('Date not supported'), findsOneWidget);
      expect(find.byType(AstrBusyAction), findsNothing);
      expect(find.text(AstrEventList.failureWords), findsNothing);
      expect(find.text('No events tonight'), findsNothing);
    });

    testWidgets('a night with no darkness keeps informational rows under the one no-night pill',
        (WidgetTester tester) async {
      final EvaluatedEvent rateable = EvaluatedEvent(
        event: CelestialEvent.instantWindow(
          id: 'c',
          type: EventType.conjunction,
          name: 'Mars and Jupiter',
          occurrenceUtc: _utc(11, 23),
        ),
        role: EventFrameRole.occurrence,
        visibility: CurrentInput<EventVisibility>.ready(
            null, EventVisibility.noNight(reference: _utc(11, 12))),
      );
      await pumpState(
          tester,
          ready(EventNight.computed(
              frameDate: frame,
              noNight: true,
              rows: <EvaluatedEvent>[_informationalRow('Solstice', _utc(11, 21, 30)), rateable])));

      expect(find.text('The sky does not get dark enough tonight'), findsOneWidget);
      expect(find.text('Solstice'), findsOneWidget);
      expect(find.text('03:00'), findsOneWidget);
      expect(find.text('Mars and Jupiter'), findsOneWidget, reason: 'the event is listed, with no verdict');
      expect(find.byType(AstrPill), findsOneWidget, reason: 'only the one no-night pill');
      expect(find.text('No events tonight'), findsNothing);
    });

    testWidgets('forty rows at text scale 2.0 and 320 wide show every row with no overflow and no cap',
        (WidgetTester tester) async {
      final List<EvaluatedEvent> many = <EvaluatedEvent>[
        for (int i = 0; i < 40; i++)
          _informationalRow('Event number $i with a long enough name to wrap on a narrow screen',
              _utc(11, 12).add(Duration(minutes: i * 20))),
      ];
      await pumpState(tester, ready(EventNight.computed(frameDate: frame, rows: many)), width: 320, scale: 2);

      expect(tester.takeException(), isNull);
      expect(find.byType(AstrEventRow), findsNWidgets(40));
      for (int i = 0; i < 40; i++) {
        expect(find.textContaining('Event number $i with'), findsOneWidget);
      }
      expect(find.textContaining('more'), findsNothing, reason: 'no cap and so no words about one');
    });
  });

  group('the row content', () {
    test('every event type has a glyph and the candidates are the UI-SPEC set', () {
      expect(eventGlyph(EventType.moonPhase), TablerIcons.moon);
      expect(eventGlyph(EventType.conjunction), TablerIcons.circlesRelation);
      expect(eventGlyph(EventType.meteorShower), TablerIcons.meteor);
      expect(eventGlyph(EventType.solarEclipse), TablerIcons.sunMoon);
      expect(eventGlyph(EventType.lunarEclipse), TablerIcons.moon2);
      expect(eventGlyph(EventType.opposition), TablerIcons.planet);
      expect(eventGlyph(EventType.greatestElongation), TablerIcons.arrowsLeftRight);
      expect(eventGlyph(EventType.equinox), TablerIcons.calendarStar);
      expect(eventGlyph(EventType.solstice), TablerIcons.calendarStar);
    });

    test('an instant is a 24-hour clock in the observed place zone', () {
      final AstrContext observer = AstrContext(selectedDate: _utc(11, 20), location: _dehradun);
      expect(eventTimeLine(_utc(11, 21, 30), observer), '03:00');
      expect(eventTimeLine(_utc(11, 6, 5), observer), '11:35');
    });

    test('an informational row never carries a visibility, and a pending rateable row is the quiet pill', () {
      final AstrContext observer = AstrContext(selectedDate: _utc(11, 20), location: _dehradun);
      final EventRowContent info =
          eventRowContent(_informationalRow('Equinox', _utc(11, 21, 30)), observer, _utc(11, 20));
      expect(info.time, '03:00');
      expect(info.visibility, isNull);

      final EvaluatedEvent pending = EvaluatedEvent(
        event: CelestialEvent.instantWindow(
            id: 'c', type: EventType.conjunction, name: 'Mars and Jupiter', occurrenceUtc: _utc(11, 23)),
        role: EventFrameRole.occurrence,
        visibility: const CurrentInput<EventVisibility>.pending(null),
      );
      final EventRowContent waiting = eventRowContent(pending, observer, _utc(11, 20));
      expect(waiting.time, isNull);
      expect(waiting.visibility!.label, 'Checking visibility');
      expect(waiting.visibility!.quiet, isTrue);
    });
  });
}

/// Lets every pending future and timer settle and then draws the result. The providers run in the test's
/// fake-async zone, so a timer needs a pump to fire and a microtask needs a real turn of the event loop.
Future<void> settle(WidgetTester tester) async {
  for (int round = 0; round < 12; round++) {
    await tester.runAsync(() async {
      for (int i = 0; i < 10; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    });
    await tester.pump(const Duration(milliseconds: 50));
  }
}
