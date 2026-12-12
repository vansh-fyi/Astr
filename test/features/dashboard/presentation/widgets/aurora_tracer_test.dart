// The aurora tracer (Phase 14.1, D-24, D-31, D-32, D-33, D-40): who gets an AURORA cell in the Atmospherics sheet, and
// what it says, end to end and offline.
//
// The cell exists if and only if the absolute centred-dipole geomagnetic latitude of the selected place is at least 45
// degrees, a pure function of the place (docs/astr_aurora_chance.md, section 2). For an eligible place (Tromso) it
// shows the level word and the integer Kp, one quiet pill for a viewing note, or '--' with one pill for missing space
// weather; for an ineligible place (Mumbai, Denpasar) there is no cell, no placeholder, no pill, no info button and no
// word about aurora anywhere, and no aurora provider is read. The same vectors as scripts/test_astr_aurora.py decide
// the eligibility, read here from the shared fixture.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/utils/astr_aurora_model.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/data/repositories/cached_space_weather_repository.dart';
import 'package:astr/features/dashboard/domain/entities/space_weather.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/presentation/providers/air_quality_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/space_weather_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/atmospherics_sheet.dart';
import 'package:astr/features/dashboard/presentation/widgets/aurora_words.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import 'atmospherics_sheet_test.dart' show PlotSky, SheetEngine, ZoneFor;
import 'conditions_card_test.dart' show ControlledWeather, FixedObserver;

const GeoLocation tromso = GeoLocation(latitude: 69.65, longitude: 18.96);
const GeoLocation mumbai = GeoLocation(latitude: 19.08, longitude: 72.88);
const GeoLocation denpasar = GeoLocation(latitude: -8.65, longitude: 115.22);

class _RepositoryMock extends Mock implements CachedSpaceWeatherRepository {}

/// The viewing conditions a test sets by hand.
final StateProvider<AuroraViewing> _viewingSource = StateProvider<AuroraViewing>((Ref ref) => AuroraViewing.none);

