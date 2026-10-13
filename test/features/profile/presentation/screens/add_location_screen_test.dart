import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/repositories/i_geocoding_repository.dart';
import 'package:astr/features/context/presentation/providers/geocoding_provider.dart';
import 'package:astr/features/profile/presentation/providers/user_locations_provider.dart';
import 'package:astr/features/profile/presentation/screens/add_location_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import '../widgets/location_options_sheet_test.dart' show LocationsSpy, place;

void main() {
  Finder field(String label) => find.descendant(
      of: find.widgetWithText(AstrGlassTextField, label),
      matching: find.byType(TextField));
  testWidgets('search selects a result and fills manual fields',
      (WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(overrides: <Override>[
      geocodingRepositoryProvider.overrideWithValue(FakeGeocoding()),
    ], child: const MaterialApp(home: AddLocationScreen())));
    await tester.enterText(field('Search'), 'Hill');
    await tester.pump(const Duration(milliseconds: 501));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hill, Country').last);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field('Name')).controller!.text,
        'Hill, Country');
    expect(
        tester.widget<TextField>(field('Latitude')).controller!.text, '12.0');
    expect(
        tester
            .widgetList<AstrChoiceGroup<bool>>(
                find.byType(AstrChoiceGroup<bool>))
            .first
            .selected,
        isFalse);
  });
  testWidgets('manual entry validates empty and invalid latitude',
      (WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(overrides: <Override>[
      userLocationsNotifierProvider.overrideWith(LocationsSpy.new),
    ], child: const MaterialApp(home: AddLocationScreen())));
    await tester.tap(find.text('Enter coordinates manually'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save Location'));
    await tester.tap(find.text('Save Location'));
    await tester.pump();
    expect(find.text('Please fill in all fields'), findsOneWidget);
    await tester.enterText(field('Name'), 'Test');
    await tester.enterText(field('Latitude'), '95');
    await tester.enterText(field('Longitude'), '12');
    await tester.ensureVisible(find.text('Save Location'));
    await tester.tap(find.text('Save Location'));
    await tester.pump();
    expect(find.text('Latitude must be between -90 and 90'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('edit prefills fields and names the Update action',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
        home: AddLocationScreen(
            locationToEdit: place.copyWith(latitude: -1, longitude: -2))));
    expect(find.text('Edit Location'), findsOneWidget);
    expect(find.text('Update Location'), findsOneWidget);
    expect(tester.widget<TextField>(field('Name')).controller!.text, 'Hill');
    expect(
        tester
            .widgetList<AstrChoiceGroup<bool>>(
                find.byType(AstrChoiceGroup<bool>))
            .every((AstrChoiceGroup<bool> g) => g.selected == false),
        isTrue);
  });
}

class FakeGeocoding implements IGeocodingRepository {
  @override
  Future<Either<Failure, List<GeoLocation>>> searchLocations(
          String query) async =>
      const Right(<GeoLocation>[
        GeoLocation(latitude: -12, longitude: 20, name: 'Hill, Country'),
        GeoLocation(latitude: 2, longitude: 3, name: 'Park, Country')
      ]);
  @override
  Future<Either<Failure, String>> getPlaceName(double lat, double lon) async =>
      const Right('Hill');
}
