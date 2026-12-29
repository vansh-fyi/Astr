// What this tests: the acceptance of Home as a whole screen (Phase 19 plan 24; CONTEXT D-09, UX-02). One named
// test per applicable state of the UI-SPEC Acceptance Matrix, drawn through the real HomeScreen at the phone width
// (390 by 844): loading, data, stale or offline, error, empty (no events) and polar or no night. The hero, the
// conditions card, the card pair and Events of today each keep their own tests; here the screen is drawn once per
// state so that no region shows a previous value, a stale badge, or the wrong state's words next to another's.
//
// Every verdict, event, place and time is made up and nothing opens a connection. The fakes are the ones
// home_screen_test.dart already owns. Nothing in lib/ is read around or changed by this file.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_event.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/providers/observer_selection_provider.dart';
import 'package:astr/core/widgets/red_mode_overlay.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/presentation/providers/astronomy_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_selection.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/bortle_scale.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/presentation/home_screen.dart';
import 'package:astr/features/dashboard/presentation/providers/air_quality_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/bortle_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/conditions_card.dart';
import 'package:astr/features/dashboard/presentation/widgets/sky_state_background.dart';
import 'package:astr/features/events/index.dart';
import 'package:astr/features/splash/domain/entities/launch_result.dart';
import 'package:astr/features/splash/presentation/providers/smart_launch_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph, RenderRepaintBoundary;
import 'package:flutter/services.dart' show ByteData, FontLoader, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../../../helpers/real_fonts.dart';
import 'home_screen_test.dart' show FakeAstronomyNotifier, FixedHomeContext, FixedZone, HomeSky, RecordingWeather;

/// A weather source that never answers: the cloud cell is loading and stays so.
class _NeverWeather extends WeatherNotifier {
  @override
  Future<Weather> build() => Completer<Weather>().future;
}

/// A weather source that has failed: the cloud cell is the error variant.
class _FailedWeather extends WeatherNotifier {
  int refreshes = 0;
  @override
  Future<Weather> build() async => throw Exception('offline');
  @override
  Future<void> refresh() async {
    refreshes++;
  }
}

/// What a state of Home is drawn from: one scripted answer per region.
class _Scene {
  const _Scene({
    required this.verdict,
    required this.events,
    required this.weather,
    this.night,
    this.zone = _zone,
  });

  final CurrentInput<SkyVerdict>? Function(ObserverInputKey key) verdict;
  final CurrentInput<EventNight> events;
  final WeatherNotifier Function() weather;

  /// The night the shared site answers with; the scripted London night when null.
  final ObservingNight? night;
  final VisibilityState zone;
}

const GeoLocation _place = GeoLocation(latitude: 51.5, longitude: 0, name: 'London');
const VisibilityState _zone = VisibilityState(
    lightPollution: LightPollution(
        visibilityIndex: 4, artificialRatio: 1, radiance: 1, mpsas: 21.3, source: LightPollutionSource.precise, zone: '4'),
    availability: Availability.available,
    location: _place);
final DateTime _now = DateTime.utc(2026, 10, 11, 21);
final AstrContext _observer = AstrContext(selectedDate: _now, location: _place);
final NightInterval _night = NightInterval(
    civilDate: DateTime(2026, 10, 11),
    frameStart: DateTime.utc(2026, 10, 11, 11),
    frameEnd: DateTime.utc(2026, 10, 12, 11),
    start: DateTime.utc(2026, 10, 11, 18),
    end: DateTime.utc(2026, 10, 12, 6),
    hasSunset: true,
    hasSunrise: true);
final NoNight _polar = NoNight(
    civilDate: DateTime(2026, 10, 11),
    frameStart: DateTime.utc(2026, 10, 11, 11),
    frameEnd: DateTime.utc(2026, 10, 12, 11));
final DateTime _frame = DateTime.utc(2026, 10, 11);

const SkyVerdict _starry = SkyVerdict(
    state: SkyState.starrySkies, cause: null, windowStart: null, windowEnd: null, now: null, darkHours: 8, moonUpHours: 0);

