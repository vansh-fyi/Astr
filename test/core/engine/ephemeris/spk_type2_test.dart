import 'dart:typed_data';

import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:flutter_test/flutter_test.dart';

// Synthetic polynomials with analytic answers; no Swiss or external kernel.
Uint8List kernel(
    {Endian endian = Endian.little,
    int frame = 1,
    int type = 2,
    int centre = 0,
    bool duplicate = false}) {
  final Uint8List bytes = Uint8List(4096);
  final ByteData d = ByteData.sublistView(bytes);
  void text(int at, String value) =>
      bytes.setRange(at, at + value.length, value.codeUnits);
  void i(int at, int value) => d.setInt32(at, value, endian);
  void f(int at, double value) => d.setFloat64(at, value, endian);
  text(0, 'DAF/SPK ');
  text(88, endian == Endian.little ? 'LTL-IEEE' : 'BIG-IEEE');
  text(699, 'FTPSTR:\r:\n:\r\n:\r\x00:\x81:\x10\xce:ENDFTP');
  i(8, 2);
  i(12, 6);
  i(76, 2);
  i(80, 2);
  final int count = duplicate ? 2 : 1;
  i(84, 385 + count * 15);
  f(1024 + 16, count.toDouble());
  for (int segment = 0; segment < count; segment++) {
    final int summary = 1024 + 24 + segment * 40;
    final int first = 385 + segment * 15;
    f(summary, -10);
    f(summary + 8, 10);
    i(summary + 16, 10);
    i(summary + 20, centre);
    i(summary + 24, frame);
    i(summary + 28, type);
    i(summary + 32, first);
    i(summary + 36, first + 14);
    final List<double> words = <double>[
      0,
      10,
      1 + segment * 10.0,
      2,
      3,
      4,
      5,
      0,
      6,
      0,
      0,
      -10,
      20,
      11,
      1,
    ];
    for (int j = 0; j < words.length; j++) {
      f((first - 1 + j) * 8, words[j]);
    }
  }
  return bytes;
}

void main() {
  for (final Endian endian in <Endian>[Endian.little, Endian.big]) {
    test('analytic polynomial and derivative in $endian', () {
      final SpkType2 reader = SpkType2(kernel(endian: endian));
      expect(reader.state(10, 0, 5), <double>[0.5, 6.5, 6, 0.8, 0.5, 0]);
      expect(reader.state(0, 10, 5), <double>[-0.5, -6.5, -6, -0.8, -0.5, 0]);
      expect(reader.state(10, 10, 5), List<double>.filled(6, 0));
    });
  }
  test('coverage endpoints included; out-of-range and missing bodies rejected',
      () {
    final SpkType2 reader = SpkType2(kernel());
    expect(reader.state(10, 0, -10)[0], 2);
    expect(reader.state(10, 0, 10)[0], 6);
    expect(() => reader.state(10, 0, 10.001),
        throwsA(isA<SpkCoverageException>()));
    expect(() => reader.state(10, 0, -10.001),
        throwsA(isA<SpkCoverageException>()));
    expect(() => reader.state(599, 0, 0), throwsA(isA<SpkCoverageException>()));
    expect(() => reader.state(10, 0, double.nan), throwsArgumentError);
  });
  test('later segment wins on overlap', () {
    expect(SpkType2(kernel(duplicate: true)).state(10, 0, 5)[0], 10.5);
  });
  test('missing and cyclic centre chains fail', () {
    expect(() => SpkType2(kernel(centre: 399)).state(10, 0, 0),
        throwsA(isA<SpkCoverageException>()));
    expect(() => SpkType2(kernel(centre: 10)).state(10, 0, 0),
        throwsFormatException);
  });
  test('unsupported frame and segment types fail at load', () {
    expect(() => SpkType2(kernel(frame: 2)), throwsUnsupportedError);
    expect(() => SpkType2(kernel(type: 3)), throwsUnsupportedError);
  });
  test('truncation, transfer corruption and bad directory fail', () {
    expect(() => SpkType2(Uint8List(100)), throwsFormatException);
    final Uint8List damaged = kernel()..[699] = 0;
    expect(() => SpkType2(damaged), throwsFormatException);
    final Uint8List short = Uint8List.sublistView(kernel(), 0, 3080);
    expect(() => SpkType2(short), throwsFormatException);
    final Uint8List malformed = kernel();
    ByteData.sublistView(malformed)
        .setFloat64((398 - 1) * 8, 10, Endian.little);
    expect(() => SpkType2(malformed), throwsFormatException);
  });
  test('summary cycle and non-finite coefficients fail', () {
    final Uint8List cyclic = kernel();
    ByteData.sublistView(cyclic).setFloat64(1024, 2, Endian.little);
    expect(() => SpkType2(cyclic), throwsFormatException);
    final Uint8List nan = kernel();
    ByteData.sublistView(nan).setFloat64(386 * 8, double.nan, Endian.little);
    expect(() => SpkType2(nan).state(10, 0, 0), throwsFormatException);
  });
  test('reader owns its buffer; caller mutation cannot change states', () {
    final Uint8List bytes = kernel();
    final SpkType2 reader = SpkType2(bytes);
    bytes.fillRange(0, bytes.length, 0);
    expect(reader.state(10, 0, 5)[0], 0.5);
  });

  test('a view reads the same states as the owning reader without copying', () {
    final Uint8List bytes = kernel();
    final SpkType2 owned = SpkType2(bytes);
    final SpkType2 view = SpkType2.view(ByteData.sublistView(bytes));
    for (final double t in <double>[-10, -3.5, 0, 7.25, 10]) {
      expect(view.state(10, 0, t), owned.state(10, 0, t));
    }
  });
}
