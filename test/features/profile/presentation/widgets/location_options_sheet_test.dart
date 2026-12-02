import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/profile/domain/entities/user_location.dart';
import 'package:astr/features/profile/presentation/providers/user_locations_provider.dart';
import 'package:astr/features/profile/presentation/widgets/location_options_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final UserLocation place = UserLocation(
    id: 'place',
    name: 'Hill',
    latitude: 1,
    longitude: 2,
    h3Index: '',
    lastViewedTimestamp: DateTime(2020),
    isPinned: false,
    createdAt: DateTime(2020));

class LocationsSpy extends UserLocationsNotifier {
  LocationsSpy({this.locations = const <UserLocation>[]});
  final List<UserLocation> locations;
  int deletes = 0;
  int pins = 0;
  @override
  Future<List<UserLocation>> build() async => locations;
  @override
  Future<void> deleteLocation(String id) async {
    deletes++;
  }

  @override
  Future<bool> togglePinned(String id) async {
    pins++;
    return true;
  }
}

class ObserverSpy extends AstrContextNotifier {
  ObserverSpy({this.resetFails = false});
  final bool resetFails;
  int resets = 0;

  @override
  Future<AstrContext> build() async => AstrContext(
      selectedDate: DateTime(2025),
      location: resetFails
          ? const GeoLocation(latitude: 1.00001, longitude: 2)
          : const GeoLocation(latitude: 3, longitude: 4),
      origin: resetFails ? SelectionOrigin.manual : SelectionOrigin.currentFix);

  @override
  Future<void> refreshLocation(
      {LocationAttemptOrigin origin = LocationAttemptOrigin.automatic}) async {
    resets++;
    state = AsyncError<AstrContext>(
        StateError('No device fix'), StackTrace.current);
  }
}

void main() {
  Future<void> open(WidgetTester tester, LocationsSpy spy,
      {ObserverSpy? observer}) async {
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          userLocationsNotifierProvider.overrideWith(() => spy),
          astrContextProvider.overrideWith(() => observer ?? ObserverSpy()),
        ],
        child: MaterialApp(home: Scaffold(
            body: Consumer(builder: (BuildContext context, WidgetRef ref, _) {
          ref
            ..watch(userLocationsNotifierProvider)
            ..watch(astrContextProvider);
          return AstrGlassButton(
              label: 'Options',
              onPressed: () => showLocationOptions(context, ref, place));
        })))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Options'));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'deleting a nearby selected place reports only the successful delete',
      (WidgetTester tester) async {
    final LocationsSpy spy = LocationsSpy();
    final ObserverSpy observer = ObserverSpy(resetFails: true);
    await open(tester, spy, observer: observer);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(spy.deletes, 1);
    expect(observer.resets, 1);
    expect(find.text('Hill deleted'), findsOneWidget);
    expect(find.textContaining('Reset to current location'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final bool confirm in <bool>[false, true]) {
    testWidgets(
        confirm
            ? 'explicit Delete removes the place'
            : 'Cancel keeps the place', (WidgetTester tester) async {
      final LocationsSpy spy = LocationsSpy();
      await open(tester, spy);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Pin'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(spy.deletes, 0);
      expect(find.text('Delete Hill?'), findsOneWidget);
      await tester.tap(find.text(confirm ? 'Delete' : 'Cancel'));
      await tester.pumpAndSettle();
      expect(spy.deletes, confirm ? 1 : 0);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets('Pin updates once and reports the new state',
      (WidgetTester tester) async {
    final LocationsSpy spy = LocationsSpy();
    await open(tester, spy);
    await tester.tap(find.text('Pin'));
    await tester.pumpAndSettle();
    expect(spy.pins, 1);
    expect(find.text('Location pinned'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
