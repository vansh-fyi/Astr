// MoonMiniCard maps the keyed moon phase onto the documented card, and never
// draws a moon it has not calculated for the selected time. The phase is
// geocentric: a new place keeps it, a new date replaces it in the same frame,
// and a late reply for the previous date is rejected. A missing phase says why
// in the card's own pill (D-03): a date outside the qualified range has no
// Retry; a failure a new attempt can fix has one. The place's typed Moon
// events never withhold the phase (D-01, D-10).
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_opacity.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/home_facts_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/moon_mini_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:timezone/data/latest.dart' as tz_data;

const GeoLocation london = GeoLocation(latitude: 51.5, longitude: 0);
const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);

class Observer extends AstrContextNotifier {
  @override
  Future<AstrContext> build() async => AstrContext(selectedDate: DateTime.utc(2025, 1, 1, 20), location: london);

  void select({GeoLocation? place, DateTime? date}) {
    final AstrContext now = state.requireValue;
    state = AsyncData<AstrContext>(AstrContext(
        selectedDate: date ?? now.selectedDate, location: place ?? now.location, isCurrentTime: false));
  }
}

/// Moon phases on demand: each requested time waits for its own reply.
class ControlledMoon extends Fake implements IAstroEngine {
  final Map<DateTime, Completer<Either<Failure, MoonPhaseInfo>>> requests =
      <DateTime, Completer<Either<Failure, MoonPhaseInfo>>>{};
  int calls = 0;

  @override
  Future<Either<Failure, MoonPhaseInfo>> getMoonPhaseInfo({required DateTime time}) {
    calls++;
    return (requests[time.toUtc()] ??= Completer<Either<Failure, MoonPhaseInfo>>()).future;
  }

  /// Positions are not part of the phase; a provider that needs them gets none.
  @override
  Future<Either<Failure, CelestialPosition>> getPosition({
    required CelestialBody body,
    required DateTime time,
    required double latitude,
    required double longitude,
  }) async =>
      const Left<Failure, CelestialPosition>(CalculationFailure('not used'));

  void reply(DateTime time, MoonPhaseInfo info) =>
      requests[time.toUtc()]!.complete(Right<Failure, MoonPhaseInfo>(info));
}

