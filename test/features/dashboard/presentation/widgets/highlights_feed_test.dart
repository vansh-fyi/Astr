import 'dart:async';

// HighlightsFeed puts tonightHighlightsProvider into words for AstrHighlights,
// with times in the observed place's zone, and never hides a failure.
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/tonight_highlights.dart';
import 'package:astr/features/dashboard/presentation/providers/tonight_highlights_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/highlights_feed.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

/// Dehradun, India (UTC+5:30).
class FixedObserver extends AstrContextNotifier {
  @override
  Future<AstrContext> build() async =>
      AstrContext(selectedDate: DateTime.utc(2026, 10, 12, 9), location: const GeoLocation(latitude: 30.33, longitude: 78.04));
}

void main() {
  setUpAll(tz_data.initializeTimeZones);

  final TonightHighlights tTonight = TonightHighlights(
    windowStart: DateTime.utc(2026, 10, 12, 13, 15),
    windowEnd: DateTime.utc(2026, 10, 12, 23, 45),
    items: <TonightHighlight>[
      TonightHighlight(body: CelestialBody.venus, time: DateTime.utc(2026, 10, 12, 13, 15), altitude: 12.4, magnitude: -4.2),
      TonightHighlight(body: CelestialBody.saturn, time: DateTime.utc(2026, 10, 12, 18, 30), altitude: 41.2, magnitude: 0.6),
    ],
  );

  Future<AstrHighlights> pump(WidgetTester tester, Future<DataEnvelope<TonightHighlights>> Function() result) async {
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        astrContextProvider.overrideWith(FixedObserver.new),
        tonightHighlightsProvider.overrideWith((Ref ref) => result()),
      ],
      child: const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: HighlightsFeed()))),
    ));
    await tester.pump();
    return tester.widget<AstrHighlights>(find.byType(AstrHighlights));
  }

  testWidgets('rows are worded in local time, brightest first', (WidgetTester tester) async {
    final AstrHighlights feed = await pump(
        tester, () async => DataEnvelope<TonightHighlights>(availability: Availability.available, payload: tTonight));
    expect(feed.state, AstrHighlightsState.data);
    expect(feed.window, '18:45 – 05:15');
    expect(feed.items.map((AstrHighlight h) => h.name), <String>['Venus', 'Saturn']);
    expect(feed.items.first.detail, 'Highest at 18:45, 12° up · magnitude −4.2');
    expect(feed.items.last.detail, 'Highest at 00:00, 41° up · magnitude 0.6');
    expect(find.text('Venus'), findsOneWidget);
  });

  testWidgets('loading shows the spinner state', (WidgetTester tester) async {
    final AstrHighlights feed = await pump(tester, () => Completer<DataEnvelope<TonightHighlights>>().future);
    expect(feed.state, AstrHighlightsState.loading);
  });

  testWidgets('nothing bright enough is empty', (WidgetTester tester) async {
    final AstrHighlights feed = await pump(
        tester,
        () async => DataEnvelope<TonightHighlights>(
            availability: Availability.available,
            payload: TonightHighlights(windowStart: tTonight.windowStart, windowEnd: tTonight.windowEnd, items: const <TonightHighlight>[])));
    expect(feed.state, AstrHighlightsState.empty);
    expect(find.text(AstrHighlights.noteFor(AstrHighlightsState.empty)), findsOneWidget);
  });

  testWidgets('a sky that never gets dark says so', (WidgetTester tester) async {
    final AstrHighlights feed = await pump(tester,
        () async => const DataEnvelope<TonightHighlights>(availability: Availability.available, payload: TonightHighlights.noDarkSky()));
    expect(feed.state, AstrHighlightsState.noNight);
  });

  testWidgets('a calculation failure is unavailable with its reason', (WidgetTester tester) async {
    final AstrHighlights feed = await pump(
        tester,
        () async => const DataEnvelope<TonightHighlights>.failed(FailureReason.providerUnavailable,
            message: 'Positions unavailable'));
    expect(feed.state, AstrHighlightsState.unavailable);
    expect(find.text('Positions unavailable'), findsOneWidget);
  });

  test('magnitudes use a true minus sign', () {
    expect(HighlightsFeed.magnitude(-2.36), '−2.4');
    expect(HighlightsFeed.magnitude(0.6), '0.6');
  });
}