/// The words a Tromso observer must never see unless there is something to say.
final RegExp _auroraNotes =
    RegExp('Daylight hides it|Cloud covers it|Bright Moon dims it|City lights dim it|Space weather|space weather');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(tz_data.initializeTimeZones);

  // The observer's default hour is 2025-01-01 20:00 UTC, the Kp bin 18:00 to 21:00 UTC, 19:00 to 22:00 in Tromso.
  final DateTime binStart = DateTime.utc(2025, 1, 1, 18);

  AuroraReading reading({
    double kp = 1,
    AuroraLevel level = AuroraLevel.possible,
    AuroraBlocker blocker = AuroraBlocker.none,
    KpStatus status = KpStatus.predicted,
  }) =>
      AuroraReading(binStart: binStart, kp: kp, status: status, level: level, blocker: blocker, fetchedAt: binStart);

  List<Override> auroraState(CurrentInput<AuroraReading> input) => <Override>[
        auroraInputStateProvider.overrideWithValue(input),
        auroraInputResultProvider.overrideWith((Ref ref) async => input),
      ];

  CurrentInput<AuroraReading> ready(AuroraReading r) => CurrentInput<AuroraReading>.ready(null, r);
  CurrentInput<AuroraReading> failed(AuroraUnavailableFailure f) => CurrentInput<AuroraReading>.failed(null, f);

  Future<List<Uri>> pumpSheet(
    WidgetTester tester,
    GeoLocation place, {
    List<Override> extra = const <Override>[],
    CachedSpaceWeatherRepository? repository,
    SheetEngine? engine,
  }) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final PlotSky sky = PlotSky();
    final SheetEngine positions = engine ?? SheetEngine();
    final List<Uri> opened = <Uri>[];
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        observerClockProvider.overrideWithValue(() => DateTime.utc(2025, 1, 1, 7)),
        astrContextProvider.overrideWith(() => FixedObserver(place)),
        qualifiedObservingEphemerisProvider.overrideWithValue(sky),
        astroEngineProvider.overrideWithValue(positions),
        qualifiedAstroEngineProvider.overrideWithValue(positions),
        visibilityProvider.overrideWith((Ref ref) => ZoneFor(place)),
        weatherProvider.overrideWith(ControlledWeather.new),
        spaceWeatherRepositoryProvider.overrideWith((Ref ref) =>
            repository ?? (throw StateError('Eligibility must not read space weather'))),
        // Air quality is pending, so everything this test sees about aurora comes from the aurora providers.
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
        ...extra,
      ],
      child: MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
                body: AtmosphericsSheet(openLink: (Uri url) async {
              opened.add(url);
              return true;
            }))),
      ),
    ));
    for (int i = 0; i < 6; i++) {
      await tester.pump();
    }
    return opened;
  }

  List<String> readoutLabels(WidgetTester tester) =>
      tester.widgetList<AstrReadout>(find.byType(AstrReadout)).map((AstrReadout r) => r.label).toList();

  AstrReadout aurora(WidgetTester tester) =>
      tester.widgetList<AstrReadout>(find.byType(AstrReadout)).firstWhere((AstrReadout r) => r.label == 'AURORA');

  Finder retryButton() => find.byWidgetPredicate((Widget w) => w is AstrBusyAction && w.label == 'Retry');
  Finder auroraInfoButton() =>
      find.byWidgetPredicate((Widget w) => w is AstrPressable && w.semanticLabel == 'About aurora chance');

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

  group('Tromso with a usable forecast', () {
    testWidgets('the cell is the level word and the integer Kp, last in the grid, with no pill and no percent',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pumpSheet(tester, tromso, extra: auroraState(ready(reading(kp: 4.67))));

      expect(readoutLabels(tester).last, 'AURORA');
      expect(find.text('AURORA'), findsOneWidget);
      final AstrReadout cell = aurora(tester);
      expect(cell.value, 'Possible');
      expect(cell.detail, 'Kp 5');
      expect(cell.state, AstrDataState.data);
      expect(cell.onInfo, isNotNull);
      expect(find.bySemanticsLabel(RegExp('About aurora chance')), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
      expect(find.textContaining(RegExp('probab', caseSensitive: false)), findsNothing);
      expect(find.textContaining(_auroraNotes), findsNothing, reason: 'no blocker, so no pill');
      expect(retryButton(), findsNothing);
      semantics.dispose();
    });

    testWidgets('the info dialog names the bin status, its valid time in Tromso and the fixed NOAA credit',
        (WidgetTester tester) async {
      final List<Uri> opened = await pumpSheet(
          tester, tromso, extra: auroraState(ready(reading(status: KpStatus.estimated))));
      await tester.tap(auroraInfoButton());
      await tester.pumpAndSettle();

      expect(find.text('Aurora chance'), findsOneWidget);
      expect(find.textContaining('Kp 1 is estimated for 19:00 to 22:00 here'), findsOneWidget);
      expect(find.textContaining(AuroraWords.creditText), findsOneWidget);
      expect(find.textContaining('not a NOAA product'), findsOneWidget);
      expect(find.textContaining('does not endorse it'), findsOneWidget);
      expect(find.textContaining('can be wrong'), findsOneWidget);

      await tester.tap(find.text('Open spaceweather.gov'));
      await tester.pumpAndSettle();
      expect(opened, <Uri>[Uri.parse('https://www.spaceweather.gov/')]);
    });

    for (final LogicalKeyboardKey key in <LogicalKeyboardKey>[LogicalKeyboardKey.enter, LogicalKeyboardKey.space]) {
      testWidgets('Tab focuses the Aurora credit and ${key.keyLabel} opens it', (WidgetTester tester) async {
        await pumpSheet(tester, tromso, extra: auroraState(ready(reading())));
        final Finder ring = find.descendant(of: auroraInfoButton(), matching: find.byType(AstrFocusRing));
        for (int i = 0; i < 12 && !tester.widget<AstrFocusRing>(ring).visible; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        expect(tester.widget<AstrFocusRing>(ring).visible, isTrue);

        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
        expect(find.textContaining(AuroraWords.creditText), findsOneWidget);
      });
    }

    for (final (String, AuroraBlocker, String) c in <(String, AuroraBlocker, String)>[
      ('cloud', AuroraBlocker.cloud, 'Cloud covers it'),
      ('daylight', AuroraBlocker.daylight, 'Daylight hides it'),
      ('a bright Moon', AuroraBlocker.moon, 'Bright Moon dims it'),
      ('city lights', AuroraBlocker.zone, 'City lights dim it'),
    ]) {
      testWidgets('${c.$1}: the cell keeps the chance and one quiet pill adds the note', (WidgetTester tester) async {
        await pumpSheet(tester, tromso,
            extra: auroraState(ready(reading(kp: 3.33, level: AuroraLevel.likely, blocker: c.$2))));
        final AstrReadout cell = aurora(tester);
        expect(cell.value, 'Likely', reason: 'the note never changes the chance');
        expect(cell.detail, 'Kp 3');
        expect(cell.state, AstrDataState.data);
        expect(find.widgetWithText(AstrPill, c.$3), findsOneWidget);
        expect(tester.widget<AstrPill>(find.widgetWithText(AstrPill, c.$3)).quiet, isTrue);
        expect(tester.widget<AstrPill>(find.widgetWithText(AstrPill, c.$3)).info, isTrue);
        expect(find.text('Space weather not available'), findsNothing);
        expect(retryButton(), findsNothing);
      });
    }
  });

  group('Tromso without usable space weather', () {
    testWidgets('a recoverable failure is "--" with the info button, one pill and Retry', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pumpSheet(tester, tromso, extra: auroraState(failed(const AuroraUnavailableFailure())));

      expect(readoutLabels(tester).last, 'AURORA');
      final AstrReadout cell = aurora(tester);
      expect(cell.state, AstrDataState.unavailable);
      expect(cell.value, isNull);
      expect(cell.detail, isNull);
      expect(cell.placeholder, '--');
      expect(cell.onInfo, isNotNull);
      expect(find.bySemanticsLabel(RegExp('About aurora chance')), findsOneWidget);
      expect(find.widgetWithText(AstrPill, 'Space weather not available'), findsOneWidget);
      expect(retryButton(), findsOneWidget);
      for (final String level in <String>['Likely', 'Possible', 'Unlikely', 'Very unlikely']) {
        expect(find.text(level), findsNothing, reason: 'missing data is never a chance or "no aurora"');
      }

      cell.onInfo!();
      await tester.pumpAndSettle();
      expect(find.textContaining('not available right now'), findsOneWidget);
      expect(find.textContaining(AuroraWords.creditText), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('an hour past the coverage says so and offers no Retry', (WidgetTester tester) async {
      await pumpSheet(tester, tromso,
          extra: auroraState(failed(const AuroraUnavailableFailure(unsupported: true, retryable: false, beyondCoverage: true))));
      expect(aurora(tester).placeholder, '--');
      expect(aurora(tester).state, AstrDataState.unavailable);
      expect(find.widgetWithText(AstrPill, 'No space weather that far ahead'), findsOneWidget);
      expect(retryButton(), findsNothing);
      aurora(tester).onInfo!();
      await tester.pumpAndSettle();
      expect(find.textContaining('three days ahead'), findsOneWidget);
    });

    testWidgets('while it loads the cell is its loading variant and there is no pill or Retry',
        (WidgetTester tester) async {
      await pumpSheet(tester, tromso, extra: auroraState(const CurrentInput<AuroraReading>.pending(null)));
      expect(aurora(tester).state, AstrDataState.loading);
      expect(aurora(tester).value, isNull);
      expect(find.textContaining(_auroraNotes), findsNothing);
      expect(retryButton(), findsNothing);
    });
  });

  group('Retry, end to end over the real providers', () {
    const GeoLocation place = tromso;
    late _RepositoryMock repository;
    late bool answers;
    late Completer<void>? gate;

    KpForecast forecast() => KpForecast(<KpBin>[
          for (int i = 0; i < 40; i++)
            KpBin(start: DateTime.utc(2025).add(Duration(hours: 3 * i)), kp: 1, status: KpStatus.predicted),
        ]);
    DataEnvelope<KpForecast> envelope() => answers
        ? DataEnvelope<KpForecast>(
            availability: Availability.available,
            payload: forecast(),
            provenance: Provenance(provider: 'noaa', schemaVersion: 1, fetchedAt: DateTime.utc(2025, 1, 1, 6)))
        : const DataEnvelope<KpForecast>.failed(FailureReason.offline);

    setUp(() {
      repository = _RepositoryMock();
      answers = false;
      gate = null;
      when(() => repository.changes).thenAnswer((_) => const Stream<void>.empty());
      when(() => repository.getKpForecast()).thenAnswer((_) async => envelope());
      when(() => repository.refreshKpForecast(explicit: any(named: 'explicit'))).thenAnswer((_) async {
        await gate?.future;
        return envelope();
      });
    });

    testWidgets('a failed hour offers Retry, the cell loads while it runs, then shows the reading',
        (WidgetTester tester) async {
      await pumpSheet(tester, place, repository: repository, engine: SheetEngine(moonMissing: true));
      expect(aurora(tester).state, AstrDataState.unavailable);
      expect(find.widgetWithText(AstrPill, 'Space weather not available'), findsOneWidget);
      expect(retryButton(), findsOneWidget);

      answers = true;
      gate = Completer<void>();
      await tester.tap(retryButton());
      await tester.pump();
      await tester.pump();
      // The exact loading variant: no value, no pill, no Retry.
      expect(aurora(tester).state, AstrDataState.loading);
      expect(find.textContaining(_auroraNotes), findsNothing);
      expect(retryButton(), findsNothing);

      gate!.complete();
      for (int i = 0; i < 8; i++) {
        await tester.pump();
      }
      final AstrReadout cell = aurora(tester);
      expect(cell.state, AstrDataState.data);
      expect(cell.value, 'Possible');
      expect(cell.detail, 'Kp 1');
      expect(find.textContaining(_auroraNotes), findsNothing);
      expect(retryButton(), findsNothing);
    });

    testWidgets('a viewing input that lands after the reading only adds the note: the cell never goes back to loading',
        (WidgetTester tester) async {
      answers = true;
      await pumpSheet(tester, place,
          repository: repository,
          engine: SheetEngine(moonMissing: true),
          extra: <Override>[auroraViewingProvider.overrideWith((Ref ref) => ref.watch(_viewingSource))]);
      expect(aurora(tester).state, AstrDataState.data);
      expect(find.textContaining(_auroraNotes), findsNothing);

      final ProviderContainer container = ProviderScope.containerOf(tester.element(find.byType(AtmosphericsSheet)));
      container.read(_viewingSource.notifier).state = const AuroraViewing(cloudFraction: 0.85);
      await tester.pump();
      expect(aurora(tester).state, AstrDataState.data, reason: 'the very next frame is still the reading');
      expect(aurora(tester).value, 'Possible');
      expect(find.widgetWithText(AstrPill, 'Cloud covers it'), findsOneWidget);
      container.read(_viewingSource.notifier).state = const AuroraViewing(cloudFraction: 0.85, sunAltitudeDeg: -3);
      await tester.pump();
      expect(find.widgetWithText(AstrPill, 'Daylight hides it'), findsOneWidget);
      expect(find.widgetWithText(AstrPill, 'Cloud covers it'), findsNothing);
      expect(aurora(tester).state, AstrDataState.data);
      verify(() => repository.getKpForecast()).called(1);
      verifyNever(() => repository.refreshKpForecast(explicit: any(named: 'explicit')));
    });
  });

  for (final (String, GeoLocation) p in <(String, GeoLocation)>[('Mumbai', mumbai), ('Denpasar', denpasar)]) {
    testWidgets('${p.$1}: nothing aurora exists, no cell, no placeholder, no pill, no info button, no word',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pumpSheet(tester, p.$2, extra: <Override>[
        // Reading any aurora provider for an ineligible place is a bug.
        auroraInputStateProvider.overrideWith((Ref ref) => throw StateError('aurora state was read')),
        auroraInputResultProvider.overrideWith((Ref ref) => throw StateError('aurora result was read')),
        auroraRetryingProvider.overrideWith((Ref ref) => throw StateError('aurora retry was read')),
      ]);

      expect(readoutLabels(tester), <String>['VISIBILITY', 'DARKNESS', 'HUMIDITY', 'TEMP', 'AIR QUALITY', 'HAZE']);
      expect(find.text('AURORA'), findsNothing);
      expect(find.textContaining('Space weather'), findsNothing);
      expect(find.textContaining(RegExp('aurora', caseSensitive: false)), findsNothing);
      expect(find.bySemanticsLabel(RegExp('aurora', caseSensitive: false)), findsNothing);
      expect(find.byWidgetPredicate((Widget w) => w is AstrReadout && w.infoLabel == 'About aurora chance'), findsNothing);
      expect(find.text('Open spaceweather.gov'), findsNothing);
      semantics.dispose();
    });
  }
}
