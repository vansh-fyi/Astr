import '../../../astronomy/domain/entities/celestial_body.dart';
import '../entities/tonight_highlights.dart';

/// Chooses tonight's highlights from sampled altitudes (website: Highlights
/// feed, Graphs). The thresholds are proposals for owner review.
abstract final class HighlightsLogic {
  /// The Sun must be this far below the horizon: nautical twilight, when the
  /// Moon and the bright planets stand out.
  static const double darkSunAltitude = -6;

  /// An object must climb at least this high in the dark span.
  static const double minAltitude = 10;

  /// Fainter than this is not a naked-eye highlight.
  static const double faintestMagnitude = 6;

  static const int maxItems = 3;

  /// The bodies considered: the Moon and the planets, never the Sun.
  static const List<CelestialBody> candidates = <CelestialBody>[
    CelestialBody.moon,
    CelestialBody.mercury,
    CelestialBody.venus,
    CelestialBody.mars,
    CelestialBody.jupiter,
    CelestialBody.saturn,
    CelestialBody.uranus,
    CelestialBody.neptune,
  ];

  /// Indices of the samples where the Sun is below [darkSunAltitude].
  static List<int> darkSamples(List<double> sunAltitudes) =>
      <int>[for (int i = 0; i < sunAltitudes.length; i++) if (sunAltitudes[i] < darkSunAltitude) i];

  /// Each body's highest dark sample, kept only when it reaches
  /// [minAltitude]. [altitudes] share the sample [times] of [sunAltitudes].
  static Map<CelestialBody, ({DateTime time, double altitude})> peaks({
    required List<DateTime> times,
    required List<double> sunAltitudes,
    required Map<CelestialBody, List<double>> altitudes,
  }) {
    final List<int> dark = darkSamples(sunAltitudes);
    final Map<CelestialBody, ({DateTime time, double altitude})> result =
        <CelestialBody, ({DateTime time, double altitude})>{};
    for (final MapEntry<CelestialBody, List<double>> entry in altitudes.entries) {
      int? best;
      for (final int i in dark) {
        if (best == null || entry.value[i] > entry.value[best]) best = i;
      }
      if (best != null && entry.value[best] >= minAltitude) {
        result[entry.key] = (time: times[best], altitude: entry.value[best]);
      }
    }
    return result;
  }

  /// Naked-eye objects only, brightest first, at most [maxItems].
  static List<TonightHighlight> rank(Iterable<TonightHighlight> found) =>
      (found.where((TonightHighlight h) => h.magnitude <= faintestMagnitude).toList()
            ..sort((TonightHighlight a, TonightHighlight b) => a.magnitude.compareTo(b.magnitude)))
          .take(maxItems)
          .toList();
}
