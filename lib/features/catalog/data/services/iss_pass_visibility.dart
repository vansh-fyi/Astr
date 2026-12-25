// ISS viewing intervals on top of the qualified geometry (Phase 17, D-11 to
// D-13; docs/catalogue-spec.md section 9).
//
// A viewing interval is an estimate of when the station is sunlit and the sky
// is dark enough. It is not a promise that the station will be seen: cloud and
// brightness are not inputs, and brightness is unknown.
import 'dart:math' as math;

import 'package:equatable/equatable.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/engine/ephemeris/sgp4_propagator.dart' show Sgp4Exception;
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../domain/identity/capability.dart';
import '../../domain/identity/catalog_lookup.dart';
import '../../domain/services/i_catalogue_observing.dart';
import 'satellite_observing.dart';

/// Why a pass is not likely to be seen, in the order they are listed.
enum IssPassReason {
  /// The highest point of the geometric pass is under 10 degrees.
  veryLow,

  /// No part of the pass is sunlit.
  inEarthShadow,

  /// The Sun is never 6 degrees or more below the horizon during the pass.
  skyTooBright,

  /// Sunlight and darkness both occur during the pass, never at the same time.
  noOverlap,
}

/// One stretch of a pass in which the station is sunlit and the sky is dark
/// enough. Times are UTC and not rounded.
final class IssViewingInterval extends Equatable {
  const IssViewingInterval({
    required this.startUtc,
    required this.startAzimuthDegrees,
    required this.peakUtc,
    required this.peakAltitudeDegrees,
    required this.peakAzimuthDegrees,
    required this.endUtc,
    required this.endAzimuthDegrees,
  });

  /// Null when viewing was already in progress at the start of the window.
  final DateTime? startUtc;
  final double? startAzimuthDegrees;

  /// The highest point of the station inside this interval.
  final DateTime peakUtc;
  final double peakAltitudeDegrees;
  final double peakAzimuthDegrees;

  /// Null when viewing continues beyond the end of the window.
  final DateTime? endUtc;
  final double? endAzimuthDegrees;

  @override
  List<Object?> get props => <Object?>[
        startUtc,
        startAzimuthDegrees,
        peakUtc,
        peakAltitudeDegrees,
        peakAzimuthDegrees,
        endUtc,
        endAzimuthDegrees,
      ];
}

sealed class IssVisibility extends Equatable {
  const IssVisibility();

  @override
  List<Object?> get props => const <Object?>[];
}

/// At least one viewing interval, in time order.
final class IssLikelyVisible extends IssVisibility {
  const IssLikelyVisible(this.intervals);

  final List<IssViewingInterval> intervals;

  @override
  List<Object?> get props => <Object?>[intervals];
}

final class IssNotLikelyVisible extends IssVisibility {
  const IssNotLikelyVisible(this.reasons);

  final List<IssPassReason> reasons;

  @override
  List<Object?> get props => <Object?>[reasons];
}

/// Sunlight or darkness could not be evaluated. The geometric pass still holds.
final class IssVisibilityUnknown extends IssVisibility {
  const IssVisibilityUnknown();
}

/// A geometric pass, unchanged, and what can be said about seeing it.
final class IssPass extends Equatable {
  const IssPass({required this.geometric, required this.visibility});

  final GeometricPass geometric;
  final IssVisibility visibility;

  @override
  List<Object?> get props => <Object?>[geometric, visibility];
}

/// The passes of one window, and what ended it (D-08). No pass is an answer,
/// not a refusal.
final class IssPredictions extends Equatable {
  const IssPredictions({required this.fromUtc, required this.untilUtc, required this.horizon, required this.passes, this.sample});

  /// The very same checked orbit and site. No extrapolation beyond the window.
  final SatelliteLook? Function(DateTime)? sample;

  final DateTime fromUtc;
  final DateTime untilUtc;
  final SatelliteHorizon horizon;
  final List<IssPass> passes;

  @override
  List<Object?> get props => <Object?>[fromUtc, untilUtc, horizon, passes];
}

/// What the classification reads at one instant.
typedef IssPassSignals = ({
  double Function(DateTime utc) sunlitMarginDegrees,
  double Function(DateTime utc) sunAltitudeDegrees,
  SatelliteLook Function(DateTime utc) station,
});

/// A value that is not a number, so nothing can be said from it.
final class _NotFinite implements Exception {
  const _NotFinite();
}

