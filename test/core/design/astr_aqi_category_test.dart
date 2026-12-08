// AstrAqiCategory (UI-SPEC contract 2, D-01): the one owner of the US AQI band
// table, the labels, the tones and the standard's name, in the mirrored design
// system. The bands are AirNow's. The contrast group measures the words of a
// toned pill (the tone palette's 50 stop) over its fill (the tone's 400 stop at
// Mag.m4 over ink): at least 4.5 to 1, composited. A lower ratio is reported to
// the owner; no stop, opacity step or tone is changed to pass it.
import 'dart:math' as math;

import 'package:astr/core/design/astr_colors.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_opacity.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG relative luminance of an opaque colour.
double _luminance(Color c) {
  double lin(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
}

/// WCAG contrast ratio of two opaque colours.
double _contrast(Color a, Color b) {
  final double la = _luminance(a);
  final double lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  group('AstrAqiCategory.fromUsAqi', () {
    test('maps every band edge to its AirNow category', () {
      const Map<int, AstrAqiCategory> edges = <int, AstrAqiCategory>{
        0: AstrAqiCategory.good,
        50: AstrAqiCategory.good,
        51: AstrAqiCategory.moderate,
        100: AstrAqiCategory.moderate,
        101: AstrAqiCategory.sensitive,
        150: AstrAqiCategory.sensitive,
        151: AstrAqiCategory.unhealthy,
        200: AstrAqiCategory.unhealthy,
        201: AstrAqiCategory.veryUnhealthy,
        300: AstrAqiCategory.veryUnhealthy,
        301: AstrAqiCategory.hazardous,
        500: AstrAqiCategory.hazardous,
      };
      for (final MapEntry<int, AstrAqiCategory> edge in edges.entries) {
        expect(AstrAqiCategory.fromUsAqi(edge.key), edge.value, reason: '${edge.key}');
      }
    });

    test('a negative value is good', () {
      expect(AstrAqiCategory.fromUsAqi(-1), AstrAqiCategory.good);
      expect(AstrAqiCategory.fromUsAqi(-400), AstrAqiCategory.good);
    });

    test('a value above 500 stays hazardous', () {
      expect(AstrAqiCategory.fromUsAqi(501), AstrAqiCategory.hazardous);
      expect(AstrAqiCategory.fromUsAqi(9999), AstrAqiCategory.hazardous);
    });

    test('the categories are the six AirNow ones, in order', () {
      expect(AstrAqiCategory.values, <AstrAqiCategory>[
        AstrAqiCategory.good,
        AstrAqiCategory.moderate,
        AstrAqiCategory.sensitive,
        AstrAqiCategory.unhealthy,
        AstrAqiCategory.veryUnhealthy,
        AstrAqiCategory.hazardous,
      ]);
    });
  });

  group('AstrAqiCategory words and tones', () {
    test('the standard is named US AQI', () {
      expect(AstrAqiCategory.standard, 'US AQI');
    });

    test('the labels are the full AirNow names', () {
      expect(<String>[for (final AstrAqiCategory c in AstrAqiCategory.values) c.label], <String>[
        'Good',
        'Moderate',
        'Unhealthy for Sensitive Groups',
        'Unhealthy',
        'Very Unhealthy',
        'Hazardous',
      ]);
    });

    test('the tones are aurora green, sodium airglow twice and oxygen airglow three times', () {
      expect(<AstrTone>[for (final AstrAqiCategory c in AstrAqiCategory.values) c.tone], <AstrTone>[
        AstrTone.auroraGreen,
        AstrTone.sodiumAirglow,
        AstrTone.sodiumAirglow,
        AstrTone.oxygenAirglow,
        AstrTone.oxygenAirglow,
        AstrTone.oxygenAirglow,
      ]);
    });

    test('every category tone is one a toned pill accepts', () {
      for (final AstrAqiCategory c in AstrAqiCategory.values) {
        expect(() => AstrPill('US AQI 1', tone: c.tone), returnsNormally, reason: c.name);
      }
    });

    test('no two neighbouring bands share a label', () {
      for (int i = 1; i < AstrAqiCategory.values.length; i++) {
        expect(AstrAqiCategory.values[i].label, isNot(AstrAqiCategory.values[i - 1].label));
      }
    });
  });

  group('toned pill contrast (UI-SPEC: at least 4.5 to 1, composited)', () {
    final Map<AstrTone, Color> palette50 = <AstrTone, Color>{
      AstrTone.auroraGreen: AstrColors.auroraGreen[50]!,
      AstrTone.sodiumAirglow: AstrColors.sodiumAirglow[50]!,
      AstrTone.oxygenAirglow: AstrColors.oxygenAirglow[50]!,
    };

    /// The fill of a toned pill (the tone's 400 stop at Mag.m4) composited over
    /// the ink the glass sits over, as an opaque colour.
    Color fill(AstrTone tone) => Color.alphaBlend(tone.color.withValues(alpha: Mag.m4), AstrRoles.ink);

    for (final AstrTone tone in palette50.keys) {
      test('${tone.name}: palette 50 words over the tone fill over ink', () {
        final double ratio = _contrast(palette50[tone]!, fill(tone));
        // ignore: avoid_print
        print('contrast ${tone.name}: ${ratio.toStringAsFixed(2)} : 1');
        expect(ratio, greaterThanOrEqualTo(4.5), reason: '${tone.name} measured ${ratio.toStringAsFixed(2)} to 1');
      });
    }

    test('each tone stroke and fill stop is its 400 stop', () {
      for (final AstrTone tone in palette50.keys) {
        expect(tone.color, switch (tone) {
          AstrTone.auroraGreen => AstrColors.auroraGreen[400],
          AstrTone.sodiumAirglow => AstrColors.sodiumAirglow[400],
          _ => AstrColors.oxygenAirglow[400],
        });
      }
    });
  });
}
