// Tests observerSelectionProvider: the shared observer carries its night and
// elevation, and never pairs a previous place's elevation with a new place.
// See docs/runtime-contracts.md, "Observer selection and asynchronous work".
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/providers/observer_selection_provider.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_elevation.dart';
import 'package:astr/features/context/domain/entities/observer_selection.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/night_window_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

class SwitchableContext extends AstrContextNotifier {
  SwitchableContext(this.initial);
  final AstrContext initial;
  @override
  Future<AstrContext> build() async => initial;
  void select(AstrContext next) => state = AsyncValue<AstrContext>.data(next);
}

void main() {
  setUpAll(tz_data.initializeTimeZones);
  const GeoLocation tA = GeoLocation(latitude: 51.5, longitude: 0);
  const GeoLocation tB = GeoLocation(latitude: 28.6, longitude: 77.2);
  final DateTime tInstant = DateTime.utc(2026, 10, 11, 20);
  final AstrContext contextA = AstrContext(selectedDate: tInstant, location: tA, generation: 1);
  final AstrContext contextB =
      AstrContext(selectedDate: tInstant, location: tB, origin: SelectionOrigin.manual, generation: 2);
  final NightInterval tNight = NightInterval(
    civilDate: DateTime(2026, 10, 11), frameStart: DateTime.utc(2026, 10, 11, 11),
    frameEnd: DateTime.utc(2026, 10, 12, 11), start: DateTime.utc(2026, 10, 11, 17),
    end: DateTime.utc(2026, 10, 12, 6), hasSunset: true, hasSunrise: true);

  DataEnvelope<ObserverElevation> elevation(double metres) => DataEnvelope<ObserverElevation>(
    availability: Availability.available,
    payload: ObserverElevation(metres: metres, source: ElevationSource.weatherGrid,
        provenance: const Provenance(provider: 'open-meteo', schemaVersion: 1)));

  late Map<GeoLocation, Completer<DataEnvelope<ObserverElevation>>> lookups;
  late SwitchableContext notifier;
  late ProviderContainer container;

  setUp(() {
    lookups = <GeoLocation, Completer<DataEnvelope<ObserverElevation>>>{};
    notifier = SwitchableContext(contextA);
    container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(() => notifier),
      nightWindowProvider.overrideWith((Ref ref) async => tNight),
      observerElevationProvider.overrideWith((Ref ref) async {
        final AstrContext context = await ref.watch(astrContextProvider.future);
        return (lookups[context.location] ??= Completer<DataEnvelope<ObserverElevation>>()).future;
      }),
    ]);
    addTearDown(container.dispose);
  });

  Future<ObserverSelection> settle() async {
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    return container.read(observerSelectionProvider.future);
  }

  test('carries place, origin, instant, timezone, observing date and night', () async {
    final ObserverSelection selection = await container.read(observerSelectionProvider.future);
    expect(selection.location, tA);
    expect(selection.origin, SelectionOrigin.currentFix);
    expect(selection.instant, tInstant);
    expect(selection.timezone, 'Europe/London');
    expect(selection.observingDate, DateTime(2026, 10, 11));
    expect(selection.night, tNight);
  });

  test('elevation is pending until resolved, then attached with provenance', () async {
    container.listen<AsyncValue<ObserverSelection>>(observerSelectionProvider, (_, __) {});
    expect((await settle()).elevation, isNull);
    lookups[tA]!.complete(elevation(24));
    expect((await settle()).elevation!.payload!.metres, 24);
  });

  test('switching place never shows the previous place elevation', () async {
    container.listen<AsyncValue<ObserverSelection>>(observerSelectionProvider, (_, __) {});
    await settle();
    lookups[tA]!.complete(elevation(24));
    expect((await settle()).elevation!.payload!.metres, 24);

    notifier.select(contextB);
    final ObserverSelection switched = await settle();
    expect(switched.location, tB);
    expect(switched.elevation, isNull);

    lookups[tB]!.complete(elevation(216));
    expect((await settle()).elevation!.payload!.metres, 216);
  });
}
