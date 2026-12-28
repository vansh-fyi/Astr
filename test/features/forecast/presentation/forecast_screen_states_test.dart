// What this tests: the acceptance of the Forecast screen as a whole (Phase 19 plan 26; CONTEXT D-09, UX-01,
// UX-02). One named test per applicable state of the UI-SPEC Acceptance Matrix, drawn through the real
// ForecastScreen at the phone width (390; the viewport is made tall so every lazily built row is laid out):
// loading, data, stale or offline, error, empty (a complete empty events period) and polar or no night.
// Then the coverage and selection rules through the real night-keyed chain (the plus 9, plus 10 and plus 11
// nights), and the narrow width (320) at text scale 2.0: the day rows, the Upcoming events date column, a long
// name, the date order across a daylight-saving change and a screen that scrolls vertically only.
//
// The day rows' nights are scripted through skyNightStateStateFamily and the Upcoming events through
// upcomingEventsStateProvider, so the screen's own rules are what is tested; the first and the coverage
// groups' wider behaviour is proved over the real chain in forecast_night_rows_test.dart and
// upcoming_events_section_test.dart. Every verdict, event, place and time is made up and nothing opens a
// connection. Nothing in lib/ is read around or changed by this file.
//
// Opt-in evidence captures (set ASTR_CAPTURE_DIR): the same scenes drawn at 390 and 320, plain and under the
// Red Mode overlay, with the real fonts, written as PNG files. They are widget-rendered, not a device.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_event.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_forecast.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/utils/astr_sky_model.dart';
import 'package:astr/core/utils/astr_zone_scale.dart';
import 'package:astr/core/widgets/red_mode_overlay.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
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
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/domain/logic/solar_flux_input.dart';
import 'package:astr/features/dashboard/domain/repositories/i_weather_repository.dart';
import 'package:astr/features/dashboard/presentation/providers/air_quality_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/space_weather_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/events/index.dart';
import 'package:astr/features/forecast/domain/entities/daily_forecast.dart';
import 'package:astr/features/forecast/presentation/forecast_screen.dart';
import 'package:astr/features/forecast/presentation/widgets/upcoming_events_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph, RenderRepaintBoundary;
import 'package:flutter/services.dart' show ByteData, FontLoader, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../dashboard/presentation/providers/night_sky_state_test.dart' as seams;
import 'forecast_screen_test.dart' show FailingContext, FixedContext, GatedWeather;

class _NoWeather extends Fake implements IWeatherRepository {}

const GeoLocation _london = GeoLocation(latitude: 51.5, longitude: 0, name: 'London');
const GeoLocation _madrid = GeoLocation(latitude: 40, longitude: -3, name: 'Madrid');
const ObserverInputKey _key = ObserverInputKey(latitude: 51.5, longitude: 0, model: 'scripted');
const InputLimit _noCoverage = InputLimit(GuidanceInput.weather, InputLimitation.unsupported, retryable: false);
const InputLimit _outage = InputLimit(GuidanceInput.weather, InputLimitation.retrievalFailed, retryable: true);
const InputLimit _noDate = InputLimit(GuidanceInput.astronomy, InputLimitation.unsupported, retryable: false);

DateTime _day(int month, int day) => DateTime.utc(2026, month, day);

DateTime _at(int month, int day, [int hour = 22]) => DateTime.utc(2026, month, day, hour);

SkyVerdict _verdict({SkyState? state = SkyState.starrySkies, String cause = 'moon'}) => SkyVerdict(
    state: state,
    cause: state == null ? null : SkyCause(cause, 0, 0),
    windowStart: null,
    windowEnd: null,
    now: null,
    darkHours: state == null ? 0 : 8,
    moonUpHours: 2);

CurrentInput<NightSkyState> _covered({SkyState? state = SkyState.starrySkies, String cause = 'moon', Availability availability = Availability.available}) =>
    CurrentInput<NightSkyState>.ready(
        _key, NightSkyState(verdict: _verdict(state: state, cause: cause), cloudFree: false, weatherUsable: true),
        availability: availability, reason: availability == Availability.stale ? FailureReason.offline : null);

CurrentInput<NightSkyState> _uncovered({InputLimit limit = _noCoverage}) => CurrentInput<NightSkyState>.ready(
    _key,
    NightSkyState(verdict: _verdict(state: SkyState.fewStars, cause: 'light'), cloudFree: true, weatherUsable: false, weatherLimit: limit),
    availability: Availability.partial);

EvaluatedEvent _informational(String name, DateTime at) => EvaluatedEvent(
      event: CelestialEvent.informational(id: name, type: EventType.equinox, name: name, occurrenceUtc: at),
      role: EventFrameRole.occurrence,
      visibility: CurrentInput<EventVisibility>.ready(null, EventVisibility.informational(reference: at)),
    );

EvaluatedEvent _conjunction(String name, DateTime at, {bool noNight = false}) => EvaluatedEvent(
      event: CelestialEvent.instantWindow(id: name, type: EventType.conjunction, name: name, occurrenceUtc: at),
      role: EventFrameRole.occurrence,
      visibility: CurrentInput<EventVisibility>.ready(
          null, noNight ? EventVisibility.noNight(reference: at) : EventVisibility.noOpportunity(reference: at)),
    );

UpcomingDate _date(int month, int day, EventNight Function(DateTime day) night) =>
    UpcomingDate(frameDate: _day(month, day), night: CurrentInput<EventNight>.ready(null, night(_day(month, day))));

