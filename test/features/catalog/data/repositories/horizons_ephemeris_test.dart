// What this tests: the reader for JPL Horizons' observer table and the rise, set and peak derived from it. The
// sample is the shape Horizons answered for C/2014 OE4 on 2026-12-27 (captured with one request), and the
// "no match" text is its answer for a designation it does not hold.
import 'dart:convert';
import 'dart:typed_data';

import 'package:astr/features/catalog/data/repositories/horizons_ephemeris.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _answer(String result) => Uint8List.fromList(utf8.encode(jsonEncode(<String, Object?>{
      'signature': <String, String>{'version': '1.2', 'source': 'NASA/JPL Horizons API'},
      'result': result,
    })));

const String _table = '''
*******************************************************************************
 Date__(UT)__HR:MN, , ,Azi_(a-app), Elev_(a-app),
*************************************************
\$\$SOE
 2026-Dec-27 12:00,C, ,  85.203653,    32.122825,
 2026-Dec-27 12:30,N, ,  88.762828,    38.604788,
 2026-Dec-27 13:00,A, ,  92.635776,    45.095233,
\$\$EOE
*******************************************************************************
''';

void main() {
  group('the table', () {
    test('reads each row as a UTC time, an azimuth and an elevation', () {
      final HorizonsAnswer answer = parseHorizonsTable(_answer(_table));
      expect(answer.kind, HorizonsAnswerKind.table);
      expect(answer.rows, hasLength(3));
      expect(answer.rows.first.utc, DateTime.utc(2026, 12, 27, 12));
      expect(answer.rows.first.azimuthDegrees, closeTo(85.203653, 1e-9));
      expect(answer.rows.first.elevationDegrees, closeTo(32.122825, 1e-9));
      expect(answer.rows.last.utc, DateTime.utc(2026, 12, 27, 13));
    });

    test('a designation Horizons does not hold is not found, never an empty table', () {
      final HorizonsAnswer answer = parseHorizonsTable(_answer('Matching small-bodies: \n    No matches found.\n'));
      expect(answer.kind, HorizonsAnswerKind.notFound);
      expect(answer.rows, isEmpty);
    });

    test('a row that is not a date and two numbers makes the whole answer unreadable', () {
      expect(parseHorizonsTable(_answer('\$\$SOE\n 2026-Foo-27 12:00,C, ,85.2,32.1,\n\$\$EOE')).kind, HorizonsAnswerKind.unavailable);
      expect(parseHorizonsTable(_answer('\$\$SOE\n 2026-Dec-27 12:00,C, ,abc,32.1,\n\$\$EOE')).kind, HorizonsAnswerKind.unavailable);
      expect(parseHorizonsTable(_answer('\$\$SOE\n\$\$EOE')).kind, HorizonsAnswerKind.unavailable);
    });

    test('text that is not Horizons JSON is unreadable', () {
      expect(parseHorizonsTable(Uint8List.fromList(utf8.encode('not json'))).kind, HorizonsAnswerKind.unavailable);
      expect(parseHorizonsTable(Uint8List.fromList(utf8.encode('[]'))).kind, HorizonsAnswerKind.unavailable);
    });
  });

  group('the day', () {
    HorizonsRow row(int hour, double elevation) => HorizonsRow(DateTime.utc(2026, 12, 27, hour), 0, elevation);

    test('places a rise and a set between the rows that straddle the horizon, and the peak at the highest row', () {
      final HorizonsDay day = deriveHorizonsDay(<HorizonsRow>[
        row(0, -20),
        row(2, 10), // rises about 1.4 h in, so the crossing lies between 0 and 2 h
        row(4, 40),
        row(6, 10),
        row(8, -20),
      ]);
      expect(day.rises, hasLength(1));
      expect(day.sets, hasLength(1));
      expect(day.rises.single.isAfter(DateTime.utc(2026, 12, 27, 0)) && day.rises.single.isBefore(DateTime.utc(2026, 12, 27, 2)), isTrue);
      expect(day.sets.single.isAfter(DateTime.utc(2026, 12, 27, 6)) && day.sets.single.isBefore(DateTime.utc(2026, 12, 27, 8)), isTrue);
      expect(day.peakUtc, DateTime.utc(2026, 12, 27, 4));
      expect(day.wholeDay, isNull);
    });

    test('an object that never crosses is above or below the horizon the whole day', () {
      expect(deriveHorizonsDay(<HorizonsRow>[row(0, 20), row(6, 30), row(12, 25)]).wholeDay, 'above');
      expect(deriveHorizonsDay(<HorizonsRow>[row(0, -20), row(6, -30), row(12, -25)]).wholeDay, 'below');
    });
  });
}
