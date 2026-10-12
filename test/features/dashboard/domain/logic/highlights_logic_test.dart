// HighlightsLogic: tonight's peaks in the dark span and the naked-eye ranking.
// Thresholds are proposals (website: Highlights feed).
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/dashboard/domain/entities/tonight_highlights.dart';
import 'package:astr/features/dashboard/domain/logic/highlights_logic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final List<DateTime> tTimes = <DateTime>[for (int i = 0; i < 6; i++) DateTime.utc(2026, 10, 12, 18).add(Duration(hours: i))];
  // Twilight at the first sample, then dark.
  const List<double> tSun = <double>[-3, -8, -20, -30, -20, -8];

  group('darkSamples', () {
    test('keeps the samples with the Sun below -6 degrees', () {
      expect(HighlightsLogic.darkSamples(tSun), <int>[1, 2, 3, 4, 5]);
    });
  });

  group('peaks', () {
    test('picks the highest dark sample, not a higher twilight one', () {
      final Map<CelestialBody, ({DateTime time, double altitude})> peaks = HighlightsLogic.peaks(
        times: tTimes,
        sunAltitudes: tSun,
        altitudes: <CelestialBody, List<double>>{CelestialBody.venus: <double>[40, 30, 20, 10, 0, -10]},
      );
      expect(peaks[CelestialBody.venus]!.altitude, 30);
      expect(peaks[CelestialBody.venus]!.time, tTimes[1]);
    });

    test('drops a body that never reaches 10 degrees in the dark', () {
      final Map<CelestialBody, ({DateTime time, double altitude})> peaks = HighlightsLogic.peaks(
        times: tTimes,
        sunAltitudes: tSun,
        altitudes: <CelestialBody, List<double>>{CelestialBody.mars: <double>[50, 9, 5, 2, 0, -5]},
      );
      expect(peaks, isEmpty);
    });

    test('a sky that never gets dark gives no peaks', () {
      final Map<CelestialBody, ({DateTime time, double altitude})> peaks = HighlightsLogic.peaks(
        times: tTimes,
        sunAltitudes: const <double>[-1, -2, -3, -4, -5, -4],
        altitudes: <CelestialBody, List<double>>{CelestialBody.jupiter: <double>[60, 60, 60, 60, 60, 60]},
      );
      expect(peaks, isEmpty);
    });
  });

  group('rank', () {
    TonightHighlight h(CelestialBody body, double magnitude) =>
        TonightHighlight(body: body, time: tTimes.first, altitude: 30, magnitude: magnitude);

    test('brightest first, at most three, naked-eye only', () {
      final List<TonightHighlight> ranked = HighlightsLogic.rank(<TonightHighlight>[
        h(CelestialBody.saturn, 0.6),
        h(CelestialBody.neptune, 7.8),
        h(CelestialBody.venus, -4.2),
        h(CelestialBody.mars, 1.1),
        h(CelestialBody.jupiter, -2.4),
      ]);
      expect(ranked.map((TonightHighlight x) => x.body),
          <CelestialBody>[CelestialBody.venus, CelestialBody.jupiter, CelestialBody.saturn]);
    });

    test('nothing bright enough gives an empty list', () {
      expect(HighlightsLogic.rank(<TonightHighlight>[h(CelestialBody.neptune, 7.8)]), isEmpty);
    });
  });
}
