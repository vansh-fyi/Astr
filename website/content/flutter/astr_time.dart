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
/// Arriving uses [orbitOut], leaving or ending uses `orbitIn`, a move that
/// stays on screen uses `orbitInOut`. The control points are the fit of the
/// Kepler equation in `content/data/time-fit.json`.
abstract final class AstrCurves {
  /// Arriving: fast first, settling at the end. `--ease-orbit-out`.
  static const Cubic orbitOut = Cubic(0.325, 0.519, 0.637, 1);
}
