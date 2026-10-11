import 'package:astr/core/engine/models/condition_quality.dart';
import 'package:astr/core/engine/models/condition_result.dart';
import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/weather.dart';
import 'package:astr/features/dashboard/presentation/providers/condition_quality_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/conditions_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:timezone/data/latest.dart' as tz_data;

class MockWeatherNotifier extends AsyncNotifier<Weather> implements WeatherNotifier {
  @override
  Future<Weather> build() async {
    return const Weather(cloudCover: 10);
  }

  @override
  Future<void> refresh() async {}
}

class FakeObjectDetailNotifier extends ObjectDetailNotifier {
  FakeObjectDetailNotifier(CelestialObject object)
      : super(
          _FakeCatalogRepository(object),
          _FakeRef(),
          '',
        );
}

class _FakeCatalogRepository implements ICatalogRepository {
  _FakeCatalogRepository(this._object);
  final CelestialObject _object;

  @override
  Future<Either<Failure, CelestialObject>> getObjectById(String id) async {
    return Right(_object);
  }

  @override
  Future<Either<Failure, List<CelestialObject>>> getAllObjects() async {
    return Right(<CelestialObject>[_object]);
  }

  @override
  Future<Either<Failure, List<CelestialObject>>> getObjectsByType(CelestialType type) async {
    return Right(<CelestialObject>[_object]);
  }
}

class _FakeRef implements Ref {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class FixedObserver extends AstrContextNotifier {
  FixedObserver(this.location);
  final GeoLocation location;
  @override
  Future<AstrContext> build() async => AstrContext(selectedDate: DateTime.utc(2025, 1, 1, 20), location: location);
}

class FailingWeather extends AsyncNotifier<Weather> implements WeatherNotifier {
  @override
  Future<Weather> build() async => throw Exception('offline');
  @override
  Future<void> refresh() async {}
}

void main() {
  setUpAll(tz_data.initializeTimeZones);

  final CelestialObject sunObject = CelestialObject(
      id: 'sun', name: 'Sun', type: CelestialType.star, iconPath: '', magnitude: -26.74);
  final CelestialObject moonObject = CelestialObject(
      id: 'moon', name: 'Moon', type: CelestialType.satellite, iconPath: '', magnitude: -12.74);
  const GeoLocation london = GeoLocation(latitude: 51.5, longitude: 0);
  const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);

  Future<void> pump(
    WidgetTester tester, {
    GeoLocation observer = london,
    AsyncNotifier<Weather> Function()? weather,
    Override? verdict,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => FixedObserver(observer)),
          weatherProvider.overrideWith(weather as WeatherNotifier Function()? ?? MockWeatherNotifier.new),
          verdict ??
              conditionQualityProvider.overrideWith((Ref ref) => const ConditionResult(
                    quality: ConditionQuality.excellent,
                    shortSummary: 'Clear Skies',
                    detailedAdvice: 'Perfect visibility for observation',
                    statusColor: Colors.green,
                    skyState: SkyState.milkyWayVisible,
                  )),
          objectDetailNotifierProvider.overrideWith(
              (Ref ref, String id) => FakeObjectDetailNotifier(id == 'sun' ? sunObject : moonObject)),
          riseSetProvider.overrideWith((Ref ref, CelestialObject object) async => <String, DateTime?>{
                'rise': DateTime.utc(2025, 1, 1, 6),
                'set': DateTime.utc(2025, 1, 1, 18),
              }),
        ],
        child: const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: ConditionsCard()))),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('shows the verdict, cloud cover and the four times in the observer zone', (WidgetTester tester) async {
    await pump(tester);
    expect(find.text('Clear Skies'), findsOneWidget);
    expect(find.text('Perfect visibility for observation'), findsOneWidget);
    expect(find.text('Cloud Cover'), findsOneWidget);
    expect(find.text('10%'), findsOneWidget);
    for (final String label in <String>['SUNRISE', 'SUNSET', 'MOONRISE', 'MOONSET']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('06:00'), findsNWidgets(2));
    expect(find.text('18:00'), findsNWidgets(2));
  });

  testWidgets('a remote place shows its own local time, not the phone time', (WidgetTester tester) async {
    await pump(tester, observer: delhi);
    expect(find.text('11:30'), findsNWidgets(2));
    expect(find.text('23:30'), findsNWidgets(2));
  });

  testWidgets('without a verdict it says so instead of implying clear skies', (WidgetTester tester) async {
    await pump(tester, verdict: conditionQualityProvider.overrideWith((Ref ref) => Future<ConditionResult>.error(Exception('x'))));
    expect(find.text('Conditions unavailable'), findsOneWidget);
    expect(find.text('Clear Skies'), findsNothing);
  });

  testWidgets('a weather failure shows the cloud bar error, not 0%', (WidgetTester tester) async {
    await pump(tester, weather: FailingWeather.new);
    expect(find.text('Weather unavailable'), findsOneWidget);
    expect(find.text('0%'), findsNothing);
  });
}
