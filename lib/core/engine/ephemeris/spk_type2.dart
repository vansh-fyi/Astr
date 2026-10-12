import 'dart:typed_data';

/// Experimental SPK type-2 reader. Not connected to the application engine.
/// Inputs are TDB seconds from J2000, outputs geometric J2000 km and km/s.
/// No UTC conversion, light-time, aberration, Earth rotation or refraction.
/// Based on NAIF's DAF and SPK required reading; no Swiss implementation used.
class SpkType2 {
  /// Copies [bytes], so later changes by the caller cannot alter states.
  SpkType2(Uint8List bytes) : this._(ByteData.sublistView(Uint8List.fromList(bytes)));

  /// Reads [data] in place without copying. For bytes nobody can change, such
  /// as a bundled asset, so a 32 MB kernel is not held twice in memory.
  SpkType2.view(ByteData data) : this._(data);

  SpkType2._(this._data) {
    if (_data.lengthInBytes < 1024 || _text(0, 8).trim() != 'DAF/SPK') {
      throw const FormatException('Not a DAF/SPK file');
    }
    _endian = switch (_text(88, 8)) {
      'LTL-IEEE' => Endian.little,
      'BIG-IEEE' => Endian.big,
      _ => throw const FormatException('Unsupported DAF encoding'),
    };
    if (_int(8) != 2 || _int(12) != 6) {
      throw const FormatException('Unsupported SPK summary layout');
    }
    if (_text(699, 28) != 'FTPSTR:\r:\n:\r\n:\r\x00:\x81:\x10\xce:ENDFTP') {
      throw const FormatException('Missing or damaged DAF transfer marker');
    }
    final int free = _int(84);
    if (free < 1 || (free - 1) * 8 > _data.lengthInBytes) {
      throw const FormatException('Truncated DAF data');
    }
    final Set<int> visited = <int>{};
    int record = _int(76);
    int previous = 0;
    while (record != 0) {
      if (record < 2 || !visited.add(record)) {
        throw const FormatException('Invalid DAF summary chain');
      }
      final int base = (record - 1) * 1024;
      _bounds(base, 1024);
      final int next = _whole(_double(base));
      if (_whole(_double(base + 8)) != previous) {
        throw const FormatException('Broken DAF backward link');
      }
      final int count = _whole(_double(base + 16));
      if (count < 0 || count > 25) {
        throw const FormatException('Invalid DAF summary count');
      }
      for (int i = 0; i < count; i++) {
        final int offset = base + 24 + i * 40;
        final double start = _double(offset);
        final double end = _double(offset + 8);
        final int target = _int(offset + 16);
        final int centre = _int(offset + 20);
        final int frame = _int(offset + 24);
        final int type = _int(offset + 28);
        final int first = _int(offset + 32);
        final int last = _int(offset + 36);
        if (frame != 1 || type != 2) {
          throw UnsupportedError('Only J2000 type-2 segments are supported');
        }
        if (start > end || first < 1 || last >= free || last - first < 4) {
          throw const FormatException('Invalid SPK descriptor');
        }
        final double initial = _word(last - 3);
        final double interval = _word(last - 2);
        final int size = _whole(_word(last - 1));
        final int records = _whole(_word(last));
        if (size < 5 ||
            (size - 2) % 3 != 0 ||
            records < 1 ||
            interval <= 0 ||
            records * size + 4 != last - first + 1 ||
            start < initial ||
            end > initial + records * interval) {
          throw const FormatException('Invalid type-2 directory');
        }
        _segments.add(_Segment(target, centre, start, end, first, initial,
            interval, size, records));
      }
      previous = record;
      record = next;
    }
    if (_segments.isEmpty || previous != _int(80)) {
      throw const FormatException('Empty or inconsistent SPK directory');
    }
  }

  final ByteData _data;
  late final Endian _endian;
  final List<_Segment> _segments = <_Segment>[];

  List<Map<String, Object>> get inventory => <Map<String, Object>>[
        for (final _Segment s in _segments)
          <String, Object>{
            'target': s.target,
            'centre': s.centre,
            'startTdbSeconds': s.start,
            'endTdbSeconds': s.end,
            'frame': 1,
            'type': 2,
            'recordSeconds': s.interval
          },
      ];

