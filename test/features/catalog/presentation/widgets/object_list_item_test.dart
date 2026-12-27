// A list row states rise and set in words, in the observed place's time zone,
// from the object's typed day (11-05): a certified time, a confirmed answer,
// an indeterminate event, or why nothing was calculated. It never reads a
// missing or failed calculation as a time.
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/catalog/presentation/widgets/object_list_item.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../../dashboard/presentation/widgets/conditions_card_test.dart' show FixedObserver;
import '../providers/object_input_state_test.dart' show ObjectSky, computedDay, crossing, unknownSlot;

void main() {
  setUpAll(tz_data.initializeTimeZones);
  const CelestialObject object = CelestialObject(
      id: 'star',
      name: 'Star',
      type: CelestialType.star,
      iconPath: '',
      magnitude: 1.2);
  const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);

  Future<int> pump(WidgetTester tester,
      FutureOr<CurrentInput<ObjectEvents>> Function(ObserverInputKey? key) events) async {
    int taps = 0;
    // A fresh scope for each outcome.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => FixedObserver(delhi)),
          objectEventsResultProvider(ObjectEventsKey(object)).overrideWith((Ref ref) async =>
              events(ref.watch(objectEventsInputKeyProvider(ObjectEventsKey(object))))),
        ],
        child: MaterialApp(
            home: Scaffold(
                body: ObjectListItem(object: object, onTap: () => taps++)))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    return taps;
  }

  testWidgets('row states rise and set in the place\'s time and activates once',
      (WidgetTester tester) async {
    int taps = 0;
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => FixedObserver(delhi)),
          objectEventsResultProvider(ObjectEventsKey(object)).overrideWith((Ref ref) async =>
              CurrentInput<ObjectEvents>.ready(
                  ref.watch(objectEventsInputKeyProvider(ObjectEventsKey(object))),
                  ObjectEvents(computedDay(DateTime.utc(2025, 1, 1),
                      rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(2025, 1, 1, 13, 10)),
                      set: crossing(AstronomyCrossingKind.set, DateTime.utc(2025, 1, 2, 23, 42)))),
                  availability: Availability.available)),
        ],
        child: MaterialApp(
            home: Scaffold(
                body: ObjectListItem(object: object, onTap: () => taps++)))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Rises 18:40 · Sets 05:12'), findsOneWidget);
    // The end of the row carries the verdict (Good, Too cloudy...), never the magnitude (owner-directed, Phase 18 UAT).
    expect(find.text('Mag 1.2'), findsNothing);
    await tester.tap(find.text('Star'));
    expect(taps, 1);
  });

  testWidgets('a pending calculation is words, not times', (WidgetTester tester) async {
    await pump(tester, (_) => Completer<CurrentInput<ObjectEvents>>().future);
    expect(find.text('Calculating rise and set'), findsOneWidget);
  });

  CurrentInput<ObjectEvents> day(ObserverInputKey? key, AstronomyOutcome<DailyAstronomyEvents> outcome) =>
      CurrentInput<ObjectEvents>.ready(key, ObjectEvents(outcome), availability: Availability.available);

  testWidgets('a failed calculation is unavailable, never --:--', (WidgetTester tester) async {
    await pump(
        tester,
        (ObserverInputKey? key) => day(
            key, const AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.kernelLoad, recoverable: true)));
    expect(find.text('Rise and set unavailable'), findsOneWidget);
    expect(find.textContaining('--:--'), findsNothing);
  });

  testWidgets('an indeterminate set is unavailable beside a certified rise, never an absence', (WidgetTester tester) async {
    await pump(
        tester,
        (ObserverInputKey? key) => day(
            key,
            computedDay(DateTime.utc(2025, 1, 1),
                rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(2025, 1, 1, 13, 10)), set: unknownSlot)));
    expect(find.text('Rises 18:40 · Set unavailable'), findsOneWidget);
  });

  testWidgets('a confirmed absence and a whole day are stated as answers for the date', (WidgetTester tester) async {
    await pump(
        tester,
        (ObserverInputKey? key) => day(
            key,
            computedDay(DateTime.utc(2025, 1, 1),
                rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(2025, 1, 1, 13, 10)))));
    expect(find.text('Rises 18:40 · No set on this date'), findsOneWidget);
    await pump(tester,
        (ObserverInputKey? key) => day(key, computedDay(DateTime.utc(2025, 1, 1), whole: AstronomyHorizonState.alwaysAbove)));
    expect(find.text('Stays above the horizon'), findsOneWidget);
  });

  testWidgets('an unsupported date, a height requirement and no sky position each say so', (WidgetTester tester) async {
    await pump(tester,
        (ObserverInputKey? key) => day(key, const AstronomyDateUnsupported<DailyAstronomyEvents>(AstronomyCoverageLimit.earthRotation)));
    expect(find.text('Date not supported'), findsOneWidget);
    await pump(tester, (ObserverInputKey? key) => day(key, const AstronomyVerifiedHeightRequired<DailyAstronomyEvents>()));
    expect(find.text('Needs verified height'), findsOneWidget);
    await pump(
        tester,
        (ObserverInputKey? key) => CurrentInput<ObjectEvents>.failed(key, const ObjectInputUnsupported('Star'),
            availability: Availability.missingCoverage));
    expect(find.text('No sky position'), findsOneWidget);
  });

  testWidgets('the row reads the same typed day as the detail and drops a superseded place (11-05 Task 2)',
      (WidgetTester tester) async {
    const CelestialObject sirius = CelestialObject(
        id: 'sirius', name: 'Sirius', type: CelestialType.star, iconPath: '', magnitude: -1.46, ra: 101.287, dec: -16.716);
    const GeoLocation london = GeoLocation(latitude: 51.5, longitude: -0.1);
    final ObjectSky sky = ObjectSky()..hold[delhi.latitude] = Completer<void>();
    final FixedObserver observer = FixedObserver(delhi);
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => observer),
          qualifiedObservingEphemerisProvider.overrideWithValue(sky),
        ],
        child: MaterialApp(home: Scaffold(body: ObjectListItem(object: sirius, onTap: () {})))));
    await tester.pump();
    expect(find.text('Calculating rise and set'), findsOneWidget);
    observer.select(london);
    await tester.pump();
    expect(find.text('Calculating rise and set'), findsOneWidget, reason: 'the new place is pending in its first frame');
    for (int i = 0; i < 6; i++) {
      await tester.pump();
    }
    expect(find.text('Rises 08:06 · Sets 20:06'), findsOneWidget, reason: 'the fixed direction at the standard altitude');
    sky.release(delhi.latitude);
    for (int i = 0; i < 6; i++) {
      await tester.pump();
    }
    expect(find.text('Rises 08:06 · Sets 20:06'), findsOneWidget, reason: 'the late reply for Delhi is dropped');
  });
}
