import 'package:fpdart/fpdart.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/engine/ephemeris/fixed_sky_astrometry.dart';
import '../../../../core/error/failure.dart';
import '../../../astronomy/data/jpl_observing_ephemeris.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/entities/moon_phase_info.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../astronomy/domain/repositories/i_astro_engine.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/graph_point.dart';
import '../../domain/entities/visibility_graph_data.dart';
import '../../domain/services/i_visibility_service.dart';
import '../repositories/fixed_sky_seed_inputs.dart';

class VisibilityServiceImpl implements IVisibilityService {
  const VisibilityServiceImpl(this._ephemeris, this._astroEngine);

  final IQualifiedObservingEphemeris _ephemeris;
  final IAstroEngine _astroEngine;

  @override
  Future<AstronomyOutcome<List<GraphPoint>>> calculateVisibility({
    required CelestialObject object,
    required AstronomyObserverSite site,
    required NightInterval night,
  }) async {
    final CelestialBody? body = object.ephemerisId == null
        ? null
        : CelestialBody.values.asNameMap()[object.name.toLowerCase()];
    final double? ra = object.ra;
    final double? dec = object.dec;
    if (body == null && (ra == null || dec == null)) {
      return const AstronomyFailure<List<GraphPoint>>(
        AstronomyFailureKind.invalidInput,
        recoverable: false,
      );
    }

    // The same record lookup as the events, so both use one direction.
    final FixedSkyInput? record =
        body == null ? fixedSkySeedInput(object) : null;
    final IFixedSkyObservingEphemeris? sky = switch (_ephemeris) {
      final IFixedSkyObservingEphemeris companion => companion,
      _ => null,
    };
    final AstronomyOutcome<AstronomyTrajectory> outcome;
    if (body != null) {
      outcome = await _ephemeris.altitudeTrajectory(
          body: body, start: night.start, end: night.end, site: site);
    } else if (record != null && sky != null) {
      outcome = await sky.fixedSkyTrajectory(
          input: record, start: night.start, end: night.end, site: site);
    } else {
      outcome = await _ephemeris.fixedTrajectory(
          ra: ra!, dec: dec!, start: night.start, end: night.end, site: site);
    }
    return switch (outcome) {
      AstronomyComputed<AstronomyTrajectory>(
        :final AstronomyTrajectory value,
        :final AstronomyProvenance provenance
      )
          when _matchesCurve(
              value, provenance, site, night.start, night.end, body) =>
        AstronomyComputed<List<GraphPoint>>(
            _localPoints(value, site), provenance),
      AstronomyComputed<AstronomyTrajectory>() =>
        const AstronomyFailure<List<GraphPoint>>(
            AstronomyFailureKind.calculation,
            recoverable: false),
      AstronomyDateUnsupported<AstronomyTrajectory>(
        :final AstronomyCoverageLimit limit
      ) =>
        AstronomyDateUnsupported<List<GraphPoint>>(limit),
      AstronomyVerifiedHeightRequired<AstronomyTrajectory>() =>
        const AstronomyVerifiedHeightRequired<List<GraphPoint>>(),
      AstronomyFailure<AstronomyTrajectory>(
        :final AstronomyFailureKind kind,
        :final bool recoverable,
        :final Object? cause
      ) =>
        AstronomyFailure<List<GraphPoint>>(kind,
            recoverable: recoverable, cause: cause),
    };
  }

  @override
  Future<AstronomyOutcome<List<GraphPoint>>> moonCurve(
      {required AstronomyObserverSite site,
      required DateTime start,
      required DateTime end}) async {
    const AstronomyFailure<List<GraphPoint>> mismatch =
        AstronomyFailure<List<GraphPoint>>(AstronomyFailureKind.calculation,
            recoverable: false);
    final AstronomyOutcome<AstronomyTrajectory> outcome =
        await _ephemeris.altitudeTrajectory(
      body: CelestialBody.moon,
      start: start,
      end: end,
      site: site,
    );
    switch (outcome) {
      case AstronomyComputed<AstronomyTrajectory>(
          :final AstronomyTrajectory value,
          :final AstronomyProvenance provenance
        ):
        if (!_matchesCurve(
            value, provenance, site, start, end, CelestialBody.moon)) {
          return mismatch;
        }
        final List<GraphPoint?> samples =
            await Future.wait(<Future<GraphPoint?>>[
          for (final GraphPoint point in _localPoints(value, site))
            _illuminatedMoon(point),
        ]);
        // A sample without a phase would draw a partial curve: the layer is
        // drawn whole or not at all.
        if (samples.contains(null)) return mismatch;
        return AstronomyComputed<List<GraphPoint>>(
            List<GraphPoint>.unmodifiable(samples.whereType<GraphPoint>()),
            provenance);
      case AstronomyDateUnsupported<AstronomyTrajectory>(
          :final AstronomyCoverageLimit limit
        ):
        return AstronomyDateUnsupported<List<GraphPoint>>(limit);
      case AstronomyVerifiedHeightRequired<AstronomyTrajectory>():
        return const AstronomyVerifiedHeightRequired<List<GraphPoint>>();
      case AstronomyFailure<AstronomyTrajectory>(
          :final AstronomyFailureKind kind,
          :final bool recoverable,
          :final Object? cause
        ):
        return AstronomyFailure<List<GraphPoint>>(kind,
            recoverable: recoverable, cause: cause);
    }
  }

