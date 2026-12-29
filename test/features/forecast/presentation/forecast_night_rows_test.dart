// The Forecast rows over the real night-keyed state (19-19, D-04, D-05, T-19-27): nothing in the
// state chain is scripted except the qualified boundary (the Sun and Moon curves, the Moon's phase)
// and the weather, as in night_sky_state_test.dart, whose scripted seams are reused.
//
// What this proves:
//  - the row for the selected night says what Home's hero says (state and cause) for the same
//    overrides, and a night beyond weather coverage says the astronomical state's own words with
//    --:-- and one pill, is static and selects nothing;
//  - the row's instant is 22:00 in the place's zone, the cloud at it is the shared weather
//    eligibility's, and the legacy rating words and bars are absent;
//  - a new place and a new date show that selection's rows loading in the same frame, never the
//    previous selection's, and a late reply for the previous place is dropped (T-19-27).
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_event.dart' show AstrEventRow;
import 'package:astr/core/design/astr_forecast.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/core/utils/astr_sky_model.dart';
import 'package:astr/core/utils/astr_zone_scale.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_elevation.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/air_quality_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/logic/solar_flux_input.dart';
import 'package:astr/features/dashboard/presentation/providers/air_quality_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/space_weather_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/home_sky_hero.dart';
import 'package:astr/features/forecast/domain/entities/daily_forecast.dart';
import 'package:astr/features/forecast/domain/entities/forecast_night.dart';
import 'package:astr/features/forecast/presentation/forecast_screen.dart';
import 'package:astr/features/forecast/presentation/providers/forecast_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../dashboard/presentation/providers/night_sky_state_test.dart' as seams;

