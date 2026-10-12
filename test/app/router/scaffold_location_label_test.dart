// The header names the place by its origin, so a picked place is never
// labelled as the current location and no colour has to carry the meaning.
import 'package:astr/app/router/scaffold_with_nav_bar.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime tInstant = DateTime.utc(2026, 10, 11, 20);
  AstrContext at(SelectionOrigin origin, {String? name}) => AstrContext(
      selectedDate: tInstant, location: GeoLocation(latitude: 1, longitude: 2, placeName: name), origin: origin);

  test('a fresh fix is the current location', () {
    expect(ScaffoldWithNavBar.locationLabel(at(SelectionOrigin.currentFix, name: 'Greenwich')), 'Current Location');
  });

  test('a picked place shows its name, and never claims to be current', () {
    expect(ScaffoldWithNavBar.locationLabel(at(SelectionOrigin.manual, name: 'Tromsø')), 'Tromsø');
    expect(ScaffoldWithNavBar.locationLabel(at(SelectionOrigin.manual)), 'Selected location');
  });

  test('a stored fix is labelled as last known until named', () {
    expect(ScaffoldWithNavBar.locationLabel(at(SelectionOrigin.lastKnown)), 'Last known location');
  });

  test('no selection asks for one', () {
    expect(ScaffoldWithNavBar.locationLabel(null), 'Choose a location');
  });
}
