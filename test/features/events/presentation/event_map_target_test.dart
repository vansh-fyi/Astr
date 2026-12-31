// What this tests: the map control of an event row (Phase 19 plan 18; CONTEXT D-15, D-16; T-19-24; owner answers
// OPEN-4b, OPEN-6). A supported object opens the Sky Map through /sky-map?find=<name> and shows no toast; an
// object the Map does not hold shows one toast in the owner's words and goes nowhere; an event with no object has
// no control; the control is named "Show on Sky Map, [event]"; a name that cannot travel in the route gives no
// target; and the conjunction rule is its first-named object. Whether the Map holds an object is read from
// `skyMapHolds`, so these tests use a body, a star and a satellite object rather than a list of event types.
// Every event and object is made up; nothing opens a connection.
import 'package:astr/core/design/astr_event.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/events/index.dart';
import 'package:astr/features/sky_map/sky_search.dart' show skyMapHolds;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/data/latest.dart' as tz_data;

DateTime _utc(int day, int hour) => DateTime.utc(2026, 10, day, hour);

CelestialEvent _event(String name, EventType type, List<EventTarget> targets) => CelestialEvent.informational(
    id: name, type: type, name: name, occurrenceUtc: _utc(11, 20), targets: targets);

CelestialObject _object(String name, CelestialType type) =>
    CelestialObject(id: name.toLowerCase(), name: name, type: type, iconPath: '');

EvaluatedEvent _row(CelestialEvent event) => EvaluatedEvent(
      event: event,
      role: EventFrameRole.occurrence,
      visibility: CurrentInput<EventVisibility>.ready(null, EventVisibility.informational(reference: event.occurrenceUtc)),
    );

const GeoLocation _dehradun = GeoLocation(latitude: 30.32, longitude: 78.03, name: 'Dehradun');

/// A host with a real router, so a tap on the control is a real navigation: Home holds [child]; /sky-map shows the
/// `find` it was handed.
Widget _router(Widget Function(BuildContext) child, {required List<String?> opened}) => MaterialApp.router(
      routerConfig: GoRouter(routes: <RouteBase>[
        GoRoute(
            path: '/',
            builder: (BuildContext context, GoRouterState state) => Scaffold(body: Builder(builder: child))),
        GoRoute(
            path: '/sky-map',
            builder: (BuildContext context, GoRouterState state) {
              opened.add(state.uri.queryParameters['find']);
              return Scaffold(body: Text('Sky Map for ${state.uri.queryParameters['find']}'));
            }),
      ]),
    );

