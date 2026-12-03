// Tonight's highlights over scripted curves: the dark span, peaks, the
// magnitude ranking, no night, and a failed position reported as unavailable.
// The highlights are keyed by place and observing frame and read the shared
// observer and night directly, so they never wait for the weather and a late
// reply for a previous place never enters the current feed.
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/engine/prime_view_calculator.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/tonight_highlights.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/presentation/providers/home_facts_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/prime_view_provider.dart';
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
/// every body low; a latitude in [hold] waits for [release]. On the
/// qualified seams (11-11), [night] replaces the scripted night and [curves]
/// replaces one body's whole-night curve; [sites] records each curve's site.
class ScriptedSky extends Fake implements IObservingEphemeris, IQualifiedObservingEphemeris {
  ScriptedSky({this.noNight = false, this.low = false});
  final bool noNight;
  final bool low;
  final Map<double, Completer<void>> hold = <double, Completer<void>>{};
  AstronomyOutcome<ObservingNight>? night;
  final Map<CelestialBody, AstronomyOutcome<AstronomyTrajectory>> curves =
      <CelestialBody, AstronomyOutcome<AstronomyTrajectory>>{};
  final List<AstronomyObserverSite> sites = <AstronomyObserverSite>[];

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
      night ??
      AstronomyComputed<ObservingNight>(
          await getObservingNight(instant: instant, lat: site.latitudeDegrees, long: site.longitudeDegrees), provenance);

  /// The scripted altitudes as one whole-interval curve on the site, every 15
  /// minutes from [start] with the last sample at [end].
  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> altitudeTrajectory(
      {required CelestialBody body,
      required DateTime start,
      required DateTime end,
      required AstronomyObserverSite site}) async {
    sites.add(site);
    final Completer<void>? gate = hold[site.latitudeDegrees];
    if (gate != null) await gate.future;
    final AstronomyOutcome<AstronomyTrajectory>? scripted = curves[body];
    if (scripted != null) return scripted;
    final List<AstronomyAltitudeSample> samples = <AstronomyAltitudeSample>[];
    for (DateTime t = start;; t = t.add(const Duration(minutes: 15))) {
      final DateTime at = t.isBefore(end) ? t : end;
      samples.add((utc: at, altitudeDegrees: _altitude(body, at.difference(start).inMinutes / 60)));
      if (at == end) break;
    }
    return AstronomyComputed<AstronomyTrajectory>(
        AstronomyTrajectory(startUtc: start, endUtc: end, step: const Duration(minutes: 15), samples: samples), provenance);
  }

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

class FixedMagnitudes extends Fake implements IAstroEngine, IQualifiedAstroEngine {
  FixedMagnitudes({this.fail = false});
  final bool fail;

  /// The typed failure a position gives instead of a magnitude, if any.
  Failure? failure;

  /// The Moon's geocentric phase: independent of the site.
  @override
  Future<Either<Failure, MoonPhaseInfo>> getMoonPhaseInfo({required DateTime time}) async =>
      const Right<Failure, MoonPhaseInfo>(MoonPhaseInfo(illumination: 0.3, phaseAngle: 70));

  @override
  Future<Either<Failure, CelestialPosition>> getPositionForSite({
    required CelestialBody body,
    required DateTime time,
    required AstronomyObserverSite site,
  }) async {
    final Failure? withheld = failure;
    if (withheld != null) return Left<Failure, CelestialPosition>(withheld);
    return getPosition(body: body, time: time, latitude: site.latitudeDegrees, longitude: site.longitudeDegrees);
  }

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
  FixedMagnitudes? magnitudes,
  Completer<DataEnvelope<WeatherForecast>>? weather,
}) =>
    <Override>[
      astrContextProvider.overrideWith(() => observer),
      observingEphemerisProvider.overrideWithValue(sky),
      qualifiedObservingEphemerisProvider.overrideWithValue(sky),
      astroEngineProvider.overrideWithValue(magnitudes ?? FixedMagnitudes(fail: fail)),
      qualifiedAstroEngineProvider.overrideWithValue(magnitudes ?? FixedMagnitudes(fail: fail)),
      weatherForecastProvider.overrideWith(
          (Ref ref) => (weather ?? Completer<DataEnvelope<WeatherForecast>>()).future),
    ];

