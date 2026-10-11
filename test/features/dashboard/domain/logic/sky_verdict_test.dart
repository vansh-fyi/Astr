// SkyVerdictCalculator: hourly inputs into the sky model, with no invented
// inputs. See docs/astr_sky_synthesis.md §8–9 and docs/runtime-contracts.md.
import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime t0 = DateTime.utc(2026, 10, 11, 18);
  final DateTime midnight = DateTime.utc(2026, 10, 12, 0, 30);

  /// Twelve hours from 18:00: twilight at the ends, dark from 20:00 to 04:00.
  List<SkyHourInput> night({double cloud = 5, double moonAltitude = -30, double? missingAt}) => <SkyHourInput>[
        for (int i = 0; i < 12; i++)
          SkyHourInput(
            time: t0.add(Duration(hours: i)),
            sunAltitude: i >= 2 && i < 10 ? -30 : -10,
            moonAltitude: moonAltitude,
            cloudPercent: missingAt == i.toDouble() ? null : cloud,
          ),
      ];

  (SkyVerdict?, SkyVerdictGap?) run(List<SkyHourInput> hours, {double radiance = 0, double illumination = 0}) =>
      SkyVerdictCalculator.compute(
          hours: hours, radiance: radiance, moonIllumination: illumination, elevationM: 30, now: midnight);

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
        hours: night(), radiance: 0, moonIllumination: 0, elevationM: 30, now: t0.add(const Duration(minutes: 30)));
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
}
