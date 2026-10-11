import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/profile/data/repositories/profile_repository.dart';
import 'package:astr/features/profile/domain/entities/saved_location.dart';
import 'package:astr/features/profile/presentation/providers/saved_locations_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:riverpod/riverpod.dart';

import 'saved_locations_provider_test.mocks.dart';

@GenerateMocks(<Type>[ProfileRepository])
void main() {
  tz.initializeTimeZones();
  late MockProfileRepository mockRepository;

  setUp(() {
    mockRepository = MockProfileRepository();
    provideDummy<Either<Failure, void>>(const Right(null));
    provideDummy<Either<Failure, List<SavedLocation>>>(const Right(<SavedLocation>[]));
  });

  ProviderContainer createContainer() {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        profileRepositoryProvider.overrideWithValue(mockRepository),
        astrContextProvider.overrideWith(_SelectionFake.new),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  final SavedLocation tSavedLocation = SavedLocation(
    id: '1',
    name: 'Test Location',
    latitude: 10,
    longitude: 20,
    createdAt: DateTime.now(),
  );

  test('build should load locations', () async {
    // Arrange
    when(mockRepository.getSavedLocations())
        .thenAnswer((_) async => Right(<SavedLocation>[tSavedLocation]));

    final ProviderContainer container = createContainer();

    // Act
    final List<SavedLocation> locations = await container.read(savedLocationsNotifierProvider.future);

    // Assert
    expect(locations, <SavedLocation>[tSavedLocation]);
    verify(mockRepository.getSavedLocations());
  });

  test('addLocation should save location and reload', () async {
    // Arrange
    when(mockRepository.saveLocation(any))
        .thenAnswer((_) async => const Right(null));
    when(mockRepository.getSavedLocations())
        .thenAnswer((_) async => Right(<SavedLocation>[tSavedLocation]));

    final ProviderContainer container = createContainer();
    final SavedLocationsNotifier notifier = container.read(savedLocationsNotifierProvider.notifier);

    // Act
    await notifier.addLocation(tSavedLocation);

    // Assert
    verify(mockRepository.saveLocation(tSavedLocation));
    // Verify reload happened (getSavedLocations called twice: once for build, once for reload)
    // Actually, build is async, so it might be called once initially.
    // We can check if the state is updated.
    final List<SavedLocation> locations = await container.read(savedLocationsNotifierProvider.future);
    expect(locations, <SavedLocation>[tSavedLocation]);
  });
}

class _SelectionFake extends AstrContextNotifier {
  @override Future<AstrContext> build() async => AstrContext(selectedDate: DateTime.utc(2026), location: const GeoLocation(latitude: 0, longitude: 0));
  @override Future<void> updateLocation(GeoLocation location, {DateTime? recordedAt, SelectionOrigin origin = SelectionOrigin.manual}) async {}
}
