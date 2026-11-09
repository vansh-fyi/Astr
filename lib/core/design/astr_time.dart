import 'package:flutter/animation.dart';

/// Astr time: one rule for every duration (the Time page, `/time`).
///
/// A motion across spacing step fN takes N to the power 1.5 milliseconds, the
/// way a period follows the orbit size in Kepler's third law. The interface
/// steps are f13 to f144; f1 to f8 are the derivation only and are not
/// mirrored. The constants mirror the `--time-f*` values in `scale.css`, which
/// are generated into `content/data/time-fit.json`, so web and Flutter move at
/// the same pace. The floor for anything on the interface is f13.
///
/// Usage: `duration: AstrTime.f55`, `AstrTime.times(AstrTime.f144, 2)`
abstract final class AstrTime {
  /// 47 ms. Feedback: a press, a lift, a squeeze.
  static const Duration f13 = Duration(milliseconds: 47);

  /// 96 ms. Feedback: a glow, a colour change.
  static const Duration f21 = Duration(milliseconds: 96);

  /// 198 ms. A surface changing while the user waits.
  static const Duration f34 = Duration(milliseconds: 198);

  /// 408 ms. A surface changing while the user waits, never longer.
  static const Duration f55 = Duration(milliseconds: 408);

  /// 840 ms. Ambient and brand motion; the horizon the springs are sampled
  /// over, so it is the only duration they are valid with.
  static const Duration f89 = Duration(milliseconds: 840);

  /// 1728 ms. Ambient and brand motion, and the base period of a loop.
  static const Duration f144 = Duration(milliseconds: 1728);

  /// [step] repeated [n] times: the 2P and 4P periods of an ambient loop,
  /// written `calc(var(--time-f144) * 2)` on the web.
  static Duration times(Duration step, int n) => step * n;
}

/// Astr curves: the orbit curves and the springs of the Time page, mirrored
/// from `--ease-orbit-*` and `--ease-spring*` in `scale.css`.
///
/// Arriving uses [orbitOut], leaving or ending uses [orbitIn], a move that
/// stays on screen uses [orbitInOut]. A one-time tap or return may use
/// [spring] or [springSoft]. [linear] is only for the Mag-stepped fade and for
/// a continuous spin. The control points and samples are the fit of the Kepler
/// equation and of the damped oscillator in `content/data/time-fit.json`.
abstract final class AstrCurves {
  /// Leaving or ending: slow first, fast at the end. `--ease-orbit-in`.
  static const Cubic orbitIn = Cubic(0.358, 0, 0.667, 0.484);

  /// Arriving: fast first, settling at the end. `--ease-orbit-out`.
  static const Cubic orbitOut = Cubic(0.325, 0.519, 0.637, 1);

  /// A move that stays on screen: slow, fast, slow. `--ease-orbit-in-out`.
  static const Cubic orbitInOut = Cubic(0.357, 0, 0.629, 1);

  /// The bouncy spring (damping ratio 0.2), overshooting by 27.3 percent.
  /// Valid only with [AstrTime.f89], the horizon the 101 samples were taken
  /// over. `--ease-spring`.
  static const Curve spring = AstrSpringCurve(_springSamples);

  /// The soft spring (damping ratio 0.382), overshooting by 8.45 percent.
  /// Valid only with [AstrTime.f89], the horizon the 100 samples were taken
  /// over. `--ease-spring-soft`.
  static const Curve springSoft = AstrSpringCurve(_springSoftSamples);

  /// No easing. Only for the Mag-stepped fade and for a continuous spin.
  static const Curve linear = Curves.linear;

  static const List<double> _springSamples = <double>[
    0, 0.0081, 0.0312, 0.0675, 0.1153, 0.1727, 0.2378, 0.3089, 0.3843, 0.4624,
    0.5418, 0.6209, 0.6986, 0.7739, 0.8456, 0.913, 0.9755, 1.0325, 1.0836, 1.1286,
    1.1673, 1.1997, 1.2258, 1.246, 1.2603, 1.2691, 1.2728, 1.2718, 1.2666, 1.2576,
    1.2454, 1.2304, 1.2132, 1.1942, 1.1739, 1.1527, 1.1311, 1.1095, 1.0881, 1.0674,
    1.0475, 1.0287, 1.0113, 0.9953, 0.9809, 0.9681, 0.9571, 0.9478, 0.9402, 0.9342,
    0.9299, 0.9271, 0.9257, 0.9256, 0.9267, 0.9289, 0.932, 0.9359, 0.9404, 0.9455,
    0.951, 0.9567, 0.9626, 0.9685, 0.9743, 0.9801, 0.9856, 0.9908, 0.9956, 1.0001,
    1.0042, 1.0078, 1.0109, 1.0136, 1.0158, 1.0175, 1.0188, 1.0197, 1.0202, 1.0203,
    1.0201, 1.0196, 1.0188, 1.0178, 1.0166, 1.0153, 1.0138, 1.0123, 1.0107, 1.0091,
    1.0074, 1.0059, 1.0044, 1.0029, 1.0016, 1.0003, 0.9992, 0.9981, 0.9972, 0.9965,
    1,
  ];

  static const List<double> _springSoftSamples = <double>[
    0, 0.0081, 0.0306, 0.065, 0.109, 0.1604, 0.2174, 0.2783, 0.3414, 0.4054,
    0.4693, 0.532, 0.5927, 0.6508, 0.7057, 0.7571, 0.8046, 0.8481, 0.8875, 0.9228,
    0.9541, 0.9814, 1.0049, 1.0249, 1.0415, 1.0549, 1.0655, 1.0735, 1.0791, 1.0826,
    1.0844, 1.0845, 1.0833, 1.0809, 1.0776, 1.0736, 1.0691, 1.0641, 1.0589, 1.0535,
    1.048, 1.0427, 1.0374, 1.0324, 1.0276, 1.023, 1.0188, 1.015, 1.0114, 1.0082,
    1.0054, 1.0029, 1.0007, 0.9988, 0.9973, 0.996, 0.995, 0.9942, 0.9936, 0.9932,
    0.9929, 0.9928, 0.9929, 0.993, 0.9933, 0.9936, 0.9939, 0.9943, 0.9948, 0.9952,
    0.9957, 0.9961, 0.9966, 0.997, 0.9974, 0.9978, 0.9982, 0.9985, 0.9989, 0.9992,
    0.9994, 0.9996, 0.9998, 1, 1.0002, 1.0003, 1.0004, 1.0005, 1.0005, 1.0006,
    1.0006, 1.0006, 1.0006, 1.0006, 1.0006, 1.0006, 1.0005, 1.0005, 1.0005, 1,
  ];
}

/// A curve given by evenly spaced samples of 0 to 1, with a straight line
/// between neighbours. It plays back the same numbers as a CSS `linear()`
/// list, which places its points evenly when it gives no positions, so the
/// web and the app follow the same path. The first sample is 0 and the last 1.
class AstrSpringCurve extends Curve {
  /// A curve through [samples], the first at 0 and the last at 1.
  const AstrSpringCurve(this.samples);

  /// The sampled values, evenly spaced over 0 to 1.
  final List<double> samples;

  @override
  double transformInternal(double t) {
    final int last = samples.length - 1;
    final double position = t * last;
    final int index = position.floor().clamp(0, last - 1);
    final double fraction = position - index;
    return samples[index] + (samples[index + 1] - samples[index]) * fraction;
  }
}
