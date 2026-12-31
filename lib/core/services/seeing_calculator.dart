/// Estimates atmospheric seeing on the Pickering names (1 to 10) from forecast
/// weather.
///
/// The true Pickering scale is an observer's judgement of a star's diffraction
/// pattern through a telescope. This is a proxy, and its steps are a proposal,
/// not a measurement:
///
/// - Start at 10.
/// - Wind near the jet stream (250 hPa, about 10 km up), the usual cause of poor
///   seeing on a calm night: above 60 km/h 1 point, above 100 km/h 2, above
///   140 km/h 3, above 180 km/h 4.
/// - Wind at the ground (10 m): above 10 km/h 1 point, above 20 km/h 2, above
///   30 km/h 3.
/// - Temperature change over the last three hourly values: above 3 °C 1 point,
///   above 5 °C 2.
/// - Without the upper wind the score is at most 8, because Excellent cannot be
///   supported from ground weather alone.
library;

class SeeingCalculator {
  /// The most a score can be when the upper wind is not known ("Good").
  static const int groundOnlyCap = 8;

  /// The rising upper wind limits, in km/h; each one passed costs 1 point.
  static const List<double> upperWindLimits = <double>[60, 100, 140, 180];

  /// Returns the score (1 to 10) and its label: 9 to 10 Excellent, 7 to 8 Good,
  /// 5 to 6 Fair, 3 to 4 Poor, 1 to 2 Extremely Poor.
  ///
  /// [temperatures] are the hour's own and up to two hours before it, in °C;
  /// [windSpeed] and [upperWindSpeed] are the hour's, in km/h.
  (int, String) calculateSeeing({
    required List<double> temperatures,
    required double windSpeed,
    double? upperWindSpeed,
  }) {
    int score = 10 - _steps(windSpeed, const <double>[10, 20, 30]) - _steps(_change(temperatures), const <double>[3, 5]);
    if (upperWindSpeed == null) {
      if (score > groundOnlyCap) score = groundOnlyCap;
    } else {
      score -= _steps(upperWindSpeed, upperWindLimits);
    }
    score = score.clamp(1, 10);
    return (score, _label(score));
  }

  /// How many of the rising [limits] the [value] is above.
  static int _steps(double value, List<double> limits) => limits.where((double limit) => value > limit).length;

  /// The largest difference between the [temperatures]; none for fewer than two.
  static double _change(List<double> temperatures) {
    if (temperatures.length < 2) return 0;
    final List<double> sorted = <double>[...temperatures]..sort();
    return sorted.last - sorted.first;
  }

  static String _label(int score) {
    if (score >= 9) return 'Excellent';
    if (score >= 7) return 'Good';
    if (score >= 5) return 'Fair';
    if (score >= 3) return 'Poor';
    return 'Extremely Poor';
  }
}
