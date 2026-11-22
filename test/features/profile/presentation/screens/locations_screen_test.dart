import 'package:astr/features/profile/domain/entities/user_location.dart';
import 'package:astr/features/profile/presentation/providers/user_locations_provider.dart';
import 'package:astr/features/profile/presentation/screens/locations_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../widgets/location_options_sheet_test.dart' show LocationsSpy, place;

void main() {
  testWidgets('Locations reports a repository error', (WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(overrides: <Override>[
      userLocationsNotifierProvider.overrideWith(FailedLocations.new),
    ], child: const MaterialApp(home: LocationsScreen())));
    await tester.pumpAndSettle();
    expect(find.text('Locations unavailable'), findsOneWidget);
  });
  testWidgets('Locations shows named places, the Pinned pill and options, with no Stale pill',
      (WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(overrides: <Override>[
      userLocationsNotifierProvider.overrideWith(() =>
          LocationsSpy(locations: <UserLocation>[
            place,
            place.copyWith(id: 'pinned', name: 'Pinned Hill', isPinned: true)
          ])),
    ], child: const MaterialApp(home: LocationsScreen())));
    await tester.pumpAndSettle();
    // The first place is long unviewed, so it is stale; staleness is not drawn.
    expect(UserLocationsNotifier.isStale(place), isTrue);
    expect(find.text('Stale'), findsNothing);
    expect(find.text('Pinned'), findsOneWidget);
    expect(find.bySemanticsLabel('Options for Hill'), findsOneWidget);
    expect(find.text('1.0000, 2.0000'), findsNWidgets(2));
  });
  testWidgets('empty Locations offers Add location',
      (WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(overrides: <Override>[
      userLocationsNotifierProvider.overrideWith(LocationsSpy.new),
    ], child: const MaterialApp(home: LocationsScreen())));
    expect(find.text('Loading locations'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('No saved locations'), findsOneWidget);
    expect(find.text('Add location'), findsOneWidget);
  });
}

class FailedLocations extends UserLocationsNotifier {
  @override
  Future<List<UserLocation>> build() async => throw Exception('offline');
}