/// What a state of Forecast is drawn from: one scripted answer per night and for the events, and the
/// weather envelope the cloud value is read from.
class _Scene {
  _Scene({
    required this.script,
    required this.upcoming,
    this.weatherFails = false,
    this.weatherStale = false,
    this.failedContext = false,
    DateTime? now,
  }) : now = now ?? _at(11, 10, 15);

  final CurrentInput<NightSkyState> Function(DateTime frame) script;
  final UpcomingEvents upcoming;
  final bool weatherFails;
  final bool weatherStale;
  final bool failedContext;
  final DateTime now;

  /// The retained forecast hours: from two days before [now] for 240 hours, so the covered nights have a value.
  DateTime get _from => DateTime.utc(now.year, now.month, now.day - 2);

  (DateTime, DateTime) get window => (_from, _from.add(const Duration(days: 5)));
}

/// 10, 11 and 12 November have forecast hours; 13 to 16 November do not.
CurrentInput<NightSkyState> _byCoverage(DateTime frame) => frame.day <= 12 ? _covered() : _uncovered();

UpcomingEvents _sevenDates({String name = 'Equinox'}) => UpcomingEvents(<UpcomingDate>[
      for (int d = 11; d <= 17; d++)
        _date(11, d, (DateTime day) => EventNight.computed(frameDate: day, rows: <EvaluatedEvent>[_informational('$name $d', _at(11, d))])),
    ]);

_Scene _dataScene() => _Scene(script: _byCoverage, upcoming: _sevenDates());

