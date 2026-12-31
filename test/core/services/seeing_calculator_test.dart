import 'package:astr/core/services/seeing_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

/// Unit tests for [SeeingCalculator]: the ground wind, temperature change and
/// upper wind steps, and the cap when the upper wind is not known.
void main() {
  final SeeingCalculator calculator = SeeingCalculator();

  (int, String) seeing({List<double> t = const <double>[15, 15, 15], double wind = 5, double? upper = 40}) =>
      calculator.calculateSeeing(temperatures: t, windSpeed: wind, upperWindSpeed: upper);

  test('calm at the ground and aloft is Excellent', () => expect(seeing(), (10, 'Excellent')));

  test('a calm night under a strong jet stream is not Excellent', () {
    expect(seeing(upper: 60), (10, 'Excellent'));
    expect(seeing(upper: 61), (9, 'Excellent'));
    expect(seeing(upper: 101), (8, 'Good'));
    expect(seeing(upper: 141), (7, 'Good'));
    expect(seeing(upper: 181), (6, 'Fair'));
  });

  test('ground wind lowers the score in steps', () {
    expect(seeing(wind: 10).$1, 10);
    expect(seeing(wind: 11).$1, 9);
    expect(seeing(wind: 21).$1, 8);
    expect(seeing(wind: 31).$1, 7);
  });

  test('the temperature change over the window lowers the score, rising or falling', () {
    expect(seeing(t: <double>[15, 17, 18]).$1, 10);
    expect(seeing(t: <double>[15, 17, 19]).$1, 9);
    expect(seeing(t: <double>[21, 18, 15]).$1, 8);
  });

  test('the worst of every input is Extremely Poor', () {
    expect(seeing(t: <double>[10, 18, 25], wind: 45, upper: 250), (1, 'Extremely Poor'));
  });

  test('without the upper wind the score never reaches Excellent, and is still lowered', () {
    expect(seeing(upper: null), (8, 'Good'));
    expect(seeing(t: <double>[10, 18, 25], wind: 45, upper: null), (5, 'Fair'));
  });

  test('a single or missing temperature gives no change penalty', () {
    expect(seeing(t: <double>[15]).$1, 10);
    expect(seeing(t: <double>[]).$1, 10);
  });
}