const InputLimit _weatherTime = InputLimit(GuidanceInput.weather, InputLimitation.notCovered, retryable: true);

EvaluatedEvent _informational(String name, DateTime at) => EvaluatedEvent(
      event: CelestialEvent.informational(id: name, type: EventType.equinox, name: name, occurrenceUtc: at),
      role: EventFrameRole.occurrence,
      visibility: CurrentInput<EventVisibility>.ready(null, EventVisibility.informational(reference: at)),
    );

EvaluatedEvent _conjunction({required bool noNight}) => EvaluatedEvent(
      event: CelestialEvent.instantWindow(
          id: 'c', type: EventType.conjunction, name: 'Mars and Jupiter', occurrenceUtc: DateTime.utc(2026, 10, 11, 23)),
      role: EventFrameRole.occurrence,
      visibility: CurrentInput<EventVisibility>.ready(
          null,
          noNight
              ? EventVisibility.noNight(reference: DateTime.utc(2026, 10, 11, 12))
              : EventVisibility.noOpportunity(reference: DateTime.utc(2026, 10, 11, 21))),
    );

CurrentInput<EventNight> _ready(EventNight night) => CurrentInput<EventNight>.ready(null, night);

CurrentInput<SkyVerdict> _withheld(ObserverInputKey key, List<InputLimit> limits) =>
    CurrentInput<SkyVerdict>.failed(key, null, availability: Availability.unavailable, limits: limits);