void main() {
  setUpAll(tz_data.initializeTimeZones);

  late FixedContext context;

  List<Override> overrides(_Scene scene, {GeoLocation place = _london}) {
    context = FixedContext(AstrContext(selectedDate: scene.now, location: place));
    return <Override>[
      if (scene.failedContext) astrContextProvider.overrideWith(FailingContext.new) else astrContextProvider.overrideWith(() => context),
      weatherForecastProvider.overrideWith((Ref ref) async {
        await ref.watch(astrContextProvider.future);
        if (scene.weatherFails) return const DataEnvelope<WeatherForecast>.failed(FailureReason.offline);
        return DataEnvelope<WeatherForecast>(
          availability: scene.weatherStale ? Availability.stale : Availability.available,
          reason: scene.weatherStale ? FailureReason.offline : null,
          provenance: Provenance(provider: 'open-meteo', schemaVersion: 1, fetchedAt: scene.now.subtract(const Duration(hours: 9))),
          payload: WeatherForecast(
            grid: const WeatherGrid(latitude: 51.5, longitude: 0),
            hours: <HourlyForecast>[
              for (int i = 0; i < 120; i++)
                HourlyForecast(
                    time: scene._from.add(Duration(hours: i)),
                    cloudCover: 20,
                    temperatureC: 8,
                    humidity: 70,
                    windSpeedKph: 6,
                    seeingScore: 5,
                    seeingLabel: 'Good',
                    weatherCode: 1,
                    lastUpdated: scene.now),
            ],
          ),
        );
      }),
      weatherRepositoryProvider.overrideWithValue(_NoWeather()),
      weatherProvider.overrideWith(GatedWeather.new),
      weatherSupportedWindowProvider.overrideWithValue((GeoLocation _) => scene.window),
      observerClockProvider.overrideWithValue(() => scene.now),
      // Another place's events are never this one's: they are pending at once, as the real family is.
      upcomingEventsStateProvider.overrideWith((Ref ref) {
        final GeoLocation? at = ref.watch(astrContextProvider).valueOrNull?.location;
        return at == _london || at == null
            ? scene.upcoming
            : UpcomingEvents(<UpcomingDate>[UpcomingDate(frameDate: _day(11, 11), night: const CurrentInput<EventNight>.pending(null))]);
      }),
      skyNightStateStateFamily.overrideWith((Ref ref, DateTime frame) {
        // The scripted state recomputes with the weather and the place, as the real family does.
        ref.watch(weatherForecastProvider);
        final GeoLocation? at = ref.watch(astrContextProvider).valueOrNull?.location;
        return at == _london || at == null ? scene.script(frame) : const CurrentInput<NightSkyState>.pending(_key);
      }),
    ];
  }

  Widget app(List<Override> overrides, {double textScale = 1, bool themed = false, GlobalKey? frame, bool red = false}) {
    final GoRouter router = GoRouter(initialLocation: '/forecast', routes: <RouteBase>[
      GoRoute(path: '/', builder: (_, __) => const Text('HOME')),
      GoRoute(path: '/forecast', builder: (_, __) => const ForecastScreen()),
    ]);
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: themed ? AstrTheme.dark : null,
        builder: (BuildContext context, Widget? child) {
          final Widget inner = MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: themed),
              child: child!);
          return frame == null ? inner : RepaintBoundary(key: frame, child: RedModeOverlay(enabled: red, child: inner));
        },
        routerConfig: router,
      ),
    );
  }

  void surface(WidgetTester tester, {double width = 390, double height = 3400}) {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// Lets the providers answer; the spinners never settle, so no pumpAndSettle.
  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> pumpScene(WidgetTester tester, _Scene scene,
      {double width = 390, double height = 3400, double scale = 1, bool themed = false, GlobalKey? frame, bool red = false}) async {
    surface(tester, width: width, height: height);
    GatedWeather.refreshes = 0;
    await tester.pumpWidget(app(overrides(scene), textScale: scale, themed: themed, frame: frame, red: red));
    await settle(tester);
  }

  List<AstrForecastDayRow> rows(WidgetTester tester) =>
      tester.widgetList<AstrForecastDayRow>(find.byType(AstrForecastDayRow)).toList();

  const List<String> legacy = <String>['EXCELLENT', 'GOOD', 'FAIR', 'POOR', 'BAD'];

  /// The number of lines a laid-out paragraph occupies: its height over the height of its first line.
  int lines(RenderParagraph p) => (p.size.height / p.getFullHeightForCaret(const TextPosition(offset: 0))).round();

  group('Forecast acceptance states at the phone width (UI-SPEC Acceptance Matrix)', () {
    testWidgets('loading: every day row and the events section show their loading pattern, never an earlier selection',
        (WidgetTester tester) async {
      await pumpScene(tester, _dataScene());
      expect(rows(tester).first.state, 'Starry skies');
      expect(find.text('Equinox 11'), findsOneWidget);

      // Another place: nothing of London is drawn in the same frame, by the rows or by the events.
      context.select(AstrContext(selectedDate: _at(11, 10, 15), location: _madrid));
      await tester.pump();
      final List<AstrForecastDayRow> frame = rows(tester);
      expect(frame, hasLength(kForecastNights));
      expect(frame.every((AstrForecastDayRow r) => r.loading), isTrue, reason: "London's rows must not show under Madrid");
      expect(frame.every((AstrForecastDayRow r) => r.state == null && r.cause == null && r.cloud == null && r.note == null), isTrue);
      expect(find.descendant(of: find.byType(AstrForecastDayRow), matching: find.byType(AstrSpinner)), findsNWidgets(kForecastNights));
      expect(find.text('Upcoming events'), findsOneWidget);
      expect(find.byType(AstrEventRow), findsNothing, reason: "London's events must not show under Madrid");
      expect(find.byType(AstrSpinner), findsNWidgets(kForecastNights + 1), reason: 'one for each row and one for the events header');
      expect(find.byType(AstrPill), findsNothing);
      expect(find.byType(AstrStatus), findsNothing);
      expect(find.text('Retry'), findsNothing);
      expect(find.text(UpcomingEventsSection.emptyCaption), findsNothing, reason: 'loading is never an empty period');
    });

    testWidgets('data: covered rows say state, cause and cloud; the seven dated event groups follow, days first',
        (WidgetTester tester) async {
      await pumpScene(tester, _dataScene());
      final List<AstrForecastDayRow> all = rows(tester);
      expect(all, hasLength(kForecastNights));
      for (final AstrForecastDayRow row in all.take(3)) {
        expect(row.state, 'Starry skies', reason: row.date);
        expect(row.cause, 'Limited by the moon', reason: row.date);
        expect(row.cloud, 'Cloud 20%', reason: row.date);
        expect(row.note, isNull, reason: row.date);
        expect(row.onPressed, isNotNull, reason: row.date);
      }
      expect(all.first.title, 'Today');
      expect(find.byType(AstrEventRow), findsNWidgets(7));
      for (int d = 11; d <= 17; d++) {
        expect(find.text('$d'), findsOneWidget, reason: 'the date column of 11 November onward, once per date: $d');
        expect(find.text('Equinox $d'), findsOneWidget);
      }
      expect(find.text('Nov'), findsNWidgets(7));
      final List<double> tops = <double>[for (int d = 11; d <= 17; d++) tester.getTopLeft(find.text('$d')).dy];
      expect(tops, <double>[...tops]..sort(), reason: 'the dates run in date order');
      final double lastDay = tester.getTopLeft(find.byType(AstrForecastDayRow).last).dy;
      expect(tester.getTopLeft(find.text('Upcoming events')).dy, greaterThan(lastDay));
      for (final String word in legacy) {
        expect(find.text(word), findsNothing);
      }
      expect(find.byType(AstrRatingBars), findsNothing);
      expect(find.byType(AstrStatus), findsNothing);
    });

    testWidgets('stale or offline: retained weather and events stay, with no stale badge, no toast and no extra words',
        (WidgetTester tester) async {
      final _Scene scene = _Scene(
        script: (DateTime frame) => frame.day <= 12 ? _covered(availability: Availability.stale) : _uncovered(),
        upcoming: UpcomingEvents(<UpcomingDate>[
          for (int d = 11; d <= 17; d++)
            UpcomingDate(
                frameDate: _day(11, d),
                night: CurrentInput<EventNight>.ready(
                    null, EventNight.computed(frameDate: _day(11, d), rows: <EvaluatedEvent>[_informational('Equinox $d', _at(11, d))]),
                    availability: Availability.stale, reason: FailureReason.offline)),
        ]),
        weatherStale: true,
      );
      await pumpScene(tester, scene);
      final List<AstrForecastDayRow> all = rows(tester);
      for (final AstrForecastDayRow row in all.take(3)) {
        expect(row.state, 'Starry skies', reason: row.date);
        expect(row.cloud, 'Cloud 20%', reason: 'the retained forecast hour keeps its value: ${row.date}');
        expect(row.note, isNull, reason: 'no pill for a usable retained night: ${row.date}');
        expect(row.onPressed, isNotNull, reason: 'a retained covered night still selects: ${row.date}');
      }
      expect(find.byType(AstrEventRow), findsNWidgets(7), reason: 'retained events stay');
      expect(find.byType(AstrToast), findsNothing);
      expect(find.byType(AstrStatus), findsNothing, reason: 'no banner and no Retry for retained values');
      expect(find.text('Retry'), findsNothing);
      for (final String word in <String>['Stale', 'stale', 'out of date', 'Out of date', 'Offline', 'offline', 'cached', 'Cached']) {
        expect(find.textContaining(word), findsNothing, reason: word);
      }
      // Four nights past the weather window keep exactly their one pill each; nothing else is a pill.
      expect(find.byType(AstrPill), findsNWidgets(4));
    });

    testWidgets('error: a weather outage keeps each nights state, shows the one shared Retry and a failed date its own',
        (WidgetTester tester) async {
      GatedWeather.gate = Completer<void>();
      final _Scene scene = _Scene(
        script: (DateTime frame) => _uncovered(limit: _outage),
        weatherFails: true,
        upcoming: UpcomingEvents(<UpcomingDate>[
          _date(11, 11, (DateTime day) => EventNight.computed(frameDate: day, rows: <EvaluatedEvent>[_informational('Equinox 11', _at(11, 11))])),
          _date(11, 12, (DateTime day) => EventNight.sourceFailure(frameDate: day, failure: const CalculationFailure('x'), recoverable: true)),
          _date(11, 13, (DateTime day) => EventNight.sourceFailure(frameDate: day, failure: const CalculationFailure('x'), recoverable: false)),
        ]),
      );
      await pumpScene(tester, scene);
      for (final AstrForecastDayRow row in rows(tester)) {
        expect(row.state, 'Few stars', reason: row.date);
        expect(row.cloud, isNull);
        expect(row.note, 'Weather unavailable for this time');
        expect(row.onPressed, isNull);
      }
      expect(find.byType(AstrStatus), findsOneWidget, reason: 'one shared Retry for the whole list, not one per row');
      expect(find.text('Retry'), findsOneWidget);
      // The events: an outage is its own dated group with the failure words, never an empty period; Retry only where it can recover.
      expect(find.text(AstrEventList.failureWords), findsNWidgets(2));
      expect(find.descendant(of: find.byType(UpcomingEventsSection), matching: find.byType(AstrBusyAction)), findsOneWidget,
          reason: 'only the date whose source can answer again offers Retry');
      expect(find.text(UpcomingEventsSection.emptyCaption), findsNothing);
      expect(find.text('Equinox 11'), findsOneWidget, reason: 'a failed date never hides the others');
    });

    testWidgets('error: an unsupported date and a night beyond all coverage offer no Retry and are static rows',
        (WidgetTester tester) async {
      final _Scene scene = _Scene(
        script: (DateTime frame) => frame.day == 11
            ? const CurrentInput<NightSkyState>.failed(_key, null, availability: Availability.missingCoverage, limits: <InputLimit>[_noDate])
            : _byCoverage(frame),
        upcoming: UpcomingEvents(<UpcomingDate>[
          _date(11, 11, (DateTime day) => EventNight.dateUnsupported(frameDate: day, limit: AstronomyCoverageLimit.utcTai)),
          _date(11, 12, (DateTime day) => EventNight.computed(frameDate: day, rows: <EvaluatedEvent>[_informational('Equinox 12', _at(11, 12))])),
        ]),
      );
      await pumpScene(tester, scene);
      final AstrForecastDayRow unsupported = rows(tester)[1];
      expect(unsupported.state, isNull);
      expect(unsupported.cause, isNull);
      expect(unsupported.note, 'Date not supported');
      expect(unsupported.onPressed, isNull);
      expect(find.text('Retry'), findsNothing, reason: 'no limit here can recover');
      expect(find.text(AstrEventList.unsupportedWords), findsWidgets);
      expect(find.text('Equinox 12'), findsOneWidget, reason: 'an unsupported date never hides the others');
      expect(find.byType(AstrBusyAction), findsNothing);
    });

    testWidgets('error: a place that cannot be resolved is the screen-wide error with Retry and no rows',
        (WidgetTester tester) async {
      await pumpScene(tester, _Scene(script: _byCoverage, upcoming: _sevenDates(), failedContext: true));
      expect(find.text('Forecast unavailable'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.byType(AstrForecastDayRow), findsNothing);
      expect(find.text('Upcoming events'), findsNothing, reason: 'no place, so no events either');
    });

    testWidgets('empty: a complete empty events period says its caption once, with no rows and no failure words',
        (WidgetTester tester) async {
      final _Scene scene = _Scene(
        script: _byCoverage,
        upcoming: UpcomingEvents(<UpcomingDate>[
          for (int d = 11; d <= 17; d++) _date(11, d, (DateTime day) => EventNight.computed(frameDate: day, rows: const <EvaluatedEvent>[])),
        ]),
      );
      await pumpScene(tester, scene);
      expect(find.text('Upcoming events'), findsOneWidget);
      expect(find.text('No events in these seven nights'), findsOneWidget);
      expect(find.byType(AstrEventRow), findsNothing);
      expect(find.text(AstrEventList.failureWords), findsNothing, reason: 'an empty period is not a source failure');
      expect(find.text(AstrEventList.unsupportedWords), findsNothing, reason: 'nor an unsupported date');
      expect(find.byType(AstrBusyAction), findsNothing);
      expect(rows(tester), hasLength(kForecastNights), reason: 'the day rows are unaffected');
      expect(rows(tester).first.state, 'Starry skies');
    });

    testWidgets('polar or no night: a night with no astronomical night has no cause line; its events keep informational rows',
        (WidgetTester tester) async {
      final _Scene scene = _Scene(
        script: (DateTime frame) => frame.day == 11 ? _covered(state: null) : _byCoverage(frame),
        upcoming: UpcomingEvents(<UpcomingDate>[
          _date(
              11,
              11,
              (DateTime day) => EventNight.computed(frameDate: day, noNight: true, rows: <EvaluatedEvent>[
                    _informational('Solstice', _at(11, 11, 21)),
                    _conjunction('Mars and Jupiter', _at(11, 11, 23), noNight: true),
                  ])),
          _date(11, 12, (DateTime day) => EventNight.computed(frameDate: day, rows: const <EvaluatedEvent>[])),
        ]),
      );
      await pumpScene(tester, scene);
      final AstrForecastDayRow polar = rows(tester)[1];
      expect(polar.state, 'No astronomical night');
      expect(polar.cause, isNull, reason: 'no cause line without a night');
      expect(polar.cloud, 'Cloud 20%');
      expect(find.text('The sky does not get dark enough'), findsOneWidget, reason: 'the no-night words, once');
      expect(find.text('Solstice'), findsOneWidget, reason: 'informational rows are kept');
      expect(find.text('Mars and Jupiter'), findsOneWidget, reason: 'listed with no verdict');
      expect(find.text('No events in these seven nights'), findsNothing, reason: 'a no-night date is not an empty period');
    });
  });

  group('Forecast coverage and selection over the real night-keyed chain', () {
    const Provenance prov = Provenance(provider: 'open-meteo', schemaVersion: 1);
    final DateTime selected = DateTime.utc(2026, 10, 11, 21); // 22:00 BST on 11 October
    final LightPollution dark = LightPollution(
        visibilityIndex: 1,
        artificialRatio: AstrZoneScale.legacyRatioFromRadiance(0.05),
        radiance: 0.05,
        mpsas: 21.9,
        source: LightPollutionSource.precise,
        zone: '1');
    late seams.FixedContext chainContext;
    late ProviderContainer container;

    DataEnvelope<WeatherForecast> weather(int count) => DataEnvelope<WeatherForecast>(
          availability: Availability.available,
          payload: WeatherForecast(
            grid: const WeatherGrid(latitude: 51.5, longitude: 0, elevationM: 30),
            hours: <HourlyForecast>[
              for (int i = 0; i < count; i++)
                HourlyForecast(
                    time: DateTime.utc(2026, 10, 7, 12).add(Duration(hours: i)),
                    cloudCover: 100,
                    temperatureC: 10,
                    humidity: 50,
                    windSpeedKph: 5,
                    seeingScore: 5,
                    seeingLabel: 'Good'),
            ],
          ),
          provenance: prov,
        );

    Future<void> boot({required DateTime weatherEnd}) async {
      final seams.Gauge gauge = seams.Gauge();
      final seams.DatedPhaseEngine engine = seams.DatedPhaseEngine(gauge);
      chainContext = seams.FixedContext(AstrContext(selectedDate: selected, location: _london));
      container = ProviderContainer(overrides: <Override>[
        astrContextProvider.overrideWith(() => chainContext),
        observerElevationProvider.overrideWith((Ref ref) async => const DataEnvelope<ObserverElevation>(
            availability: Availability.available,
            payload: ObserverElevation(metres: 30, source: ElevationSource.weatherGrid, provenance: prov))),
        visibilityProvider.overrideWith((Ref ref) => seams.FixedVisibility(
            VisibilityState(lightPollution: dark, availability: Availability.available, location: _london))),
        // 348 hours from 7 October 12:00 UTC end at 00:00 UTC on 22 October.
        weatherForecastProvider.overrideWith((Ref ref) async => weather(348)),
        weatherSupportedWindowProvider.overrideWithValue((GeoLocation _) => (DateTime.utc(2026, 10), weatherEnd)),
        observerClockProvider.overrideWithValue(() => selected),
        airQualityForecastProvider.overrideWith((Ref ref) async => DataEnvelope<AirQualityForecast>(
              availability: Availability.available,
              payload: AirQualityForecast(
                grid: const AirQualityGrid(latitude: 51.5, longitude: 0, elevationM: 30),
                hours: <AirQualityHour>[
                  for (int i = 0; i < 480; i++)
                    AirQualityHour(time: DateTime.utc(2026, 10, 7, 12).add(Duration(hours: i)), usAqi: 400, aod550: AstrSkyModel.aodReference),
                ],
              ),
              provenance: prov,
            )),
        solarFluxInputProvider.overrideWith((Ref ref) async => SolarFluxInput.reference),
        qualifiedObservingEphemerisProvider.overrideWithValue(seams.SkyFake(gauge)),
        astroEngineProvider.overrideWithValue(engine),
        qualifiedAstroEngineProvider.overrideWithValue(engine),
        upcomingEventsStateProvider.overrideWithValue(UpcomingEvents(const <UpcomingDate>[])),
      ]);
      addTearDown(container.dispose);
      await container.read(astrContextProvider.future);
      await container.read(observerElevationProvider.future);
    }

    Widget host() => UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: GoRouter(initialLocation: '/forecast', routes: <RouteBase>[
              GoRoute(path: '/', builder: (_, __) => const Text('HOME')),
              GoRoute(path: '/forecast', builder: (_, __) => const ForecastScreen()),
            ]),
          ),
        );

    Future<void> realSettle(WidgetTester tester) async {
      for (int i = 0; i < 30; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    // Today is 11 October, so the rows below start at plus 5 (16 October) and end at plus 11 (22 October).
    Future<List<AstrForecastDayRow>> pumpPlusFiveToEleven(WidgetTester tester) async {
      surface(tester, height: 3200);
      await boot(weatherEnd: DateTime.utc(2026, 10, 22));
      chainContext.updateDate(DateTime.utc(2026, 10, 16, 21));
      await tester.pumpWidget(host());
      await realSettle(tester);
      return rows(tester);
    }

    testWidgets('plus 5 to plus 9 are covered and selectable; plus 10 is only partly covered and plus 11 is outside, both static with one pill',
        (WidgetTester tester) async {
      final List<AstrForecastDayRow> all = await pumpPlusFiveToEleven(tester);
      expect(all.map((AstrForecastDayRow r) => r.date), <String>['16 Oct', '17 Oct', '18 Oct', '19 Oct', '20 Oct', '21 Oct', '22 Oct']);
      for (final AstrForecastDayRow r in all.take(5)) {
        expect(r.state, 'Cloudy', reason: r.date);
        expect(r.cloud, 'Cloud 100%', reason: r.date);
        expect(r.note, isNull, reason: r.date);
        expect(r.onPressed, isNotNull, reason: '${r.date} (plus 5 to plus 9) is covered');
      }
      // Plus 10 (21 October): the retained weather ends at 00:00 of plus 11, inside the night. Finding F1 (19-24):
      // the night is cloud-free with --:-- and one pill and cannot be selected. Weather windows are unchanged here.
      final AstrForecastDayRow plusTen = all[5];
      expect(plusTen.date, '21 Oct');
      expect(plusTen.state, isNotNull, reason: 'the astronomical state is still computed');
      expect(plusTen.state, isNot('Cloudy'), reason: 'never rated from absent cloud');
      expect(plusTen.cloud, isNull);
      expect(plusTen.note, 'Weather unavailable');
      expect(plusTen.onPressed, isNull);
      // Plus 11 (22 October): wholly past the weather.
      final AstrForecastDayRow plusEleven = all[6];
      expect(plusEleven.date, '22 Oct');
      expect(plusEleven.state, isNotNull);
      expect(plusEleven.state, isNot('Cloudy'));
      expect(plusEleven.cloud, isNull);
      expect(plusEleven.note, isNotNull);
      expect(plusEleven.onPressed, isNull);
      expect(find.byType(AstrPill), findsNWidgets(2), reason: 'the two uncovered nights have one pill each and nothing else does');
    });

    testWidgets('tapping a static night does nothing; tapping a covered night selects its 22:00 once and goes to Home',
        (WidgetTester tester) async {
      await pumpPlusFiveToEleven(tester);
      final DateTime before = chainContext.state.value!.selectedDate;
      await tester.tap(find.text('--:--').first, warnIfMissed: false);
      await realSettle(tester);
      expect(find.text('HOME'), findsNothing, reason: 'plus 10 goes nowhere');
      expect(chainContext.state.value!.selectedDate, before);
      await tester.tap(find.text('--:--').last, warnIfMissed: false);
      await realSettle(tester);
      expect(find.text('HOME'), findsNothing, reason: 'plus 11 goes nowhere');
      expect(chainContext.state.value!.selectedDate, before);

      await tester.tap(find.text('Tuesday')); // 20 October 2026 is a Tuesday and plus 9
      await realSettle(tester);
      expect(find.text('HOME'), findsOneWidget);
      expect(chainContext.state.value!.selectedDate.toUtc(), DateTime.utc(2026, 10, 20, 21), reason: '22:00 BST of the night it names');
    });
  });

  group('Forecast at the narrow width (320) and text scale 2.0', () {
    const double narrow = 320;

    /// Seven nights with every day-row form: covered, a night with no night, an unsupported date and
    /// the weather-unavailable pill, so each row shape is laid out at large text.
    _Scene narrowScene({UpcomingEvents? upcoming, DateTime? now}) => _Scene(
          now: now,
          script: (DateTime frame) {
            switch (frame.day % 4) {
              case 0:
                return _covered(state: null);
              case 1:
                return const CurrentInput<NightSkyState>.failed(_key, null,
                    availability: Availability.missingCoverage, limits: <InputLimit>[_noDate]);
              default:
                return _byCoverage(frame);
            }
          },
          upcoming: upcoming ?? _sevenDates(name: 'Event with a long enough name'),
        );

    testWidgets('every day row shows its full cause line and pill with no overflow and a trailing column within its cap',
        (WidgetTester tester) async {
      await pumpScene(tester, _dataScene(), width: narrow, height: 9000, scale: 2);
      expect(tester.takeException(), isNull);
      final List<AstrForecastDayRow> all = rows(tester);
      expect(all, hasLength(kForecastNights));
      for (final Element row in find.byType(AstrForecastDayRow).evaluate()) {
        final Rect rect = tester.getRect(find.byWidget(row.widget));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(narrow));
      }
      // The full cause line is laid out, not clipped to a line count.
      for (final Element cause in find.textContaining('Limited by the moon').evaluate()) {
        final RenderParagraph p = cause.renderObject! as RenderParagraph;
        expect(p.didExceedMaxLines, isFalse);
      }
      expect(find.textContaining('Limited by light pollution'), findsWidgets);
      expect(find.text('Weather unavailable'), findsNWidgets(4), reason: 'each uncovered night keeps its one pill, in full');
      // The trailing column never exceeds its cap (the 144 of AstrSpace.f144).
      for (final Element pill in find.byType(AstrPill).evaluate()) {
        expect(tester.getSize(find.byWidget(pill.widget)).width, lessThanOrEqualTo(144));
      }
      for (final Element cloud in find.text('Cloud 20%').evaluate()) {
        expect(tester.getSize(find.byWidget(cloud.widget)).width, lessThanOrEqualTo(144));
      }
      for (final Element dashes in find.text('--:--').evaluate()) {
        expect(tester.getSize(find.byWidget(dashes.widget)).width, lessThanOrEqualTo(144));
      }
    });

    testWidgets('every row form (no night, unsupported, uncovered) lays out at large text without overflow', (WidgetTester tester) async {
      await pumpScene(tester, narrowScene(), width: narrow, height: 9000, scale: 2);
      expect(tester.takeException(), isNull);
      final List<AstrForecastDayRow> all = rows(tester);
      expect(all.map((AstrForecastDayRow r) => r.state).toSet(), containsAll(<String?>['No astronomical night', null]));
      expect(all.any((AstrForecastDayRow r) => r.note == 'Date not supported'), isTrue);
      for (final Element row in find.byType(AstrForecastDayRow).evaluate()) {
        final Rect rect = tester.getRect(find.byWidget(row.widget));
        expect(rect.right, lessThanOrEqualTo(narrow));
      }
    });

    testWidgets('Upcoming events: the date column is once per group, one line each, and never meets a row, its mark or its map control',
        (WidgetTester tester) async {
      await pumpScene(tester, _dataScene(), width: narrow, height: 9000, scale: 2);
      expect(tester.takeException(), isNull);
      expect(find.byType(AstrEventRow), findsNWidgets(7));
      final List<Rect> eventRows = <Rect>[for (final Element e in find.byType(AstrEventRow).evaluate()) tester.getRect(find.byWidget(e.widget))];
      final List<Finder> column = <Finder>[
        for (int d = 11; d <= 17; d++) find.text('$d'),
        find.text('Nov'),
        for (final String w in <String>['Wed', 'Thu', 'Fri', 'Sat', 'Sun', 'Mon', 'Tue']) find.text(w),
      ];
      expect(find.text('Nov'), findsNWidgets(7), reason: 'the date column once per date');
      for (final Finder f in column) {
        for (final Element e in f.evaluate()) {
          final RenderParagraph p = e.renderObject! as RenderParagraph;
          expect(lines(p), 1, reason: 'no wrap in the date column');
          final Rect rect = tester.getRect(find.byWidget(e.widget));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(narrow));
          for (final Rect row in eventRows) {
            expect(rect.overlaps(row), isFalse, reason: 'the date column does not collide with a row');
          }
        }
      }
      // The narrow form: the date line sits above its rows.
      expect(tester.getTopLeft(find.text('Equinox 11')).dy, greaterThan(tester.getTopLeft(find.text('11')).dy));
      for (final Rect row in eventRows) {
        expect(row.left, greaterThanOrEqualTo(0));
        expect(row.right, lessThanOrEqualTo(narrow));
      }
    });

    testWidgets('a long event name wraps in full with no ellipsis and no cap',
        (WidgetTester tester) async {
      const String long = 'A conjunction with a very long name that has to wrap in full on a narrow screen at large text';
      final _Scene scene = _Scene(
        script: _byCoverage,
        upcoming: UpcomingEvents(<UpcomingDate>[
          _date(
              11,
              11,
              (DateTime day) => EventNight.computed(
                  frameDate: day, rows: <EvaluatedEvent>[_informational(long, _at(11, 11)), _conjunction('Mars and Jupiter', _at(11, 11, 23))])),
        ]),
      );
      await pumpScene(tester, scene, width: narrow, height: 9000, scale: 2);
      expect(tester.takeException(), isNull);
      expect(find.text(long), findsOneWidget, reason: 'the whole name is in the tree');
      final RenderParagraph p = tester.renderObject<RenderParagraph>(find.text(long));
      expect(p.didExceedMaxLines, isFalse, reason: 'no ellipsis and no cap');
      expect(lines(p), greaterThan(1), reason: 'it wraps instead of clipping');
      expect(p.size.width, lessThanOrEqualTo(narrow));
      expect(find.text('Mars and Jupiter'), findsOneWidget);
    });

    testWidgets('seven dates across the 2026-10-25 daylight-saving change keep their date order at the screen level',
        (WidgetTester tester) async {
      final DateTime now = DateTime.utc(2026, 10, 22, 20);
      final _Scene scene = _Scene(
        now: now,
        script: (DateTime frame) => _covered(),
        upcoming: UpcomingEvents(<UpcomingDate>[
          for (int d = 23; d <= 29; d++)
            _date(10, d, (DateTime day) => EventNight.computed(frameDate: day, rows: <EvaluatedEvent>[_informational('Night $d', _at(10, d))])),
        ]),
      );
      await pumpScene(tester, scene, width: narrow, height: 9000, scale: 2);
      expect(tester.takeException(), isNull);
      final List<double> tops = <double>[for (int d = 23; d <= 29; d++) tester.getTopLeft(find.text('$d')).dy];
      expect(tops, <double>[...tops]..sort(), reason: 'the dates run in date order');
      expect(find.text('Oct'), findsNWidgets(7));
      expect(find.text('23:00'), findsNWidgets(2), reason: '23 and 24 October are summer time, so 22:00 UTC is 23:00');
      expect(find.text('22:00'), findsNWidgets(5), reason: '25 to 29 October are winter time');
    });

    testWidgets('the whole screen scrolls vertically only: no horizontal scrollable, no horizontal movement and nothing wider than the screen',
        (WidgetTester tester) async {
      // A phone-height viewport so the list really scrolls.
      await pumpScene(tester, _dataScene(), width: narrow, height: 640, scale: 2);
      expect(tester.takeException(), isNull);
      final List<Scrollable> scrollables = tester.widgetList<Scrollable>(find.byType(Scrollable)).toList();
      expect(scrollables, isNotEmpty);
      expect(scrollables.every((Scrollable s) => s.axis == Axis.vertical), isTrue, reason: 'only vertical scrollables');
      final ScrollableState state = tester.state<ScrollableState>(find.byType(Scrollable).first);
      expect(state.position.maxScrollExtent, greaterThan(0), reason: 'the content is taller than the screen');
      await tester.drag(find.byType(ListView).first, const Offset(-200, 0));
      await tester.pump();
      expect(state.position.pixels, 0, reason: 'a horizontal drag moves nothing');
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pump();
      expect(state.position.pixels, greaterThan(0), reason: 'a vertical drag scrolls');
      expect(tester.takeException(), isNull);
      for (final Element row in find.byType(AstrForecastDayRow).evaluate()) {
        expect(tester.getRect(find.byWidget(row.widget)).right, lessThanOrEqualTo(narrow));
      }
    });
  });

  // ---- Evidence captures (opt-in) -------------------------------------------------------------------------------
  //
  // Not a check. With ASTR_CAPTURE_DIR set, the real Forecast is drawn in each state at the phone width (390) and
  // the 320 narrow width, plain and under the Red Mode overlay, with the real fonts, tall enough to hold the day
  // rows, a row beyond coverage and Upcoming events, and written as PNG files. They are widget-rendered fixtures,
  // not a device and not the running app.
  final String? captureDir = Platform.environment['ASTR_CAPTURE_DIR'];
  group('evidence captures (plan 19-26)', skip: captureDir == null ? 'set ASTR_CAPTURE_DIR to write the screenshots' : false, () {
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

    Future<void> shot(WidgetTester tester, String name) async {
      await tester.pump(const Duration(milliseconds: 600));
      tester.takeException();
      final RenderRepaintBoundary boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(frame));
      await tester.runAsync(() async {
        final ui.Image image = await boundary.toImage(pixelRatio: 2);
        final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        Directory(captureDir!).createSync(recursive: true);
        File('$captureDir/astr-19-26-forecast-$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    final Map<String, _Scene Function()> scenes = <String, _Scene Function()>{
      'loading': () => _Scene(
          script: (DateTime frame) => const CurrentInput<NightSkyState>.pending(_key),
          upcoming: UpcomingEvents(<UpcomingDate>[UpcomingDate(frameDate: _day(11, 11), night: const CurrentInput<EventNight>.pending(null))])),
      'data': () => _Scene(
            script: _byCoverage,
            upcoming: UpcomingEvents(<UpcomingDate>[
              _date(11, 11, (DateTime d) => EventNight.computed(frameDate: d, rows: <EvaluatedEvent>[_informational('New Moon', _at(11, 11, 12))])),
              _date(
                  11,
                  12,
                  (DateTime d) => EventNight.computed(frameDate: d, rows: <EvaluatedEvent>[
                        _conjunction('Mars and Jupiter', _at(11, 12, 23)),
                        _informational('A solstice with a long enough name to wrap on a narrow screen at large text', _at(11, 12, 21)),
                      ])),
              _date(11, 14, (DateTime d) => EventNight.computed(frameDate: d, rows: <EvaluatedEvent>[_informational('Equinox', _at(11, 14))])),
            ]),
          ),
      'stale': () => _Scene(
            script: (DateTime frame) => frame.day <= 12 ? _covered(availability: Availability.stale) : _uncovered(),
            upcoming: _sevenDates(name: 'Retained event'),
            weatherStale: true,
          ),
      'error': () => _Scene(
            script: (DateTime frame) => _uncovered(limit: _outage),
            weatherFails: true,
            upcoming: UpcomingEvents(<UpcomingDate>[
              _date(11, 11, (DateTime d) => EventNight.sourceFailure(frameDate: d, failure: const CalculationFailure('x'), recoverable: true)),
              _date(11, 12, (DateTime d) => EventNight.dateUnsupported(frameDate: d, limit: AstronomyCoverageLimit.utcTai)),
              _date(11, 13, (DateTime d) => EventNight.computed(frameDate: d, rows: <EvaluatedEvent>[_informational('Equinox', _at(11, 13))])),
            ]),
          ),
      'empty': () => _Scene(
            script: _byCoverage,
            upcoming: UpcomingEvents(<UpcomingDate>[
              for (int d = 11; d <= 17; d++) _date(11, d, (DateTime day) => EventNight.computed(frameDate: day, rows: const <EvaluatedEvent>[])),
            ]),
          ),
      'polar': () => _Scene(
            script: (DateTime frame) => frame.day == 11 || frame.day == 13 ? _covered(state: null) : _byCoverage(frame),
            upcoming: UpcomingEvents(<UpcomingDate>[
              _date(
                  11,
                  11,
                  (DateTime d) => EventNight.computed(frameDate: d, noNight: true, rows: <EvaluatedEvent>[
                        _informational('Solstice', _at(11, 11, 21)),
                        _conjunction('Mars and Jupiter', _at(11, 11, 23), noNight: true),
                      ])),
            ]),
          ),
      'unsupported-date': () => _Scene(
            script: (DateTime frame) => frame.day == 11
                ? const CurrentInput<NightSkyState>.failed(_key, null, availability: Availability.missingCoverage, limits: <InputLimit>[_noDate])
                : _byCoverage(frame),
            upcoming: UpcomingEvents(<UpcomingDate>[
              _date(11, 11, (DateTime d) => EventNight.dateUnsupported(frameDate: d, limit: AstronomyCoverageLimit.utcTai)),
              _date(11, 12, (DateTime d) => EventNight.computed(frameDate: d, rows: <EvaluatedEvent>[_informational('Equinox', _at(11, 12))])),
            ]),
          ),
    };

    for (final MapEntry<String, _Scene Function()> scene in scenes.entries) {
      for (final (String width, double w) in const <(String, double)>[('phone', 390), ('narrow', 320)]) {
        for (final bool red in <bool>[false, true]) {
          testWidgets('${scene.key} at the $width width${red ? ' under Red Mode' : ''}', (WidgetTester tester) async {
            await fonts(tester);
            await pumpScene(tester, scene.value(), width: w, height: 1800, themed: true, frame: frame, red: red);
            await shot(tester, '${scene.key}-$width${red ? '-red' : ''}');
          });
        }
      }
    }
  });
}
