import 'dart:math' as math;

import 'spk_type2.dart';

/// Reception geometry corrected for converged Newtonian one-way light time.
/// No stellar aberration, gravitational deflection, refraction or Earth rotation.
/// This must not be labelled a complete apparent/topocentric sky position.
class ReceptionPosition {
  const ReceptionPosition(
      {required this.j2000Km, required this.lightTimeSeconds});
  final List<double> j2000Km;
  final double lightTimeSeconds;
}

ReceptionPosition lightTimeCorrectedPosition({
  required SpkType2 kernel,
  required int target,
  required int observer,
  required double receptionTdbSeconds,
}) {
  final List<double> observerState =
      kernel.state(observer, 0, receptionTdbSeconds);
  double delay = 0;
  for (int iteration = 0; iteration < 10; iteration++) {
    final List<double> targetState =
        kernel.state(target, 0, receptionTdbSeconds - delay);
    final List<double> relative =
        List<double>.generate(3, (int i) => targetState[i] - observerState[i]);
    final double nextDelay = math.sqrt(
            relative.fold<double>(0, (double sum, double v) => sum + v * v)) /
        299792.458;
    if ((nextDelay - delay).abs() <= 1e-9) {
      return ReceptionPosition(
          j2000Km: List<double>.unmodifiable(relative),
          lightTimeSeconds: nextDelay);
    }
    delay = nextDelay;
  }
  throw StateError('Light-time iteration did not converge');
}