  Future<GraphPoint?> _illuminatedMoon(GraphPoint point) async {
    if (point.value <= 0) return GraphPoint(time: point.time, value: 0);
    final Either<Failure, MoonPhaseInfo> phase =
        await _astroEngine.getMoonPhaseInfo(time: point.time.toUtc());
    return phase.fold((Failure _) => null, (MoonPhaseInfo info) {
      final double lit = info.illumination;
      return lit.isFinite && lit >= 0 && lit <= 1
          ? GraphPoint(time: point.time, value: lit * point.value)
          : null;
    });
  }

  @override
  Future<VisibilityEventLayer> certifiedEvents({
    required CelestialBody body,
    required DateTime instant,
    required AstronomyObserverSite site,
    required DateTime start,
    required DateTime end,
  }) async {
    final AstronomyOutcome<DailyAstronomyEvents> outcome;
    try {
      outcome = await _ephemeris.dailyEvents(
          body: body, instant: instant, site: site);
    } on Object catch (error) {
      return VisibilityEventLayer(
          instant,
          AstronomyFailure<DailyAstronomyEvents>(
              AstronomyFailureKind.calculation,
              recoverable: false,
              cause: error));
    }
    if (outcome is! AstronomyComputed<DailyAstronomyEvents>) {
      return VisibilityEventLayer(instant, outcome);
    }
    final DailyAstronomyEvents day = outcome.value;
    final tz.Location zone = tz.getLocation(site.timeZoneId);
    final tz.TZDateTime local = tz.TZDateTime.from(instant, zone);
    final tz.TZDateTime civilStart =
        tz.TZDateTime(zone, local.year, local.month, local.day);
    final tz.TZDateTime civilEnd =
        tz.TZDateTime(zone, local.year, local.month, local.day + 1);
    if (!_matchesTarget(outcome.provenance, site, body) ||
        !day.startUtc.isAtSameMomentAs(civilStart) ||
        !day.endUtc.isAtSameMomentAs(civilEnd)) {
      return VisibilityEventLayer(
          instant,
          const AstronomyFailure<DailyAstronomyEvents>(
              AstronomyFailureKind.calculation,
              recoverable: false));
    }
    return VisibilityEventLayer(
        instant,
        outcome,
        List<AstronomyCrossing>.unmodifiable(<AstronomyCrossing>[
          for (final (AstronomyCrossingKind kind, AstronomyEventSlot slot)
              in <(AstronomyCrossingKind, AstronomyEventSlot)>[
            (AstronomyCrossingKind.rise, day.rise),
            (AstronomyCrossingKind.set, day.set),
          ])
            if (slot is AstronomyEventCrossings)
              for (final AstronomyCrossing crossing in slot.crossings)
                if (crossing.kind == kind &&
                    !crossing.utc.isBefore(civilStart) &&
                    crossing.utc.isBefore(civilEnd) &&
                    !crossing.utc.isBefore(start) &&
                    !crossing.utc.isAfter(end))
                  crossing,
        ]..sort((AstronomyCrossing a, AstronomyCrossing b) =>
            a.utc.compareTo(b.utc))));
  }

  bool _matchesTarget(AstronomyProvenance provenance,
          AstronomyObserverSite site, CelestialBody? target) =>
      provenance.site == site &&
      (target == null
          ? provenance.targetIdentity == AstronomyTargetIdentity.fixedDirection
          : provenance.targetNaifId == JplObservingEphemeris.naifId(target));

  bool _matchesCurve(
      AstronomyTrajectory curve,
      AstronomyProvenance provenance,
      AstronomyObserverSite site,
      DateTime start,
      DateTime end,
      CelestialBody? target) {
    if (!_matchesTarget(provenance, site, target) ||
        !curve.startUtc.isAtSameMomentAs(start) ||
        !curve.endUtc.isAtSameMomentAs(end) ||
        curve.step <= Duration.zero) {
      return false;
    }
    if (curve.samples.isEmpty) return true;
    DateTime expected = curve.startUtc;
    for (final AstronomyAltitudeSample sample in curve.samples) {
      if (!sample.utc.isAtSameMomentAs(expected) ||
          expected.isAfter(curve.endUtc) ||
          !sample.altitudeDegrees.isFinite ||
          sample.altitudeDegrees.abs() > 90) {
        return false;
      }
      final DateTime next = expected.add(curve.step);
      expected = expected.isBefore(curve.endUtc) && next.isAfter(curve.endUtc)
          ? curve.endUtc
          : next;
    }
    return curve.samples.last.utc.isAtSameMomentAs(curve.endUtc);
  }

  List<GraphPoint> _localPoints(
      AstronomyTrajectory curve, AstronomyObserverSite site) {
    final tz.Location zone = tz.getLocation(site.timeZoneId);
    return List<GraphPoint>.unmodifiable(<GraphPoint>[
      for (final AstronomyAltitudeSample sample in curve.samples)
        GraphPoint(
            time: tz.TZDateTime.from(sample.utc, zone),
            value: sample.altitudeDegrees),
    ]);
  }
}
