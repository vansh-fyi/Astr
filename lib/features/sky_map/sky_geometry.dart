import 'dart:math' as math;
import 'dart:ui';

import '../../core/engine/ephemeris/earth_orientation.dart';
import '../../core/engine/ephemeris/ephemeris_time.dart';
import '../../core/engine/ephemeris/leap_seconds.dart';
import '../astronomy/data/jpl_operation_coverage.dart';

const double degrees = math.pi / 180;

class SkyVector {
  const SkyVector(this.x, this.y, this.z);

  factory SkyVector.radec(double ra, double dec) => SkyVector(
      math.cos(ra) * math.cos(dec),
      math.sin(ra) * math.cos(dec),
      math.sin(dec));

  static const SkyVector up = SkyVector(0, 0, 1);
  static const SkyVector north = SkyVector(0, 1, 0);

  final double x;
  final double y;
  final double z;

  SkyVector operator +(SkyVector b) => SkyVector(x + b.x, y + b.y, z + b.z);
  SkyVector operator -(SkyVector b) => SkyVector(x - b.x, y - b.y, z - b.z);
  SkyVector operator *(double s) => SkyVector(x * s, y * s, z * s);

  double dot(SkyVector b) => x * b.x + y * b.y + z * b.z;

  SkyVector cross(SkyVector b) =>
      SkyVector(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x);

  SkyVector get normalized => this * (1 / math.sqrt(dot(this)));

  SkyVector rotate(SkyVector axis, double angle) {
    final double c = math.cos(angle);
    return this * c +
        axis.cross(this) * math.sin(angle) +
        axis * (axis.dot(this) * (1 - c));
  }
}

class SkyFrame {
  const SkyFrame(this.east, this.north, this.zenith);

  static SkyFrame? at(DateTime utc, double latitude, double longitude) {
    final ({UtcTaiOffset offset, bool verified}) offset = LeapSeconds.at(utc);
    if (!offset.verified ||
        utc.isBefore(DateTime.utc(2000)) ||
        !utc.isBefore(JplOperationCoverage.rotationEndUtc)) {
      return null;
    }
    final double seconds =
        utc.difference(DateTime.utc(2000, 1, 1, 12)).inMicroseconds / 1e6;
    final Matrix3 rotation = celestialToTerrestrial(2451545, seconds / 86400,
        2451545, (seconds + offset.offset.seconds + 32.184) / 86400);
    final double phi = latitude * degrees;
    final double lambda = longitude * degrees;
    final double sl = math.sin(lambda);
    final double cl = math.cos(lambda);
    final double sp = math.sin(phi);
    final double cp = math.cos(phi);
    SkyVector inertial(double x, double y, double z) => SkyVector(
        rotation[0][0] * x + rotation[1][0] * y + rotation[2][0] * z,
        rotation[0][1] * x + rotation[1][1] * y + rotation[2][1] * z,
        rotation[0][2] * x + rotation[1][2] * y + rotation[2][2] * z);
    return SkyFrame(inertial(-sl, cl, 0), inertial(-sp * cl, -sp * sl, cp),
        inertial(cp * cl, cp * sl, sp));
  }

  final SkyVector east;
  final SkyVector north;
  final SkyVector zenith;
  SkyVector horizontalDirection(double altitudeDegrees, double azimuthDegrees) {
    final double altitude = altitudeDegrees * degrees;
    final double azimuth = azimuthDegrees * degrees;
    final double horizontal = math.cos(altitude);
    return toSky(SkyVector(horizontal * math.sin(azimuth),
        horizontal * math.cos(azimuth), math.sin(altitude)));
  }

  SkyVector toSky(SkyVector enu) =>
      east * enu.x + north * enu.y + zenith * enu.z;
}

class SkyCamera {
  const SkyCamera(this.forward, this.up);
  factory SkyCamera.level(SkyVector forward) {
    final SkyVector normalized = forward.normalized;
    final SkyVector reference =
        normalized.z.abs() > 0.9999 ? SkyVector.north : SkyVector.up;
    return SkyCamera(
        normalized, normalized.cross(reference).cross(normalized).normalized);
  }

  final SkyVector forward;
  final SkyVector up;
  SkyVector get right => forward.cross(up).normalized;

  SkyCamera align(SkyVector from, SkyVector to) {
    final SkyVector cross = from.cross(to);
    final double sin = math.sqrt(cross.dot(cross));
    if (sin < 1e-7) return this;
    final SkyVector axis = cross * (1 / sin);
    final double angle = math.atan2(sin, from.dot(to));
    return SkyCamera(forward.rotate(axis, angle), up.rotate(axis, angle));
  }

  SkyCamera inFrame(SkyFrame frame) =>
      SkyCamera(frame.toSky(forward), frame.toSky(up));
}

class SkyProjection {
  SkyProjection(this.camera, this.size, this.fieldOfView)
      : scale = size.shortestSide / (4 * math.tan(fieldOfView / 4)),
        right = camera.right;

  final SkyCamera camera;
  final Size size;
  final double fieldOfView;
  final double scale;
  final SkyVector right;
  Offset get center => size.center(Offset.zero);

  double get capRadius => 2 * math.atan(center.distance / (scale * 2));

  Offset? project(SkyVector vector) {
    final double div = 1 + camera.forward.dot(vector);
    if (div < 0.001) return null;
    final double factor = 2 * scale / div;
    return center +
        Offset(right.dot(vector) * factor, -camera.up.dot(vector) * factor);
  }

  SkyVector ray(Offset pixel) {
    final Offset p = (pixel - center) / (2 * scale);
    final double sq = p.distanceSquared;
    return (right * (2 * p.dx) -
            camera.up * (2 * p.dy) +
            camera.forward * (1 - sq)) *
        (1 / (1 + sq));
  }
}
