import 'package:astr/features/sky_map/sky_geometry.dart';
import 'package:astr/features/sky_map/sky_motion.dart';
import 'package:flutter_test/flutter_test.dart';

SkyCamera _yaw(double angle) =>
    SkyCamera.level(SkyVector.north.rotate(SkyVector.up, angle * degrees));

void main() {
  test('a full turn stays continuous through a compass jump and recovery', () {
    final SkyMotion motion = SkyMotion()
      ..update(_yaw(0), rate: null, time: 1, screen: 0, reliable: true);
    const double step = 2;
    const double dt = 0.02;
    for (int i = 1; i <= 180; i++) {
      final double heading = i * step;
      final bool disturbance = i >= 35 && i <= 110;
      final SkyCamera pose = motion.update(
        _yaw(heading + (disturbance ? 65 : 0)),
        rate: const SkyVector(0, step * degrees / dt, 0),
        time: 1 + i * dt,
        screen: 0,
        reliable: !disturbance || i >= 55,
      );
      expect(pose.forward.dot(_yaw(heading).forward), closeTo(1, 1e-9));
    }
  });

  test('a restarted stream holds the view and corrects gradually', () {
    final SkyMotion motion = SkyMotion();
    final SkyCamera initial = motion.update(
      _yaw(0),
      rate: null,
      time: 1,
      screen: 0,
      reliable: true,
    );
    motion.restartStream();
    final SkyCamera resumed = motion.update(
      _yaw(50),
      rate: const SkyVector(0, 0, 0),
      time: 8,
      screen: 0,
      reliable: true,
    );
    expect(resumed, same(initial));

    SkyCamera last = resumed;
    for (int i = 1; i <= 400; i++) {
      final SkyCamera current = motion.update(
        _yaw(50),
        rate: const SkyVector(0, 0, 0),
        time: 8 + i * 0.02,
        screen: 0,
        reliable: true,
      );
      expect(last.forward.dot(current.forward), greaterThan(0.99998));
      last = current;
    }
    expect(last.forward.dot(_yaw(50).forward), closeTo(1, 0.001));
  });

  test('clock gaps and display rotation preserve the last camera', () {
    final SkyMotion motion = SkyMotion();
    final SkyCamera initial = motion.update(
      _yaw(0),
      rate: null,
      time: 1,
      screen: 0,
      reliable: true,
    );
    expect(
        motion.update(_yaw(90), rate: null, time: 2, screen: 0, reliable: true),
        same(initial));
    final SkyCamera rotated = motion.update(_yaw(90),
        rate: null, time: 2.02, screen: 1, reliable: true);
    expect(rotated.forward.dot(initial.forward), closeTo(1, 1e-9));
    expect(rotated.up.dot(initial.up), closeTo(0, 1e-9));
  });
}
