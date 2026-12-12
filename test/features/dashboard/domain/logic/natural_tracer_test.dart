// Tracer for phase 14.1: one 30-day solar flux value travels through the real sky model, pinned by the
// shared vectors, into the night verdict. Offline: no network, no Worker, no live API call.
//
// The natural term is a deviation from the 22.0 mag/arcsec² convention. At the reference flux (129 sfu) it
// is exactly 1.0, and a flux left out must give the Phase 13 verdict field for field.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/core/utils/astr_sky_model.dart';
import 'package:astr/core/utils/astr_zone_scale.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/domain/logic/solar_flux_input.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final Map<String, dynamic> vectors =
      jsonDecode(File('test/fixtures/astr_sky_model.vectors.json').readAsStringSync()) as Map<String, dynamic>;

  double n(Object? x) => (x! as num).toDouble();
  List<Map<String, dynamic>> cases(Object? raw) => (raw! as List<dynamic>).cast<Map<String, dynamic>>();

  const List<SkyState> bestToWorst = <SkyState>[
    SkyState.milkyWayVisible,
    SkyState.starrySkies,
    SkyState.planetsVisible,
    SkyState.fewStars,
  ];

  /// Twelve hours, dark from the third to the tenth, no moon, 5 percent cloud, no aerosol value.
  List<SkyHourInput> night() => <SkyHourInput>[
        for (int i = 0; i < 12; i++)
          SkyHourInput(
            time: DateTime.utc(2026, 12, 8).add(Duration(hours: i)),
            sunAltitude: i >= 2 && i < 10 ? -30 : -10,
            moonAltitude: -30,
            cloudPercent: 5,
          ),
      ];

  // The zone ratio sits just under a ladder edge so that 200 sfu crosses it. With the calibration (2026-12-13) the
  // earlier 1.25 reads Starry sky at every flux (Python reference: calibrated r_eq 1.9949 at 129 sfu, 2.2623 at 200 sfu),
  // so the ratio is 0.6: calibrated r_eq 1.1297 at 129 sfu (Milky Way visible) and 1.3971 at 200 sfu (Starry sky).
  SkyVerdict verdict({double? flux, bool passFlux = true, double rArt = 0.6}) {
    final List<SkyHourInput> hours = night();
    final (SkyVerdict? v, SkyVerdictGap? gap) = passFlux
        ? SkyVerdictCalculator.compute(
            hours: hours,
            rArt: rArt,
            moonIllumination: 0,
            elevationM: 30,
            now: hours.first.time.add(const Duration(hours: 4, minutes: 30)),
            latitude: 51.5,
            longitude: -0.1,
            solarFlux: flux == null ? null : SolarFluxInput(f30: flux, provenance: SolarFluxProvenance.live),
          )
        : SkyVerdictCalculator.compute(
            hours: hours,
            rArt: rArt,
            moonIllumination: 0,
            elevationM: 30,
            now: hours.first.time.add(const Duration(hours: 4, minutes: 30)),
          );
    expect(gap, isNull);
    return v!;
  }

  test('the airglow vectors hold in the Dart model', () {
    final Map<String, dynamic> t = vectors['natural_airglow'] as Map<String, dynamic>;
    for (final Map<String, dynamic> c in cases(t['cases'])) {
      expect(AstrSkyModel.deltaAirglow(n(c['f30'])), closeTo(n(c['delta']), n(t['tolerance'])), reason: '$c');
      expect(AstrSkyModel.naturalTerm(n(c['f30'])), closeTo(n(c['natural']), n(t['tolerance'])), reason: '$c');
      if (c['same_as_no_natural'] == true) {
        expect(AstrSkyModel.deltaAirglow(n(c['f30'])), 0.0);
        expect(AstrSkyModel.naturalTerm(n(c['f30'])), 1.0);
      }
    }
  });

  test('the natural hour vectors hold in the Dart model', () {
    final Map<String, dynamic> t = vectors['natural_hours'] as Map<String, dynamic>;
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
      expect(h.sqm, closeTo(n(e['sqm']), n(t['tolerance'])), reason: '${c['name']}');
      expect(h.nelm, closeTo(n(e['nelm']), n(t['tolerance'])), reason: '${c['name']}');
      expect(h.rEq, closeTo(n(e['r_eq']), n(t['tolerance'])), reason: '${c['name']}');
      expect(h.usable, e['usable'], reason: '${c['name']}');
      final SkyState? st = AstrSkyModel.instantState(h);
      expect(st?.name, e['state'], reason: '${c['name']}');
    }
  });

  test('a 200 sfu night is strictly worse than the 129 sfu night, and an omitted flux is Phase 13', () {
    final SkyVerdict reference = verdict(flux: 129);
    final SkyVerdict omitted = verdict(passFlux: false);
    final SkyVerdict high = verdict(flux: 200);

    expect(reference.state, SkyState.milkyWayVisible);
    expect(bestToWorst.indexOf(high.state!), greaterThan(bestToWorst.indexOf(reference.state!)));

    // Omitted equals the reference and equals the verdict with no natural term at all, field for field.
    expect(omitted.state, reference.state);
    expect(omitted.cause!.primary, reference.cause!.primary);
    expect(omitted.cause!.lightLoss, reference.cause!.lightLoss);
    expect(omitted.cause!.moonLoss, reference.cause!.moonLoss);
    expect(omitted.cause!.hazeLoss, reference.cause!.hazeLoss);
    expect(omitted.darkHours, reference.darkHours);
    expect(omitted.windowStart, reference.windowStart);
    expect(omitted.windowEnd, reference.windowEnd);
    expect(omitted.now, reference.now);
    expect(omitted.aerosolDefaultedHours, reference.aerosolDefaultedHours);
    expect(verdict(flux: double.nan).state, omitted.state);
    expect(verdict(flux: double.infinity).naturalMean, 1.0);
  });

  test('naturalMean is 1.0 when the flux is omitted and above 1.0 at 200 sfu', () {
    expect(verdict(passFlux: false).naturalMean, 1.0);
    expect(verdict(flux: 129).naturalMean, 1.0);
    expect(verdict(flux: 200).naturalMean, greaterThan(1.0));
    expect(verdict(flux: 200).naturalMean, closeTo(AstrSkyModel.naturalTerm(200), 1e-12));
    expect(verdict(flux: 60).naturalMean, lessThan(1.0));
  });

  test('the light loss is measured against that hour natural sky', () {
    final SkyCause quiet = verdict(flux: 60).cause!;
    final SkyCause active = verdict(flux: 200).cause!;
    // A brighter natural sky leaves less of the limiting magnitude for light pollution to take.
    expect(active.lightLoss, lessThan(quiet.lightLoss));
  });

  test('a quiet 60 sfu sun helps by at most one state and never beats the natural limit', () {
    final SkyVerdict reference = verdict(flux: 129);
    final SkyVerdict quiet = verdict(flux: 60);
    expect(bestToWorst.indexOf(reference.state!) - bestToWorst.indexOf(quiet.state!), lessThanOrEqualTo(1));

    // Even a flux far below the cycle minimum cannot push the sky past the floor of the natural term.
    final double floor = AstrSkyModel.naturalTerm(-1000);
    expect(floor, AstrSkyModel.naturalMin);
    final SkyHour darkest = AstrSkyModel.hourQuality(
      dark: true,
      cloud: 0,
      rArt: 0,
      bMoon: 0,
      natural: AstrSkyModel.naturalTerm(60),
    );
    // With the calibration (2026-12-13) the reported sky brightness carries the SQM offset once, so both bounds
    // move down by it. Python: sqm_effective(0, natural=natural_term(60)) = 21.88271359569453, the convention
    // 22.0 less the offset is 21.689513595694528 and the natural floor 22.442088584854484.
    final double limit =
        AstrZoneScale.referenceSqm - 2.5 * math.log(AstrSkyModel.naturalMin) / math.ln10 - AstrSkyModel.sqmOffsetMag;
    expect(darkest.sqm, lessThanOrEqualTo(limit));
    expect(darkest.sqm, greaterThan(AstrZoneScale.referenceSqm - AstrSkyModel.sqmOffsetMag));
  });
}
