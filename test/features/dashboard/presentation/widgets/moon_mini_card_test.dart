// MoonMiniCard maps the keyed moon phase onto the documented card, and never
// draws a moon it has not calculated for the selected time. The phase is
// geocentric: a new place keeps it, a new date replaces it in the same frame,
// and a late reply for the previous date is rejected.
import 'dart:async';

import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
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
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: MoonMiniCard(moon: value)))));
    return tester.widget<AstrMoonCard>(find.byType(AstrMoonCard));
  }

  testWidgets('a calculated phase shows the moon, percentage and name', (WidgetTester tester) async {
    final AstrMoonCard card = await pump(
        tester, const CurrentInput<MoonPhaseInfo>.ready(null, MoonPhaseInfo(illumination: 0.85, phaseAngle: 135)));
    expect(card.state, AstrDataState.data);
    expect(find.text('85%'), findsOneWidget);
    expect(find.text('Waxing Gibbous'), findsOneWidget);
    expect(find.descendant(of: find.byType(MoonMiniCard), matching: find.byType(GestureDetector)), findsNothing);
  });

  testWidgets('while pending no moon is drawn', (WidgetTester tester) async {
    final AstrMoonCard card = await pump(tester, const CurrentInput<MoonPhaseInfo>.pending(null));
    expect(card.state, AstrDataState.loading);
    expect(find.byType(Image), findsNothing);
    expect(find.text('New Moon'), findsNothing);
  });

  testWidgets('a failed ephemeris is unavailable, not a new moon', (WidgetTester tester) async {
    final AstrMoonCard card = await pump(tester, CurrentInput<MoonPhaseInfo>.failed(null, Exception('x')));
    expect(card.state, AstrDataState.unavailable);
    expect(find.text('Unavailable'), findsOneWidget);
    expect(find.text('Moon position unavailable'), findsOneWidget);
    expect(find.text('New Moon'), findsNothing);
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
