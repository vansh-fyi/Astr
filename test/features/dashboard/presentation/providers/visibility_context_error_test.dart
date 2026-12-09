// Regression: a failed GPS fix leaves astrContextProvider in AsyncError; the
// next manual pick must still start the zone fetch. Reading `.value` on that
// error state rethrew inside the listener, so Home loaded forever.
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class ZoneMock extends Mock implements ILightPollutionService {}

class FailedThenManualContext extends AstrContextNotifier {
  @override
  Future<AstrContext> build() async {
    throw const LocationSelectionRequired(LocationFailure('Couldn’t find your location.'), null);
  }

  void pick(AstrContext next) => state = AsyncValue<AstrContext>.data(next);
}

void main() {
  const GeoLocation uig = GeoLocation(latitude: 57.5845, longitude: -6.3549);
  const LightPollution zoneOne = LightPollution(
      visibilityIndex: 1, artificialRatio: 0, radiance: 0, mpsas: 22, source: LightPollutionSource.precise, zone: '1');

  test('manual pick after a failed GPS fix still fetches the zone', () async {
    final ZoneMock source = ZoneMock();
    when(() => source.getLightPollutionData(uig)).thenAnswer(
        (_) async => const DataEnvelope<LightPollution>(availability: Availability.available, payload: zoneOne));
    final FailedThenManualContext context = FailedThenManualContext();
    final ProviderContainer container = ProviderContainer(overrides: [
      lightPollutionRepositoryProvider.overrideWithValue(source),
      astrContextProvider.overrideWith(() => context),
    ]);
    addTearDown(container.dispose);

    container.listen<VisibilityState>(visibilityProvider, (VisibilityState? previous, VisibilityState next) {});
    await container.read(astrContextProvider.future).then<void>((_) {}, onError: (Object _) {});
    expect(container.read(astrContextProvider).hasError, isTrue);

    context.pick(AstrContext(
        selectedDate: DateTime.utc(2026, 11, 21, 20), location: uig, origin: SelectionOrigin.manual, generation: 1));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    verify(() => source.getLightPollutionData(uig)).called(1);
    expect(container.read(visibilityProvider).lightPollution, zoneOne);
  });
}
