// Tests the solar-flux input of D-22 and the "estimated" disclosure rule of D-36 (NSKY-03): the 30 day
// mean, the cycle table parser, the live / estimated / reference resolution and the boundary table of
// the rule. Pure domain code, no I/O: tables are built from synthetic JSON of the schema that the
// release-time builder writes, and no asset file is read.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/utils/astr_sky_model.dart';
import 'package:astr/features/dashboard/domain/entities/solar_cycle_table.dart';
import 'package:astr/features/dashboard/domain/entities/space_weather.dart';
import 'package:astr/features/dashboard/domain/logic/solar_flux_input.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// A table JSON of the builder's schema; [months] are `[month, f107]` pairs.
  String tableJson(List<List<Object>> months) => jsonEncode(<String, Object>{
        'issued': '2026-01',
        'sourceUrl': 'https://example.invalid/predicted-solar-cycle.json',
        'sourceSha256': 'a' * 64,
        'months': <Map<String, Object>>[
          for (final List<Object> m in months) <String, Object>{'month': m[0], 'f107': m[1]},
        ],
      });

  SolarCycleTable tableOf(List<List<Object>> months) => SolarCycleTable.parse(tableJson(months));

  SolarFlux30Day fluxOf(List<double> values) => SolarFlux30Day(<SolarFluxDay>[
        for (int i = 0; i < values.length; i++)
          SolarFluxDay(time: DateTime.utc(2026, 11, 1 + i, 20), sfu: values[i]),
      ]);

  SolarFluxInput inputOf(double f, SolarFluxProvenance p) => SolarFluxInput(f30: f, provenance: p);

  group('SolarFlux30Day', () {
    test('mean30 is the arithmetic mean of the daily values', () {
      final SolarFlux30Day flux = fluxOf(<double>[for (int i = 0; i < 30; i++) 100.0 + i]);
      expect(flux.mean30, closeTo(114.5, 1e-12));
    });

    test('fewer than 20 days is not constructible', () {
      expect(() => fluxOf(List<double>.filled(19, 120)), throwsArgumentError);
      expect(() => fluxOf(<double>[]), throwsArgumentError);
      expect(fluxOf(List<double>.filled(20, 120)).days, hasLength(20));
    });

    test('names its product and identifies it for provenance', () {
      expect(SolarFlux30Day.productId, 'noaa-swpc-10cm-flux-30-day');
      expect(fluxOf(List<double>.filled(30, 120)).id, SolarFlux30Day.productId);
    });
  });

  group('SolarCycleTable.parse', () {
    test('reads the builder schema and answers a month', () {
      final SolarCycleTable table = tableOf(<List<Object>>[
        <Object>['2026-11', 118.5],
        <Object>['2026-12', 120],
        <Object>['2027-01', 121.25],
      ]);
      expect(table.issued, '2026-01');
      expect(table.sourceSha256, 'a' * 64);
      expect(table.months, hasLength(3));
      expect(table.fluxForMonth(DateTime.utc(2026, 12, 12, 3)), 120);
      expect(table.fluxForMonth(DateTime.utc(2027, 1, 31, 23, 59)), 121.25);
    });

    test('a month outside the table is null, before and after', () {
      final SolarCycleTable table = tableOf(<List<Object>>[
        <Object>['2026-11', 118.5],
        <Object>['2026-12', 120],
      ]);
      expect(table.fluxForMonth(DateTime.utc(2026, 10, 31, 23)), isNull);
      expect(table.fluxForMonth(DateTime.utc(2027, 1, 1)), isNull);
    });

    test('an instant is read in UTC, not in the local zone', () {
      final SolarCycleTable table = tableOf(<List<Object>>[
        <Object>['2026-11', 118.5],
        <Object>['2026-12', 120],
      ]);
      // 2026-12-01 00:30 at UTC+2 is still November in UTC.
      final DateTime local = DateTime.parse('2026-12-01T00:30:00+02:00');
      expect(table.fluxForMonth(local), 118.5);
    });

    test('rejects unsorted months', () {
      expect(
        () => tableOf(<List<Object>>[<Object>['2026-12', 120], <Object>['2026-11', 118]]),
        throwsFormatException,
      );
    });

    test('rejects duplicate months', () {
      expect(
        () => tableOf(<List<Object>>[<Object>['2026-11', 118], <Object>['2026-11', 119]]),
        throwsFormatException,
      );
    });

    test('rejects a value outside 50 to 400', () {
      expect(() => tableOf(<List<Object>>[<Object>['2026-11', 49.9]]), throwsFormatException);
      expect(() => tableOf(<List<Object>>[<Object>['2026-11', 400.1]]), throwsFormatException);
      expect(tableOf(<List<Object>>[<Object>['2026-11', 50]]).months, hasLength(1));
      expect(tableOf(<List<Object>>[<Object>['2026-11', 400]]).months, hasLength(1));
    });

    test('rejects a malformed month, a non-numeric flux and a non-object body', () {
      expect(() => tableOf(<List<Object>>[<Object>['2026-13', 120]]), throwsFormatException);
      expect(() => tableOf(<List<Object>>[<Object>['2026-1', 120]]), throwsFormatException);
      expect(() => tableOf(<List<Object>>[<Object>['2026-11', '120']]), throwsFormatException);
      expect(() => SolarCycleTable.parse('[]'), throwsFormatException);
      expect(() => SolarCycleTable.parse('not json'), throwsFormatException);
    });

    test('an empty table parses and answers null for every month', () {
      final SolarCycleTable table = tableOf(<List<Object>>[]);
      expect(table.months, isEmpty);
      expect(table.fluxForMonth(DateTime.utc(2026, 12)), isNull);
    });
  });

  group('SolarFluxResolver.resolve', () {
    final DateTime now = DateTime.utc(2026, 12, 12, 21);
    final SolarCycleTable table = tableOf(<List<Object>>[
      <Object>['2026-11', 118.5],
      <Object>['2026-12', 120],
    ]);

    test('a usable live value is live and uses its 30 day mean', () {
      final SolarFlux30Day live = fluxOf(<double>[for (int i = 0; i < 30; i++) 100.0 + i]);
      final SolarFluxInput input = SolarFluxResolver.resolve(live: live, now: now, table: table);
      expect(input.provenance, SolarFluxProvenance.live);
      expect(input.f30, closeTo(114.5, 1e-12));
    });

    test('live wins over the table and works with no table', () {
      final SolarFlux30Day live = fluxOf(List<double>.filled(30, 140));
      expect(SolarFluxResolver.resolve(live: live, now: now).provenance, SolarFluxProvenance.live);
    });

    test('without live, the bundled table gives the value for the month, estimated', () {
      final SolarFluxInput input = SolarFluxResolver.resolve(now: now, table: table);
      expect(input.provenance, SolarFluxProvenance.estimated);
      expect(input.f30, 120);
    });

    test('a month past the last row falls to the reference', () {
      final SolarFluxInput input = SolarFluxResolver.resolve(now: DateTime.utc(2027, 1, 5), table: table);
      expect(input.provenance, SolarFluxProvenance.reference);
      expect(input.f30, AstrSkyModel.fRef);
    });

    test('an absent table gives the reference', () {
      final SolarFluxInput input = SolarFluxResolver.resolve(now: now);
      expect(input.provenance, SolarFluxProvenance.reference);
      expect(input.f30, AstrSkyModel.fRef);
    });

    test('an empty table gives the reference', () {
      final SolarFluxInput input = SolarFluxResolver.resolve(now: now, table: tableOf(<List<Object>>[]));
      expect(input.provenance, SolarFluxProvenance.reference);
      expect(input.f30, AstrSkyModel.fRef);
    });

    test('the flux is never null or zero for any combination', () {
      for (final SolarFlux30Day? live in <SolarFlux30Day?>[null, fluxOf(List<double>.filled(30, 90))]) {
        for (final SolarCycleTable? t in <SolarCycleTable?>[null, table, tableOf(<List<Object>>[])]) {
          final SolarFluxInput input = SolarFluxResolver.resolve(live: live, now: now, table: t);
          expect(input.f30, greaterThan(0));
          expect(input.f30.isFinite, isTrue);
        }
      }
    });

    test('the reference input is F_REF with reference provenance', () {
      expect(SolarFluxInput.reference.f30, AstrSkyModel.fRef);
      expect(SolarFluxInput.reference.provenance, SolarFluxProvenance.reference);
    });
  });

  group('the D-36 disclosure rule', () {
    // gamma * |F - F_REF| >= 0.13 mag, inclusive. The exact bounds are 129 -/+ 0.13 / 0.0028, that is
    // 82.57 and 175.43; the rounded 82.6 and 175.4 of the prose sit just inside the not-disclosed side.
    bool disclosable(double f, SolarFluxProvenance p) =>
        SolarFluxResolver.airglowDisclosable(inputOf(f, p));

    test('the resolvable magnitude is a proposal equal to natural_constants.resolvable_mag', () {
      final Map<String, dynamic> vectors =
          jsonDecode(File('test/fixtures/astr_sky_model.vectors.json').readAsStringSync()) as Map<String, dynamic>;
      final Map<String, dynamic> constants = vectors['natural_constants'] as Map<String, dynamic>;
      expect(SolarFluxResolver.airglowResolvableMag, (constants['resolvable_mag'] as num).toDouble());
      expect(SolarFluxResolver.airglowResolvableMag, 0.13);
    });

    test('estimated: disclosed at and beyond the exact bounds', () {
      expect(disclosable(82.5, SolarFluxProvenance.estimated), isTrue);
      expect(disclosable(82.57, SolarFluxProvenance.estimated), isTrue);
      expect(disclosable(175.43, SolarFluxProvenance.estimated), isTrue);
      expect(disclosable(175.5, SolarFluxProvenance.estimated), isTrue);
      expect(disclosable(60, SolarFluxProvenance.estimated), isTrue);
      expect(disclosable(250, SolarFluxProvenance.estimated), isTrue);
    });

    test('estimated: not disclosed just inside the bounds, including the rounded 82.6 and 175.4', () {
      expect(disclosable(82.6, SolarFluxProvenance.estimated), isFalse);
      expect(disclosable(82.7, SolarFluxProvenance.estimated), isFalse);
      expect(disclosable(175.3, SolarFluxProvenance.estimated), isFalse);
      expect(disclosable(175.4, SolarFluxProvenance.estimated), isFalse);
    });

    test('a live value is never disclosed as estimated', () {
      for (final double f in <double>[60, 82.5, 82.6, 82.7, 175.3, 175.4, 175.5, 250]) {
        expect(disclosable(f, SolarFluxProvenance.live), isFalse, reason: 'F = $f live');
      }
    });

    test('at the reference flux it is never disclosed, whatever the provenance', () {
      for (final SolarFluxProvenance p in SolarFluxProvenance.values) {
        expect(disclosable(AstrSkyModel.fRef, p), isFalse, reason: '$p');
      }
      expect(SolarFluxResolver.airglowDisclosable(SolarFluxInput.reference), isFalse);
    });

    test('the reference provenance follows the same rule as estimated', () {
      expect(disclosable(60, SolarFluxProvenance.reference), isTrue);
      expect(disclosable(129, SolarFluxProvenance.reference), isFalse);
    });
  });
}
