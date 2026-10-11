// The header names the place by its origin, so a picked place is never
// labelled as the current location and no colour has to carry the meaning.
import 'package:astr/app/router/scaffold_with_nav_bar.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/dashboard/domain/entities/weather.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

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

  group('caption', () {
    final DateTime clock = DateTime(2026, 10, 11, 21);
    Weather updatedAgo(Duration age, {bool stale = false}) =>
        Weather(cloudCover: 10, lastUpdated: clock.subtract(age), isStale: stale);

    test('names the resolved place when geocoding found one', () {
      expect(ScaffoldWithNavBar.placeCaption(at(SelectionOrigin.currentFix, name: 'Greater London')), 'Greater London');
      expect(ScaffoldWithNavBar.placeCaption(at(SelectionOrigin.currentFix)), isNull);
    });

    test('says how fresh the weather is, in words', () {
      expect(ScaffoldWithNavBar.updatedCaption(updatedAgo(Duration.zero), now: clock), 'Updated now');
      expect(ScaffoldWithNavBar.updatedCaption(updatedAgo(const Duration(minutes: 23)), now: clock), 'Updated 23 minutes ago');
      expect(ScaffoldWithNavBar.updatedCaption(updatedAgo(const Duration(hours: 3)), now: clock), 'Updated ${DateFormat.jm().format(clock.subtract(const Duration(hours: 3)))}');
      expect(ScaffoldWithNavBar.updatedCaption(null, now: clock), isNull);
    });

    test('out-of-date weather says so', () {
      expect(ScaffoldWithNavBar.updatedCaption(updatedAgo(const Duration(hours: 2), stale: true), now: clock),
          'Updated ${DateFormat.jm().format(clock.subtract(const Duration(hours: 2)))}, out of date');
    });
  });
}