void main() {
  setUpAll(tz_data.initializeTimeZones);

  group('the target of an event', () {
    test('a conjunction opens its first-named object, not the second', () {
      final EventMapTarget? target = eventMapTarget(_event('Mars and Jupiter', EventType.conjunction,
          const <EventTarget>[BodyEventTarget(CelestialBody.mars), BodyEventTarget(CelestialBody.jupiter)]));
      expect(target!.name, 'Mars');
      expect(target.location, '/sky-map?find=Mars');
    });

    test('a body event opens that body, including the Moon and the Sun', () {
      expect(eventMapTarget(_event('Full Moon', EventType.moonPhase, const <EventTarget>[BodyEventTarget(CelestialBody.moon)]))!.name,
          'Moon');
      expect(eventMapTarget(_event('September equinox', EventType.equinox, const <EventTarget>[BodyEventTarget(CelestialBody.sun)]))!.name,
          'Sun');
    });

    test('an event with no associated object has no target', () {
      expect(eventMapTarget(_event('Nothing to point at', EventType.equinox, const <EventTarget>[])), isNull);
    });

    test('a meteor shower radiant has no target until the Map can hold one (OPEN-4b)', () {
      expect(
          eventMapTarget(_event('Perseids', EventType.meteorShower,
              const <EventTarget>[FixedEventTarget('Perseids radiant', 48, 58)])),
          isNull);
    });

    test('every Solar System body the events name is held by the Map (its own rule)', () {
      for (final CelestialBody body in CelestialBody.values) {
        final EventMapTarget target =
            eventMapTarget(_event(body.displayName, EventType.opposition, <EventTarget>[BodyEventTarget(body)]))!;
        expect(skyMapHolds(target.object), isTrue, reason: '${body.displayName} must be on the Map');
      }
    });

    test('a name of 80 characters travels; a longer or untrimmed one gives no target (T-19-24)', () {
      final String eighty = 'A' * 80;
      expect(eventMapTargetOf(_object(eighty, CelestialType.star)), isNotNull);
      expect(eventMapTargetOf(_object('A' * 81, CelestialType.star)), isNull);
      expect(eventMapTargetOf(_object('', CelestialType.star)), isNull);
      expect(eventMapTargetOf(_object(' Vega', CelestialType.star)), isNull);
    });

    test('the query is encoded by Uri, so text cannot add a parameter', () {
      final EventMapTarget target = eventMapTargetOf(_object('Alpha&iss=1 #x', CelestialType.star))!;
      expect(target.location, '/sky-map?find=Alpha%26iss%3D1+%23x');
      expect(Uri.parse(target.location).queryParameters.keys, <String>['find']);
      expect(Uri.parse(target.location).queryParameters['find'], 'Alpha&iss=1 #x');
    });
  });

  group('the control on a row', () {
    EventRowContent contentOf(CelestialEvent event) => eventRowContent(
        _row(event), AstrContext(selectedDate: _utc(11, 20), location: _dehradun), _utc(11, 20));

    testWidgets('a supported object opens /sky-map?find=Jupiter and shows no toast', (WidgetTester tester) async {
      final List<String?> opened = <String?>[];
      final EventRowContent content = contentOf(
          _event('Jupiter at opposition', EventType.opposition, const <EventTarget>[BodyEventTarget(CelestialBody.jupiter)]));
      await tester.pumpWidget(_router((BuildContext context) => eventRowWidget(context, content, map: true), opened: opened));

      await tester.tap(find.bySemanticsLabel('Show on Sky Map, Jupiter at opposition'));
      await tester.pumpAndSettle();

      expect(opened, <String?>['Jupiter']);
      expect(find.text('Sky Map for Jupiter'), findsOneWidget);
      expect(find.byType(AstrToast), findsNothing);
    });

    testWidgets('an object the Map does not hold shows one toast in the owner words and navigates nowhere',
        (WidgetTester tester) async {
      final List<String?> opened = <String?>[];
      final EventMapTarget target = eventMapTargetOf(_object('Hubble', CelestialType.satellite))!;
      await tester.pumpWidget(_router(
          (BuildContext context) => TextButton(onPressed: () => openMapTarget(context, target), child: const Text('go')),
          opened: opened));

      await tester.tap(find.text('go'));
      await tester.pump();

      expect(find.byType(AstrToast), findsOneWidget);
      expect(find.text('Satellites are not supported by Sky Map'), findsOneWidget);
      expect(find.textContaining('star map'), findsNothing, reason: 'OPEN-6: the name of the app, Sky Map');
      expect(opened, isEmpty);
      expect(find.text('go'), findsOneWidget, reason: 'still on the same screen');
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('an event with no object draws no map control and no placeholder', (WidgetTester tester) async {
      final EventRowContent content = contentOf(_event('Just a time', EventType.equinox, const <EventTarget>[]));
      await tester.pumpWidget(_router((BuildContext context) => eventRowWidget(context, content, map: true), opened: <String?>[]));

      expect(content.mapTarget, isNull);
      expect(find.text('Just a time'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Show on Sky Map')), findsNothing);
    });

    testWidgets('the control is named Show on Sky Map followed by the event name', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final EventRowContent content = contentOf(
          _event('Full Moon', EventType.moonPhase, const <EventTarget>[BodyEventTarget(CelestialBody.moon)]));
      await tester.pumpWidget(_router((BuildContext context) => eventRowWidget(context, content, map: true), opened: <String?>[]));

      expect(find.bySemanticsLabel('Show on Sky Map, Full Moon'), findsOneWidget);
      expect(tester.widget<AstrEventRow>(find.byType(AstrEventRow)).mapLabel, 'Show on Sky Map');
      handle.dispose();
    });

    testWidgets('openEventOnMap on an event with no target does nothing', (WidgetTester tester) async {
      final List<String?> opened = <String?>[];
      final CelestialEvent event = _event('Just a time', EventType.equinox, const <EventTarget>[]);
      await tester.pumpWidget(_router(
          (BuildContext context) => TextButton(onPressed: () => openEventOnMap(context, event), child: const Text('go')),
          opened: opened));

      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      expect(opened, isEmpty);
      expect(find.byType(AstrToast), findsNothing);
    });

    testWidgets('openEventOnMap opens the first-named object of a conjunction', (WidgetTester tester) async {
      final List<String?> opened = <String?>[];
      final CelestialEvent event = _event('Venus and Saturn conjunction', EventType.conjunction,
          const <EventTarget>[BodyEventTarget(CelestialBody.venus), BodyEventTarget(CelestialBody.saturn)]);
      await tester.pumpWidget(_router(
          (BuildContext context) => TextButton(onPressed: () => openEventOnMap(context, event), child: const Text('go')),
          opened: opened));

      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      expect(opened, <String?>['Venus']);
    });
  });
}
