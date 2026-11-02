// A list row states rise and set in words, in the observed place's time zone,
// and never reads a missing or failed calculation as a time.
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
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
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => FixedObserver(delhi)),
          objectEventsResultProvider(object).overrideWith((Ref ref) async =>
              events(ref.watch(objectEventsInputKeyProvider(object)))),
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
          objectEventsResultProvider(object).overrideWith((Ref ref) async =>
              CurrentInput<ObjectEvents>.ready(
                  ref.watch(objectEventsInputKeyProvider(object)),
                  ObjectEvents(
                      rise: DateTime.utc(2025, 1, 1, 13, 10),
                      set: DateTime.utc(2025, 1, 2, 23, 42)),
                  availability: Availability.available)),
        ],
        child: MaterialApp(
            home: Scaffold(
                body: ObjectListItem(object: object, onTap: () => taps++)))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Rises 18:40 · Sets 05:12 · UTC+5:30'), findsOneWidget);
    expect(find.text('Mag 1.2'), findsOneWidget);
    await tester.tap(find.text('Star'));
    expect(taps, 1);
  });

  testWidgets('a pending calculation is words, not times', (WidgetTester tester) async {
    await pump(tester, (_) => Completer<CurrentInput<ObjectEvents>>().future);
    expect(find.text('Calculating rise and set'), findsOneWidget);
  });

  testWidgets('a failed calculation is unavailable, never --:--', (WidgetTester tester) async {
    await pump(
        tester,
        (ObserverInputKey? key) => CurrentInput<ObjectEvents>.failed(
            key, StateError('down'),
            availability: Availability.unavailable));
    expect(find.text('Rise and set unavailable'), findsOneWidget);
    expect(find.textContaining('--:--'), findsNothing);
  });

  testWidgets('an undetermined time reads unknown, not a placeholder time', (WidgetTester tester) async {
    await pump(
        tester,
        (ObserverInputKey? key) => CurrentInput<ObjectEvents>.ready(
            key, ObjectEvents(rise: DateTime.utc(2025, 1, 1, 13, 10)),
            availability: Availability.available));
    expect(find.text('Rises 18:40 · Sets unknown · UTC+5:30'), findsOneWidget);
  });
}