void main() {
  setUpAll(tz_data.initializeTimeZones);

  Future<AstrMoonCard> pump(WidgetTester tester, CurrentInput<MoonPhaseInfo> value) async {
    await tester.pumpWidget(
        ProviderScope(child: MaterialApp(home: Scaffold(body: Center(child: MoonMiniCard(moon: value))))));
    return tester.widget<AstrMoonCard>(find.byType(AstrMoonCard));
  }

  /// The card's pill, or null when there is none.
  String? pill(WidgetTester tester) {
    final Finder found = find.byWidgetPredicate((Widget w) => w is AstrPill && w.info);
    return found.evaluate().isEmpty ? null : tester.widget<AstrPill>(found).text;
  }

  Finder retry() => find.byWidgetPredicate((Widget w) => w is AstrBusyAction && w.label == 'Retry');

  testWidgets('a calculated phase shows the moon, percentage and name', (WidgetTester tester) async {
    final AstrMoonCard card = await pump(
        tester, const CurrentInput<MoonPhaseInfo>.ready(null, MoonPhaseInfo(illumination: 0.85, phaseAngle: 135)));
    expect(card.state, AstrDataState.data);
    expect(find.text('85%'), findsOneWidget);
    expect(find.text('Waxing Gibbous'), findsOneWidget);
    expect(find.descendant(of: find.byType(MoonMiniCard), matching: find.byType(GestureDetector)), findsNothing);
  });

  testWidgets('while pending no calculated moon is drawn, only the decorative pulsing crescent',
      (WidgetTester tester) async {
    final AstrMoonCard card = await pump(tester, const CurrentInput<MoonPhaseInfo>.pending(null));
    expect(card.state, AstrDataState.loading);
    expect(find.byType(AstrSpinner), findsOneWidget, reason: 'loading is announced as before');
    expect(find.text('Loading…'), findsOneWidget, reason: "on the name's line");
    final Image crescent = tester.widget<Image>(find.byType(Image));
    expect(crescent.excludeFromSemantics, isTrue, reason: 'the crescent is decoration');
    expect(find.descendant(of: find.byType(AstrMoonPulse), matching: find.byType(Image)), findsOneWidget);
    expect(find.bySemanticsLabel('Waning Crescent'), findsNothing);
    expect(find.text('New Moon'), findsNothing);
  });

  testWidgets('a failed ephemeris is unavailable, not a new moon, and says so in one pill',
      (WidgetTester tester) async {
    final AstrMoonCard card = await pump(tester, CurrentInput<MoonPhaseInfo>.failed(null, Exception('x')));
    expect(card.state, AstrDataState.unavailable);
    expect(pill(tester), 'Not available');
    expect(find.bySemanticsLabel('Moon phase not available'), findsOneWidget, reason: 'heard in full');
    expect(find.text('--%'), findsOneWidget, reason: 'the lit share is a placeholder, not a value');
    expect(find.bySemanticsLabel('Illumination unavailable'), findsOneWidget);
    expect(find.text('Unavailable'), findsNothing, reason: 'no status word in place of the moon');
    final Opacity dim = tester.widget<Opacity>(find.ancestor(of: find.byType(Image), matching: find.byType(Opacity)));
    expect(dim.opacity, Mag.m2, reason: 'the new moon at the disabled role');
    expect(tester.widget<Image>(find.byType(Image)).excludeFromSemantics, isTrue);
    expect(find.text('New Moon'), findsNothing);
    expect(retry(), findsNothing, reason: 'an escaped exception is not recoverable');
  });

  testWidgets('an unsupported date says so in the pill, with no Retry', (WidgetTester tester) async {
    await pump(tester,
        const CurrentInput<MoonPhaseInfo>.failed(null, AstroDateUnsupportedFailure(AstronomyCoverageLimit.utcTai),
            availability: Availability.missingCoverage));
    expect(pill(tester), 'Not supported');
    expect(find.bySemanticsLabel('Moon phase not supported for this date'), findsOneWidget);
    expect(find.text('Date not supported'), findsNothing);
    expect(retry(), findsNothing, reason: 'a coverage limit is not a transient outage');
  });

  testWidgets('a calculation that would fail again offers no Retry', (WidgetTester tester) async {
    await pump(
        tester,
        const CurrentInput<MoonPhaseInfo>.failed(
            null, AstroCalculationFailure('x', AstronomyFailureKind.calculation, recoverable: false)));
    expect(pill(tester), 'Not available');
    expect(retry(), findsNothing);
  });

  group('keyed phase on Home', () {
    late Observer observer;
    late ControlledMoon engine;

    Future<void> pumpHome(WidgetTester tester) async {
      observer = Observer();
      engine = ControlledMoon();
      await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => observer),
          astroEngineProvider.overrideWithValue(engine),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: Consumer(
                  builder: (BuildContext context, WidgetRef ref, _) =>
                      MoonMiniCard(moon: ref.watch(moonPhaseStateProvider))),
            ),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('a new date drops the previous phase in its first frame and rejects the late reply',
        (WidgetTester tester) async {
      await pumpHome(tester);
      final DateTime a = DateTime.utc(2025, 1, 1, 20);
      final DateTime b = DateTime.utc(2025, 1, 8, 20);
      engine.reply(a, const MoonPhaseInfo(illumination: 0.02, phaseAngle: 10));
      await tester.pump();
      await tester.pump();
      expect(find.text('2%'), findsOneWidget);

      observer.select(date: b);
      await tester.pump();
      expect(find.text('2%'), findsNothing, reason: 'the old date phase must not show under the new date');
      expect(find.text('Waxing Crescent'), findsNothing);
      expect(tester.widget<AstrMoonCard>(find.byType(AstrMoonCard)).state, AstrDataState.loading);

      engine.reply(b, const MoonPhaseInfo(illumination: 0.5, phaseAngle: 90));
      await tester.pump();
      await tester.pump();
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('First Quarter'), findsOneWidget);
    });

    testWidgets('a reply for a superseded date never paints over the current one', (WidgetTester tester) async {
      await pumpHome(tester);
      final DateTime a = DateTime.utc(2025, 1, 1, 20);
      final DateTime b = DateTime.utc(2025, 1, 8, 20);
      observer.select(date: b);
      await tester.pump();
      engine.reply(a, const MoonPhaseInfo(illumination: 0.02, phaseAngle: 10));
      await tester.pump();
      await tester.pump();
      expect(find.text('2%'), findsNothing);
      expect(tester.widget<AstrMoonCard>(find.byType(AstrMoonCard)).state, AstrDataState.loading);
    });

    testWidgets('a new place at the same time keeps the geocentric phase without recalculating',
        (WidgetTester tester) async {
      await pumpHome(tester);
      engine.reply(DateTime.utc(2025, 1, 1, 20), const MoonPhaseInfo(illumination: 0.85, phaseAngle: 135));
      await tester.pump();
      await tester.pump();
      final int calls = engine.calls;
      observer.select(place: delhi);
      await tester.pump();
      expect(find.text('85%'), findsOneWidget, reason: 'the phase does not depend on the place');
      expect(engine.calls, calls);
    });

    testWidgets('a later minute in the same hour refreshes quietly', (WidgetTester tester) async {
      await pumpHome(tester);
      engine.reply(DateTime.utc(2025, 1, 1, 20), const MoonPhaseInfo(illumination: 0.85, phaseAngle: 135));
      await tester.pump();
      await tester.pump();
      observer.select(date: DateTime.utc(2025, 1, 1, 20, 1));
      await tester.pump();
      expect(find.text('85%'), findsOneWidget);
      expect(find.bySemanticsLabel('Loading'), findsNothing);
    });
  });
}
