// scan_refine.dart: the scan-and-refine helper every event finder reuses.
// Covers a known root to the stated tolerance, the 360 degree wrap, a span
// with no root, the iteration cap, an oversized span, a non-finite value and
// a known extremum. Each failure mode ends in a typed ScanFailure.
import 'package:astr/features/events/data/scan_refine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

T _right<T>(Either<ScanFailure, T> result) =>
    result.fold((ScanFailure f) => throw StateError(f.toString()), (T v) => v);

ScanFailure _left<T>(Either<ScanFailure, T> result) =>
    result.fold((ScanFailure f) => f, (T v) => throw StateError('Expected a failure, got $v'));

double _seconds(DateTime t, DateTime origin) => t.difference(origin).inMicroseconds / 1e6;

void main() {
  final DateTime origin = DateTime.utc(2026, 7, 15);
  // A root deliberately off every sample and every bisection midpoint.
  final DateTime root = origin.add(const Duration(hours: 31, minutes: 7, seconds: 13, milliseconds: 417));

  group('findRoots and refineRoot', () {
    test('recover a known root to the stated tolerance', () {
      double line(DateTime t) => _seconds(t, root);
      final List<RootBracket> brackets = _right(findRoots(
        quantity: line,
        from: origin,
        to: origin.add(const Duration(days: 3)),
        step: const Duration(hours: 6),
      ));
      expect(brackets, hasLength(1));
      expect(brackets.single.increasing, isTrue);
      expect(brackets.single.start.isBefore(root), isTrue);
      expect(brackets.single.end.isAfter(root), isTrue);
      final DateTime refined = _right(refineRoot(quantity: line, bracket: brackets.single, toleranceSeconds: 0.01));
      expect(refined.difference(root).inMicroseconds.abs(), lessThan(10000));
    });

    test('a falling crossing is flagged as not increasing', () {
      final List<RootBracket> brackets = _right(findRoots(
        quantity: (DateTime t) => -_seconds(t, root),
        from: origin,
        to: origin.add(const Duration(days: 3)),
        step: const Duration(hours: 6),
      ));
      expect(brackets.single.increasing, isFalse);
    });

    test('the target need not be zero', () {
      final List<RootBracket> brackets = _right(findRoots(
        quantity: (DateTime t) => 100 + _seconds(t, root) / 3600,
        from: origin,
        to: origin.add(const Duration(days: 3)),
        step: const Duration(hours: 6),
        target: 100,
      ));
      expect(brackets, hasLength(1));
    });

    test('a crossing exactly on a sample is reported once', () {
      final DateTime onSample = origin.add(const Duration(hours: 12));
      final List<RootBracket> brackets = _right(findRoots(
        quantity: (DateTime t) => _seconds(t, onSample),
        from: origin,
        to: origin.add(const Duration(days: 2)),
        step: const Duration(hours: 6),
      ));
      expect(brackets, hasLength(1));
    });

    test('the 360 degree wrap is one continuous passage and the plus or minus 180 jump is no root', () {
      // 12 degrees a day, 355 at the origin: through 0 (= 360) at about 10 hours
      // and again 30 days later, sweeping through 180 in between.
      double angle(DateTime t) => (355 + 12 * _seconds(t, origin) / 86400) % 360;
      final List<RootBracket> brackets = _right(findRoots(
        quantity: angle,
        from: origin,
        to: origin.add(const Duration(days: 40)),
        step: const Duration(hours: 6),
        wrap: true,
      ));
      expect(brackets, hasLength(2));
      expect(brackets.every((RootBracket b) => b.increasing), isTrue);
      final DateTime first = _right(refineRoot(quantity: angle, bracket: brackets.first, wrap: true, toleranceSeconds: 0.01));
      const double expectedSeconds = 5 / 12 * 86400;
      expect(_seconds(first, origin), closeTo(expectedSeconds, 0.05));
      final DateTime second = _right(refineRoot(quantity: angle, bracket: brackets.last, wrap: true, toleranceSeconds: 0.01));
      expect(_seconds(second, origin), closeTo(expectedSeconds + 30 * 86400, 0.05));
    });

    test('a non-zero wrapped target is found across the wrap', () {
      // Target 359 degrees; angle passes 359 about 4 hours after the origin... at 12 deg/day.
      double angle(DateTime t) => (355 + 12 * _seconds(t, origin) / 86400) % 360;
      final List<RootBracket> brackets = _right(findRoots(
        quantity: angle,
        from: origin,
        to: origin.add(const Duration(days: 2)),
        step: const Duration(hours: 6),
        target: 359,
        wrap: true,
      ));
      expect(brackets, hasLength(1));
      final DateTime refined =
          _right(refineRoot(quantity: angle, bracket: brackets.single, target: 359, wrap: true, toleranceSeconds: 0.01));
      expect(_seconds(refined, origin), closeTo(4 / 12 * 86400, 0.05));
    });

    test('a span with no root returns no interval', () {
      final List<RootBracket> brackets = _right(findRoots(
        quantity: (DateTime t) => 5,
        from: origin,
        to: origin.add(const Duration(days: 3)),
        step: const Duration(hours: 6),
      ));
      expect(brackets, isEmpty);
    });

    test('a bracket that does not straddle the target is refused', () {
      final ScanFailure failure = _left(refineRoot(
        quantity: (DateTime t) => 5,
        bracket: RootBracket(start: origin, end: origin.add(const Duration(hours: 6)), increasing: true),
      ));
      expect(failure.kind, ScanFailureKind.notBracketed);
    });

    test('the iteration cap ends a non-converging search with a typed failure', () {
      int calls = 0;
      final ScanFailure failure = _left(refineRoot(
        quantity: (DateTime t) {
          calls++;
          return _seconds(t, root);
        },
        bracket: RootBracket(start: origin, end: origin.add(const Duration(days: 3)), increasing: true),
        toleranceSeconds: 1e-9,
        maxIterations: 5,
      ));
      expect(failure.kind, ScanFailureKind.iterationLimit);
      expect(calls, lessThanOrEqualTo(2 + 5));
    });

    test('an oversized span is rejected before anything is scanned', () {
      int calls = 0;
      final ScanFailure failure = _left(findRoots(
        quantity: (DateTime t) {
          calls++;
          return 0;
        },
        from: origin,
        to: origin.add(const Duration(days: 3650)),
        step: const Duration(hours: 6),
      ));
      expect(failure.kind, ScanFailureKind.spanTooLong);
      expect(calls, 0);
      expect(
          _left(findRoots(
            quantity: (DateTime t) => 0,
            from: origin,
            to: origin.add(const Duration(days: 30)),
            step: const Duration(hours: 6),
            maxSteps: 100,
          )).kind,
          ScanFailureKind.spanTooLong);
    });

    test('a reversed span or a non-positive step is invalid', () {
      expect(
          _left(findRoots(quantity: (DateTime t) => 0, from: origin, to: origin, step: const Duration(hours: 1))).kind,
          ScanFailureKind.invalidSpan);
      expect(
          _left(findRoots(
                  quantity: (DateTime t) => 0, from: origin, to: origin.add(const Duration(days: 1)), step: Duration.zero))
              .kind,
          ScanFailureKind.invalidSpan);
    });

    test('a non-finite value gives the typed failure rather than a wrong root', () {
      expect(
          _left(findRoots(
            quantity: (DateTime t) => t.isAfter(root) ? double.nan : _seconds(t, root),
            from: origin,
            to: origin.add(const Duration(days: 3)),
            step: const Duration(hours: 6),
          )).kind,
          ScanFailureKind.nonFinite);
      expect(
          _left(refineRoot(
            // The first bisection midpoint is the root itself, inside the bad window.
            quantity: (DateTime t) => _seconds(t, root).abs() < 60 ? double.infinity : _seconds(t, root),
            bracket: RootBracket(
                start: root.subtract(const Duration(hours: 3)), end: root.add(const Duration(hours: 3)), increasing: true),
          )).kind,
          ScanFailureKind.nonFinite);
    });
  });

  group('refineExtremum', () {
    final DateTime peak = origin.add(const Duration(hours: 2, minutes: 41, seconds: 9, milliseconds: 250));

    test('finds a known maximum', () {
      final Extremum found = _right(refineExtremum(
        quantity: (DateTime t) => 47 - _seconds(t, peak).abs() * 0.001 - _seconds(t, peak) * _seconds(t, peak) * 1e-7,
        from: origin,
        to: origin.add(const Duration(hours: 6)),
        toleranceSeconds: 0.05,
      ));
      expect(_seconds(found.time, peak).abs(), lessThan(0.2));
      expect(found.value, closeTo(47, 1e-3));
    });

    test('finds a known minimum', () {
      final Extremum found = _right(refineExtremum(
        quantity: (DateTime t) => 3 + _seconds(t, peak).abs() * 0.001,
        from: origin,
        to: origin.add(const Duration(hours: 6)),
        maximize: false,
        toleranceSeconds: 0.05,
      ));
      expect(_seconds(found.time, peak).abs(), lessThan(0.2));
    });

    test('the iteration cap ends a non-converging search with a typed failure', () {
      final ScanFailure failure = _left(refineExtremum(
        quantity: (DateTime t) => -_seconds(t, peak).abs(),
        from: origin,
        to: origin.add(const Duration(hours: 6)),
        toleranceSeconds: 1e-9,
        maxIterations: 4,
      ));
      expect(failure.kind, ScanFailureKind.iterationLimit);
    });

    test('a non-finite value gives the typed failure', () {
      expect(
          _left(refineExtremum(
            quantity: (DateTime t) => double.nan,
            from: origin,
            to: origin.add(const Duration(hours: 6)),
          )).kind,
          ScanFailureKind.nonFinite);
    });

    test('a reversed span is invalid', () {
      expect(_left(refineExtremum(quantity: (DateTime t) => 0, from: origin, to: origin)).kind, ScanFailureKind.invalidSpan);
    });
  });

  group('wrapDegrees', () {
    test('folds into (-180, 180]', () {
      expect(wrapDegrees(359), closeTo(-1, 1e-12));
      expect(wrapDegrees(-359), closeTo(1, 1e-12));
      expect(wrapDegrees(180), 180);
      expect(wrapDegrees(-180), 180);
      expect(wrapDegrees(720.5), closeTo(0.5, 1e-12));
    });
  });
}