void main() {
  setUpAll(tz_data.initializeTimeZones);

  Future<void> pumpHome(WidgetTester tester, _Scene scene,
      {double width = 390, double scale = 1, double height = 844, GlobalKey? frame, bool red = false}) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ObservingNight night = scene.night ?? _night;
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        weatherProvider.overrideWith(scene.weather),
        astronomyProvider.overrideWith(FakeAstronomyNotifier.new),
        bortleProvider.overrideWithValue(BortleScale.class4),
        astrContextProvider.overrideWith(() => FixedHomeContext(_observer)),
        visibilityProvider.overrideWith((Ref ref) => FixedZone(scene.zone)),
        launchResultProvider.overrideWith((Ref ref) async => const LaunchSuccess(
            location: GeoLocation(latitude: 0, longitude: 0, name: 'Test'), h3Index: 'test', zoneData: null)),
        observerSelectionProvider
            .overrideWith((Ref ref) async => ObserverSelection(context: _observer, night: night)),
        qualifiedObservingEphemerisProvider.overrideWithValue(HomeSky(night)),
        weatherForecastProvider
            .overrideWith((Ref ref) async => const DataEnvelope<WeatherForecast>.failed(FailureReason.offline)),
        weatherSupportedWindowProvider
            .overrideWithValue((GeoLocation _) => (DateTime.utc(2026, 10, 9), DateTime.utc(2026, 10, 14))),
        observerClockProvider.overrideWithValue(() => _now),
        airQualityInputStateProvider.overrideWithValue(const CurrentInput<AirQualityReading>.pending(null)),
        eventsOfTodayStateProvider.overrideWithValue(scene.events),
        skyVerdictResultProvider.overrideWith((Ref ref) {
          final ObserverInputKey? key = ref.watch(skyVerdictInputKeyProvider);
          final CurrentInput<SkyVerdict>? answer = key == null ? null : scene.verdict(key);
          return answer == null
              ? Completer<CurrentInput<SkyVerdict>>().future
              : Future<CurrentInput<SkyVerdict>>.value(answer);
        }),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: frame == null ? null : AstrTheme.dark,
        builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(padding: const EdgeInsets.only(top: 100), disableAnimations: true, textScaler: TextScaler.linear(scale)),
            child: child!),
        home: frame == null
            ? const HomeScreen()
            : RepaintBoundary(key: frame, child: RedModeOverlay(enabled: red, child: const HomeScreen())),
      ),
    ));
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  AstrCloudBarState cloudState(WidgetTester tester) =>
      tester.widget<AstrConditionsCard>(find.byType(AstrConditionsCard)).cloudState;

  _Scene dataScene({CurrentInput<SkyVerdict>? Function(ObserverInputKey key)? verdict, CurrentInput<EventNight>? events}) => _Scene(
        verdict: verdict ?? (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key, _starry),
        events: events ??
            _ready(EventNight.computed(frameDate: _frame, rows: <EvaluatedEvent>[
              _informational('September equinox', DateTime.utc(2026, 10, 11, 22)),
              _conjunction(noNight: false),
            ])),
        weather: () => RecordingWeather(null),
      );

  testWidgets('loading: every region shows its own loading pattern and no earlier value', (WidgetTester tester) async {
    await pumpHome(
        tester,
        _Scene(
          verdict: (ObserverInputKey key) => null,
          events: const CurrentInput<EventNight>.pending(null),
          weather: _NeverWeather.new,
        ));
    // The hero reads the sky, the cloud cell loads and Events of today is its header with a spinner.
    expect(tester.widget<AstrSkyHero>(find.byType(AstrSkyHero)).state, AstrHeroState.loading);
    expect(find.text('Reading the sky'), findsWidgets);
    expect(cloudState(tester), AstrCloudBarState.loading);
    expect(find.text('Events of today'), findsOneWidget);
    expect(find.descendant(of: find.byType(EventsOfToday), matching: find.byType(AstrSpinner)), findsOneWidget);
    expect(find.byType(AstrEventRow), findsNothing);
    // No verdict, no picture, no failure words and no empty caption while anything is still loading.
    expect(find.byType(SkyStateBackground), findsNothing);
    expect(find.text('Starry skies'), findsNothing);
    expect(find.text('No verdict'), findsNothing);
    expect(find.text(EventsOfToday.emptyCaption), findsNothing);
    expect(find.text(AstrEventList.failureWords), findsNothing);
    expect(find.text('Retry'), findsNothing);
    await leave(tester);
  });

  testWidgets('data: the hero, the conditions card, the card pair and the Events of today rows', (WidgetTester tester) async {
    await pumpHome(tester, dataScene());
    expect(tester.widget<AstrSkyHero>(find.byType(AstrSkyHero)).state, AstrHeroState.data);
    expect(find.text('Starry skies'), findsOneWidget);
    expect(find.byType(SkyStateBackground), findsOneWidget);
    expect(find.byType(ConditionsCard), findsOneWidget);
    expect(cloudState(tester), AstrCloudBarState.data);
    expect(tester.widget<AstrConditionsCard>(find.byType(AstrConditionsCard)).cloud, 10);
    expect(find.byType(AstrCardPair), findsOneWidget);
    expect(find.descendant(of: find.byType(EventsOfToday), matching: find.byType(AstrEventRow)), findsNWidgets(2));
    expect(find.text('September equinox'), findsOneWidget);
    expect(find.text('Mars and Jupiter'), findsOneWidget);
    // Nothing of a failure or of loading remains.
    expect(find.text('Reading the sky'), findsNothing);
    expect(find.text('No verdict'), findsNothing);
    expect(find.text('Retry'), findsNothing);
    expect(find.byType(AstrToast), findsNothing);
    await leave(tester);
  });

  testWidgets('stale or offline: retained values stay, with no stale badge and no toast', (WidgetTester tester) async {
    await pumpHome(
        tester,
        dataScene(
          verdict: (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key, _starry,
              availability: Availability.stale, reason: FailureReason.offline),
          events: CurrentInput<EventNight>.ready(
              null,
              EventNight.computed(
                  frameDate: _frame, rows: <EvaluatedEvent>[_informational('September equinox', DateTime.utc(2026, 10, 11, 22))]),
              availability: Availability.stale,
              reason: FailureReason.offline),
        ));
    // The retained verdict, cloud and event stay exactly as they are.
    expect(find.text('Starry skies'), findsOneWidget);
    expect(find.byType(SkyStateBackground), findsOneWidget);
    expect(cloudState(tester), AstrCloudBarState.data);
    expect(find.text('September equinox'), findsOneWidget);
    // The existing quiet disclosure is no badge and no sentence about being out of date (D-10).
    expect(find.text('Stale'), findsNothing);
    expect(find.text('Some inputs are out of date'), findsNothing);
    expect(find.textContaining('out of date'), findsNothing);
    expect(find.textContaining('Offline'), findsNothing);
    expect(find.byType(AstrToast), findsNothing);
    expect(find.text('Retry'), findsNothing);
    await leave(tester);
  });

  testWidgets('error: the hero says No verdict with Retry, the cloud cell and the events each fail in their own words',
      (WidgetTester tester) async {
    await pumpHome(
        tester,
        _Scene(
          verdict: (ObserverInputKey key) => _withheld(key, const <InputLimit>[_weatherTime]),
          events: _ready(EventNight.sourceFailure(
              frameDate: _frame, failure: const CalculationFailure('x'), recoverable: true)),
          weather: _FailedWeather.new,
        ));
    expect(tester.widget<AstrSkyHero>(find.byType(AstrSkyHero)).state, AstrHeroState.unavailable);
    expect(find.text('No verdict'), findsOneWidget);
    expect(find.text('Weather unavailable for this time'), findsWidgets);
    expect(find.text('Starry skies'), findsNothing);
    expect(find.byType(SkyStateBackground), findsNothing, reason: 'a failed verdict draws no sky picture');
    expect(cloudState(tester), AstrCloudBarState.error);
    expect(find.text(AstrEventList.failureWords), findsOneWidget);
    expect(find.descendant(of: find.byType(EventsOfToday), matching: find.byType(AstrEventRow)), findsNothing,
        reason: 'an outage is never a quiet night');
    expect(find.text(EventsOfToday.emptyCaption), findsNothing);
    // Retry is offered where a new attempt can help: the hero, the cloud cell and the events.
    expect(find.text('Retry'), findsWidgets);
    expect(find.descendant(of: find.byType(EventsOfToday), matching: find.byType(AstrBusyAction)), findsOneWidget);
    await leave(tester);
  });

  testWidgets('error: a coverage failure that cannot recover offers no Retry', (WidgetTester tester) async {
    await pumpHome(
        tester,
        _Scene(
          verdict: (ObserverInputKey key) => _withheld(
              key, const <InputLimit>[InputLimit(GuidanceInput.weather, InputLimitation.unsupported, retryable: false)]),
          events: _ready(EventNight.sourceFailure(
              frameDate: _frame, failure: const CalculationFailure('x'), recoverable: false)),
          weather: () => RecordingWeather(null),
        ));
    expect(find.text('No verdict'), findsOneWidget);
    expect(find.text('Weather unavailable'), findsOneWidget);
    expect(find.descendant(of: find.byType(AstrSkyHero), matching: find.text('Retry')), findsNothing);
    expect(find.text(AstrEventList.failureWords), findsOneWidget);
    expect(find.descendant(of: find.byType(EventsOfToday), matching: find.byType(AstrBusyAction)), findsNothing);
    await leave(tester);
  });

  testWidgets('empty: a computed night with no events shows the caption and no rows', (WidgetTester tester) async {
    await pumpHome(tester, dataScene(events: _ready(EventNight.computed(frameDate: _frame, rows: const <EvaluatedEvent>[]))));
    expect(find.text('Starry skies'), findsOneWidget, reason: 'the rest of Home is a normal night');
    expect(find.text(EventsOfToday.emptyCaption), findsOneWidget);
    expect(find.text('No events tonight'), findsOneWidget);
    expect(find.byType(AstrEventRow), findsNothing);
    expect(find.descendant(of: find.byType(EventsOfToday), matching: find.byType(AstrSpinner)), findsNothing);
    expect(find.text(AstrEventList.failureWords), findsNothing, reason: 'an empty night is not a failure');
    await leave(tester);
  });

  testWidgets('polar or no night: the hero says there is no astronomical night and Events keeps informational rows',
      (WidgetTester tester) async {
    await pumpHome(
        tester,
        _Scene(
          verdict: (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key,
              const SkyVerdict(state: null, cause: null, windowStart: null, windowEnd: null, now: null, darkHours: 0, moonUpHours: 0)),
          events: _ready(EventNight.computed(frameDate: _frame, noNight: true, rows: <EvaluatedEvent>[
            _informational('Solstice', DateTime.utc(2026, 10, 11, 22)),
            _conjunction(noNight: true),
          ])),
          weather: () => RecordingWeather(null),
          night: _polar,
        ));
    expect(tester.widget<AstrSkyHero>(find.byType(AstrSkyHero)).state, AstrHeroState.noNight);
    expect(find.descendant(of: find.byType(AstrHeroRegion), matching: find.text('No astronomical night')), findsOneWidget);
    expect(find.textContaining('Best time'), findsNothing);
    expect(find.byType(SkyStateBackground), findsNothing, reason: 'no verdict state, so no sky picture');
    // Events of today: the one no-night pill, the informational row kept and the event listed with no verdict.
    expect(find.text(EventsOfToday.noNightCaption), findsOneWidget);
    expect(find.text('Solstice'), findsOneWidget);
    expect(find.text('Mars and Jupiter'), findsOneWidget);
    expect(find.text(EventsOfToday.emptyCaption), findsNothing);
    expect(find.text('Retry'), findsNothing);
    await leave(tester);
  });

  testWidgets('every state of Home fits the narrow width (320) with nothing reported', (WidgetTester tester) async {
    final List<_Scene> scenes = <_Scene>[
      dataScene(),
      dataScene(events: _ready(EventNight.computed(frameDate: _frame, rows: const <EvaluatedEvent>[]))),
      _Scene(
        verdict: (ObserverInputKey key) => _withheld(key, const <InputLimit>[_weatherTime]),
        events: _ready(EventNight.sourceFailure(frameDate: _frame, failure: const CalculationFailure('x'), recoverable: true)),
        weather: _FailedWeather.new,
      ),
    ];
    for (final _Scene scene in scenes) {
      await pumpHome(tester, scene, width: 320);
      expect(tester.takeException(), isNull);
      await leave(tester);
    }
  });

  // ---- Narrow and enlarged (plan 19-40, GAP2-3.3 and GAP2-3.4) ----------------------------------------------------------
  //
  // The whole of Home at 320 wide and 200 percent text and at 390 wide and 150 percent, in the scenes data, no events,
  // weather and events failing, and no night, with the app's own Satoshi and Inter files loaded (the default test font
  // draws MOONRISE about half as wide again). The viewport is tall so that every region is laid out. The owner chose
  // two rows of two for the time cells and the card pair stacked (GAP2-3.3 and GAP2-3.4, both recommended), so nothing
  // is excluded: no overflow is reported, the four time labels are each on one line and VISIBILITY is whole. A layout
  // error is never caught or filtered here: takeException is read only inside an expect.
  final List<(String, _Scene)> enlargedScenes = <(String, _Scene)>[
    ('data', dataScene()),
    ('no events', dataScene(events: _ready(EventNight.computed(frameDate: _frame, rows: const <EvaluatedEvent>[])))),
    (
      'weather and events failing',
      _Scene(
        verdict: (ObserverInputKey key) => _withheld(key, const <InputLimit>[_weatherTime]),
        events: _ready(EventNight.sourceFailure(frameDate: _frame, failure: const CalculationFailure('x'), recoverable: true)),
        weather: _FailedWeather.new,
      ),
    ),
    (
      'no night',
      _Scene(
        verdict: (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key,
            const SkyVerdict(state: null, cause: null, windowStart: null, windowEnd: null, now: null, darkHours: 0, moonUpHours: 0)),
        events: _ready(EventNight.computed(frameDate: _frame, noNight: true, rows: <EvaluatedEvent>[
          _informational('Solstice', DateTime.utc(2026, 10, 11, 22)),
          _conjunction(noNight: true),
        ])),
        weather: () => RecordingWeather(null),
        night: _polar,
      ),
    ),
  ];
  for (final (double width, double scale) in const <(double, double)>[(320, 1), (320, 2), (390, 1.5)]) {
    for (final (String name, _Scene scene) in enlargedScenes) {
      testWidgets('Home at $width wide and ${(scale * 100).round()} percent text, $name: nothing overflows, the time labels and VISIBILITY are whole',
          (WidgetTester tester) async {
        await loadRealFonts(tester);
        await pumpHome(tester, scene, width: width, scale: scale, height: 4000);
        expect(tester.takeException(), isNull);
        // Each label is on one line: its paragraph is as high as one line of its style.
        final TextPainter one = TextPainter(
            text: TextSpan(text: 'A', style: AstrText.labelSm),
            textDirection: TextDirection.ltr,
            textScaler: TextScaler.linear(scale))
          ..layout();
        final double line = one.height;
        one.dispose();
        for (final String label in const <String>['SUNRISE', 'SUNSET', 'MOONRISE', 'MOONSET']) {
          expect(find.text(label), findsOneWidget, reason: label);
          expect(tester.getSize(find.text(label)).height, closeTo(line, 0.5), reason: '$label is on one line');
        }
        expect(find.text('VISIBILITY'), findsOneWidget);
        expect(tester.renderObject<RenderParagraph>(find.text('VISIBILITY')).didExceedMaxLines, isFalse,
            reason: 'VISIBILITY is not cut');
        await leave(tester);
      });
    }
  }

  testWidgets('Home at normal text: 360 and 390 wide keep the pair side by side and the times in one row; 320 wide stacks the pair and stands the times two by two',
      (WidgetTester tester) async {
    await loadRealFonts(tester);
    for (final (double width, bool wide) in const <(double, bool)>[(360, true), (390, true), (320, false)]) {
      await pumpHome(tester, dataScene(), width: width, height: 2000);
      expect(tester.takeException(), isNull);
      final Rect vis = tester.getRect(find.byType(AstrVisibilityCard));
      final Rect moon = tester.getRect(find.byType(AstrMoonCard));
      final Set<double> cellTops = tester.widgetList<AstrTimeCell>(find.byType(AstrTimeCell)).map((AstrTimeCell c) => tester.getTopLeft(find.byWidget(c)).dy).toSet();
      expect(vis.top == moon.top, wide, reason: '$width wide: the pair is side by side only on a wide phone');
      expect(vis.height, 165, reason: '$width wide');
      expect(moon.height, 165, reason: '$width wide');
      expect(cellTops.length, wide ? 1 : 2, reason: '$width wide: one row of four, or two rows of two');
      await leave(tester);
    }
  });

  // ---- Evidence captures (opt-in) ------------------------------------------------------------------------------
  //
  // Not a check. With ASTR_CAPTURE_DIR set, the real Home is drawn in each state at the phone width (390) and the 320
  // narrow width, plain and under the Red Mode overlay, with the real fonts, and written as PNG files. The viewport is
  // 1500 high so that Events of today, below the fold on a phone, is in the picture. They are widget-rendered fixtures,
  // not a device and not the running app.
  final String? captureDir = Platform.environment['ASTR_CAPTURE_DIR'];
  group('evidence captures (plans 19-24 and 19-40)', skip: captureDir == null ? 'set ASTR_CAPTURE_DIR to write the screenshots' : false, () {
    final GlobalKey frame = GlobalKey();

    Future<void> fonts(WidgetTester tester) async {
      Future<void> load(String family, List<String> assets) async {
        final FontLoader loader = FontLoader(family);
        for (final String a in assets) {
          loader.addFont(rootBundle.load(a));
        }
        await loader.load();
      }

      await tester.runAsync(() async {
        await load('Inter', <String>['assets/fonts/Inter-Regular.ttf', 'assets/fonts/Inter-SemiBold.ttf']);
        await load('Satoshi', <String>[
          'assets/fonts/Satoshi-Bold.ttf',
          'assets/fonts/Satoshi-Medium.ttf',
          'assets/fonts/Satoshi-Regular.ttf',
          'assets/fonts/Satoshi-Light.ttf',
        ]);
        await load('packages/tabler_icons_plus/tabler-icons', <String>['packages/tabler_icons_plus/lib/fonts/tabler-icons.ttf']);
        await load('packages/tabler_icons_plus/tabler-icons-filled', <String>['packages/tabler_icons_plus/lib/fonts/tabler-icons-filled.ttf']);
      });
    }

    Future<void> shot(WidgetTester tester, String name, {String plan = '19-24'}) async {
      await tester.pump(const Duration(milliseconds: 600));
      tester.takeException();
      final RenderRepaintBoundary boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(frame));
      await tester.runAsync(() async {
        final ui.Image image = await boundary.toImage(pixelRatio: 2);
        final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        Directory(captureDir!).createSync(recursive: true);
        File('$captureDir/astr-$plan-$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    final Map<String, _Scene> scenes = <String, _Scene>{
      'loading': _Scene(
          verdict: (ObserverInputKey key) => null,
          events: const CurrentInput<EventNight>.pending(null),
          weather: _NeverWeather.new),
      'data': dataScene(),
      'stale': dataScene(
          verdict: (ObserverInputKey key) =>
              CurrentInput<SkyVerdict>.ready(key, _starry, availability: Availability.stale, reason: FailureReason.offline)),
      'error': _Scene(
          verdict: (ObserverInputKey key) => _withheld(key, const <InputLimit>[_weatherTime]),
          events: _ready(EventNight.sourceFailure(frameDate: _frame, failure: const CalculationFailure('x'), recoverable: true)),
          weather: _FailedWeather.new),
      'empty': dataScene(events: _ready(EventNight.computed(frameDate: _frame, rows: const <EvaluatedEvent>[]))),
      'polar': _Scene(
          verdict: (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key,
              const SkyVerdict(state: null, cause: null, windowStart: null, windowEnd: null, now: null, darkHours: 0, moonUpHours: 0)),
          events: _ready(EventNight.computed(frameDate: _frame, noNight: true, rows: <EvaluatedEvent>[
            _informational('Solstice', DateTime.utc(2026, 10, 11, 22)),
            _conjunction(noNight: true),
          ])),
          weather: () => RecordingWeather(null),
          night: _polar),
    };

    for (final MapEntry<String, _Scene> scene in scenes.entries) {
      for (final (String width, double w) in const <(String, double)>[('phone', 390), ('narrow', 320)]) {
        for (final bool red in <bool>[false, true]) {
          testWidgets('${scene.key} at the $width width${red ? ' under Red Mode' : ''}', (WidgetTester tester) async {
            await fonts(tester);
            await pumpHome(tester, scene.value, width: w, height: 1500, frame: frame, red: red);
            await shot(tester, 'home-${scene.key}-$width${red ? '-red' : ''}');
          });
        }
      }
    }

    // Plan 19-40: the data state at the sizes the owner's two answers are about (the time cells two by two and the
    // card pair stacked), plain and under Red Mode, written as astr-19-40-*.
    for (final (String name, double w, double scale) in const <(String, double, double)>[
      ('narrow', 320, 1),
      ('narrow-200', 320, 2),
      ('phone-150', 390, 1.5),
    ]) {
      for (final bool red in <bool>[false, true]) {
        testWidgets('plan 19-40: data at $name${red ? ' under Red Mode' : ''}', (WidgetTester tester) async {
          await fonts(tester);
          await pumpHome(tester, dataScene(), width: w, scale: scale, height: 2400, frame: frame, red: red);
          await shot(tester, 'home-data-$name${red ? '-red' : ''}', plan: '19-40');
        });
      }
    }
  });
}
