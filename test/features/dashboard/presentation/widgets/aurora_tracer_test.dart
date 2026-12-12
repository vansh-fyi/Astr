// The aurora tracer (Phase 14.1, D-40): who gets an AURORA row in the Atmospherics sheet, end to end and offline.
//
// The row exists if and only if the absolute centred-dipole geomagnetic latitude of the selected place is at least 45
// degrees, a pure function of the place (docs/astr_aurora_chance.md, section 2). For an eligible place (Tromso)
// the row exists in a disclosed unavailable state even though no source can answer; for an ineligible place
// (Mumbai, Denpasar) there is no cell, no placeholder, no pill, no info button and no word about aurora anywhere.
// The same vectors as scripts/test_astr_aurora.py decide the eligibility, read here from the shared fixture.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/utils/astr_aurora_model.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/presentation/providers/air_quality_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/space_weather_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/atmospherics_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import 'atmospherics_sheet_test.dart' show PlotSky, SheetEngine, ZoneFor;
import 'conditions_card_test.dart' show ControlledWeather, FixedObserver;

const GeoLocation tromso = GeoLocation(latitude: 69.65, longitude: 18.96);
const GeoLocation mumbai = GeoLocation(latitude: 19.08, longitude: 72.88);
const GeoLocation denpasar = GeoLocation(latitude: -8.65, longitude: 115.22);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(tz_data.initializeTimeZones);

  Future<void> pumpSheet(WidgetTester tester, GeoLocation place) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final PlotSky sky = PlotSky();
    final SheetEngine positions = SheetEngine();
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        astrContextProvider.overrideWith(() => FixedObserver(place)),
        qualifiedObservingEphemerisProvider.overrideWithValue(sky),
        astroEngineProvider.overrideWithValue(positions),
        qualifiedAstroEngineProvider.overrideWithValue(positions),
        visibilityProvider.overrideWith((Ref ref) => ZoneFor(place)),
        weatherProvider.overrideWith(ControlledWeather.new),
        spaceWeatherRepositoryProvider.overrideWith((Ref ref) => throw StateError('Eligibility must not read space weather')),
        // Air quality is pending, so everything this test sees about aurora comes from the place alone.
        airQualityInputStateProvider.overrideWithValue(const CurrentInput<AirQualityReading>.pending(null)),
        airQualityInputResultProvider
            .overrideWith((Ref ref) async => const CurrentInput<AirQualityReading>.pending(null)),
        skyVerdictStateProvider.overrideWithValue(const CurrentInput<SkyVerdict>.ready(
            null,
            SkyVerdict(
                state: null,
                cause: null,
                windowStart: null,
                windowEnd: null,
                now: null,
                darkHours: 8,
                moonUpHours: 3))),
        weatherForecastProvider.overrideWith((Ref ref) => Completer<Never>().future),
      ],
      child: MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(body: AtmosphericsSheet(openLink: (Uri _) async => true))),
      ),
    ));
    for (int i = 0; i < 6; i++) {
      await tester.pump();
    }
  }

  List<String> readoutLabels(WidgetTester tester) =>
      tester.widgetList<AstrReadout>(find.byType(AstrReadout)).map((AstrReadout r) => r.label).toList();

  group('the shared vectors decide who gets the row', () {
    final Map<String, dynamic> v =
        jsonDecode(File('test/fixtures/astr_aurora.vectors.json').readAsStringSync()) as Map<String, dynamic>;
    Map<String, dynamic> dipole(String name) =>
        ((v['dipole_latitude'] as Map<String, dynamic>)['cases'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .firstWhere((Map<String, dynamic> c) => c['name'] == name);
    Map<String, dynamic> eligibility(String name) =>
        ((v['eligibility'] as Map<String, dynamic>)['cases'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .firstWhere((Map<String, dynamic> c) => c['name'] == name);

    for (final (String, GeoLocation, bool) p in <(String, GeoLocation, bool)>[
      ('Tromso', tromso, true),
      ('Mumbai', mumbai, false),
      ('Bali (Denpasar)', denpasar, false),
    ]) {
      test('${p.$1}: the Dart model gives the vector latitude and the vector answer', () {
        final Map<String, dynamic> c = dipole(p.$1);
        expect((c['lat'] as num).toDouble(), p.$2.latitude);
        expect((c['lon'] as num).toDouble(), p.$2.longitude);
        expect(AstrAuroraModel.dipoleLatitudeDeg(p.$2.latitude, p.$2.longitude),
            closeTo((c['phi'] as num).toDouble(), 1e-6));
        expect(eligibility(p.$1)['eligible'], p.$3);
        expect(AstrAuroraModel.eligible(p.$2.latitude, p.$2.longitude), p.$3);
      });
    }
  });

  testWidgets('Tromso: the AURORA row exists with a disclosed unavailable state, a pill and an info button',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await pumpSheet(tester, tromso);

    expect(readoutLabels(tester).last, 'AURORA', reason: 'the row is the last cell of the grid');
    expect(find.text('AURORA'), findsOneWidget);
    final AstrReadout aurora =
        tester.widgetList<AstrReadout>(find.byType(AstrReadout)).firstWhere((AstrReadout r) => r.label == 'AURORA');
    expect(aurora.state, AstrDataState.unavailable);
    expect(aurora.value, isNull);
    expect(aurora.placeholder, '--');
    expect(aurora.onInfo, isNotNull);
    expect(find.widgetWithText(AstrPill, 'Space weather not available'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('About aurora chance')), findsOneWidget);

    // The info button opens a dialog that says only that the data is not available yet.
    aurora.onInfo!();
    await tester.pumpAndSettle();
    expect(find.text('Aurora chance'), findsOneWidget);
    expect(find.textContaining('space-weather data that is not available yet'), findsOneWidget);
    semantics.dispose();
  });

  for (final (String, GeoLocation) p in <(String, GeoLocation)>[('Mumbai', mumbai), ('Denpasar', denpasar)]) {
    testWidgets('${p.$1}: nothing aurora exists, no cell, no placeholder, no pill, no info button, no word',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pumpSheet(tester, p.$2);

      expect(readoutLabels(tester), <String>['VISIBILITY', 'DARKNESS', 'HUMIDITY', 'TEMP', 'AIR QUALITY', 'HAZE']);
      expect(find.text('AURORA'), findsNothing);
      expect(find.textContaining('Space weather'), findsNothing);
      expect(find.textContaining(RegExp('aurora', caseSensitive: false)), findsNothing);
      expect(find.bySemanticsLabel(RegExp('aurora', caseSensitive: false)), findsNothing);
      expect(find.byWidgetPredicate((Widget w) => w is AstrReadout && w.infoLabel == 'About aurora chance'), findsNothing);
      semantics.dispose();
    });
  }
}
