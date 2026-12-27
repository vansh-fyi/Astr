import 'dart:math' as math;

import 'package:timezone/timezone.dart' as tz;

import '../astronomy/domain/entities/astronomy_observer_site.dart';
import '../astronomy/domain/entities/celestial_body.dart';
import '../astronomy/domain/entities/celestial_position.dart';
import '../astronomy/domain/repositories/i_astro_engine.dart';
import '../catalog/data/repositories/celestrak_orbit_client.dart';
import '../catalog/data/services/satellite_observing.dart';
import 'sky_geometry.dart';
import 'sky_satellites.dart';

/// Positions are stored relative to the observer's horizon. A sample must
/// stay over the same landmark when the user changes the displayed sky time.
class SkyPathSample {
  const SkyPathSample(this.utc, this.horizontal);
  final DateTime utc;
  final SkyVector horizontal;

  double get altitude => math.asin(horizontal.z.clamp(-1.0, 1.0)) / degrees;
  double get azimuth => math.atan2(horizontal.x, horizontal.y) / degrees % 360;
}

class SkyPathTarget {
  const SkyPathTarget.fixed(this.name, SkyVector direction)
      : fixed = direction,
        orbit = null,
        body = null;
  const SkyPathTarget.moving(this.name, CelestialBody target)
      : body = target,
        orbit = null,
        fixed = null;
  SkyPathTarget.satellite(CelestrakSolution satellite)
      : name = satelliteName(satellite),
        orbit = satellite,
        body = null,
        fixed = null;

  final CelestrakSolution? orbit;

  final String name;
  final SkyVector? fixed;
  final CelestialBody? body;

  bool get canAim => body != CelestialBody.sun;
}

class SkyPath {
  SkyPath._(this.target, this.site, this.samples)
      : altitudes = List<double>.unmodifiable(
            samples.map((SkyPathSample p) => p.altitude));

  final SkyPathTarget target;
  final AstronomyObserverSite site;
  final List<SkyPathSample> samples;
  final List<double> altitudes;
  static const Duration step = Duration(minutes: 5);

  Duration get interval => samples[1].utc.difference(samples.first.utc);

  /// A sampled trace around the tapped marker, clipped at the first
  /// unsupported position on each side. It never predicts a pass.
  static SkyPath? satellite(
      SkyPathTarget target, AstronomyObserverSite site, DateTime anchor) {
    final CelestrakSolution orbit = target.orbit!;
    final SatelliteLook? Function(DateTime)? sample =
        SatelliteObserving().provisionalPosition(site, orbit.epochUtc, orbit.elements);
    if (sample == null) return null;
    SkyPathSample? point(int i) {
      final DateTime at = anchor.add(Duration(seconds: i * 5));
      final SatelliteLook? p = sample(at);
      if (p == null) return null;
      final double alt = p.altitude * degrees;
      final double az = p.azimuth * degrees;
      return SkyPathSample(
          at,
          SkyVector(math.cos(alt) * math.sin(az), math.cos(alt) * math.cos(az),
              math.sin(alt)));
    }

    final SkyPathSample? middle = point(0);
    if (middle == null) return null;
    Iterable<SkyPathSample> side(int sign) sync* {
      for (int i = 1; i <= 180; i++) {
        final SkyPathSample? p = point(i * sign);
        if (p == null) break;
        yield p;
      }
    }

    final List<SkyPathSample> samples = <SkyPathSample>[
      ...side(-1).toList().reversed,
      middle,
      ...side(1),
    ];
    if (samples.length < 2) return null;
    return SkyPath._(target, site, List<SkyPathSample>.unmodifiable(samples));
  }

  int nearest(DateTime instant) =>
      (instant.difference(samples.first.utc).inMicroseconds /
              interval.inMicroseconds)
          .round()
          .clamp(0, samples.length - 1);

  int? current(DateTime now) =>
      now.isBefore(samples.first.utc) || !now.isBefore(samples.last.utc)
          ? null
          : nearest(now);

  /// Select the observing night containing the anchor, including its morning.
  /// Advancing civil dates instead of adding 24 hours respects clock changes.
  static (DateTime, DateTime) window(tz.Location zone, DateTime anchor) {
    final tz.TZDateTime local = tz.TZDateTime.from(anchor, zone);
    final int day = local.day - (local.hour < 12 ? 1 : 0);
    DateTime noon(int d) =>
        tz.TZDateTime(zone, local.year, local.month, d, 12).toUtc();
    return (noon(day), noon(day + 1));
  }

  static Future<SkyPath?> calculate({
    required SkyPathTarget target,
    required AstronomyObserverSite site,
    required DateTime anchor,
    required IQualifiedAstroEngine engine,
    required bool Function() cancelled,
  }) async {
    if (!site.hasValidCoordinates) return null;
    if (target.orbit != null) return satellite(target, site, anchor);
    final (DateTime start, DateTime end) =
        window(tz.getLocation(site.timeZoneId), anchor);
    SkyFrame? frameAt(DateTime at) =>
        SkyFrame.at(at, site.latitudeDegrees, site.longitudeDegrees);
    if (!end.isAfter(start) || frameAt(end) == null) return null;
    final List<SkyPathSample> samples = <SkyPathSample>[];
    for (DateTime at = start; !at.isAfter(end); at = at.add(step)) {
      // Yield to gestures and let a changed observer cancel unfinished work.
      if (samples.isNotEmpty && samples.length % 12 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      if (cancelled()) return null;
      final SkyFrame? frame = frameAt(at);
      if (frame == null) return null;
      final SkyVector horizontal;
      if (target.body case final CelestialBody body) {
        final CelestialPosition? p =
            (await engine.getPositionForSite(body: body, site: site, time: at))
                .fold<CelestialPosition?>(
                    (_) => null, (CelestialPosition value) => value);
        if (p == null ||
            p.body != body ||
            !p.time.isAtSameMomentAs(at) ||
            !p.altitude.isFinite ||
            p.altitude.abs() > 90 ||
            !p.azimuth.isFinite) {
          return null;
        }
        final double alt = p.altitude * degrees;
        final double az = p.azimuth * degrees;
        horizontal = SkyVector(math.cos(alt) * math.sin(az),
            math.cos(alt) * math.cos(az), math.sin(alt));
      } else {
        final SkyVector direction = target.fixed!;
        horizontal = SkyVector(frame.east.dot(direction),
            frame.north.dot(direction), frame.zenith.dot(direction));
      }
      if (!horizontal.z.isFinite ||
          !horizontal.x.isFinite ||
          !horizontal.y.isFinite) {
        return null;
      }
      samples.add(SkyPathSample(at, horizontal));
    }
    if (samples.length < 2 || samples.last.utc != end) return null;
    return SkyPath._(target, site, List<SkyPathSample>.unmodifiable(samples));
  }
}

class SkyPathPreview {
  SkyPathPreview(this.path, DateTime initial, DateTime now, this.labels)
      : index = path.nearest(initial),
        nowIndex = path.current(now);

  final SkyPath path;
  final Map<int, String> labels;
  int index;
  int? nowIndex;
  SkyPathSample get selected => path.samples[index];
}
