// Declared event coverage (D-01, D-02, D-18, 19-04): a source declares the
// types and span it answers; a query outside them is never an empty list.
import 'package:astr/features/events/domain/entities/event_coverage.dart';
import 'package:astr/features/events/domain/entities/event_type.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final EventCoverage coverage = EventCoverage(
    types: <EventType>{EventType.moonPhase, EventType.equinox},
    startUtc: DateTime.utc(2026),
    endUtc: DateTime.utc(2028),
  );

  group('EventCoverage.check', () {
    test('a span inside the declared range is supported', () {
      expect(coverage.check(DateTime.utc(2026, 5), DateTime.utc(2026, 6)),
          EventCoverageCheck.supported);
    });

    test(
        'the span may touch both declared ends (start inclusive, end '
        'exclusive)', () {
      expect(coverage.check(DateTime.utc(2026), DateTime.utc(2028)),
          EventCoverageCheck.supported);
    });

    test('a span straddling the end is dateUnsupported', () {
      expect(coverage.check(DateTime.utc(2027, 12), DateTime.utc(2028, 1, 2)),
          EventCoverageCheck.dateUnsupported);
    });

    test('a span straddling the start is dateUnsupported', () {
      expect(coverage.check(DateTime.utc(2025, 12), DateTime.utc(2026, 1, 2)),
          EventCoverageCheck.dateUnsupported);
    });

    test('a span wholly outside the range is dateUnsupported', () {
      expect(coverage.check(DateTime.utc(2040), DateTime.utc(2040, 2)),
          EventCoverageCheck.dateUnsupported);
      expect(coverage.check(DateTime.utc(2020), DateTime.utc(2020, 2)),
          EventCoverageCheck.dateUnsupported);
    });

    test('a queried type outside the declared set is typeNotDeclared', () {
      expect(
        coverage.check(DateTime.utc(2026, 5), DateTime.utc(2026, 6),
            type: EventType.meteorShower),
        EventCoverageCheck.typeNotDeclared,
      );
    });

    test('a declared type inside the range is supported', () {
      expect(
        coverage.check(DateTime.utc(2026, 5), DateTime.utc(2026, 6),
            type: EventType.moonPhase),
        EventCoverageCheck.supported,
      );
    });

    test('an empty or reversed span is rejected', () {
      expect(() => coverage.check(DateTime.utc(2026, 5), DateTime.utc(2026, 5)),
          throwsArgumentError);
      expect(() => coverage.check(DateTime.utc(2026, 6), DateTime.utc(2026, 5)),
          throwsArgumentError);
    });
  });

  group('EventCoverage.supports', () {
    test('is true only for declared types', () {
      expect(coverage.supports(EventType.moonPhase), isTrue);
      expect(coverage.supports(EventType.equinox), isTrue);
      expect(coverage.supports(EventType.meteorShower), isFalse);
    });

    test('the declared set cannot be changed afterwards', () {
      final Set<EventType> declared = <EventType>{EventType.moonPhase};
      final EventCoverage sut = EventCoverage(
        types: declared,
        startUtc: DateTime.utc(2026),
        endUtc: DateTime.utc(2027),
      );
      declared.add(EventType.meteorShower);
      expect(sut.supports(EventType.meteorShower), isFalse);
      expect(
          () => sut.types.add(EventType.meteorShower), throwsUnsupportedError);
    });
  });

  group('EventType', () {
    test('D-18: EventType.values is exactly the nine D-02 names, in order', () {
      expect(
        EventType.values.map((EventType t) => t.name).toList(),
        <String>[
          'moonPhase',
          'conjunction',
          'meteorShower',
          'solarEclipse',
          'lunarEclipse',
          'opposition',
          'greatestElongation',
          'equinox',
          'solstice',
        ],
      );
    });
  });
}
