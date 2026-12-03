// Tonight's highlights over scripted curves: the dark span, peaks, the
// magnitude ranking, no night, and a failed position reported as unavailable.
// The highlights are keyed by place and observing frame and read the shared
// observer and night directly, so they never wait for the weather and a late
// reply for a previous place never enters the current feed.
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/tonight_highlights.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/presentation/providers/tonight_highlights_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:timezone/data/latest.dart' as tz_data;

const GeoLocation dehradun = GeoLocation(latitude: 30.33, longitude: 78.04);
const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);

/// The night runs 18:00 to 06:00 UTC on the selected UTC date. The Sun is
/// below -6 degrees from 19:00 to 05:00. Venus peaks early, Jupiter late,
/// Mars stays low, the Moon is down. [noNight] is polar day; [low] keeps
/// every body low; a latitude in [hold] waits for [release].
class ScriptedSky extends Fake implements IObservingEphemeris, IQualifiedObservingEphemeris {
  ScriptedSky({this.noNight = false, this.low = false});
  final bool noNight;
  final bool low;
  final Map<double, Completer<void>> hold = <double, Completer<void>>{};

  void release(double latitude) => hold.remove(latitude)!.complete();

  @override
  Future<ObservingNight> getObservingNight({required DateTime instant, required double lat, required double long}) async {
    final DateTime d = instant.toUtc();
    if (noNight) {
      return NoNight(
          civilDate: DateTime(d.year, d.month, d.day),
          frameStart: DateTime.utc(d.year, d.month, d.day, 6),
          frameEnd: DateTime.utc(d.year, d.month, d.day + 1, 6));
    }
    final DateTime start = DateTime.utc(d.year, d.month, d.day, 18);
    return NightInterval(
        civilDate: DateTime(d.year, d.month, d.day),
        frameStart: DateTime.utc(d.year, d.month, d.day, 6),
        frameEnd: DateTime.utc(d.year, d.month, d.day + 1, 6),
        start: start,
        end: start.add(const Duration(hours: 12)),
        hasSunset: true,
        hasSunrise: true);
  }

  /// The same night on the qualified boundary, for the shared site.
  @override
  Future<AstronomyOutcome<ObservingNight>> observingNightAtSite(
          {required DateTime instant, required AstronomyObserverSite site}) async =>
      AstronomyComputed<ObservingNight>(
          await getObservingNight(instant: instant, lat: site.latitudeDegrees, long: site.longitudeDegrees), provenance);

  static const AstronomyProvenance provenance = AstronomyProvenance(
      kernelSha256: 'scripted', timeSource: 'scripted', frame: 'scripted', targetIdentity: AstronomyTargetIdentity.bodyCentre);

  @override
  Future<List<GraphPoint>> calculateAltitudeTrajectory({
    required CelestialBody body,
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  }) async {
    final Completer<void>? gate = hold[lat];
    if (gate != null) await gate.future;
    return <GraphPoint>[
      for (int m = 0; m <= duration.inMinutes; m += 15)
        GraphPoint(time: startTime.add(Duration(minutes: m)), value: _altitude(body, m / 60)),
    ];
  }

  double _altitude(CelestialBody body, double h) => switch (body) {
        CelestialBody.sun => h < 1 || h > 11 ? -3 : -30,
        _ when low => 2,
        CelestialBody.venus => 30 - 5 * h,
        CelestialBody.jupiter => 5 * h,
        CelestialBody.mars => 8,
        _ => -20,
      };
}

class FixedMagnitudes extends Fake implements IAstroEngine {
  FixedMagnitudes({this.fail = false});
  final bool fail;

  @override
  Future<Either<Failure, CelestialPosition>> getPosition({
    required CelestialBody body,
    required DateTime time,
    required double latitude,
    required double longitude,
  }) async =>
      fail
          ? const Left<Failure, CelestialPosition>(CalculationFailure('no kernel'))
          : Right<Failure, CelestialPosition>(CelestialPosition(
              body: body,
              name: body.displayName,
              time: time,
              altitude: 0,
              azimuth: 0,
              distance: 1,
              // Venus reads -4.0 from Delhi, so each place's feed is recognisable.
              magnitude: body == CelestialBody.venus ? (latitude == delhi.latitude ? -4.0 : -4.2) : -2.4));
}

/// The shared observer: 09:00 UTC on 12 October 2026 at [start].
class Observer extends AstrContextNotifier {
  Observer([this.start = dehradun]);
  final GeoLocation start;

