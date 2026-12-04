import 'package:astr/core/error/failure.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

const AstronomyObserverSite site = AstronomyObserverSite(
  latitudeDegrees: 0,
  longitudeDegrees: 0,
  timeZoneId: 'UTC',
  verifiedHeight: VerifiedEllipsoidalHeight(metres: 50, source: 'fixture'),
);

const CelestialObject mars = CelestialObject(
  id: 'mars',
  name: 'Mars',
  type: CelestialType.planet,
  iconPath: '',
  ephemerisId: 4,
);

final NightInterval night = NightInterval(
  civilDate: DateTime.utc(2026, 10, 12),
  frameStart: DateTime.utc(2026, 10, 12, 12),
  frameEnd: DateTime.utc(2026, 10, 13, 12),
  start: DateTime.utc(2026, 10, 12, 18),
  end: DateTime.utc(2026, 10, 13, 6),
  hasSunset: true,
  hasSunrise: true,
);

AstronomyProvenance provenance(int? target,
        {AstronomyObserverSite at = site}) =>
    AstronomyProvenance(
      kernelSha256: 'fixture',
      timeSource: 'fixture',
      frame: 'fixture',
      targetIdentity: target == null
          ? AstronomyTargetIdentity.fixedDirection
          : AstronomyTargetIdentity.bodyCentre,
      targetNaifId: target,
      site: at,
      height: at.verifiedHeight,
    );

AstronomyComputed<AstronomyTrajectory> trajectory(
    int? target, double Function(int i) altitude,
    {bool empty = false, DateTime? end, AstronomyObserverSite at = site}) {
  const Duration step = Duration(minutes: 15);
  final DateTime stop = end ?? night.end;
  return AstronomyComputed<AstronomyTrajectory>(
    AstronomyTrajectory(
        startUtc: night.start,
        endUtc: stop,
        step: step,
        samples: <AstronomyAltitudeSample>[
          if (!empty) ...<AstronomyAltitudeSample>[
            for (int i = 0; night.start.add(step * i).isBefore(stop); i++)
              (utc: night.start.add(step * i), altitudeDegrees: altitude(i)),
            (
              utc: stop,
              altitudeDegrees: altitude(
                  stop.difference(night.start).inMinutes ~/ step.inMinutes)
            ),
          ],
        ]),
    provenance(target, at: at),
  );
}

class FixedPhase extends Fake implements IAstroEngine {
  DateTime? failAt;
  final List<DateTime> read = <DateTime>[];

  @override
  Future<Either<Failure, MoonPhaseInfo>> getMoonPhaseInfo(
      {required DateTime time}) async {
    read.add(time);
    return failAt != null && time.isAtSameMomentAs(failAt!)
        ? const Left<Failure, MoonPhaseInfo>(
            CalculationFailure('phase unavailable'))
        : const Right<Failure, MoonPhaseInfo>(
            MoonPhaseInfo(illumination: 0.5, phaseAngle: 90));
  }
}
