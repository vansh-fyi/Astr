// Checks AstrSkyModel against test/fixtures/astr_sky_model.vectors.json, the same
// vectors that scripts/test_astr_sky.py runs against the Python reference.
//
// Calibration (2026-12-13): the vectors are regenerated from the Python reference with the calibration on.
// The calibration group below mirrors CalibrationTest in scripts/test_astr_sky.py; the identities that held only
// without the calibration are rewritten to the calibrated ones, each with its Python counterpart named.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/core/utils/astr_sky_model.dart';
import 'package:astr/core/utils/astr_zone_scale.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final Map<String, dynamic> v = jsonDecode(
    File('test/fixtures/astr_sky_model.vectors.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  double n(Object? x) => (x! as num).toDouble();
  List<Map<String, dynamic>> cases(Object? raw) => (raw! as List<dynamic>).cast<Map<String, dynamic>>();
  SkyHour hour(List<dynamic> r) => AstrSkyModel.hourQuality(
        dark: r[0] as bool,
        cloud: n(r[1]),
        rArt: n(r[2]),
        bMoon: n(r[3]),
      );
  SkyState? state(Object? name) =>
      name == null ? null : SkyState.values.firstWhere((SkyState s) => s.name == name);

  double phase(Map<String, dynamic> c) => n(c['phase_angle']);

  group('AstrSkyModel', () {
    test('published Krisciunas and Schaefer anchor', () {
      final Map<String, dynamic> a = v['anchor'] as Map<String, dynamic>;
      expect(
        AstrSkyModel.moonBrightnessV(
          obsZenithDeg: n(a['obs_zenith']),
          moonZenithDeg: n(a['moon_zenith']),
          separationDeg: n(a['separation']),
          phaseAngleDeg: n(a['phase_angle']),
          kV: n(a['k_v']),
        ),
        closeTo(n(a['v']), n(a['tolerance'])),
      );
    });

    test('numeric tables', () {
      void check(String key, double Function(Map<String, dynamic>) fn, String out) {
        final Map<String, dynamic> t = v[key] as Map<String, dynamic>;
        for (final Map<String, dynamic> c in cases(t['cases'])) {
          expect(fn(c), closeTo(n(c[out]), n(t['tolerance'])), reason: '$key $c');
        }
      }

      check('scattering_airmass', (Map<String, dynamic> c) => AstrSkyModel.scatteringAirmass(n(c['zenith'])), 'x');
      check('phase_angle_from_illumination',
          (Map<String, dynamic> c) => AstrSkyModel.phaseAngleFromIllumination(n(c['illumination'])), 'degrees');
      check('pressure_ratio', (Map<String, dynamic> c) => AstrSkyModel.pressureRatio(n(c['elevation_m'])), 'ratio');
      check(
        'extinction_k_v',
        (Map<String, dynamic> c) =>
            AstrSkyModel.extinctionKV(aod550: n(c['aod550']), elevationM: n(c['elevation_m'])),
        'k',
      );
      check(
        'moon_brightness_v',
        (Map<String, dynamic> c) => AstrSkyModel.moonBrightnessV(
          obsZenithDeg: n(c['obs_zenith']),
          moonZenithDeg: n(c['moon_zenith']),
          separationDeg: n(c['separation']),
          phaseAngleDeg: phase(c),
          kV: n(c['k_v']),
        ),
        'v',
      );
      check(
        'moon_ratio',
        (Map<String, dynamic> c) => AstrSkyModel.moonRatio(
          obsZenithDeg: n(c['obs_zenith']),
          moonZenithDeg: n(c['moon_zenith']),
          separationDeg: n(c['separation']),
          phaseAngleDeg: phase(c),
          kV: n(c['k_v']),
        ),
        'ratio',
      );
      check(
        'angular_separation',
        (Map<String, dynamic> c) =>
            AstrSkyModel.angularSeparationDeg(n(c['alt1']), n(c['az1']), n(c['alt2']), n(c['az2'])),
        'degrees',
      );
      check(
        'sqm_effective',
        (Map<String, dynamic> c) => AstrSkyModel.sqmEffective(n(c['r_art']), bMoon: n(c['b_moon'])),
        'sqm',
      );
      check('relative_star_count', (Map<String, dynamic> c) => AstrSkyModel.relativeStarCount(n(c['nelm'])), 'relative');
    });

    test('moon below the horizon', () {
      expect(
        AstrSkyModel.moonBrightnessV(
          obsZenithDeg: 0,
          moonZenithDeg: 90,
          separationDeg: 90,
          phaseAngleDeg: 0,
          kV: 0.15,
        ).isInfinite,
        isTrue,
      );
      expect(
        AstrSkyModel.moonRatio(obsZenithDeg: 0, moonZenithDeg: 95, separationDeg: 95, phaseAngleDeg: 0, kV: 0.15),
        0,
      );
    });

    test('sky state table', () {
      for (final Map<String, dynamic> c in cases(v['sky_state'])) {
        expect(
          AstrSkyModel.skyState(cloud: n(c['cloud']), rArt: n(c['r_art']), rEff: n(c['r_eff'])),
          state(c['state']),
          reason: '$c',
        );
      }
    });

    test('night state and window', () {
      final Map<String, dynamic> t = v['night_state'] as Map<String, dynamic>;
      for (final Map<String, dynamic> c in cases(t['cases'])) {
        final List<SkyHour> hours = (c['hours'] as List<dynamic>)
            .map((dynamic r) => hour(r as List<dynamic>))
            .toList();
        final NightSky? res = AstrSkyModel.nightState(hours);
        if (c['state'] == null) {
          expect(res, isNull, reason: '${c['name']}');
          continue;
        }
        expect(res!.state, state(c['state']), reason: '${c['name']}');
        final List<dynamic>? w = c['window'] as List<dynamic>?;
        expect(res.window, w == null ? isNull : SkyWindow(w[0] as int, w[1] as int), reason: '${c['name']}');
      }
    });

    test('best window', () {
      final Map<String, dynamic> t = v['best_window'] as Map<String, dynamic>;
      for (final Map<String, dynamic> c in cases(t['cases'])) {
        final List<SkyHour> hours = (c['hours'] as List<dynamic>)
            .map((dynamic r) => hour(r as List<dynamic>))
            .toList();
        final List<dynamic>? w = c['window'] as List<dynamic>?;
        expect(
          AstrSkyModel.bestWindow(hours),
          w == null ? isNull : SkyWindow(w[0] as int, w[1] as int),
          reason: '${c['name']}',
        );
      }
    });

    group('window share', () {
      List<SkyHour> clouds(List<double> cs) =>
          cs.map((double c) => AstrSkyModel.hourQuality(dark: true, cloud: c, rArt: 0, bMoon: 0)).toList();

      test('the share is the golden major share of the layout', () {
        expect(AstrSkyModel.windowShareMin, AstrLayout.major);
      });

      test('Test place: the window is found but does not speak for the night', () {
        final List<SkyHour> hours = clouds(<double>[.44, .34, .69, .51, .60, .80, .98, .99, .91, .98]);
        expect(AstrSkyModel.bestWindow(hours), const SkyWindow(0, 5));
        final NightSky? night = AstrSkyModel.nightState(hours);
        expect(night!.state, SkyState.cloudy);
        expect(night.window, isNull);
      });

      test('a window of 5 of 8 dark hours is kept', () {
        final NightSky? night = AstrSkyModel.nightState(clouds(<double>[.1, .1, .9, .1, .1, .1, .1, .1]));
        expect(night!.window, const SkyWindow(3, 8));
        expect(night.state, SkyState.milkyWayVisible);
      });

      test('a window of 3 of 5 dark hours is not', () {
        final NightSky? night = AstrSkyModel.nightState(clouds(<double>[.5, .9, .1, .1, .1]));
        expect(night!.window, isNull);
        expect(night.state, SkyState.starrySkies);
      });

      test('zero dark hours is no verdict, with no division', () {
        final List<SkyHour> twilight = List<SkyHour>.generate(
          6,
          (int _) => AstrSkyModel.hourQuality(dark: false, cloud: 0.1, rArt: 0, bMoon: 0),
        );
        expect(AstrSkyModel.nightState(twilight), isNull);
        expect(AstrSkyModel.nightState(const <SkyHour>[]), isNull);
      });
    });

    test('instant state', () {
      for (final Map<String, dynamic> c in cases(v['instant_state'])) {
        expect(
          AstrSkyModel.instantState(hour(c['hour'] as List<dynamic>)),
          state(c['state']),
          reason: '$c',
        );
      }
    });

    test('why', () {
      final Map<String, dynamic> t = v['why'] as Map<String, dynamic>;
      for (final Map<String, dynamic> c in cases(t['cases'])) {
        final SkyCause w = AstrSkyModel.why(cloud: n(c['cloud']), rArt: n(c['r_art']), rEff: n(c['r_eff']));
        expect(w.primary, c['primary'], reason: '$c');
        expect(w.lightLoss, closeTo(n(c['light_loss']), n(t['tolerance'])));
        expect(w.moonLoss, closeTo(n(c['moon_loss']), n(t['tolerance'])));
      }
    });

    group('aerosols', () {
      SkyHour aerosolHour(Map<String, dynamic> c) => AstrSkyModel.hourQuality(
            dark: c['dark'] as bool,
            cloud: n(c['cloud']),
            rArt: n(c['r_art']),
            bMoon: n(c['b_moon']),
            aerosolLoss: AstrSkyModel.aerosolLossMag(n(c['aod550'])),
          );

      test('constants are the proposals the vectors assert', () {
        final Map<String, dynamic> c = v['aerosol_constants'] as Map<String, dynamic>;
        expect(AstrSkyModel.aodReference, n(c['aod_reference']));
        expect(AstrSkyModel.aodTestedMax, n(c['aod_tested_max']));
      });

      test('aerosol loss is the excess over the reference, clamped at zero', () {
        final Map<String, dynamic> t = v['aerosol_loss_mag'] as Map<String, dynamic>;
        for (final Map<String, dynamic> c in cases(t['cases'])) {
          expect(AstrSkyModel.aerosolLossMag(n(c['aod550'])), closeTo(n(c['loss']), n(t['tolerance'])), reason: '$c');
        }
        expect(AstrSkyModel.aerosolLossMag(0.03), 0);
        expect(AstrSkyModel.aerosolLossMag(AstrSkyModel.aodReference), 0);
        expect(AstrSkyModel.aerosolLossMag(-1), 0);
      });

      test('sqmFromNelm inverts nelmFromSqm', () {
        final Map<String, dynamic> t = v['sqm_from_nelm'] as Map<String, dynamic>;
        for (final Map<String, dynamic> c in cases(t['cases'])) {
          expect(AstrSkyModel.sqmFromNelm(n(c['nelm'])), closeTo(n(c['sqm']), n(t['tolerance'])), reason: '$c');
        }
        final Map<String, dynamic> rt = t['round_trip'] as Map<String, dynamic>;
        for (final Object? q in rt['sqm'] as List<dynamic>) {
          expect(AstrSkyModel.sqmFromNelm(AstrZoneScale.nelmFromSqm(n(q))), closeTo(n(q), n(rt['tolerance'])));
        }
      });

      test('extinction with aerosol', () {
        final Map<String, dynamic> t = v['extinction_k_v_aerosol'] as Map<String, dynamic>;
        for (final Map<String, dynamic> c in cases(t['cases'])) {
          expect(
            AstrSkyModel.extinctionKV(aod550: n(c['aod550']), elevationM: n(c['elevation_m'])),
            closeTo(n(c['k']), n(t['tolerance'])),
            reason: '$c',
          );
        }
      });

      test('IAC whole-formula reference check, clear sky only', () {
        final Map<String, dynamic> c = v['iac_check'] as Map<String, dynamic>;
        expect(c['description'], contains('clear sky only'));
        expect(c['description'], contains('0.130'));
        expect(
          AstrSkyModel.extinctionKV(aod550: n(c['aod550']), elevationM: n(c['elevation_m'])),
          closeTo(n(c['measured_k']), n(c['tolerance'])),
        );
      });

      test('aerosol hours', () {
        final Map<String, dynamic> t = v['aerosol_hours'] as Map<String, dynamic>;
        for (final Map<String, dynamic> c in cases(t['cases'])) {
          final SkyHour h = aerosolHour(c);
          final Map<String, dynamic> e = c['expected'] as Map<String, dynamic>;
          expect(h.aerosolLoss, closeTo(n(e['aerosol_loss']), n(t['tolerance'])), reason: '${c['name']}');
          expect(h.nelm, closeTo(n(e['nelm']), n(t['tolerance'])), reason: '${c['name']}');
          expect(h.rEq, closeTo(n(e['r_eq']), n(t['tolerance'])), reason: '${c['name']}');
          expect(h.usable, e['usable'], reason: '${c['name']}');
          expect(AstrSkyModel.instantState(h), state(e['state']), reason: '${c['name']}');
          if (c['same_as_no_aerosol'] == true) {
            final SkyHour base = AstrSkyModel.hourQuality(
              dark: c['dark'] as bool,
              cloud: n(c['cloud']),
              rArt: n(c['r_art']),
              bMoon: n(c['b_moon']),
            );
            expect(h.nelm, base.nelm, reason: '${c['name']}');
            expect(h.rEq, base.rEq, reason: '${c['name']}');
            expect(h.usable, base.usable, reason: '${c['name']}');
          }
        }
      });

      test('without aerosol loss rEq is exactly rArt + bMoon and sqm is never dimmed', () {
        // Calibrated twin of the uncalibrated identity (Python: test_no_aerosol_loss_keeps_r_eq_exact_and_nelm_falls_by_the_loss).
        // The hour keys carry the calibrated ratios, so rEq is their sum, which is G (1 + 0.9 + 0.3) - 1.
        final SkyHour h0 = AstrSkyModel.hourQuality(dark: true, cloud: 0.1, rArt: 0.9, bMoon: 0.3);
        expect(h0.rEq, closeTo(AstrSkyModel.sqmBrightnessFactor * (1 + 0.9 + 0.3) - 1, 1e-12));
        expect(h0.rEq, closeTo(h0.rArt + h0.bMoon, 1e-12));
        expect(h0.aerosolLoss, 0);
        final SkyHour h1 = AstrSkyModel.hourQuality(dark: true, cloud: 0.1, rArt: 0.9, bMoon: 0.3, aerosolLoss: 0.4);
        expect(h0.nelm - h1.nelm, closeTo(0.4, 1e-12));
        expect(h1.sqm, h0.sqm);
        expect(h1.rEq, greaterThan(h0.rEq));
      });

      test('haze can flip usable at the reported cutoff', () {
        // Calibrated twin of the uncalibrated (rArt 0.1, bMoon 40) case, with inputs near the cutoff computed by
        // the Python reference (Python: test_haze_can_flip_usable): reported nelm 3.5109 usable, unusable at 1 mag of haze.
        final SkyHour clear = AstrSkyModel.hourQuality(dark: true, cloud: 0.1, rArt: 0.1, bMoon: 38);
        expect(clear.usable, isTrue);
        expect(clear.nelm, closeTo(3.5109, 1e-4));
        expect(AstrSkyModel.hourQuality(dark: true, cloud: 0.1, rArt: 0.1, bMoon: 38, aerosolLoss: 1).usable, isFalse);
        // The uncalibrated pair (bMoon 40) is now unusable with no haze at all: a chart-offset effect.
        expect(AstrSkyModel.hourQuality(dark: true, cloud: 0.1, rArt: 0.1, bMoon: 40).usable, isFalse);
      });

      test('the tested range is flagged, not clamped', () {
        expect(AstrSkyModel.aerosolInTestedRange(AstrSkyModel.aodTestedMax), isTrue);
        expect(AstrSkyModel.aerosolInTestedRange(AstrSkyModel.aodTestedMax + 0.01), isFalse);
        expect(AstrSkyModel.aerosolLossMag(1), closeTo(1.0857 * 0.95, 1e-9));
      });

      test('moon sensitivity rows', () {
        final Map<String, dynamic> t = v['aerosol_moon_sensitivity'] as Map<String, dynamic>;
        for (final Map<String, dynamic> r in cases(t['rows'])) {
          expect(
            AstrSkyModel.moonRatio(
              obsZenithDeg: 0,
              moonZenithDeg: n(r['moon_zenith']),
              separationDeg: n(r['moon_zenith']),
              phaseAngleDeg: n(r['phase_angle']),
              kV: AstrSkyModel.extinctionKV(aod550: n(r['aod550']), elevationM: n(r['elevation_m'])),
            ),
            closeTo(n(r['b_moon']), n(t['tolerance'])),
            reason: '$r',
          );
        }
      });

      test('moon response is non-monotone in AOD and must not be clamped', () {
        final Map<String, dynamic> t = v['aerosol_moon_sensitivity'] as Map<String, dynamic>;
        for (final Map<String, dynamic> series in cases(t['non_monotone_series'])) {
          final List<Map<String, dynamic>> rows = cases(t['rows'])
              .where((Map<String, dynamic> r) =>
                  n(r['moon_zenith']) == n(series['moon_zenith']) && n(r['phase_angle']) == n(series['phase_angle']))
              .toList()
            ..sort((Map<String, dynamic> a, Map<String, dynamic> b) => n(a['aod550']).compareTo(n(b['aod550'])));
          final List<double> values = rows.map((Map<String, dynamic> r) => n(r['b_moon'])).toList();
          final List<double> steps = <double>[for (int i = 1; i < values.length; i++) values[i] - values[i - 1]];
          expect(steps.any((double d) => d > 0), isTrue, reason: 'b_moon rises with AOD at first');
          expect(steps.any((double d) => d < 0), isTrue, reason: 'b_moon then falls with AOD');
        }
      });

      test('why names haze after cloud and before moon and light', () {
        final Map<String, dynamic> t = v['aerosol_why'] as Map<String, dynamic>;
        for (final Map<String, dynamic> c in cases(t['cases'])) {
          final SkyCause w = AstrSkyModel.why(
            cloud: n(c['cloud']),
            rArt: n(c['r_art']),
            rEff: n(c['r_eff']),
            aerosolLoss: n(c['aerosol_loss']),
            rEq: n(c['r_eq']),
          );
          expect(w.primary, c['primary'], reason: '${c['name']}');
          expect(w.lightLoss, closeTo(n(c['light_loss']), n(t['tolerance'])), reason: '${c['name']}');
          expect(w.moonLoss, closeTo(n(c['moon_loss']), n(t['tolerance'])), reason: '${c['name']}');
          expect(w.hazeLoss, closeTo(n(c['haze_loss']), n(t['tolerance'])), reason: '${c['name']}');
        }
      });

      test('why without aerosol arguments is unchanged and the old constructor still compiles', () {
        final SkyCause w = AstrSkyModel.why(cloud: 0.1, rArt: 0, rEff: 20);
        expect(w.primary, 'moon');
        expect(w.hazeLoss, 0);
        const SkyCause legacy = SkyCause('light', 1.2, 0);
        expect(legacy.hazeLoss, 0);
      });

      test('aerosol night state', () {
        final Map<String, dynamic> t = v['aerosol_night_state'] as Map<String, dynamic>;
        for (final Map<String, dynamic> c in cases(t['cases'])) {
          final List<SkyHour> hours = cases(c['hours']).map(aerosolHour).toList();
          final NightSky? res = AstrSkyModel.nightState(hours);
          if (c['state'] == null) {
            expect(res, isNull, reason: '${c['name']}');
            continue;
          }
          expect(res!.state, state(c['state']), reason: '${c['name']}');
          final List<dynamic>? w = c['window'] as List<dynamic>?;
          expect(res.window, w == null ? isNull : SkyWindow(w[0] as int, w[1] as int), reason: '${c['name']}');
        }
      });
    });

    group('natural sky (phase 14.1)', () {
      SkyHour naturalHour(Map<String, dynamic> c, {bool withNatural = true}) {
        final double? aod = c['aod550'] == null ? null : n(c['aod550']);
        final double loss = aod == null ? 0 : AstrSkyModel.aerosolLossMag(aod);
        return withNatural
            ? AstrSkyModel.hourQuality(
                dark: c['dark'] as bool,
                cloud: n(c['cloud']),
                rArt: n(c['r_art']),
                bMoon: n(c['b_moon']),
                aerosolLoss: loss,
                natural: n(c['natural']),
              )
            : AstrSkyModel.hourQuality(
                dark: c['dark'] as bool,
                cloud: n(c['cloud']),
                rArt: n(c['r_art']),
                bMoon: n(c['b_moon']),
                aerosolLoss: loss,
              );
      }

      test('constants are the unverified proposals the vectors assert', () {
        final Map<String, dynamic> c = v['natural_constants'] as Map<String, dynamic>;
        expect(AstrSkyModel.gammaMagPerSfu, n(c['gamma_mag_per_sfu']));
        expect(AstrSkyModel.fRef, n(c['f_ref']));
        expect(AstrSkyModel.naturalMin, n(c['natural_min']));
        expect(AstrSkyModel.naturalEnableAirglow, c['enable_airglow']);
        expect(AstrSkyModel.naturalEnableZodiacal, c['enable_zodiacal']);
        expect(AstrSkyModel.naturalEnableStarlight, c['enable_starlight']);
        expect(n(c['resolvable_mag']), 0.13);
        for (final String word in <String>['Patat 2008', 'Noll 2012', 'unverified', '0.1304']) {
          expect(c['description'] as String, contains(word));
        }
      });

      test('the term is exactly 1 at the reference flux and for a missing or unusable flux', () {
        expect(AstrSkyModel.deltaAirglow(129), 0.0);
        expect(AstrSkyModel.naturalTerm(129), 1.0);
        expect(AstrSkyModel.naturalTerm(null), 1.0);
        for (final double bad in <double>[double.nan, double.infinity, double.negativeInfinity]) {
          expect(AstrSkyModel.naturalTerm(bad), 1.0, reason: 'a missing flux is the reference, never zero flux');
        }
        expect(AstrSkyModel.naturalTerm(-1000), AstrSkyModel.naturalMin);
        expect(AstrSkyModel.naturalTerm(0), greaterThanOrEqualTo(AstrSkyModel.naturalMin));
      });

      test('natural airglow', () {
        final Map<String, dynamic> t = v['natural_airglow'] as Map<String, dynamic>;
        for (final Map<String, dynamic> c in cases(t['cases'])) {
          expect(AstrSkyModel.deltaAirglow(n(c['f30'])), closeTo(n(c['delta']), n(t['tolerance'])), reason: '$c');
          expect(AstrSkyModel.naturalTerm(n(c['f30'])), closeTo(n(c['natural']), n(t['tolerance'])), reason: '$c');
          if (c['same_as_no_natural'] == true) {
            expect(n(c['delta']), 0.0);
            expect(n(c['natural']), 1.0);
            expect(AstrSkyModel.naturalTerm(n(c['f30'])), 1.0);
          }
        }
      });

      test('natural hours', () {
        final Map<String, dynamic> t = v['natural_hours'] as Map<String, dynamic>;
        for (final Map<String, dynamic> c in cases(t['cases'])) {
          final SkyHour h = naturalHour(c);
          final Map<String, dynamic> e = c['expected'] as Map<String, dynamic>;
          expect(h.sqm, closeTo(n(e['sqm']), n(t['tolerance'])), reason: '${c['name']}');
          expect(h.nelm, closeTo(n(e['nelm']), n(t['tolerance'])), reason: '${c['name']}');
          expect(h.rEq, closeTo(n(e['r_eq']), n(t['tolerance'])), reason: '${c['name']}');
          expect(h.usable, e['usable'], reason: '${c['name']}');
          expect(h.natural, n(c['natural']), reason: '${c['name']}');
          expect(AstrSkyModel.instantState(h), state(e['state']), reason: '${c['name']}');
          if (c['same_as_no_natural'] == true) {
            final SkyHour base = naturalHour(c, withNatural: false);
            expect(h.sqm, base.sqm, reason: '${c['name']}');
            expect(h.nelm, base.nelm, reason: '${c['name']}');
            expect(h.rEq, base.rEq, reason: '${c['name']}');
            expect(h.usable, base.usable, reason: '${c['name']}');
            expect(h.utility, base.utility, reason: '${c['name']}');
            expect(h.natural, base.natural, reason: '${c['name']}');
            expect(h.aerosolLoss, base.aerosolLoss, reason: '${c['name']}');
          }
        }
      });

      test('natural window cases: equal utility keeps the earlier window', () {
        final Map<String, dynamic> t = v['natural_hours'] as Map<String, dynamic>;
        for (final Map<String, dynamic> c in cases(t['window_cases'])) {
          final List<SkyHour> hours = <SkyHour>[
            for (final Map<String, dynamic> h in cases(c['hours']))
              AstrSkyModel.hourQuality(
                dark: h['dark'] as bool,
                cloud: n(h['cloud']),
                rArt: n(h['r_art']),
                bMoon: n(h['b_moon']),
                aerosolLoss: h['aod550'] == null ? 0 : AstrSkyModel.aerosolLossMag(n(h['aod550'])),
                natural: n(c['natural']),
              ),
          ];
          final List<dynamic>? bw = c['best_window'] as List<dynamic>?;
          expect(AstrSkyModel.bestWindow(hours), bw == null ? isNull : SkyWindow(bw[0] as int, bw[1] as int),
              reason: '${c['name']}');
          final NightSky? res = AstrSkyModel.nightState(hours);
          expect(res?.state, state(c['state']), reason: '${c['name']}');
          final List<dynamic>? w = c['window'] as List<dynamic>?;
          expect(res?.window, w == null ? isNull : SkyWindow(w[0] as int, w[1] as int), reason: '${c['name']}');
        }
        final Map<String, dynamic> equal =
            cases(t['window_cases']).firstWhere((Map<String, dynamic> c) => (c['name'] as String).contains('equal-utility'));
        expect(equal['best_window'], <int>[0, 3]);
      });

      test('a flux moves the state at a ladder edge', () {
        final Map<String, dynamic> t = v['natural_hours'] as Map<String, dynamic>;
        final List<Map<String, dynamic>> all = cases(t['cases']);
        final Map<String, dynamic> base = all.firstWhere((Map<String, dynamic> c) => c['name'] == 'zone 1, natural 1.0');
        final Map<String, dynamic> high =
            all.firstWhere((Map<String, dynamic> c) => (c['name'] as String).contains('200 sfu: the state is worse'));
        expect(n(base['r_art']), n(high['r_art']));
        expect((base['expected'] as Map<String, dynamic>)['state'], isNot((high['expected'] as Map<String, dynamic>)['state']));
      });

      test('rEq carries the natural deviation and is never negative', () {
        // Calibrated twin (Python: test_r_eq_carries_the_natural_deviation): rEq is the sum of the calibrated
        // ratios plus natural - 1, which is G (n + r + b) - 1.
        final double g = AstrSkyModel.sqmBrightnessFactor;
        final SkyHour h = AstrSkyModel.hourQuality(dark: true, cloud: 0.1, rArt: 0.9, bMoon: 0.3, natural: 1.2);
        expect(h.rEq, closeTo(g * (1.2 + 0.9 + 0.3) - 1, 1e-12));
        final SkyHour half = AstrSkyModel.hourQuality(dark: true, cloud: 0.1, rArt: 0.9, bMoon: 0.3, natural: 0.5);
        expect(half.rEq, closeTo(g * (0.5 + 0.9 + 0.3) - 1, 1e-12));
        expect(AstrSkyModel.hourQuality(dark: true, cloud: 0.1, rArt: 0, bMoon: 0, natural: 0.5).rEq, 0.0);
      });

      test('omitting natural is bit-identical to natural 1', () {
        // A runtime 1.0 (the missing-flux reference), so the explicit argument is not a redundant constant.
        // Calibrated twin (Python: test_omitted_natural_is_bit_identical): rEq is the sum of the calibrated keys.
        final double one = AstrSkyModel.naturalTerm(null);
        expect(AstrSkyModel.sqmEffective(0.9, bMoon: 0.3), AstrSkyModel.sqmEffective(0.9, bMoon: 0.3, natural: one));
        final SkyHour a = AstrSkyModel.hourQuality(dark: true, cloud: 0.1, rArt: 0.9, bMoon: 0.3);
        final SkyHour b = AstrSkyModel.hourQuality(dark: true, cloud: 0.1, rArt: 0.9, bMoon: 0.3, natural: one);
        expect(a.sqm, b.sqm);
        expect(a.nelm, b.nelm);
        expect(a.rEq, a.rArt + a.bMoon);
        expect(a.rEq, b.rEq);
        expect(a.natural, 1.0);
        final SkyCause w0 = AstrSkyModel.why(cloud: 0.1, rArt: 0, rEff: 20);
        final SkyCause w1 = AstrSkyModel.why(cloud: 0.1, rArt: 0, rEff: 20, natural: one);
        expect(w1.primary, w0.primary);
        expect(w1.lightLoss, w0.lightLoss);
        expect(w1.moonLoss, w0.moonLoss);
      });

      test('natural why', () {
        final Map<String, dynamic> t = v['natural_why'] as Map<String, dynamic>;
        for (final Map<String, dynamic> c in cases(t['cases'])) {
          final SkyCause w = AstrSkyModel.why(
            cloud: n(c['cloud']),
            rArt: n(c['r_art']),
            rEff: n(c['r_eff']),
            aerosolLoss: n(c['aerosol_loss']),
            rEq: n(c['r_eq']),
            natural: n(c['natural']),
          );
          expect(w.primary, c['primary'], reason: '${c['name']}');
          expect(w.lightLoss, closeTo(n(c['light_loss']), n(t['tolerance'])), reason: '${c['name']}');
          expect(w.moonLoss, closeTo(n(c['moon_loss']), n(t['tolerance'])), reason: '${c['name']}');
          expect(w.hazeLoss, closeTo(n(c['haze_loss']), n(t['tolerance'])), reason: '${c['name']}');
        }
      });
    });

    group('calibration (2026-12-13)', () {
      final Map<String, dynamic> cc = v['calibration_constants'] as Map<String, dynamic>;
      final double g = AstrSkyModel.sqmBrightnessFactor;

      test('the switch and both offsets equal calibration_constants and the frozen digits', () {
        expect(AstrSkyModel.calibrationEnabled, cc['enabled']);
        expect(AstrSkyModel.calibrationEnabled, isTrue);
        expect(AstrSkyModel.sqmOffsetMag, n(cc['sqm_offset_mag']));
        expect(AstrSkyModel.chartOffsetMag, n(cc['chart_offset_mag']));
        // The digits frozen in docs/data/verdict/offset-confirmation-prereg.json frozenConstants.
        expect(AstrSkyModel.sqmOffsetMag, 0.3104864043054718);
        expect(AstrSkyModel.chartOffsetMag, -0.21063229299089667);
        expect(g, closeTo(n(cc['brightness_factor']), n(cc['tolerance'])));
        expect(g, closeTo(math.pow(10, 0.4 * 0.3104864043054718), 1e-12));
        for (final String word in <String>['calibration', 'not a physical explanation']) {
          expect(cc['description'] as String, contains(word));
        }
      });

      test('calibratedRatios equals every calibration_ratios row', () {
        final Map<String, dynamic> t = v['calibration_ratios'] as Map<String, dynamic>;
        for (final Map<String, dynamic> c in cases(t['cases'])) {
          final (double, double) r = AstrSkyModel.calibratedRatios(n(c['r_art']), n(c['b_moon']), natural: n(c['natural']));
          expect(r.$1, closeTo(n(c['calibrated_r_art']), n(t['tolerance'])), reason: '$c');
          expect(r.$2, closeTo(n(c['calibrated_b_moon']), n(t['tolerance'])), reason: '$c');
        }
        expect(AstrSkyModel.calibratedRatios(0.9, 0.3),
            AstrSkyModel.calibratedRatios(0.9, 0.3, natural: AstrSkyModel.naturalTerm(null)));
      });

      test('the nine representative zones: only zone 3 and zone 5 change state', () {
        final Map<String, dynamic> t = v['calibration_zone_states'] as Map<String, dynamic>;
        final Map<int, (SkyState, SkyState)> changed = <int, (SkyState, SkyState)>{};
        for (final Map<String, dynamic> c in cases(t['cases'])) {
          final double r = n(c['r']);
          final (double, double) cal = AstrSkyModel.calibratedRatios(r, 0);
          expect(cal.$1, closeTo(n(c['calibrated_r']), n(t['tolerance'])), reason: '$c');
          final SkyState on = AstrSkyModel.skyState(cloud: 0.1, rArt: cal.$1, rEff: cal.$1 + cal.$2);
          // The state without the calibration is the zone ladder at the raw ratio.
          final SkyState off = AstrSkyModel.skyState(cloud: 0.1, rArt: r, rEff: r);
          expect(on, state(c['state_on']), reason: '$c');
          expect(off, state(c['state_off']), reason: '$c');
          // The shipped hour (raw in, calibrated keys) reads the same state.
          expect(
            AstrSkyModel.instantState(AstrSkyModel.hourQuality(dark: true, cloud: 0.1, rArt: r, bMoon: 0)),
            on,
            reason: '$c',
          );
          if (on != off) changed[c['zone'] as int] = (off, on);
        }
        expect(changed, <int, (SkyState, SkyState)>{
          3: (SkyState.milkyWayVisible, SkyState.starrySkies),
          5: (SkyState.starrySkies, SkyState.planetsVisible),
        });
      });

      test('hourQuality equals every calibration_hours row field by field', () {
        final Map<String, dynamic> t = v['calibration_hours'] as Map<String, dynamic>;
        for (final Map<String, dynamic> c in cases(t['cases'])) {
          final double? aod = c['aod550'] == null ? null : n(c['aod550']);
          final SkyHour h = AstrSkyModel.hourQuality(
            dark: c['dark'] as bool,
            cloud: n(c['cloud']),
            rArt: n(c['r_art']),
            bMoon: n(c['b_moon']),
            aerosolLoss: aod == null ? 0 : AstrSkyModel.aerosolLossMag(aod),
            natural: n(c['natural']),
          );
          final Map<String, dynamic> e = c['expected'] as Map<String, dynamic>;
          final double tol = n(t['tolerance']);
          expect(h.sqm, closeTo(n(e['sqm']), tol), reason: '${c['name']}');
          expect(h.nelm, closeTo(n(e['nelm']), tol), reason: '${c['name']}');
          expect(h.rArt, closeTo(n(e['r_art']), tol), reason: '${c['name']}');
          expect(h.bMoon, closeTo(n(e['b_moon']), tol), reason: '${c['name']}');
          expect(h.rEq, closeTo(n(e['r_eq']), tol), reason: '${c['name']}');
          expect(h.usable, e['usable'], reason: '${c['name']}');
          expect(AstrSkyModel.instantState(h)?.name, e['state'], reason: '${c['name']}');
        }
      });

      test('hour identities: the offset is applied once and the chart offset moves the reported scale', () {
        final SkyHour h = AstrSkyModel.hourQuality(dark: true, cloud: 0.1, rArt: 0.9, bMoon: 0.3);
        expect(h.rArt, closeTo(g * (1 + 0.9) - 1, 1e-12));
        expect(h.bMoon, closeTo(g * 0.3, 1e-12));
        expect(h.rEq, closeTo(g * (1 + 0.9 + 0.3) - 1, 1e-12));
        final double sqm = 22 - 2.5 * math.log(2.2) / math.ln10 - 0.3104864043054718;
        expect(h.sqm, closeTo(sqm, 1e-12));
        expect(h.nelm, closeTo(AstrZoneScale.nelmFromSqm(sqm) + AstrSkyModel.chartOffsetMag, 1e-12));
        expect(AstrZoneScale.nelmFromSqm(sqm) - h.nelm, closeTo(0.2106, 1e-4));
        // sqmEffective takes raw ratios and subtracts the offset once.
        expect(AstrSkyModel.sqmEffective(0.9, bMoon: 0.3), closeTo(sqm, 1e-12));
        expect(AstrSkyModel.sqmEffective(0), closeTo(22 - 0.3104864043054718, 1e-12));
      });

      test('the chart offset never reaches a ratio, a state or r_eq; only nelm, usable and utility use it', () {
        int flips = 0;
        for (final double cloud in <double>[0, 0.3, 0.6, 0.7]) {
          for (final double r in <double>[0, 0.1, 0.9, 3, 12, 30]) {
            for (final double b in <double>[0, 0.3, 3, 20, 30, 36, 38, 40, 45]) {
              for (final double loss in <double>[0, 0.2, 1]) {
                final SkyHour h = AstrSkyModel.hourQuality(dark: true, cloud: cloud, rArt: r, bMoon: b, aerosolLoss: loss);
                final double nelmSqm = h.nelm - AstrSkyModel.chartOffsetMag;
                // r_eq is the calibrated sum with no loss, else the ratio of the limiting magnitude WITHOUT the chart offset.
                final (double, double) cal = AstrSkyModel.calibratedRatios(r, b);
                expect(h.rArt, cal.$1);
                expect(h.bMoon, cal.$2);
                if (loss == 0) {
                  expect(h.rEq, math.max(0, cal.$1 + cal.$2 + 0));
                } else {
                  final double viaNelm = AstrZoneScale.ratioFromSqm(AstrSkyModel.sqmFromNelm(nelmSqm));
                  expect(h.rEq, closeTo(viaNelm, 1e-9 * math.max(1, viaNelm)));
                }
                // usable and utility read the reported scale.
                expect(h.usable, cloud <= AstrSkyModel.cloudUsableMax && h.nelm >= AstrSkyModel.nelmUsableMin);
                if (h.usable) {
                  expect(h.utility, (1 - cloud) * AstrSkyModel.relativeStarCount(h.nelm));
                } else {
                  expect(h.utility, 0);
                }
                if (!h.usable && nelmSqm >= AstrSkyModel.nelmUsableMin && cloud <= AstrSkyModel.cloudUsableMax) flips++;
              }
            }
          }
        }
        expect(flips, greaterThan(0), reason: 'at least one grid hour flips usable only because of the chart offset');
        expect(AstrSkyModel.nelmUsableMin, 3.5);
      });

      test('utility carries the uniform chart factor 10^(0.48 chart offset)', () {
        final SkyHour h = AstrSkyModel.hourQuality(dark: true, cloud: 0.1, rArt: 0.1, bMoon: 0);
        final double unshifted = (1 - 0.1) * AstrSkyModel.relativeStarCount(h.nelm - AstrSkyModel.chartOffsetMag);
        expect(h.utility / unshifted, closeTo(math.pow(10, AstrSkyModel.starCountSlope * AstrSkyModel.chartOffsetMag), 1e-12));
      });

      test('r_eq with haze uses the limiting magnitude without the chart offset', () {
        final SkyHour clear = AstrSkyModel.hourQuality(dark: true, cloud: 0.1, rArt: 0.9, bMoon: 0.3);
        for (final double loss in <double>[0.05, 0.4, 1]) {
          final SkyHour h = AstrSkyModel.hourQuality(dark: true, cloud: 0.1, rArt: 0.9, bMoon: 0.3, aerosolLoss: loss);
          final double expected =
              AstrZoneScale.ratioFromSqm(AstrSkyModel.sqmFromNelm(h.nelm - AstrSkyModel.chartOffsetMag));
          expect(h.rEq, closeTo(expected, 1e-12));
          final double shifted = AstrZoneScale.ratioFromSqm(AstrSkyModel.sqmFromNelm(h.nelm));
          expect((h.rEq - shifted).abs(), greaterThan(1e-3));
          expect(h.rEq, greaterThan(clear.rEq));
        }
      });

      test('why measures losses without the offset, so the calibrated hour means are not offset twice', () {
        for (final double natural in <double>[1, 1.2]) {
          final SkyCause w = AstrSkyModel.why(cloud: 0.1, rArt: 3, rEff: 20, natural: natural);
          double nelm(double ratio) =>
              AstrZoneScale.nelmFromSqm(22 - 2.5 * math.log(natural + math.max(ratio, 0)) / math.ln10);
          expect(w.lightLoss, closeTo(nelm(0) - nelm(3), 1e-12));
          expect(w.moonLoss, closeTo(nelm(3) - nelm(20), 1e-12));
        }
        // The why, aerosol_why and natural_why vectors are unchanged by the calibration (checked by the groups above).
      });
    });

    test('moon hours', () {
      final Map<String, dynamic> t = v['moon_hours'] as Map<String, dynamic>;
      for (final Map<String, dynamic> c in cases(t['cases'])) {
        final (int, int) r = AstrSkyModel.moonHours(
          (c['dark'] as List<dynamic>).cast<bool>(),
          (c['moon_altitude'] as List<dynamic>).map(n).toList(),
        );
        expect(r, (c['up'] as int, c['down'] as int));
      }
    });
  });
}