  @override
  Future<AstrContext> build() async =>
      AstrContext(selectedDate: DateTime.utc(2026, 10, 12, 9), location: start);

  void select({GeoLocation? place, DateTime? date}) {
    final AstrContext now = state.requireValue;
    state = AsyncData<AstrContext>(AstrContext(
        selectedDate: date ?? now.selectedDate, location: place ?? now.location, isCurrentTime: false));
  }
}

/// The overrides a highlights container or widget needs. Weather never
/// answers unless [weather] is completed: the highlights must not wait for it.
List<Override> highlightOverrides({
  required Observer observer,
  required ScriptedSky sky,
  bool fail = false,
  Completer<DataEnvelope<WeatherForecast>>? weather,
}) =>
    <Override>[
      astrContextProvider.overrideWith(() => observer),
      observingEphemerisProvider.overrideWithValue(sky),
      qualifiedObservingEphemerisProvider.overrideWithValue(sky),
      astroEngineProvider.overrideWithValue(FixedMagnitudes(fail: fail)),
      weatherForecastProvider.overrideWith(
          (Ref ref) => (weather ?? Completer<DataEnvelope<WeatherForecast>>()).future),
    ];

void main() {
  setUpAll(tz_data.initializeTimeZones);

  late Observer observer;

  ProviderContainer containerFor({ScriptedSky? sky, bool fail = false}) {
    observer = Observer();
    final ProviderContainer container = ProviderContainer(
        overrides: highlightOverrides(observer: observer, sky: sky ?? ScriptedSky(), fail: fail));
    addTearDown(container.dispose);
    container.listen<CurrentInput<TonightHighlights>>(tonightHighlightsStateProvider, (_, __) {});
    return container;
  }

  Future<CurrentInput<TonightHighlights>> settled(ProviderContainer container) async {
    for (int i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    return container.read(tonightHighlightsStateProvider);
  }

  test('ranks the bodies that climb high in the dark span, brightest first', () async {
    final TonightHighlights tonight = (await settled(containerFor())).value!;
    expect(tonight.items.map((TonightHighlight h) => h.body), <CelestialBody>[CelestialBody.venus, CelestialBody.jupiter]);
    // Venus is highest at the start of the dark span, Jupiter at its end.
    expect(tonight.items.first.time, DateTime.utc(2026, 10, 12, 19));
    expect(tonight.items.last.time, DateTime.utc(2026, 10, 13, 5));
    expect(tonight.windowStart, DateTime.utc(2026, 10, 12, 19));
    expect(tonight.windowEnd, DateTime.utc(2026, 10, 13, 5));
  });

  test('no night means no dark sky, not an empty list', () async {
    final CurrentInput<TonightHighlights> result = await settled(containerFor(sky: ScriptedSky(noNight: true)));
    expect(result.value!.hasDarkSky, isFalse);
  });

  test('a failed position is unavailable, never an empty sky', () async {
    final CurrentInput<TonightHighlights> result = await settled(containerFor(fail: true));
    expect(result.value, isNull);
    expect(result.hasError, isTrue);
    expect(result.availability, Availability.unavailable);
    expect((result.error! as Failure).message, 'Positions unavailable');
  });

  test('nothing high enough is a computed empty feed, distinct from a failure', () async {
    final CurrentInput<TonightHighlights> result = await settled(containerFor(sky: ScriptedSky(low: true)));
    expect(result.hasError, isFalse);
    expect(result.value!.hasDarkSky, isTrue);
    expect(result.value!.items, isEmpty);
  });

  test('a late reply for the previous place never enters the new feed', () async {
    final ScriptedSky sky = ScriptedSky();
    sky.hold[dehradun.latitude] = Completer<void>();
    final ProviderContainer container = containerFor(sky: sky);
    expect((await settled(container)).isLoading, isTrue);

    // Delhi is selected while Dehradun's reply is still on its way.
    observer.select(place: delhi);
    final CurrentInput<TonightHighlights> delhiFeed = await settled(container);
    expect(delhiFeed.value!.items.first.magnitude, -4.0);

    // Dehradun's late reply is rejected.
    sky.release(dehradun.latitude);
    expect((await settled(container)).value!.items.first.magnitude, -4.0);

    // A new place is pending in the same frame: Delhi's rows are not offered under it.
    sky.hold[dehradun.latitude] = Completer<void>();
    observer.select(place: dehradun);
    expect(container.read(tonightHighlightsStateProvider).isLoading, isTrue);
    expect(container.read(tonightHighlightsStateProvider).value, isNull);
  });
}
