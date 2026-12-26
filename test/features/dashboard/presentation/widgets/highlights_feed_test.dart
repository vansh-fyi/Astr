import 'dart:async';

// HighlightsFeed puts the keyed tonight's highlights into words for
// AstrHighlights, with times in the observed place's zone, and never hides a
// failure. The feed runs on the real providers over a scripted sky, with
// weather that never answers: the astronomy does not wait for it, a refresh in
// the same night is quiet, and pending, unavailable and empty stay distinct.
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/catalog/presentation/providers/visibility_graph_notifier.dart';
import 'package:astr/features/catalog/domain/entities/visibility_graph_data.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import '../../../catalog/presentation/screens/object_detail_screen_test.dart'
    show FakeObjectDetailNotifier;
import '../providers/tonight_highlights_provider_test.dart'
    show Observer, ScriptedSky, highlightOverrides;

import 'package:astr/features/dashboard/presentation/widgets/highlights_feed.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

void main() {
  setUpAll(tz_data.initializeTimeZones);

  const CelestialObject venus = CelestialObject(
      id: 'venus',
      name: 'Venus',
      type: CelestialType.planet,
      iconPath: 'assets/icons/planets/venus.png');

  late Observer observer;

  /// Dehradun, India (UTC+5:30).
  Future<AstrHighlights> pump(WidgetTester tester,
      {ScriptedSky? sky,
      bool fail = false,
      Completer<DataEnvelope<WeatherForecast>>? weather}) async {
    observer = Observer();
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        ...highlightOverrides(
            observer: observer,
            sky: sky ?? ScriptedSky(),
            fail: fail,
            weather: weather),
        objectDetailNotifierProvider('venus')
            .overrideWith((ref) => FakeObjectDetailNotifier(venus)),
        visibilityGraphResultProvider('venus').overrideWith((Ref ref) async =>
            CurrentInput<VisibilityGraphData>.failed(
                ref.watch(visibilityGraphInputKeyProvider('venus')),
                StateError('not under test'))),
        objectEventsResultProvider(ObjectEventsKey(venus)).overrideWith((Ref ref) async =>
            CurrentInput<ObjectEvents>.ready(
                ref.watch(objectEventsInputKeyProvider(ObjectEventsKey(venus))),
                const ObjectEvents(AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.calculation,
                    recoverable: false)))),
        locationOffsetLabelProvider.overrideWithValue('UTC+5:30'),
      ],
      child: const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: HighlightsFeed()))),
    ));
    await settle(tester);
    return feedOf(tester);
  }

  testWidgets('rows are worded in local time, brightest first',
      (WidgetTester tester) async {
    final AstrHighlights feed = await pump(tester);
    expect(feed.state, AstrHighlightsState.data);
    // The dark span is 19:00 to 05:00 UTC: 00:30 to 10:30 in Dehradun.
    expect(feed.window, '00:30 – 10:30');
    expect(feed.items.map((AstrHighlight h) => h.name),
        <String>['Venus', 'Jupiter']);
    expect(
        feed.items.first.detail, 'Highest at 00:30, 25° up · magnitude −4.2');
    expect(feed.items.last.detail, 'Highest at 10:30, 55° up · magnitude −2.4');
    expect(find.text('Venus'), findsOneWidget);
  });

  testWidgets('a highlight opens the shared celestial sheet',
      (WidgetTester tester) async {
    await pump(tester);
    await tester.tap(find.byWidgetPredicate(
        (Widget widget) => widget is AstrGlassTile && widget.label == 'Venus'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AstrSheet), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('loading shows the spinner state', (WidgetTester tester) async {
    final ScriptedSky sky = ScriptedSky();
    sky.hold[30.33] = Completer<void>();
    final AstrHighlights feed = await pump(tester, sky: sky);
    expect(feed.state, AstrHighlightsState.loading);
  });

  testWidgets('nothing bright enough is empty', (WidgetTester tester) async {
    final AstrHighlights feed = await pump(tester, sky: ScriptedSky(low: true));
    expect(feed.state, AstrHighlightsState.empty);
    expect(find.text(AstrHighlights.noteFor(AstrHighlightsState.empty)),
        findsOneWidget);
  });

  testWidgets('a sky that never gets dark says so',
      (WidgetTester tester) async {
    final AstrHighlights feed =
        await pump(tester, sky: ScriptedSky(noNight: true));
    expect(feed.state, AstrHighlightsState.noNight);
  });

  testWidgets('a calculation failure is unavailable with its reason',
      (WidgetTester tester) async {
    final AstrHighlights feed = await pump(tester, fail: true);
    expect(feed.state, AstrHighlightsState.unavailable);
    expect(find.text('Positions unavailable'), findsOneWidget);
  });

  testWidgets(
      'one ready highlight appears before the weather and stays when it arrives',
      (WidgetTester tester) async {
    final Completer<DataEnvelope<WeatherForecast>> weather =
        Completer<DataEnvelope<WeatherForecast>>();
    expect((await pump(tester, weather: weather)).state,
        AstrHighlightsState.data);
    weather.complete(const DataEnvelope<WeatherForecast>.failed(
        FailureReason.offline,
        message: 'offline'));
    await tester.pump();
    expect(feedOf(tester).state, AstrHighlightsState.data);
    await settle(tester);
    expect(feedOf(tester).items, hasLength(2));
  });

  testWidgets('a later minute in the same night keeps the rows quietly',
      (WidgetTester tester) async {
    expect((await pump(tester)).state, AstrHighlightsState.data);
    observer.select(date: DateTime.utc(2026, 10, 12, 9, 1));
    await tester.pump();
    expect(feedOf(tester).state, AstrHighlightsState.data);
    expect(feedOf(tester).items.map((AstrHighlight h) => h.name),
        <String>['Venus', 'Jupiter']);
  });

  testWidgets('a new place is loading in its first frame, never the old rows',
      (WidgetTester tester) async {
    final ScriptedSky sky = ScriptedSky();
    expect((await pump(tester, sky: sky)).state, AstrHighlightsState.data);
    sky.hold[28.6] = Completer<void>();
    observer.select(place: const GeoLocation(latitude: 28.6, longitude: 77.2));
    await tester.pump();
    expect(feedOf(tester).state, AstrHighlightsState.loading);
    expect(feedOf(tester).items, isEmpty);
    sky.release(28.6);
    await settle(tester);
    expect(feedOf(tester).state, AstrHighlightsState.data);
  });

  test('magnitudes use a true minus sign', () {
    expect(HighlightsFeed.magnitude(-2.36), '−2.4');
    expect(HighlightsFeed.magnitude(0.6), '0.6');
  });
}

Future<void> settle(WidgetTester tester) async {
  for (int i = 0; i < 8; i++) {
    await tester.pump();
  }
}

AstrHighlights feedOf(WidgetTester tester) =>
    tester.widget<AstrHighlights>(find.byType(AstrHighlights));
