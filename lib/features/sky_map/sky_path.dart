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

  /// The same noon-to-noon trace every object gets, from the satellite's approximate position (the orbit's
  /// mean elements, valid for two days around its epoch). The trace is clipped to the longest unbroken run
  /// of supported positions that holds the anchor, and it never predicts a pass.
  static SkyPath? satellite(
      SkyPathTarget target, AstronomyObserverSite site, DateTime anchor) {
    final CelestrakSolution orbit = target.orbit!;
    final SatelliteLook? Function(DateTime)? sample =
        SatelliteObserving().provisionalPosition(site, orbit.epochUtc, orbit.elements);
    if (sample == null) return null;
    final (DateTime start, DateTime end) = window(tz.getLocation(site.timeZoneId), anchor);
    final List<SkyPathSample?> all = <SkyPathSample?>[];
    for (DateTime at = start; !at.isAfter(end); at = at.add(step)) {
      final SatelliteLook? p = sample(at);
      if (p == null) {
        all.add(null);
        continue;
      }
      final double alt = p.altitude * degrees;
      final double az = p.azimuth * degrees;
      all.add(SkyPathSample(
          at,
          SkyVector(math.cos(alt) * math.sin(az), math.cos(alt) * math.cos(az),
              math.sin(alt))));
    }
    final int held = ((anchor.difference(start).inMicroseconds) / step.inMicroseconds).round().clamp(0, all.length - 1);
    // Unbroken runs of supported samples; the one holding the anchor wins, else the longest.
    final List<(int, int)> runs = <(int, int)>[];
    int? open;
    for (int i = 0; i <= all.length; i++) {
      final bool supported = i < all.length && all[i] != null;
      if (supported) {
        open ??= i;
      } else if (open != null) {
        runs.add((open, i));
        open = null;
      }
    }
    if (runs.isEmpty) return null;
    final (int, int) run = runs.firstWhere(((int, int) r) => r.$1 <= held && held < r.$2,
        orElse: () => runs.reduce(((int, int) a, (int, int) b) => b.$2 - b.$1 > a.$2 - a.$1 ? b : a));
    final int bestStart = run.$1;
    final int bestLength = run.$2 - run.$1;
    if (bestLength < 2) return null;
    return SkyPath._(target, site,
        List<SkyPathSample>.unmodifiable(all.sublist(bestStart, bestStart + bestLength).whereType<SkyPathSample>()));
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
        nowIndex = path.current(now),
        // A preview opened at the present moment keeps up with it until the person moves the slider.
        following = initial.difference(now).abs() <= const Duration(minutes: 1) && path.current(now) != null;

  /// True while the preview rides along with the live clock; the first scrub (or a night change) ends it.
  bool following;

  /// The live moment a following preview shows; set by the screen each tick.
  DateTime? liveUtc;

  /// Where the marker sits: at the live moment while following (blended between the two samples around it, so
  /// it stays on the moving object), else on the chosen sample.
  SkyVector get horizontal {
    final DateTime? at = liveUtc;
    if (!following || at == null) return selected.horizontal;
    final List<SkyPathSample> samples = path.samples;
    final double position = at.difference(samples.first.utc).inMicroseconds / path.interval.inMicroseconds;
    final int low = position.floor().clamp(0, samples.length - 2);
    final double t = (position - low).clamp(0.0, 1.0);
    return (samples[low].horizontal * (1 - t) + samples[low + 1].horizontal * t).normalized;
  }

  final SkyPath path;
  final Map<int, String> labels;
  int index;
  int? nowIndex;
  SkyPathSample get selected => path.samples[index];
}
