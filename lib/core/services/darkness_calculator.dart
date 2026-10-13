import 'dart:math';

/// Service for calculating the Darkness Quality metric (MPSAS).
///
/// Uses the David Lorenz Light Pollution Atlas formula for base darkness
/// and a heuristic model for Moon interference.
///
/// See `docs/calculations.md` for algorithm details.
class DarknessCalculator {
  /// Calculates the effective darkness in MPSAS (Magnitude Per Square Arcsecond).
  ///
  /// [baseMPSAS] The base sky brightness without moon interference (e.g., from Light Pollution Map).
  ///             Typical range: 17.0 (Bright City) to 22.0 (Dark Sky).
  /// [moonPhase] The current moon phase (0.0 = New, 1.0 = Full).
  /// [moonAltitude] The moon's altitude in degrees (-90.0 to +90.0).
  ///
  /// Returns a [double] representing the effective MPSAS.
  /// Lower values indicate brighter (worse) skies.
  double calculateDarkness({
    required double baseMPSAS,
    required double moonPhase,
    required double moonAltitude,
  }) {
    double moonPenalty = 0;

    if (moonAltitude > 0) {
      // Only penalize if moon is above horizon
      // Penalty scales with Phase (linear approx) and Altitude (sin approx)
      // A Full Moon (1.0) at Zenith (90°) gives max penalty (4.0)

      // Convert altitude to radians for sin calculation
      final double altitudeRadians = moonAltitude * (pi / 180.0);
      final double altitudeFactor = sin(altitudeRadians); // 0.0 to 1.0

      // Ensure altitude factor is not negative (though check > 0 handles this)
      final double effectiveAltitudeFactor =
          altitudeFactor < 0 ? 0 : altitudeFactor;

      moonPenalty = 4.0 * moonPhase * effectiveAltitudeFactor;
    }

    return baseMPSAS - moonPenalty;
  }

  /// Labels only; colour is the interface's job (design system).
  String getDarknessLabel(double mpsas) {
    if (mpsas >= 21.5) return 'Excellent';
    if (mpsas >= 21.0) return 'Good';
    if (mpsas >= 20.0) return 'Fair';
    if (mpsas >= 19.0) return 'Poor';
    return 'Very Poor';
  }
}
