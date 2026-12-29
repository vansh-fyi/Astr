// SkyVerdictCalculator: hourly inputs into the sky model, with no invented
// inputs. See docs/astr_sky_synthesis.md §8–9 and docs/runtime-contracts.md.
import 'package:astr/core/utils/astr_zone_scale.dart';

import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/core/utils/astr_sky_model.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/domain/logic/solar_flux_input.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime t0 = DateTime.utc(2026, 10, 11, 18);
  final DateTime midnight = DateTime.utc(2026, 10, 12, 0, 30);

  /// Twelve hours from 18:00: twilight at the ends, dark from 20:00 to 04:00.
  ///
  /// [aod] is the aerosol optical depth of every hour and [aodAt] overrides it per hour index (null for
  /// a missing value); [moonAt] overrides the Moon altitude per hour index.
  List<SkyHourInput> night({
    double cloud = 5,
    double moonAltitude = -30,
    double? missingAt,
    double? aod,
    double? Function(int)? aodAt,
    double Function(int)? moonAt,
  }) =>
      <SkyHourInput>[
        for (int i = 0; i < 12; i++)
          SkyHourInput(
            time: t0.add(Duration(hours: i)),
            sunAltitude: i >= 2 && i < 10 ? -30 : -10,
            moonAltitude: moonAt?.call(i) ?? moonAltitude,
            cloudPercent: missingAt == i.toDouble() ? null : cloud,
            aod550: aodAt != null ? aodAt(i) : aod,
          ),
      ];

  (SkyVerdict?, SkyVerdictGap?) run(List<SkyHourInput> hours, {double radiance = 0, double illumination = 0}) =>
      SkyVerdictCalculator.compute(
          hours: hours, rArt: radiance.isFinite && radiance >= 0 ? AstrZoneScale.legacyRatioFromRadiance(radiance) : radiance, moonIllumination: illumination, elevationM: 30, now: midnight);

  test('a clear, dark, moonless night shows the Milky Way and finds a window', () {
    final (SkyVerdict? v, SkyVerdictGap? gap) = run(night());
    expect(gap, isNull);
    expect(v!.state, SkyState.milkyWayVisible);
    expect(v.windowStart, t0.add(const Duration(hours: 2)));
    expect(v.windowEnd, t0.add(const Duration(hours: 10)));
    expect(v.darkHours, 8);
    expect(v.cause!.primary, 'none');
  });

  test('the right-now chip follows the hour containing now', () {
    expect(run(night()).$1!.now, SkyState.milkyWayVisible);
    final (SkyVerdict? early, _) = SkyVerdictCalculator.compute(
        hours: night(), rArt: 0, moonIllumination: 0, elevationM: 30, now: t0.add(const Duration(minutes: 30)));
    expect(early!.now, isNull, reason: 'twilight has no instant state');
  });

  test('without astronomical night there is no verdict', () {
    final List<SkyHourInput> summer = <SkyHourInput>[
      for (int i = 0; i < 6; i++)
        SkyHourInput(time: t0.add(Duration(hours: i)), sunAltitude: -12, moonAltitude: -30, cloudPercent: 0),
    ];
    final SkyVerdict v = run(summer).$1!;
    expect(v.hasAstronomicalNight, isFalse);
    expect(v.state, isNull);
    expect(v.cause, isNull);
  });

  test('a clouded-out night is cloudy and blames the cloud', () {
    final SkyVerdict v = run(night(cloud: 95)).$1!;
    expect(v.state, SkyState.cloudy);
    expect(v.windowStart, isNull);
    expect(v.cause!.primary, 'cloud');
  });

  test('a bright high moon over a dark site is named as the cause', () {
    final SkyVerdict v = run(night(moonAltitude: 60), illumination: 1).$1!;
    expect(v.cause!.primary, 'moon');
    expect(v.moonUpHours, 8);
    expect(v.state, isNot(SkyState.milkyWayVisible));
  });

  test('a city radiance through the legacy chain leaves few stars or less', () {
    final SkyVerdict v = run(night(), radiance: 120).$1!;
    expect(<SkyState>[SkyState.fewStars, SkyState.tooMuchLight], contains(v.state));
    expect(v.cause!.primary, 'light');
  });

  test('a missing weather hour is a gap, never assumed clear', () {
    final (SkyVerdict? v, SkyVerdictGap? gap) = run(night(missingAt: 5));
    expect(v, isNull);
    expect(gap, SkyVerdictGap.weatherHours);
  });

  test('an invalid zone value is a gap', () {
    expect(run(night(), radiance: double.nan).$2, SkyVerdictGap.zone);
  });

  group('window share (the best window speaks for the night above 0.618 of the dark hours)', () {
    final DateTime d0 = DateTime.utc(2026, 10, 11, 19);

    /// One fully dark, moonless hour per cloud value, from 19:00 UTC.
    List<SkyHourInput> darkNight(List<double> cloudPercents) => <SkyHourInput>[
          for (int i = 0; i < cloudPercents.length; i++)
            SkyHourInput(
              time: d0.add(Duration(hours: i)),
              sunAltitude: -30,
              moonAltitude: -30,
              cloudPercent: cloudPercents[i],
            ),
        ];

    SkyVerdict verdict(List<double> cloudPercents) => SkyVerdictCalculator.compute(
          hours: darkNight(cloudPercents),
          rArt: 0,
          moonIllumination: 0,
          elevationM: 30,
          now: d0.add(const Duration(minutes: 30)),
        ).$1!;

    test('Test place: five usable hours of ten is Cloudy by cloud with no window', () {
      final SkyVerdict v = verdict(<double>[44, 34, 69, 51, 60, 80, 98, 99, 91, 98]);
      expect(v.state, SkyState.cloudy);
      expect(v.cause!.primary, 'cloud');
      expect(v.windowStart, isNull);
      expect(v.windowEnd, isNull);
      expect(v.darkHours, 10);
    });

    test('a window of 5 of 8 dark hours keeps its state and its times', () {
      final SkyVerdict v = verdict(<double>[10, 10, 90, 10, 10, 10, 10, 10]);
      expect(v.state, SkyState.milkyWayVisible);
      expect(v.windowStart, d0.add(const Duration(hours: 3)));
      expect(v.windowEnd, d0.add(const Duration(hours: 8)));
      expect(v.cause!.primary, 'none');
    });

    test('a window of 3 of 5 has no window and the cause follows the whole night', () {
      final SkyVerdict v = verdict(<double>[50, 90, 10, 10, 10]);
      expect(v.windowStart, isNull);
      expect(v.windowEnd, isNull);
      expect(v.state, SkyState.starrySkies, reason: 'mean cloud 0.34 over all five hours caps the Milky Way');
      // The window alone (mean cloud 0.1) would have said nothing limits the sky.
      expect(v.cause!.primary, 'cloud');
    });
  });

  group('aerosols (AIR-03, D-04, D-06): hazy hours lower the limiting magnitude and can be the named cause', () {
    const List<SkyState> bestToWorst = <SkyState>[
      SkyState.milkyWayVisible,
      SkyState.starrySkies,
      SkyState.planetsVisible,
      SkyState.fewStars,
    ];
    int rank(SkyState? s) => bestToWorst.indexOf(s!);

    SkyVerdict at(double? aod, {double radiance = 0, double illumination = 0, double moon = -30, double cloud = 5}) =>
        run(night(aod: aod, moonAltitude: moon, cloud: cloud), radiance: radiance, illumination: illumination).$1!;

    test('measured AOD at the reference equals a missing AOD, except for the defaulted-hour count', () {
      final SkyVerdict measured = at(AstrSkyModel.aodReference);
      final SkyVerdict missing = at(null);
      expect(missing.state, measured.state);
      expect(missing.cause!.primary, measured.cause!.primary);
      expect(missing.windowStart, measured.windowStart);
      expect(missing.windowEnd, measured.windowEnd);
      expect(missing.now, measured.now);
      expect(missing.darkHours, measured.darkHours);
      expect(measured.aerosolDefaultedHours, 0);
      expect(missing.aerosolDefaultedHours, missing.darkHours);
      expect(missing.darkHours, 8);
    });

    test('a hazy moonless night at a dark site is worse than the clear one and names haze', () {
      final SkyVerdict clear = at(AstrSkyModel.aodReference);
      final SkyVerdict hazy = at(0.60);
      expect(clear.state, SkyState.milkyWayVisible);
      expect(clear.cause!.primary, 'none');
      expect(rank(hazy.state), greaterThan(rank(clear.state)));
      expect(hazy.cause!.primary, 'haze');
      expect(hazy.cause!.hazeLoss, closeTo(AstrSkyModel.aerosolLossMag(0.60), 1e-9));
      expect(hazy.cause!.hazeLoss, greaterThanOrEqualTo(AstrSkyModel.lossNoticeableMag));
      expect(hazy.cause!.moonLoss, 0);
      // A zone ratio of 0 is a calibrated artificial ratio of G - 1 = 0.331 (2026-12-13), so the light loss is the
      // limiting-magnitude step from the natural sky to 22.0 - 2.5 log10(G) (Python why(): 0.14579490330785738).
      // It is below the 0.25 mag naming threshold, so the cause stays haze.
      expect(hazy.cause!.lightLoss, closeTo(0.14579490330785738, 1e-9));
      expect(hazy.now, hazy.state, reason: 'the right-now chip uses the same transparency-equivalent ratio');
      expect(hazy.aerosolDefaultedHours, 0);
    });

    test('a haze loss below 0.25 mag is not worth naming', () {
      final SkyVerdict light = at(0.15); // 1.0857 * 0.10 = 0.109 mag
      expect(light.cause!.hazeLoss, lessThan(AstrSkyModel.lossNoticeableMag));
      expect(light.cause!.primary, 'none');
      expect(light.state, SkyState.milkyWayVisible);
    });

    test('haze is named only when its loss exceeds the moon loss', () {
      // Bright full Moon at 60 degrees: a moon loss near 3 mag against a haze loss near 0.6.
      final SkyVerdict v = at(0.60, moon: 60, illumination: 1);
      expect(v.cause!.hazeLoss, greaterThanOrEqualTo(AstrSkyModel.lossNoticeableMag));
      expect(v.cause!.moonLoss, greaterThan(v.cause!.hazeLoss));
      expect(v.cause!.primary, 'moon');
    });

    test('a city radiance night keeps cause light, even when hazy', () {
      final SkyVerdict v = at(0.60, radiance: 120);
      expect(v.cause!.primary, 'light');
      expect(<SkyState>[SkyState.fewStars, SkyState.tooMuchLight], contains(v.state));
    });

    test('a clouded night keeps cause cloud, even when hazy', () {
      final SkyVerdict v = at(0.60, cloud: 95);
      expect(v.state, SkyState.cloudy);
      expect(v.cause!.primary, 'cloud');
    });

    test('the baseline zone is untouched: the light loss comes from the radiance alone', () {
      final double atReference = at(AstrSkyModel.aodReference, radiance: 10).cause!.lightLoss;
      final double missing = at(null, radiance: 10).cause!.lightLoss;
      final double hazy = at(0.60, radiance: 10).cause!.lightLoss;
      expect(atReference, greaterThan(1.0), reason: 'a real zone loss, not a zero compared with zero');
      expect(missing, closeTo(atReference, 1e-12));
      expect(hazy, closeTo(atReference, 1e-12));
    });

    for (final (String label, double moon, double illumination) in <(String, double, double)>[
      ('moon down', -30, 0),
      ('moon up at 20 degrees', 20, 1),
      ('moon up at 60 degrees', 60, 1),
    ]) {
      test('$label: the verdict is not better at AOD 0.15 or 0.60 than at the reference 0.05', () {
        final SkyVerdict base = at(0.05, moon: moon, illumination: illumination);
        final SkyVerdict mid = at(0.15, moon: moon, illumination: illumination);
        final SkyVerdict hazy = at(0.60, moon: moon, illumination: illumination);
        expect(rank(mid.state), greaterThanOrEqualTo(rank(base.state)));
        expect(rank(hazy.state), greaterThanOrEqualTo(rank(mid.state)));
        expect(rank(hazy.now), greaterThanOrEqualTo(rank(base.now)));
        // A window that exists at the reference can only get shorter or vanish under haze.
        int length(SkyVerdict v) => v.windowStart == null ? 0 : v.windowEnd!.difference(v.windowStart!).inHours;
        expect(length(mid), lessThanOrEqualTo(length(base)));
        expect(length(hazy), lessThanOrEqualTo(length(mid)));
      });
    }

    test('moon down: haze alone moves the state from the Milky Way to starry skies', () {
      expect(at(0.05).state, SkyState.milkyWayVisible);
      expect(at(0.15).state, SkyState.milkyWayVisible);
      expect(at(0.60).state, SkyState.starrySkies);
    });

    test('moon up at 15 degrees: a modest haze takes the state from planets to few stars', () {
      // The Moon altitude was 20 degrees before the calibration (2026-12-13). At 20 degrees the calibrated night
      // reads Few stars already at AOD 0.05 (Python reference), so the step is at 15 degrees: Planets visible at
      // AOD 0.05 and Few stars at AOD 0.15.
      expect(at(0.05, moon: 15, illumination: 1).state, SkyState.planetsVisible);
      expect(at(0.15, moon: 15, illumination: 1).state, SkyState.fewStars);
    });

    test('a bright high moon: the clear night keeps its window and hazy hours remove it', () {
      // The Moon altitude was 60 degrees before the calibration (2026-12-13). At 60 degrees the calibrated clear
      // night has no window either (Python reference: reported nelm below 3.5 on every hour), so the step is at
      // 45 degrees: the window (2, 10) at AOD 0.05 and none at AOD 0.15.
      final SkyVerdict clear = at(0.05, moon: 45, illumination: 1);
      final SkyVerdict hazy = at(0.15, moon: 45, illumination: 1);
      expect(clear.windowStart, t0.add(const Duration(hours: 2)));
      expect(clear.windowEnd, t0.add(const Duration(hours: 10)));
      expect(hazy.windowStart, isNull);
      expect(hazy.windowEnd, isNull);
      expect(rank(hazy.state), greaterThanOrEqualTo(rank(clear.state)));
      expect(hazy.cause!.primary, 'moon', reason: 'with no window the whole night speaks, and the moon loss leads');
    });

    test('hazy hours near a high moon drop out of the window and shorten it', () {
      // The Moon is up for the last two dark hours only. Its altitude was 60 degrees before the calibration
      // (2026-12-13); at 60 degrees the clear night already loses those two hours (Python reference: window
      // (2, 8)), so the altitude is 40 degrees: window (2, 10) at AOD 0.05 and (2, 8) at AOD 0.15.
      double moonAt(int i) => i >= 8 ? 40 : -30;
      List<SkyHourInput> hours(double aod) => night(aod: aod, moonAt: moonAt);
      SkyVerdict v(double aod) => run(hours(aod), illumination: 1).$1!;

      final SkyVerdict clear = v(0.05);
      final SkyVerdict hazy = v(0.15);
      expect(clear.windowStart, t0.add(const Duration(hours: 2)));
      expect(clear.windowEnd, t0.add(const Duration(hours: 10)));
      expect(hazy.windowStart, t0.add(const Duration(hours: 2)));
      expect(hazy.windowEnd, t0.add(const Duration(hours: 8)), reason: 'the two moonlit hours fall below the usable limit');
      expect(hazy.moonUpHours, 2);
      expect(hazy.aerosolDefaultedHours, 0);
    });

    test('the aerosol response is not clamped above the tested range', () {
      expect(AstrSkyModel.aerosolInTestedRange(1.2), isFalse);
      final SkyVerdict tested = at(AstrSkyModel.aodTestedMax);
      final SkyVerdict beyond = at(1.2);
      expect(beyond.cause!.hazeLoss, closeTo(AstrSkyModel.aerosolLossMag(1.2), 1e-9));
      expect(beyond.cause!.hazeLoss, greaterThan(tested.cause!.hazeLoss));
      expect(rank(beyond.state), greaterThan(rank(tested.state)));
    });

    group('aerosolDefaultedHours', () {
      test('none defaulted: every dark hour measured', () {
        final SkyVerdict v = run(night(aod: 0.2)).$1!;
        expect(v.aerosolDefaultedHours, 0);
        expect(v.darkHours, 8);
      });

      test('some defaulted: only the dark hours without a usable value are counted', () {
        final SkyVerdict v = run(night(aodAt: (int i) => i == 4 || i == 5 || i == 6 ? null : 0.2)).$1!;
        expect(v.aerosolDefaultedHours, 3);
        expect(v.darkHours, 8);
      });

      test('all defaulted: equals the dark hours', () {
        final SkyVerdict v = run(night()).$1!;
        expect(v.aerosolDefaultedHours, v.darkHours);
      });

      test('a twilight hour with a missing AOD is not counted', () {
        // Hours 0, 1, 10 and 11 are twilight; only they lack a value.
        final SkyVerdict v = run(night(aodAt: (int i) => i >= 2 && i < 10 ? 0.2 : null)).$1!;
        expect(v.aerosolDefaultedHours, 0);
      });

      test('a non-finite or negative AOD counts as missing and uses the reference', () {
        final List<double?> bad = <double?>[double.nan, double.infinity, double.negativeInfinity, -0.1];
        final SkyVerdict v = run(night(aodAt: (int i) => i >= 2 && i < 6 ? bad[i - 2] : AstrSkyModel.aodReference)).$1!;
        expect(v.aerosolDefaultedHours, 4);
        final SkyVerdict reference = run(night(aod: AstrSkyModel.aodReference)).$1!;
        expect(v.state, reference.state);
        expect(v.cause!.primary, reference.cause!.primary);
        expect(v.windowStart, reference.windowStart);
        expect(v.windowEnd, reference.windowEnd);
      });

      test('firstAerosolDefaulted is null with no defaulted dark hour', () {
        expect(run(night(aod: 0.2)).$1!.firstAerosolDefaulted, isNull);
      });

      test('firstAerosolDefaulted is the start of the earliest defaulted dark hour', () {
        final SkyVerdict v = run(night(aodAt: (int i) => i == 4 || i == 5 || i == 6 ? null : 0.2)).$1!;
        expect(v.firstAerosolDefaulted, t0.add(const Duration(hours: 4)));
        expect(v.firstAerosolDefaulted!.isUtc, isTrue);
        expect(run(night()).$1!.firstAerosolDefaulted, t0.add(const Duration(hours: 2)), reason: 'all defaulted: the first dark hour');
      });

      test('a twilight hour without a value is never the first defaulted hour', () {
        // Hours 0, 1, 10 and 11 are twilight and lack a value; hour 7 is the one dark hour without.
        final SkyVerdict v = run(night(aodAt: (int i) => i == 7 || (i >= 2 && i < 10) ? (i == 7 ? null : 0.2) : null)).$1!;
        expect(v.aerosolDefaultedHours, 1);
        expect(v.firstAerosolDefaulted, t0.add(const Duration(hours: 7)));
        expect(run(night(aodAt: (int i) => i >= 2 && i < 10 ? 0.2 : null)).$1!.firstAerosolDefaulted, isNull);
      });

      test('the field changes no score, state, cause or window', () {
        final SkyVerdict a = run(night(aodAt: (int i) => i >= 6 ? null : 0.05)).$1!;
        final SkyVerdict b = run(night(aod: AstrSkyModel.aodReference)).$1!;
        expect(a.state, b.state);
        expect(a.cause!.primary, b.cause!.primary);
        expect(a.windowStart, b.windowStart);
        expect(a.windowEnd, b.windowEnd);
      });

      test('with no astronomical night nothing is defaulted', () {
        final List<SkyHourInput> summer = <SkyHourInput>[
          for (int i = 0; i < 6; i++)
            SkyHourInput(time: t0.add(Duration(hours: i)), sunAltitude: -12, moonAltitude: -30, cloudPercent: 0),
        ];
        expect(run(summer).$1!.aerosolDefaultedHours, 0);
      });
    });
  });

  // The natural sky term (D-19, D-35, D-36): the model is airglow only (plan 02 dropped zodiacal light
  // and starlight), so the term is one value per night that needs a usable place and a flux.
  group('natural sky term', () {
    const double lat = 51.5;
    const double lon = -0.1;
    // A Zone 1 night near the ladder edge: milkyWayVisible at the reference flux, worse at 200 sfu. The ratio was
    // 1.25 before the calibration (2026-12-13), which now reads Starry sky at every flux (Python reference: night
    // state starrySkies at 129 and 200 sfu). At 0.6 the calibrated night is milkyWayVisible at 129 sfu and
    // starrySkies at 200 sfu.
    const double edgeRArt = 0.6;

    SkyVerdict at({
      List<SkyHourInput>? hours,
      double rArt = edgeRArt,
      double? latitude = lat,
      double? longitude = lon,
      SolarFluxInput? flux,
    }) {
      final (SkyVerdict? v, SkyVerdictGap? gap) = SkyVerdictCalculator.compute(
        hours: hours ?? night(),
        rArt: rArt,
        moonIllumination: 0,
        elevationM: 30,
        now: midnight,
        latitude: latitude,
        longitude: longitude,
        solarFlux: flux,
      );
      expect(gap, isNull);
      return v!;
    }

    SolarFluxInput input(double f, SolarFluxProvenance p) => SolarFluxInput(f30: f, provenance: p);

    void expectSameVerdict(SkyVerdict a, SkyVerdict b) {
      expect(a.state, b.state);
      expect(a.now, b.now);
      expect(a.windowStart, b.windowStart);
      expect(a.windowEnd, b.windowEnd);
      expect(a.darkHours, b.darkHours);
      expect(a.moonUpHours, b.moonUpHours);
      expect(a.aerosolDefaultedHours, b.aerosolDefaultedHours);
      expect(a.naturalMean, b.naturalMean);
      expect(a.cause?.primary, b.cause?.primary);
      expect(a.cause?.lightLoss, b.cause?.lightLoss);
      expect(a.cause?.moonLoss, b.cause?.moonLoss);
      expect(a.cause?.hazeLoss, b.cause?.hazeLoss);
    }

    test('with no place and no flux the verdict is the Phase 13 result with the reference provenance', () {
      final SkyVerdict phase13 = run(night()).$1!;
      final SkyVerdict none = at(latitude: null, longitude: null, rArt: AstrZoneScale.legacyRatioFromRadiance(0));
      expectSameVerdict(none, phase13);
      expect(none.naturalProvenance, SolarFluxProvenance.reference);
      expect(none.airglowEstimated, isFalse);
    });

    test('a place with the reference flux equals the no-place result', () {
      final SkyVerdict bare = at(latitude: null, longitude: null);
      final SkyVerdict withPlace = at(flux: SolarFluxInput.reference);
      expectSameVerdict(withPlace, bare);
      expect(withPlace.naturalMean, 1.0);
      expect(withPlace.naturalProvenance, SolarFluxProvenance.reference);
      expect(withPlace.airglowEstimated, isFalse);
    });

    test('a live flux of exactly the reference value changes nothing', () {
      final SkyVerdict v = at(flux: input(AstrSkyModel.fRef, SolarFluxProvenance.live));
      expectSameVerdict(v, at(latitude: null, longitude: null));
      expect(v.naturalProvenance, SolarFluxProvenance.live);
      expect(v.airglowEstimated, isFalse);
    });

    test('200 sfu is strictly worse than 129 sfu for a Zone 1 night near a ladder edge', () {
      const List<SkyState> bestToWorst = <SkyState>[
        SkyState.milkyWayVisible,
        SkyState.starrySkies,
        SkyState.planetsVisible,
        SkyState.fewStars,
      ];
      final SkyVerdict base = at(flux: input(129, SolarFluxProvenance.live));
      final SkyVerdict high = at(flux: input(200, SolarFluxProvenance.live));
      expect(base.state, SkyState.milkyWayVisible);
      expect(bestToWorst.indexOf(high.state!), greaterThan(bestToWorst.indexOf(base.state!)));
      expect(high.naturalMean, closeTo(AstrSkyModel.naturalTerm(200), 1e-12));
      expect(high.naturalProvenance, SolarFluxProvenance.live);
    });

    test('without a usable place the flux is not applied and the provenance is the reference', () {
      final SolarFluxInput estimated = input(70, SolarFluxProvenance.estimated);
      final SkyVerdict bare = at(latitude: null, longitude: null);
      for (final (double?, double?) place in <(double?, double?)>[
        (null, lon),
        (lat, null),
        (double.nan, lon),
        (lat, double.infinity),
      ]) {
        final SkyVerdict v = at(latitude: place.$1, longitude: place.$2, flux: estimated);
        expectSameVerdict(v, bare);
        expect(v.naturalProvenance, SolarFluxProvenance.reference, reason: '$place');
        expect(v.airglowEstimated, isFalse, reason: '$place');
      }
    });

    test('a non-finite or non-positive flux is the reference', () {
      for (final double f in <double>[double.nan, double.infinity, 0, -5]) {
        final SkyVerdict v = at(flux: input(f, SolarFluxProvenance.live));
        expect(v.naturalMean, 1.0, reason: '$f');
        expect(v.naturalProvenance, SolarFluxProvenance.reference, reason: '$f');
        expect(v.airglowEstimated, isFalse, reason: '$f');
      }
    });

    test('provenance of a usable flux is carried unchanged', () {
      for (final SolarFluxProvenance p in SolarFluxProvenance.values) {
        final SkyVerdict v = at(flux: input(150, p));
        expect(v.naturalProvenance, p);
      }
    });

    group('D-36 disclosure boundary', () {
      // |gamma (F - F_REF)| >= 0.13 mag, inclusive. The exact bounds are 82.57 and 175.43 sfu; the rounded
      // 82.6 and 175.4 of the prose sit just inside the not-disclosed side.
      const List<(double, bool)> table = <(double, bool)>[
        (60, true),
        (82.5, true),
        (82.57, true),
        (82.58, false),
        (82.6, false),
        (82.7, false),
        (129, false),
        (175.3, false),
        (175.4, false),
        (175.42, false),
        (175.43, true),
        (175.5, true),
        (250, true),
      ];

      test('estimated: true only at or beyond the exact bounds', () {
        for (final (double f, bool expected) in table) {
          expect(at(flux: input(f, SolarFluxProvenance.estimated)).airglowEstimated, expected, reason: '$f');
        }
      });

      test('live: never disclosed, at any value', () {
        for (final (double f, bool _) in table) {
          expect(at(flux: input(f, SolarFluxProvenance.live)).airglowEstimated, isFalse, reason: '$f');
        }
      });

      test('the flag follows SolarFluxResolver.airglowDisclosable for a place', () {
        for (final (double f, bool _) in table) {
          final SolarFluxInput i = input(f, SolarFluxProvenance.estimated);
          expect(at(flux: i).airglowEstimated, SolarFluxResolver.airglowDisclosable(i), reason: '$f');
        }
      });
    });

    test('an empty hours list has no state and no flux provenance to disclose', () {
      final SkyVerdict v = at(hours: <SkyHourInput>[], flux: input(70, SolarFluxProvenance.estimated));
      expect(v.state, isNull);
      expect(v.darkHours, 0);
      expect(v.naturalProvenance, SolarFluxProvenance.reference);
      expect(v.airglowEstimated, isFalse);
    });

    test('a night without a dark hour did not use the flux and discloses nothing', () {
      final List<SkyHourInput> summer = <SkyHourInput>[
        for (int i = 0; i < 6; i++)
          SkyHourInput(time: t0.add(Duration(hours: i)), sunAltitude: -12, moonAltitude: -30, cloudPercent: 0),
      ];
      final SkyVerdict v = at(hours: summer, flux: input(70, SolarFluxProvenance.estimated));
      expect(v.hasAstronomicalNight, isFalse);
      expect(v.naturalProvenance, SolarFluxProvenance.reference);
      expect(v.airglowEstimated, isFalse);
    });
  });

  group('keyed sky samples (D-15)', () {
    final DateTime nightStart = t0;
    final DateTime nightEnd = t0.add(const Duration(hours: 12));
    final double rDark = AstrZoneScale.legacyRatioFromRadiance(0);

    (SkySampleSet?, SkySampleGap?) sample(
      List<SkyHourInput> hours, {
      double? rArt,
      double illumination = 0,
      double? elevationM = 30,
      DateTime? start,
      DateTime? end,
      SolarFluxInput? flux,
    }) =>
        SkyVerdictCalculator.samples(
          hours: hours,
          rArt: rArt ?? rDark,
          moonIllumination: illumination,
          elevationM: elevationM,
          nightStart: start ?? nightStart,
          nightEnd: end ?? nightEnd,
          model: 'sky-samples-1',
          verdictModel: 'sky-verdict-6',
          latitude: 51.5,
          longitude: -0.1,
          solarFlux: flux,
        );

    SkySampleSet built(List<SkyHourInput> hours, {double? rArt, double illumination = 0, SolarFluxInput? flux}) {
      final (SkySampleSet? set, SkySampleGap? gap) = sample(hours, rArt: rArt, illumination: illumination, flux: flux);
      expect(gap, isNull);
      return set!;
    }

    group('parity with the verdict: the same hours give the same sky model hour for hour', () {
      final Map<String, (List<SkyHourInput>, double, double)> cases = <String, (List<SkyHourInput>, double, double)>{
        'clear dark night': (night(), 0, 0),
        'clouded night': (night(cloud: 95), 0, 0),
        'bright high moon': (night(moonAltitude: 60), 0, 1),
        'hazy night with a default hour': (night(aod: 0.4, aodAt: (int i) => i == 5 ? null : 0.4), 0, 0),
        'city radiance': (night(), 90, 0),
        'moon rising mid-night': (night(moonAt: (int i) => i < 6 ? -20 : 25), 0, 0.5),
      };
      cases.forEach((String name, (List<SkyHourInput>, double, double) c) {
        test(name, () {
          final (List<SkyHourInput> hours, double radiance, double illumination) = c;
          final double rArt = AstrZoneScale.legacyRatioFromRadiance(radiance);
          final SkyVerdict v = SkyVerdictCalculator.compute(
              hours: hours, rArt: rArt, moonIllumination: illumination, elevationM: 30, now: midnight).$1!;
          final SkySampleSet set = built(hours, rArt: rArt, illumination: illumination);
          final NightSky? nightSky = AstrSkyModel.nightState(set.forecastHours!);
          expect(nightSky?.state, v.state);
          expect(set.aerosolDefaultedHours, v.aerosolDefaultedHours);
          expect(set.samples.where((SkySample s) => s.dark).length, v.darkHours);
          expect(set.naturalMean, v.naturalMean);
          expect(set.naturalProvenance, v.naturalProvenance);
          final SkyWindow? w = nightSky?.window;
          expect(w == null ? null : set.samples[w.start].time, v.windowStart);
          expect(w == null ? null : set.samples[w.end - 1].end, v.windowEnd);
          for (int i = 0; i < hours.length; i++) {
            // The verdict's own hour, field for field: the model is shared, not re-derived.
            final SkyHour f = set.samples[i].forecast!;
            expect(f.nelm, set.samples[i].clear.nelm, reason: 'cloud never enters the limiting magnitude');
            expect(f.sqm, set.samples[i].clear.sqm);
            expect(f.rEq, set.samples[i].clear.rEq);
            expect(f.cloud, hours[i].cloudPercent! / 100);
          }
        });
      });
    });

    test('the clear baseline is the forecast hour with no cloud and shares every other input', () {
      final SkySampleSet set = built(night(cloud: 80, aod: 0.3));
      for (final SkySample s in set.samples) {
        final SkyHour f = s.forecast!;
        expect(s.clear.cloud, 0);
        expect(f.cloud, 0.8);
        expect(s.clear.sqm, f.sqm, reason: 'zone radiance, moon, aerosol, height and natural term are shared');
        expect(s.clear.nelm, f.nelm);
        expect(s.clear.aerosolLoss, f.aerosolLoss);
        expect(s.clear.bMoon, f.bMoon);
        expect(s.clear.natural, f.natural);
        expect(s.aod550, 0.3);
        if (s.dark) {
          expect(s.clear.usable, isTrue, reason: 'the baseline ignores cloud');
          expect(f.usable, isFalse, reason: '80 percent cloud is past the usable limit');
        }
      }
    });

    test('each sample carries real numbers for its hour: Sun and Moon altitude, limiting magnitude, brightness', () {
      final SkySampleSet set = built(night(moonAt: (int i) => i < 6 ? -20 : 40), illumination: 1);
      final SkySample dark = set.samples[3];
      expect(dark.dark, isTrue);
      expect(dark.sunAltitude, -30);
      expect(dark.moonAltitude, -20);
      expect(dark.limitingMagnitude.isFinite, isTrue);
      expect(dark.skyBrightness.isFinite, isTrue);
      final SkySample moonlit = set.samples[8];
      expect(moonlit.moonAltitude, 40);
      expect(moonlit.limitingMagnitude, lessThan(dark.limitingMagnitude), reason: 'a high full Moon brightens the sky');
      expect(set.samples[0].dark, isFalse, reason: 'the Sun is at -10 degrees at the start');
    });

    test('without any forecast the baseline is still computed and every hour is labelled omitted', () {
      final List<SkyHourInput> hours = <SkyHourInput>[
        for (final SkyHourInput h in night())
          SkyHourInput(
              time: h.time,
              sunAltitude: h.sunAltitude,
              moonAltitude: h.moonAltitude,
              cloudPercent: null,
              cloudOmission: SkyCloudOmission.unavailable),
      ];
      expect(SkyVerdictCalculator.compute(hours: hours, rArt: rDark, moonIllumination: 0, elevationM: 30, now: midnight).$2,
          SkyVerdictGap.weatherHours,
          reason: 'the verdict still refuses a night with no cloud');
      final SkySampleSet set = built(hours);
      expect(set.samples, hasLength(12));
      expect(set.cloudOmittedHours, 12);
      expect(set.cloudComplete, isFalse);
      expect(set.forecastHours, isNull);
      expect(set.clearHours.where((SkyHour h) => h.dark).length, 8);
      for (final SkySample s in set.samples) {
        expect(s.forecast, isNull, reason: 'a forecast hour is never filled from the baseline');
        expect(s.cloud.omission, SkyCloudOmission.unavailable);
        expect(s.cloud.fraction, isNull);
      }
    });

    test('a partly covered night omits only the missing hours and infers nothing from neighbours', () {
      final List<SkyHourInput> hours = <SkyHourInput>[
        for (final SkyHourInput h in night(cloud: 20))
          if (h.time == t0.add(const Duration(hours: 5)) || h.time == t0.add(const Duration(hours: 6)))
            SkyHourInput(time: h.time, sunAltitude: h.sunAltitude, moonAltitude: h.moonAltitude, cloudPercent: null)
          else
            h,
      ];
      final SkySampleSet set = built(hours);
      expect(set.cloudOmittedHours, 2);
      expect(set.samples[4].cloud.percent, 20);
      expect(set.samples[5].cloud.omission, SkyCloudOmission.notCovered, reason: 'no stated reason is not covered');
      expect(set.samples[5].forecast, isNull);
      expect(set.samples[5].clear.dark, isTrue);
      expect(set.samples[7].cloud.percent, 20);
    });

    test('cloud freshness is carried per hour, in UTC, and never invented', () {
      final DateTime saved = DateTime.utc(2026, 10, 11, 12, 15);
      final List<SkyHourInput> hours = <SkyHourInput>[
        for (final SkyHourInput h in night())
          SkyHourInput(
              time: h.time,
              sunAltitude: h.sunAltitude,
              moonAltitude: h.moonAltitude,
              cloudPercent: 10,
              cloudUpdatedAt: h.time == t0 ? saved : null),
      ];
      final SkySampleSet set = built(hours);
      expect(set.samples.first.cloud.updatedAt, saved);
      expect(set.samples.first.cloud.updatedAt!.isUtc, isTrue);
      expect(set.samples[1].cloud.updatedAt, isNull, reason: 'an unknown time stays unknown');
    });

    test('a non finite cloud is omitted, never read as clear, and an out of range one is clamped like the verdict', () {
      final List<SkyHourInput> hours = <SkyHourInput>[
        SkyHourInput(time: t0, sunAltitude: -30, moonAltitude: -30, cloudPercent: double.nan),
        SkyHourInput(time: t0.add(const Duration(hours: 1)), sunAltitude: -30, moonAltitude: -30, cloudPercent: 140),
        SkyHourInput(time: t0.add(const Duration(hours: 2)), sunAltitude: -30, moonAltitude: -30, cloudPercent: -5),
      ];
      final SkySampleSet set = built(hours);
      expect(set.samples[0].cloud.omission, SkyCloudOmission.notCovered);
      expect(set.samples[0].forecast, isNull);
      expect(set.samples[1].cloud.percent, 100);
      expect(set.samples[2].cloud.percent, 0);
    });

    test('an aerosol hour with no value shares one default between baseline and forecast and is counted when dark', () {
      final SkySampleSet set = built(night(aodAt: (int i) => i == 5 || i == 0 ? null : 0.2));
      expect(set.samples[5].aerosolDefaulted, isTrue);
      expect(set.samples[5].aod550, AstrSkyModel.aodReference);
      expect(set.samples[4].aod550, 0.2);
      expect(set.samples[5].clear.aerosolLoss, set.samples[5].forecast!.aerosolLoss);
      expect(set.aerosolDefaultedHours, 1, reason: 'the twilight hour 0 is not counted');
    });

    test('a missing or invalid zone is a zone gap, never a Zone 1 sky', () {
      for (final double bad in <double>[double.nan, double.infinity, -0.1]) {
        final (SkySampleSet? set, SkySampleGap? gap) = sample(night(), rArt: bad);
        expect(set, isNull, reason: '$bad');
        expect(gap, SkySampleGap.zone);
      }
      expect(sample(night(), rArt: 0).$1, isNotNull, reason: 'an explicit Zone 1 ratio of 0 is a value');
    });

    test('wrong inputs are refused with a typed gap and no samples', () {
      expect(sample(night(), illumination: double.nan).$2, SkySampleGap.moon);
      expect(
          sample(<SkyHourInput>[SkyHourInput(time: t0, sunAltitude: double.nan, moonAltitude: 0, cloudPercent: 0)]).$2,
          SkySampleGap.geometry,
          reason: 'a non finite Sun altitude');
      expect(
          sample(<SkyHourInput>[SkyHourInput(time: t0, sunAltitude: -30, moonAltitude: double.infinity, cloudPercent: 0)]).$2,
          SkySampleGap.geometry,
          reason: 'a non finite Moon altitude');
      expect(
          sample(<SkyHourInput>[SkyHourInput(time: DateTime(2026, 10, 11, 18), sunAltitude: -30, moonAltitude: 0, cloudPercent: 0)]).$2,
          SkySampleGap.geometry,
          reason: 'a local time is not an instant');
      expect(
          sample(<SkyHourInput>[
            SkyHourInput(time: t0, sunAltitude: -30, moonAltitude: 0, cloudPercent: 0),
            SkyHourInput(time: t0.add(const Duration(minutes: 30)), sunAltitude: -30, moonAltitude: 0, cloudPercent: 0),
          ]).$2,
          SkySampleGap.geometry,
          reason: 'overlapping hours');
      expect(
          sample(<SkyHourInput>[
            SkyHourInput(time: t0.add(const Duration(hours: 1)), sunAltitude: -30, moonAltitude: 0, cloudPercent: 0),
            SkyHourInput(time: t0, sunAltitude: -30, moonAltitude: 0, cloudPercent: 0),
          ]).$2,
          SkySampleGap.geometry,
          reason: 'out of order hours');
      expect(sample(night(), start: nightEnd.add(const Duration(days: 1)), end: nightEnd.add(const Duration(days: 2))).$2,
          SkySampleGap.geometry,
          reason: 'hours of another night');
      expect(sample(night(), start: nightEnd, end: nightStart).$2, SkySampleGap.geometry, reason: 'an empty or reversed night');
    });

    test('a half-hour phase (India) is one sample per forecast hour and the hour before the night is kept', () {
      final DateTime first = t0.subtract(const Duration(minutes: 30));
      final List<SkyHourInput> hours = <SkyHourInput>[
        for (int i = 0; i < 13; i++)
          SkyHourInput(time: first.add(Duration(hours: i)), sunAltitude: i >= 2 && i < 11 ? -30 : -10, moonAltitude: -30, cloudPercent: 5),
      ];
      final SkySampleSet set = built(hours);
      expect(set.samples.first.time, first);
      expect(set.samples.first.covers(t0), isTrue);
      expect(set.at(t0.add(const Duration(minutes: 40)))!.time, first.add(const Duration(hours: 1)));
      expect(set.at(t0.add(const Duration(minutes: 20)))!.time, first);
    });

    test('lookup is half open and never reads a neighbour or extrapolates', () {
      final SkySampleSet set = built(night());
      expect(set.at(t0)!.time, t0);
      expect(set.at(t0.add(const Duration(hours: 1)))!.time, t0.add(const Duration(hours: 1)));
      expect(set.at(t0.add(const Duration(minutes: 59, seconds: 59)))!.time, t0);
      expect(set.at(t0.subtract(const Duration(seconds: 1))), isNull);
      expect(set.at(nightEnd), isNull);
    });

    test('a night with no dark hour has samples but no flux provenance and no dark sample', () {
      final List<SkyHourInput> summer = <SkyHourInput>[
        for (int i = 0; i < 6; i++)
          SkyHourInput(time: t0.add(Duration(hours: i)), sunAltitude: -12, moonAltitude: -30, cloudPercent: 0),
      ];
      final SkySampleSet set = built(summer, flux: const SolarFluxInput(f30: 200, provenance: SolarFluxProvenance.live));
      expect(set.samples.any((SkySample s) => s.dark), isFalse);
      expect(set.naturalProvenance, SolarFluxProvenance.reference);
      expect(set.naturalMean, 1);
    });

    test('the same inputs give the same samples whatever the time of asking: there is no clock input', () {
      final SkySampleSet a = built(night(cloud: 30, moonAltitude: 20), illumination: 0.6);
      final SkySampleSet b = built(night(cloud: 30, moonAltitude: 20), illumination: 0.6);
      for (int i = 0; i < a.samples.length; i++) {
        expect(a.samples[i].limitingMagnitude, b.samples[i].limitingMagnitude);
        expect(a.samples[i].forecast!.utility, b.samples[i].forecast!.utility);
      }
    });

    test('the set names its model, the verdict model it reproduces, the place and the night', () {
      final SkySampleSet set = built(night(), illumination: 0.25);
      expect(set.model, 'sky-samples-1');
      expect(set.verdictModel, 'sky-verdict-6');
      expect(set.latitude, 51.5);
      expect(set.longitude, -0.1);
      expect(set.elevationM, 30);
      expect(set.nightStart, nightStart);
      expect(set.nightEnd, nightEnd);
      expect(set.moonIllumination, 0.25);
      expect(set.zoneRatio, rDark);
    });
  });

  group('computeCloudFree (D-04): the same model with cloud as zero', () {
    (SkyVerdict?, SkyVerdictGap?) cloudFree(List<SkyHourInput> hours, {double radiance = 0, double illumination = 0}) =>
        SkyVerdictCalculator.computeCloudFree(
            hours: hours,
            rArt: radiance.isFinite && radiance >= 0 ? AstrZoneScale.legacyRatioFromRadiance(radiance) : radiance,
            moonIllumination: illumination,
            elevationM: 30,
            now: midnight);

    void expectSame(SkyVerdict a, SkyVerdict b) {
      expect(a.state, b.state);
      expect(a.cause?.primary, b.cause?.primary);
      expect(a.cause?.lightLoss, b.cause?.lightLoss);
      expect(a.cause?.moonLoss, b.cause?.moonLoss);
      expect(a.cause?.hazeLoss, b.cause?.hazeLoss);
      expect(a.windowStart, b.windowStart);
      expect(a.windowEnd, b.windowEnd);
      expect(a.now, b.now);
      expect(a.darkHours, b.darkHours);
      expect(a.moonUpHours, b.moonUpHours);
      expect(a.aerosolDefaultedHours, b.aerosolDefaultedHours);
      expect(a.naturalMean, b.naturalMean);
    }

    test('equals compute on an all-zero-cloud night, field for field', () {
      for (final double illumination in <double>[0, 0.6, 1]) {
        for (final double radiance in <double>[0, 2, 40]) {
          final SkyVerdict expected = run(night(cloud: 0, moonAltitude: 40), radiance: radiance, illumination: illumination).$1!;
          final SkyVerdict actual = cloudFree(night(cloud: 0, moonAltitude: 40), radiance: radiance, illumination: illumination).$1!;
          expectSame(actual, expected);
        }
      }
    });

    test('ignores whatever cloud the hours carry: a missing, a clear and a clouded-out hour give one answer', () {
      final SkyVerdict zero = cloudFree(night(cloud: 0)).$1!;
      expectSame(cloudFree(night(cloud: 95)).$1!, zero);
      expectSame(cloudFree(night(missingAt: 4)).$1!, zero);
      // Where compute withholds a night with an absent hour, computeCloudFree does not.
      expect(run(night(missingAt: 4)).$2, SkyVerdictGap.weatherHours);
      expect(cloudFree(night(missingAt: 4)).$2, isNull);
    });

    test('the cause is never cloud and the state is never cloudy, over every Moon and zone', () {
      for (final double illumination in <double>[0, 0.3, 1]) {
        for (final double radiance in <double>[0, 0.5, 5, 80, 500]) {
          final SkyVerdict v = cloudFree(night(cloud: 100, moonAltitude: 60), radiance: radiance, illumination: illumination).$1!;
          expect(v.cause!.primary, isNot('cloud'));
          expect(v.state, isNot(SkyState.cloudy));
        }
      }
      // The same hours with their cloud are cloudy: the flag, not the data, is what changed.
      expect(run(night(cloud: 100)).$1!.state, SkyState.cloudy);
      expect(cloudFree(night(cloud: 100)).$1!.state, isNot(SkyState.cloudy));
    });

    test('an aerosol gap is still counted on the default depth (D-19)', () {
      final SkyVerdict v = cloudFree(night(aodAt: (int i) => i == 4 || i == 5 ? null : 0.1)).$1!;
      expect(v.aerosolDefaultedHours, 2);
      final SkyVerdict measured = cloudFree(night(aod: 0.1)).$1!;
      expect(measured.aerosolDefaultedHours, 0);
    });

    test('a polar-day night has no verdict state and an invalid zone is still the zone gap', () {
      final List<SkyHourInput> summer = <SkyHourInput>[
        for (int i = 0; i < 6; i++)
          SkyHourInput(time: t0.add(Duration(hours: i)), sunAltitude: -12, moonAltitude: -30, cloudPercent: null),
      ];
      final SkyVerdict v = cloudFree(summer).$1!;
      expect(v.hasAstronomicalNight, isFalse);
      expect(v.state, isNull);
      expect(cloudFree(night(), radiance: double.nan).$2, SkyVerdictGap.zone);
      expect(cloudFree(night(), radiance: -1).$1, isNull);
    });
  });
}