  /// Exact NAIF identities. No implicit barycentre-to-planet substitution.
  List<double> state(int target, int observer, double tdbSeconds) {
    if (!tdbSeconds.isFinite) {
      throw ArgumentError.value(tdbSeconds, 'tdbSeconds');
    }
    final List<double> a = _barycentric(target, tdbSeconds, <int>{});
    final List<double> b = _barycentric(observer, tdbSeconds, <int>{});
    return List<double>.generate(6, (int i) => a[i] - b[i]);
  }

  List<double> _barycentric(int target, double time, Set<int> path) {
    if (target == 0) return List<double>.filled(6, 0);
    if (!path.add(target)) throw const FormatException('Cyclic SPK centres');
    _Segment? selected;
    // Within a loaded file, later segments have higher priority.
    for (final _Segment s in _segments.reversed) {
      if (s.target == target && time >= s.start && time <= s.end) {
        selected = s;
        break;
      }
    }
    if (selected == null) {
      throw SpkCoverageException(target, time);
    }
    final List<double> relative = _evaluate(selected, time);
    final List<double> centre = _barycentric(selected.centre, time, path);
    return List<double>.generate(6, (int i) => relative[i] + centre[i]);
  }

  List<double> _evaluate(_Segment s, double time) {
    int index = ((time - s.initial) / s.interval).floor();
    if (index == s.records && time == s.initial + s.records * s.interval) {
      index--; // Inclusive final coverage endpoint belongs to the last record.
    }
    if (index < 0 || index >= s.records) {
      throw const FormatException('SPK directory does not cover descriptor');
    }
    final int first = s.first + index * s.size;
    final double mid = _word(first);
    final double radius = _word(first + 1);
    if (radius <= 0 ||
        mid != s.initial + (index + 0.5) * s.interval ||
        radius != s.interval / 2) {
      throw const FormatException('Invalid type-2 interval');
    }
    final double t = (time - mid) / radius;
    if (t.abs() > 1) throw const FormatException('Outside polynomial interval');
    final int n = (s.size - 2) ~/ 3;
    final List<double> result = List<double>.filled(6, 0);
    for (int axis = 0; axis < 3; axis++) {
      double b1 = 0;
      double b2 = 0;
      double d1 = 0;
      double d2 = 0;
      for (int j = n - 1; j >= 1; j--) {
        final double b = 2 * t * b1 - b2 + _word(first + 2 + axis * n + j);
        final double d = 2 * b1 + 2 * t * d1 - d2;
        b2 = b1;
        b1 = b;
        d2 = d1;
        d1 = d;
      }
      result[axis] = t * b1 - b2 + _word(first + 2 + axis * n);
      result[axis + 3] = (b1 + t * d1 - d2) / radius;
    }
    if (result.any((double v) => !v.isFinite)) {
      throw const FormatException('Non-finite SPK state');
    }
    return result;
  }

  void _bounds(int offset, int count) {
    if (offset < 0 || offset + count > _data.lengthInBytes) {
      throw const FormatException('Truncated DAF record');
    }
  }

  String _text(int offset, int count) {
    _bounds(offset, count);
    return String.fromCharCodes(
        List<int>.generate(count, (int i) => _data.getUint8(offset + i)));
  }

  int _int(int offset) {
    _bounds(offset, 4);
    return _data.getInt32(offset, _endian);
  }

  double _double(int offset) {
    _bounds(offset, 8);
    final double v = _data.getFloat64(offset, _endian);
    if (!v.isFinite) throw const FormatException('Non-finite DAF value');
    return v;
  }

  double _word(int address) => _double((address - 1) * 8);
  int _whole(double value) {
    if (value != value.truncateToDouble()) {
      throw const FormatException('Non-integral DAF pointer');
    }
    return value.toInt();
  }
}

class _Segment {
  const _Segment(this.target, this.centre, this.start, this.end, this.first,
      this.initial, this.interval, this.size, this.records);
  final int target;
  final int centre;
  final int first;
  final int size;
  final int records;
  final double start;
  final double end;
  final double initial;
  final double interval;
}

/// An exact target or its centre chain lacks coverage at the requested instant.
class SpkCoverageException implements Exception {
  const SpkCoverageException(this.target, this.tdbSeconds);
  final int target;
  final double tdbSeconds;

  @override
  String toString() => 'No SPK coverage for target $target at TDB $tdbSeconds';
}