void main() {
  setUpAll(tz_data.initializeTimeZones);

  const GeoLocation tPlace = GeoLocation(latitude: 51.5, longitude: 0, name: 'London');
  const GeoLocation tOther = GeoLocation(latitude: 40, longitude: -3, name: 'Madrid');
  const Provenance tProv = Provenance(provider: 'open-meteo', schemaVersion: 1);
  // London is on BST (UTC+1): 21:00 UTC is 22:00 local on 11 October, which is today's frame.
  final DateTime tSelected = DateTime.utc(2026, 10, 11, 21);
  final LightPollution tDark = LightPollution(
      visibilityIndex: 1,
      artificialRatio: AstrZoneScale.legacyRatioFromRadiance(0.05),
      radiance: 0.05,
      mpsas: 21.9,
      source: LightPollutionSource.precise,
      zone: '1');
  final LightPollution tCity = LightPollution(
      visibilityIndex: 9,
      artificialRatio: AstrZoneScale.legacyRatioFromRadiance(60),
      radiance: 60,
      mpsas: 17.5,
      source: LightPollutionSource.precise,
      zone: '9');

  DataEnvelope<WeatherForecast> weather({int count = 480, double Function(DateTime hour)? cloudAt, DateTime? from}) {
    final DateTime start = from ?? DateTime.utc(2026, 10, 7, 12);
    return DataEnvelope<WeatherForecast>(
      availability: Availability.available,
      payload: WeatherForecast(
        grid: const WeatherGrid(latitude: 51.5, longitude: 0, elevationM: 30),
        hours: <HourlyForecast>[
          for (int i = 0; i < count; i++)
            HourlyForecast(
                time: start.add(Duration(hours: i)),
                cloudCover: cloudAt?.call(start.add(Duration(hours: i))) ?? 5,
                temperatureC: 10,
                humidity: 50,
                windSpeedKph: 5,
                seeingScore: 5,
                seeingLabel: 'Good'),
        ],
      ),
      provenance: tProv,
    );
  }

  DataEnvelope<AirQualityForecast> airQuality() => DataEnvelope<AirQualityForecast>(
        availability: Availability.available,
        payload: AirQualityForecast(
          grid: const AirQualityGrid(latitude: 51.5, longitude: 0, elevationM: 30),
          hours: <AirQualityHour>[
            for (int i = 0; i < 480; i++)
              AirQualityHour(time: DateTime.utc(2026, 10, 7, 12).add(Duration(hours: i)), usAqi: 400, aod550: AstrSkyModel.aodReference),
          ],
        ),
        provenance: tProv,
      );

  /// The civil date of the night an hour belongs to (a night runs 18:00 to 06:00 UTC here).
  int nightOf(DateTime hour) => hour.subtract(const Duration(hours: 12)).day;

  late seams.FixedContext context;
  late ProviderContainer container;
  late seams.SkyFake sky;

  /// The real chain with the qualified boundary scripted; a bright zone away from [tPlace].
  Future<void> boot({DataEnvelope<WeatherForecast>? forecast, seams.SkyFake? skyFake, DateTime? supportedEnd}) async {
    final seams.Gauge gauge = seams.Gauge();
    final seams.DatedPhaseEngine engine = seams.DatedPhaseEngine(gauge);
    sky = skyFake ?? seams.SkyFake(gauge);
    context = seams.FixedContext(AstrContext(selectedDate: tSelected, location: tPlace));
    container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(() => context),
      observerElevationProvider.overrideWith((Ref ref) async => const DataEnvelope<ObserverElevation>(
          availability: Availability.available,
          payload: ObserverElevation(metres: 30, source: ElevationSource.weatherGrid, provenance: tProv))),
      visibilityProvider.overrideWith((Ref ref) {
        final GeoLocation place = ref.watch(astrContextProvider).valueOrNull?.location ?? tPlace;
        return seams.FixedVisibility(VisibilityState(
            lightPollution: place.latitude == tPlace.latitude ? tDark : tCity,
            availability: Availability.available,
            location: place));
      }),
      weatherForecastProvider.overrideWith((Ref ref) async => forecast ?? weather()),
      weatherSupportedWindowProvider.overrideWithValue((GeoLocation _) => (DateTime.utc(2026, 10), supportedEnd ?? DateTime.utc(2026, 10, 30))),
      observerClockProvider.overrideWithValue(() => tSelected),
      airQualityForecastProvider.overrideWith((Ref ref) async => airQuality()),
      solarFluxInputProvider.overrideWith((Ref ref) async => SolarFluxInput.reference),
      qualifiedObservingEphemerisProvider.overrideWithValue(sky),
      astroEngineProvider.overrideWithValue(engine),
      qualifiedAstroEngineProvider.overrideWithValue(engine),
    ]);
    addTearDown(container.dispose);
    await container.read(astrContextProvider.future);
    await container.read(observerElevationProvider.future);
  }

  Widget host(Widget child) => UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: GoRouter(initialLocation: '/forecast', routes: <RouteBase>[
            GoRoute(path: '/', builder: (_, __) => const Text('HOME')),
            GoRoute(path: '/forecast', builder: (_, __) => child),
          ]),
        ),
      );

  /// Real async work (the scripted ephemeris) needs real microtask turns, not just frames.
  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(1000, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  List<AstrForecastDayRow> rows(WidgetTester tester) =>
      tester.widgetList<AstrForecastDayRow>(find.byType(AstrForecastDayRow)).toList();

  testWidgets('the row for the selected night says what Homes hero says for the same overrides',
      (WidgetTester tester) async {
    tall(tester);
    await boot(forecast: weather(cloudAt: (DateTime h) => nightOf(h) == 11 ? 40 : 5));
    await tester.pumpWidget(host(const Scaffold(body: HomeSkyHero())));
    await settle(tester);
    final AstrSkyHero hero = tester.widget<AstrSkyHero>(find.byType(AstrSkyHero));
    expect(hero.state, AstrHeroState.data, reason: 'Home has a verdict for the selected night');
    expect(hero.title, isNotNull);

    await tester.pumpWidget(host(const ForecastScreen()));
    await settle(tester);
    final AstrForecastDayRow selected = rows(tester).first;
    expect(selected.date, '11 Oct');
    expect(selected.state, hero.title, reason: 'the same state words as Home');
    expect(selected.cause, hero.cause, reason: 'the same cause line as Home');
    expect(selected.cloud, 'Cloud 40%');
    expect(selected.note, isNull);
    expect(selected.onPressed, isNotNull);
  });

  testWidgets('every night is a row of the same family: Homes hero words follow the selected night to any row',
      (WidgetTester tester) async {
    tall(tester);
    await boot(forecast: weather(cloudAt: (DateTime h) => nightOf(h).isEven ? 100 : 5));
    await tester.pumpWidget(host(const ForecastScreen()));
    await settle(tester);
    final List<AstrForecastDayRow> all = rows(tester);
    expect(all, hasLength(kForecastNights));
    final String clear = all.first.state!;
    expect(all[1].state, 'Cloudy', reason: '12 October is clouded out');
    expect(all[1].cause, 'Limited by cloud');
    expect(all.first.state, isNot('Cloudy'));
    expect(clear, isNotEmpty);

    // Select the cloudy night the way the row would: Home's hero then says the row's words.
    final ForecastNight night = container.read(forecastNightRowProvider(DateTime.utc(2026, 10, 12)));
    expect(night.selectable, isTrue);
    context.updateDate(night.instant!);
    await tester.pumpWidget(host(const Scaffold(body: HomeSkyHero())));
    await settle(tester);
    final AstrSkyHero hero = tester.widget<AstrSkyHero>(find.byType(AstrSkyHero));
    expect(hero.title, all[1].state);
    expect(hero.cause, all[1].cause);
  });

  testWidgets('a night beyond the forecast keeps the astronomical state with --:-- and one pill, static, selecting nothing',
      (WidgetTester tester) async {
    tall(tester);
    // Hours cover 11 October from 17:00 UTC to 12 October 07:00 UTC: the first night only.
    await boot(forecast: weather(count: 14, from: DateTime.utc(2026, 10, 11, 17)));
    await tester.pumpWidget(host(const ForecastScreen()));
    await settle(tester);
    final List<AstrForecastDayRow> all = rows(tester);
    expect(all.first.cloud, isNotNull);
    expect(all.first.note, isNull);
    for (final AstrForecastDayRow row in all.skip(1)) {
      expect(row.state, isNotNull, reason: 'the astronomical state is still computed: ${row.date}');
      expect(row.state, isNot('Cloudy'), reason: 'never rated from absent cloud');
      expect(row.cause, isNot('Limited by cloud'));
      expect(row.cloud, isNull);
      expect(row.note, 'Weather unavailable for this time');
      expect(row.onPressed, isNull);
    }
    expect(find.byType(AstrPill), findsNWidgets(kForecastNights - 1), reason: 'one pill per such night and no banner');
    expect(find.text('--:--'), findsNWidgets(kForecastNights - 1));
    final DateTime before = context.state.value!.selectedDate;
    await tester.tap(find.text('--:--').first, warnIfMissed: false);
    await settle(tester);
    expect(find.text('HOME'), findsNothing);
    expect(context.state.value!.selectedDate, before);
  });

  testWidgets('plus 10 is rated and pressable when the retained weather runs to noon of plus 11 (gap 1, D-19)',
      (WidgetTester tester) async {
    tall(tester);
    // Today is 11 October; the retained hours end, excluded, at 12:00 of 22 October, as the weather window
    // does: 360 hours from 7 October 12:00 hold the whole night of plus 10.
    await boot(
        forecast: weather(count: 360, cloudAt: (_) => 100), supportedEnd: DateTime.utc(2026, 10, 22, 12));
    context.updateDate(DateTime.utc(2026, 10, 15, 21));
    await tester.pumpWidget(host(const ForecastScreen()));
    await settle(tester);
    final List<AstrForecastDayRow> all = rows(tester);
    expect(all.map((AstrForecastDayRow r) => r.date), <String>['15 Oct', '16 Oct', '17 Oct', '18 Oct', '19 Oct', '20 Oct', '21 Oct']);
    for (final AstrForecastDayRow r in all) {
      expect(r.state, 'Cloudy', reason: r.date);
      expect(r.cloud, 'Cloud 100%', reason: r.date);
      expect(r.note, isNull, reason: 'no pill on a rated night: ${r.date}');
      expect(r.onPressed, isNotNull, reason: 'covered, so selectable: ${r.date}');
    }
    expect(all.last.date, '21 Oct', reason: 'the last row is plus 10');
    expect(find.byType(AstrPill), findsNothing);
  });

  testWidgets('a night with missing hours inside the window is not rated from the hours it has and stays static (D-05)',
      (WidgetTester tester) async {
    tall(tester);
    // The window runs to noon of plus 11 but the hours stop at 00:00 of 22 October: the night of plus 10 is
    // partly missing, so it keeps its astronomical state with --:-- and one pill.
    await boot(
        forecast: weather(count: 348, cloudAt: (_) => 100), supportedEnd: DateTime.utc(2026, 10, 22, 12));
    context.updateDate(DateTime.utc(2026, 10, 15, 21));
    await tester.pumpWidget(host(const ForecastScreen()));
    await settle(tester);
    final List<AstrForecastDayRow> all = rows(tester);
    expect(all.map((AstrForecastDayRow r) => r.date), <String>['15 Oct', '16 Oct', '17 Oct', '18 Oct', '19 Oct', '20 Oct', '21 Oct']);
    for (final AstrForecastDayRow r in all.take(6)) {
      expect(r.state, 'Cloudy', reason: r.date);
      expect(r.cloud, 'Cloud 100%');
      expect(r.onPressed, isNotNull, reason: 'plus 9 and earlier are covered');
    }
    final AstrForecastDayRow plusTen = all.last;
    expect(plusTen.state, isNot('Cloudy'), reason: 'cloud-free, never rated from the hours it has');
    expect(plusTen.cloud, isNull);
    expect(plusTen.note, 'Weather unavailable for this time');
    expect(plusTen.onPressed, isNull, reason: 'a night with missing hours is static');
    expect(find.byType(AstrPill), findsOneWidget);
  });

  testWidgets('the selected instant is 22:00 in the places zone and the legacy rating is absent',
      (WidgetTester tester) async {
    tall(tester);
    await boot();
    await tester.pumpWidget(host(const ForecastScreen()));
    await settle(tester);
    final ForecastNight night = container.read(forecastNightRowProvider(DateTime.utc(2026, 10, 12)));
    expect(night.instant!.toUtc(), DateTime.utc(2026, 10, 12, 21), reason: '22:00 BST');
    expect(night.cloud!.cloudCover, 5);
    for (final String legacy in <String>['EXCELLENT', 'GOOD', 'FAIR', 'POOR', 'BAD']) {
      expect(find.text(legacy), findsNothing);
    }
    expect(find.byType(AstrRatingBars), findsNothing);
    expect(find.textContaining(' lit'), findsNothing);
    await tester.tap(find.text(rows(tester)[1].title));
    await settle(tester);
    expect(find.text('HOME'), findsOneWidget);
    expect(context.state.value!.selectedDate.toUtc(), DateTime.utc(2026, 10, 12, 21));
  });

  testWidgets('a new place shows its own rows loading in the same frame, never the previous place',
      (WidgetTester tester) async {
    tall(tester);
    await boot();
    await tester.pumpWidget(host(const ForecastScreen()));
    await settle(tester);
    final List<String?> london = <String?>[for (final AstrForecastDayRow r in rows(tester)) r.state];
    expect(london.every((String? s) => s != null), isTrue);
    // The bright city's rows will differ from London's dark-zone rows.
    final Completer<void> hold = Completer<void>();
    for (int day = 11; day <= 17; day++) {
      sky.hold[(tOther.latitude, day)] = hold;
    }

    context.select(AstrContext(selectedDate: tSelected, location: tOther));
    await tester.pump();
    final List<AstrForecastDayRow> frame = rows(tester);
    expect(frame, hasLength(kForecastNights));
    expect(frame.every((AstrForecastDayRow r) => r.loading), isTrue, reason: "London's rows must not show under Madrid");
    expect(frame.first.state, isNull);
    // The Upcoming events section below the rows is loading too, so only the rows' own spinners are counted.
    expect(find.descendant(of: find.byType(AstrForecastDayRow), matching: find.byType(AstrSpinner)),
        findsNWidgets(kForecastNights));
    // The Upcoming events under the rows are the new place's too: loading, never the previous place's rows.
    expect(find.text('Upcoming events'), findsOneWidget);
    expect(find.byType(AstrEventRow), findsNothing);
    expect(find.byType(AstrSpinner), findsNWidgets(kForecastNights + 1));

    hold.complete();
    await settle(tester);
    final List<AstrForecastDayRow> settled = rows(tester);
    expect(settled.any((AstrForecastDayRow r) => r.loading), isFalse);
    expect(<String?>[for (final AstrForecastDayRow r in settled) r.state], isNot(london), reason: "Madrid's own bright-zone rows");
  });

  testWidgets('a late reply for the previous place is dropped', (WidgetTester tester) async {
    tall(tester);
    final seams.Gauge gauge = seams.Gauge();
    await boot(skyFake: seams.SkyFake(gauge));
    final Completer<void> hold = Completer<void>();
    for (int day = 11; day <= 17; day++) {
      sky.hold[(tPlace.latitude, day)] = hold;
    }
    await tester.pumpWidget(host(const ForecastScreen()));
    await settle(tester);
    expect(rows(tester).every((AstrForecastDayRow r) => r.loading), isTrue, reason: "London's night is held open");

    context.select(AstrContext(selectedDate: tSelected, location: tOther));
    await settle(tester);
    final List<String?> madrid = <String?>[for (final AstrForecastDayRow r in rows(tester)) r.state];
    expect(madrid.every((String? s) => s != null), isTrue);

    hold.complete();
    await settle(tester);
    expect(<String?>[for (final AstrForecastDayRow r in rows(tester)) r.state], madrid, reason: "London's late reply never replaces Madrid's rows");
  });

  testWidgets('a new date starts the list at that night in the first frame and keeps each nights own state',
      (WidgetTester tester) async {
    tall(tester);
    await boot(forecast: weather(cloudAt: (DateTime h) => nightOf(h).isEven ? 100 : 5));
    await tester.pumpWidget(host(const ForecastScreen()));
    await settle(tester);
    expect(rows(tester).first.date, '11 Oct');
    final String? first = rows(tester).first.state;
    final String? thirteenth = rows(tester)[2].state;
    expect(rows(tester)[2].date, '13 Oct');

    context.updateDate(DateTime.utc(2026, 10, 13, 21));
    await tester.pump();
    final List<AstrForecastDayRow> frame = rows(tester);
    expect(frame.first.date, '13 Oct', reason: 'the list starts at the selected night in the same frame');
    expect(frame.first.state, thirteenth, reason: 'the row is that nights own state, not the previous first row');
    expect(frame.last.date, '19 Oct');
    expect(frame.last.loading, isTrue, reason: 'a night not read yet is loading, never another nights answer');
    await settle(tester);
    expect(rows(tester).any((AstrForecastDayRow r) => r.loading), isFalse);
    expect(first, isNotNull);
  });

  test('the row providers list kForecastNights frame dates from the selected frame, none without a place', () async {
    await boot();
    expect(container.read(forecastNightRowsProvider), <DateTime>[
      for (int d = 0; d < kForecastNights; d++) DateTime.utc(2026, 10, 11 + d),
    ]);
  });

  test('HomeSkyHero and the screen share one set of words', () {
    expect(HomeSkyHero.stateLabel(SkyState.cloudy), 'Cloudy');
    expect(ForecastScreen.noNightState, 'No astronomical night');
  });
}
