import 'dart:math' as math;

import 'sky_geometry.dart';

/// Predicts the camera from the gyro between north-referenced attitude
/// samples, then gradually corrects accumulated drift.
class SkyMotion {
  SkyCamera? _camera;
  double? _time;
  int? _screen;
  double _stableFor = 0;
  bool _alignedToNorth = false;

  void restartStream() {
    _time = null;
    _stableFor = 0;
  }

  SkyCamera update(
    SkyCamera reference, {
    required SkyVector? rate,
    required double time,
    required int screen,
    required bool reliable,
    bool following = true,
  }) {
    final SkyCamera? previous = _camera;
    final double? lastTime = _time;
    final int screenTurn = screen - (_screen ?? screen);
    _time = time;
    _screen = screen;
    if (previous == null || (!following && reliable && !_alignedToNorth)) {
      _alignedToNorth = reliable;
      return _camera = reference;
    }
    if (reliable) _alignedToNorth = true;

    final double dt = lastTime == null ? 0 : time - lastTime;
    if (screenTurn != 0) {
      _stableFor = 0;
      // Only the screen's axes rotated. Preserve the astronomical pointing.
      return _camera =
          _rotate(previous, previous.forward, screenTurn * math.pi / 2);
    }
    if (dt <= 0 || dt > 0.15) {
      _stableFor = 0;
      return previous;
    }

    final double speed = rate == null ? 0 : math.sqrt(rate.dot(rate));
    SkyCamera predicted = previous;
    if (rate != null && speed > 1e-6) {
      final SkyVector axis = (previous.right * rate.x +
              previous.up * rate.y -
              previous.forward * rate.z) *
          (1 / speed);
      predicted = _rotate(previous, axis, speed * dt);
    }
    final double error = math.max(_angle(predicted.forward, reference.forward),
        _angle(predicted.up, reference.up));

    // A north correction that disagrees with the gyro during a sweep may be
    // a compass recalibration. Reacquire large errors only after a short hold.
    _stableFor = reliable && speed < 18 * degrees ? _stableFor + dt : 0;
    if (!reliable ||
        (rate != null && error > 12 * degrees && _stableFor < 0.30)) {
      return _camera = predicted;
    }

    // Phones with no recent gyro sample can still follow the fused attitude.
    final double maxSpeed = (rate == null ? 240 : 12) * degrees;
    final double gain = rate == null ? 1.0 : 1 - math.exp(-dt * 1.8);
    final double fraction =
        math.min(gain, maxSpeed * dt / math.max(error, 1e-6));
    return _camera = _blend(predicted, reference, fraction);
  }

  static double _angle(SkyVector a, SkyVector b) {
    final SkyVector cross = a.cross(b);
    return math.atan2(math.sqrt(cross.dot(cross)), a.dot(b));
  }

  static SkyCamera _rotate(SkyCamera camera, SkyVector axis, double angle) =>
      SkyCamera(
          camera.forward.rotate(axis, angle), camera.up.rotate(axis, angle));

  static SkyCamera _blend(SkyCamera from, SkyCamera to, double fraction) {
    final SkyVector cross = from.forward.cross(to.forward);
    final double length = math.sqrt(cross.dot(cross));
    final double aim = math.atan2(length, from.forward.dot(to.forward));
    final SkyVector axis = length > 1e-6 ? cross * (1 / length) : from.up;
    final SkyCamera adjusted = _rotate(from, axis, aim * fraction);
    final SkyVector targetUp = to.up.rotate(axis, -aim * (1 - fraction));
    final double roll = math.atan2(
        adjusted.forward.dot(adjusted.up.cross(targetUp)),
        adjusted.up.dot(targetUp));
    return _rotate(adjusted, adjusted.forward, roll * fraction);
  }
}