/// Likely visibility of the International Space Station. The geometry comes
/// from [SatelliteObserving], with all its refusals, and the Sun from the
/// planetary engine for the same site and instants.
final class IssPassVisibility {
  const IssPassVisibility({required SatelliteObserving geometry, required ISunObservingEphemeris sun})
      : _geometry = geometry,
        _sun = sun;

  final SatelliteObserving _geometry;
  final ISunObservingEphemeris _sun;

  /// The geometric pass must reach this altitude, inclusive.
  static const double minimumPeakAltitudeDegrees = 10;

  /// The geometric Sun altitude must be at most this.
  static const double darkSunAltitudeDegrees = -6;

  /// The Earth that casts the shadow: a sphere of the WGS84 equatorial radius.
  /// No flattening and no atmosphere.
  static const double earthRadiusKm = 6378.137;

  /// The IAU 2015 nominal solar radius.
  static const double sunRadiusKm = 695700;

  /// How closely each change of sunlight or darkness is found.
  static const Duration crossingPrecision = Duration(milliseconds: 1);

  static const Duration _sweep = Duration(seconds: 30);

  /// How far, in degrees, any part of the Sun's disc stands clear of the Earth
  /// seen from the station. Both positions are Earth centred in km on the same
  /// axes. Positive is sunlit, penumbra included; zero or less is umbra.
  static double sunlitMarginDegrees(List<double> stationKm, List<double> sunKm) {
    final List<double> toSun = <double>[for (int i = 0; i < 3; i++) sunKm[i] - stationKm[i]];
    double dot(List<double> a, List<double> b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    final double sunRange = math.sqrt(dot(toSun, toSun));
    final double radius = math.sqrt(dot(stationKm, stationKm));
    final List<double> cross = <double>[
      toSun[2] * stationKm[1] - toSun[1] * stationKm[2],
      toSun[0] * stationKm[2] - toSun[2] * stationKm[0],
      toSun[1] * stationKm[0] - toSun[0] * stationKm[1],
    ];
    // Between the directions to the Sun's centre and to the Earth's centre.
    final double apart = math.atan2(math.sqrt(dot(cross, cross)), -dot(toSun, stationKm));
    return (apart + math.asin(sunRadiusKm / sunRange) - math.asin(earthRadiusKm / radius)) * 180 / math.pi;
  }

  /// A point seen from the site, put back on the Earth-centred axes of
  /// [observerKm].
  static List<double> earthFixedKm({
    required List<double> observerKm,
    required AstronomyObserverSite site,
    required double altitudeDegrees,
    required double azimuthDegrees,
    required double rangeKm,
  }) {
    final double lat = site.latitudeDegrees * math.pi / 180;
    final double lon = site.longitudeDegrees * math.pi / 180;
    final double alt = altitudeDegrees * math.pi / 180;
    final double az = azimuthDegrees * math.pi / 180;
    final double east = rangeKm * math.cos(alt) * math.sin(az);
    final double north = rangeKm * math.cos(alt) * math.cos(az);
    final double up = rangeKm * math.sin(alt);
    return <double>[
      observerKm[0] - math.sin(lon) * east - math.sin(lat) * math.cos(lon) * north + math.cos(lat) * math.cos(lon) * up,
      observerKm[1] + math.cos(lon) * east - math.sin(lat) * math.sin(lon) * north + math.cos(lat) * math.sin(lon) * up,
      observerKm[2] + math.cos(lat) * north + math.sin(lat) * up,
    ];
  }

  /// Every pass from the request's instant as far as predictions are trusted,
  /// or to the request's own earlier end, with its visibility; or the refusal
  /// the geometry gave.
  Future<CatalogueObservation<IssPredictions>> predictions(
    CatalogueObservationRequest request,
    SatelliteOrbitInput orbit, {
    required Provenance identity,
  }) async {
    switch (await _geometry.track(request, orbit, identity: identity)) {
      case CatalogueObservationComputed<SatelliteTrack>(value: final SatelliteTrack track):
        final List<IssPass> passes = <IssPass>[];
        for (final GeometricPass pass in track.passes) {
          passes.add(IssPass(
            geometric: pass,
            visibility: classify(pass,
                fromUtc: track.fromUtc,
                untilUtc: track.untilUtc,
                signals: await _signals(request.site, track, pass)),
          ));
        }
        return CatalogueObservationComputed<IssPredictions>(
          request,
          IssPredictions(
            fromUtc: track.fromUtc,
            untilUtc: track.untilUtc,
            horizon: track.horizon,
            sample: (DateTime at) {
              if (at.isBefore(track.fromUtc) || at.isAfter(track.untilUtc)) return null;
              try {
                final SatelliteLook look = track.look(at);
                if (look.altitude.isFinite && look.azimuth.isFinite && look.rangeKm.isFinite) return look;
              } on Sgp4Exception {
                return null;
              }
              return null;
            },
            passes: List<IssPass>.unmodifiable(passes),
          ),
          identity: identity,
        );
      case CatalogueObservationUnsupported<SatelliteTrack>(
          :final CatalogueUnsupportedCause cause,
          :final String detail,
          :final CapabilityAbsenceReason? reason
        ):
        return CatalogueObservationUnsupported<IssPredictions>(request,
            cause: cause, detail: detail, reason: reason, identity: identity);
      case CatalogueObservationNotComputed<SatelliteTrack>(:final AstronomyOutcome<SatelliteTrack> outcome):
        return CatalogueObservationNotComputed<IssPredictions>(request, _retyped(outcome));
      case CatalogueObservationUnidentified<SatelliteTrack>(:final CatalogLookup lookup):
        return CatalogueObservationUnidentified<IssPredictions>(request, lookup);
    }
  }

  static AstronomyOutcome<IssPredictions> _retyped(AstronomyOutcome<SatelliteTrack> outcome) => switch (outcome) {
        AstronomyDateUnsupported<SatelliteTrack>(:final AstronomyCoverageLimit limit) =>
          AstronomyDateUnsupported<IssPredictions>(limit),
        AstronomyVerifiedHeightRequired<SatelliteTrack>() => const AstronomyVerifiedHeightRequired<IssPredictions>(),
        AstronomyFailure<SatelliteTrack>(
          :final AstronomyFailureKind kind,
          :final bool recoverable,
          :final Object? cause
        ) =>
          AstronomyFailure<IssPredictions>(kind, recoverable: recoverable, cause: cause),
        AstronomyComputed<SatelliteTrack>() => throw StateError('A refusal holds no value'),
      };

  /// Null when the Sun cannot be had for the pass, or the pass is too low for
  /// it to matter.
  Future<IssPassSignals?> _signals(AstronomyObserverSite site, SatelliteTrack track, GeometricPass pass) async {
    if (pass.peakAltitudeDegrees < minimumPeakAltitudeDegrees) return null;
    final AstronomyOutcome<AstronomySunSighting Function(DateTime)> outcome =
        await _sun.sunOver(start: pass.riseUtc ?? track.fromUtc, end: pass.setUtc ?? track.untilUtc, site: site);
    if (outcome is! AstronomyComputed<AstronomySunSighting Function(DateTime)>) return null;
    final AstronomySunSighting Function(DateTime) sunAt = outcome.value;
    return (
      sunlitMarginDegrees: (DateTime utc) {
        final AstronomySunSighting sun = sunAt(utc);
        return sunlitMarginDegrees(
          track.positionKm(utc),
          earthFixedKm(
            observerKm: track.observerKm,
            site: site,
            altitudeDegrees: sun.altitudeDegrees,
            azimuthDegrees: sun.azimuthDegrees,
            rangeKm: sun.rangeKm,
          ),
        );
      },
      sunAltitudeDegrees: (DateTime utc) => sunAt(utc).altitudeDegrees,
      station: track.look,
    );
  }

  /// The visibility of one geometric pass of the window from [fromUtc] to
  /// [untilUtc]. The 10 degree rule reads the geometric peak alone; a viewing
  /// interval may lie wholly lower. [signals] is null when the Sun is unknown.
  static IssVisibility classify(
    GeometricPass pass, {
    required DateTime fromUtc,
    required DateTime untilUtc,
    required IssPassSignals? signals,
  }) {
    if (pass.peakAltitudeDegrees < minimumPeakAltitudeDegrees) {
      return const IssNotLikelyVisible(<IssPassReason>[IssPassReason.veryLow]);
    }
    if (signals == null) return const IssVisibilityUnknown();
    final DateTime start = pass.riseUtc ?? fromUtc;
    final int span = (pass.setUtc ?? untilUtc).difference(start).inMicroseconds;
    DateTime time(int offset) => start.add(Duration(microseconds: offset));
    double finite(double value) => value.isFinite ? value : throw const _NotFinite();

    try {
      final List<(int, int)> lit =
          _spans((int at) => finite(signals.sunlitMarginDegrees(time(at))), (double margin) => margin > 0, span);
      final List<(int, int)> dark = _spans((int at) => finite(signals.sunAltitudeDegrees(time(at))),
          (double altitude) => altitude <= darkSunAltitudeDegrees, span);

      final List<IssViewingInterval> intervals = <IssViewingInterval>[];
      for (final (int litFrom, int litTo) in lit) {
        for (final (int darkFrom, int darkTo) in dark) {
          final int begin = math.max(litFrom, darkFrom);
          final int finish = math.min(litTo, darkTo);
          if (finish - begin <= crossingPrecision.inMicroseconds) continue;
          intervals.add(_interval(pass, signals.station, time, begin, finish,
              startUnknown: begin == 0 && pass.riseUtc == null, endUnknown: finish == span && pass.setUtc == null));
        }
      }
      if (intervals.isNotEmpty) {
        intervals.sort((IssViewingInterval a, IssViewingInterval b) => a.peakUtc.compareTo(b.peakUtc));
        return IssLikelyVisible(List<IssViewingInterval>.unmodifiable(intervals));
      }
      return IssNotLikelyVisible(List<IssPassReason>.unmodifiable(<IssPassReason>[
        if (lit.isEmpty) IssPassReason.inEarthShadow,
        if (dark.isEmpty) IssPassReason.skyTooBright,
        if (lit.isNotEmpty && dark.isNotEmpty) IssPassReason.noOverlap,
      ]));
    } on Object {
      return const IssVisibilityUnknown();
    }
  }

  static IssViewingInterval _interval(
    GeometricPass pass,
    SatelliteLook Function(DateTime) station,
    DateTime Function(int) time,
    int begin,
    int finish, {
    required bool startUnknown,
    required bool endUnknown,
  }) {
    final DateTime first = time(begin);
    final DateTime last = time(finish);
    // The station's altitude has one maximum in a pass, so the highest point
    // of a part of it is that maximum or one of the part's ends.
    DateTime peak = first;
    for (final DateTime candidate in <DateTime>[
      last,
      if (pass.peakUtc.isAfter(first) && pass.peakUtc.isBefore(last)) pass.peakUtc,
    ]) {
      if (station(candidate).altitude > station(peak).altitude) peak = candidate;
    }
    final SatelliteLook highest = station(peak);
    return IssViewingInterval(
      startUtc: startUnknown ? null : first,
      startAzimuthDegrees: startUnknown ? null : station(first).azimuth,
      peakUtc: peak,
      peakAltitudeDegrees: highest.altitude,
      peakAzimuthDegrees: highest.azimuth,
      endUtc: endUnknown ? null : last,
      endAzimuthDegrees: endUnknown ? null : station(last).azimuth,
    );
  }

  /// The parts of 0 to [span], in microseconds, where [admits] holds.
  ///
  /// The turning points are found first, so a part shorter than the sweep
  /// step, or a short gap between two, is not stepped over. Each value may
  /// turn at most once in two steps: over a low orbit the shadow margin turns
  /// about twice a revolution and the Sun's altitude twice a day.
  static List<(int, int)> _spans(double Function(int) value, bool Function(double) admits, int span) {
    bool holds(int at) => admits(value(at));
    final int step = _sweep.inMicroseconds;
    final List<int> samples = <int>[for (int at = 0; at < span; at += step) at, span];
    final List<double> values = <double>[for (final int at in samples) value(at)];
    final Set<int> turns = <int>{...samples};
    for (int i = 1; i < samples.length - 1; i++) {
      final bool high = values[i] > values[i - 1] && values[i] >= values[i + 1];
      final bool low = values[i] < values[i - 1] && values[i] <= values[i + 1];
      if (high || low) {
        turns.add(SatelliteObserving.extremum(value, samples[i - 1], samples[i + 1], high ? 1 : -1));
      }
    }
    // A turn inside the first or last step has no sample beyond it to show it.
    if (samples.length > 1) {
      for (final int sense in <int>[1, -1]) {
        turns
          ..add(SatelliteObserving.extremum(value, samples.first, samples[1], sense))
          ..add(SatelliteObserving.extremum(value, samples[samples.length - 2], samples.last, sense));
      }
    }
    final List<int> points = turns.toList()..sort();

    final List<(int, int)> found = <(int, int)>[];
    int previous = points.first;
    bool inside = holds(previous);
    int start = previous;
    for (final int point in points.skip(1)) {
      if (holds(point) != inside) {
        final int change = SatelliteObserving.crossing((int at) => holds(at) ? 1 : -1, previous, point, aboveAtLeft: inside);
        if (inside) {
          found.add((start, change));
        } else {
          start = change;
        }
        inside = !inside;
      }
      previous = point;
    }
    if (inside) found.add((start, span));
    return found;
  }
}