void main() {
  setUpAll(tz_data.initializeTimeZones);

  late Observer observer;

  ProviderContainer containerFor({ScriptedSky? sky, bool fail = false, FixedMagnitudes? magnitudes}) {
    observer = Observer();
    final ProviderContainer container = ProviderContainer(
        overrides: highlightOverrides(observer: observer, sky: sky ?? ScriptedSky(), fail: fail, magnitudes: magnitudes));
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

  group('qualified inputs on the shared site (11-11: D-03, D-08 to D-11, D-13)', () {
    test('the curves are whole-night claims on the selected site, keyed with its zone and effective height', () async {
      final ScriptedSky sky = ScriptedSky();
      final ProviderContainer container = containerFor(sky: sky);
      final CurrentInput<TonightHighlights> result = await settled(container);
      expect(result.value!.items, isNotEmpty);
      expect(sky.sites.map((AstronomyObserverSite s) => s.latitudeDegrees).toSet(), <double>{dehradun.latitude});
      expect(sky.sites.first.timeZoneId, 'Asia/Kolkata');
      expect(result.key!.identity, 'Asia/Kolkata');
      expect(result.key!.astronomyHeight, isA<AssumedEllipsoidalHeight>());
    });

    test('an unsupported night is "Date not supported", never an empty feed', () async {
      final ScriptedSky sky = ScriptedSky()
        ..night = const AstronomyDateUnsupported<ObservingNight>(AstronomyCoverageLimit.earthRotation);
      final CurrentInput<TonightHighlights> result = await settled(containerFor(sky: sky));
      expect(result.value, isNull);
      expect(result.availability, Availability.missingCoverage);
      expect((result.error! as Failure).message, 'Date not supported');
    });

    test('one body outside coverage withholds the feed; the geocentric phase stays', () async {
      final ScriptedSky sky = ScriptedSky()
        ..curves[CelestialBody.jupiter] = const AstronomyDateUnsupported<AstronomyTrajectory>(AstronomyCoverageLimit.kernel);
      final ProviderContainer container = containerFor(sky: sky)..listen(moonPhaseStateProvider, (_, __) {});
      final CurrentInput<TonightHighlights> result = await settled(container);
      expect(result.value, isNull, reason: 'a partial sky is never ranked as the whole night');
      expect((result.error! as Failure).message, 'Date not supported');
      expect(container.read(moonPhaseStateProvider).value!.illumination, 0.3);
    });

    test('a position that needs a verified height says so', () async {
      final FixedMagnitudes magnitudes = FixedMagnitudes()..failure = const AstroVerifiedHeightRequiredFailure();
      final CurrentInput<TonightHighlights> result = await settled(containerFor(magnitudes: magnitudes));
      expect(result.value, isNull);
      expect((result.error! as Failure).message, 'Needs verified height');
    });

    test('a curve shorter than the night is not padded: the feed is unavailable', () async {
      final DateTime start = DateTime.utc(2026, 10, 12, 18);
      final ScriptedSky sky = ScriptedSky()
        ..curves[CelestialBody.venus] = AstronomyComputed<AstronomyTrajectory>(
            AstronomyTrajectory(
                startUtc: start,
                endUtc: start.add(const Duration(hours: 2)),
                step: const Duration(minutes: 15),
                samples: <AstronomyAltitudeSample>[
                  for (int m = 0; m <= 120; m += 15) (utc: start.add(Duration(minutes: m)), altitudeDegrees: 40),
                ]),
            ScriptedSky.provenance);
      final CurrentInput<TonightHighlights> result = await settled(containerFor(sky: sky));
      expect(result.value, isNull);
      expect((result.error! as Failure).message, 'Positions unavailable');
    });
  });

  group('Prime View on the shared night and Moon curve (11-11)', () {
    DataEnvelope<WeatherForecast> clearNight() => DataEnvelope<WeatherForecast>(
          availability: Availability.available,
          payload: WeatherForecast(grid: const WeatherGrid(latitude: 30.33, longitude: 78.04, elevationM: 600), hours: <HourlyForecast>[
            for (int h = 0; h <= 14; h++)
              HourlyForecast(
                  time: DateTime.utc(2026, 10, 12, 17).add(Duration(hours: h)),
                  cloudCover: 5,
                  temperatureC: 15,
                  humidity: 50,
                  windSpeedKph: 5,
                  seeingScore: 5,
                  seeingLabel: 'Good'),
          ]),
          provenance: const Provenance(provider: 'open-meteo', schemaVersion: 1),
        );

    ProviderContainer primeContainer(ScriptedSky sky) {
      observer = Observer();
      final Completer<DataEnvelope<WeatherForecast>> weather = Completer<DataEnvelope<WeatherForecast>>()
        ..complete(clearNight());
      final ProviderContainer container = ProviderContainer(
          overrides: highlightOverrides(observer: observer, sky: sky, weather: weather));
      addTearDown(container.dispose);
      container.listen<CurrentInput<PrimeViewWindow>>(primeViewStateProvider, (_, __) {});
      return container;
    }

    Future<CurrentInput<PrimeViewWindow>> prime(ProviderContainer container) async {
      for (int i = 0; i < 30; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      return container.read(primeViewStateProvider);
    }

    test('a supported night gives a window inside the night from the whole-night Moon curve', () async {
      final CurrentInput<PrimeViewWindow> result = await prime(primeContainer(ScriptedSky()));
      final PrimeViewWindow window = result.value!;
      expect(window.start.isBefore(DateTime.utc(2026, 10, 12, 18)), isFalse);
      expect(window.end.isAfter(DateTime.utc(2026, 10, 13, 6)), isFalse);
      expect(result.key, isNotNull);
      expect(result.key!.identity, 'Asia/Kolkata');
    });

    test('an unsupported Moon curve withholds the window; it is never a moonless window', () async {
      final ScriptedSky sky = ScriptedSky()
        ..curves[CelestialBody.moon] = const AstronomyDateUnsupported<AstronomyTrajectory>(AstronomyCoverageLimit.kernel);
      final CurrentInput<PrimeViewWindow> result = await prime(primeContainer(sky));
      expect(result.value, isNull);
      expect(result.hasError, isTrue);
      expect(result.availability, Availability.missingCoverage);
      expect(result.error, isA<AstroDateUnsupportedFailure>());
    });

    test('a night that needs a verified height withholds the window without a Moon or cloud guess', () async {
      final ScriptedSky sky = ScriptedSky()..night = const AstronomyVerifiedHeightRequired<ObservingNight>();
      final CurrentInput<PrimeViewWindow> result = await prime(primeContainer(sky));
      expect(result.value, isNull);
      expect(result.error, isA<AstroVerifiedHeightRequiredFailure>());
    });

    test('a new place while its Moon curve is pending: pending at once, and the late reply is dropped', () async {
      final ScriptedSky sky = ScriptedSky();
      final ProviderContainer container = primeContainer(sky);
      final CurrentInput<PrimeViewWindow> first = await prime(container);
      expect(first.value, isNotNull);

      sky.hold[delhi.latitude] = Completer<void>();
      observer.select(place: delhi);
      final CurrentInput<PrimeViewWindow> pending = container.read(primeViewStateProvider);
      expect(pending.isLoading, isTrue);
      expect(pending.value, isNull, reason: 'the previous place window never shows under the new one');
      expect(pending.key!.latitude, delhi.latitude);
      sky.release(delhi.latitude);
      final CurrentInput<PrimeViewWindow> delhiWindow = await prime(container);
      expect(delhiWindow.key!.latitude, delhi.latitude);
      expect(delhiWindow.value, isNotNull);
    });
  });
}
