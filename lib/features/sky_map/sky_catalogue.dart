import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../../core/engine/ephemeris/earth_orientation.dart';
import 'sky_geometry.dart';

const String _assets = 'assets/sky_map/';

class SkyStar {
  const SkyStar(this.hip, this.magnitude, this.direction, this.colour,
      {this.gaiaId});
  final int hip;
  final String? gaiaId;
  String get designation => gaiaId == null ? 'HIP $hip' : 'Gaia DR3 $gaiaId';
  String get mapDesignation => gaiaId == null ? designation : 'DR3 $gaiaId';
  final double magnitude;
  final SkyVector direction;
  final double colour;
}

class SkyPattern {
  SkyPattern(Map<String, dynamic> json)
      : code = json['iau'] as String,
        name = ((json['common_name'] as Map<String, dynamic>)['native'] ??
            (json['common_name'] as Map<String, dynamic>)['english']) as String,
        lines = (json['lines'] as List<dynamic>).cast<List<dynamic>>(),
        image = json['image'] as Map<String, dynamic>?;

  final String code;
  final String name;
  final List<List<dynamic>> lines;
  final Map<String, dynamic>? image;

  SkyArtwork? artwork(Map<int, SkyStar> bright) {
    final Map<String, dynamic>? asset = image;
    if (asset == null) return null;
    final List<dynamic> anchors = asset['anchors'] as List<dynamic>;
    final List<dynamic> size = asset['size'] as List<dynamic>;
    final List<ui.Offset> points = <ui.Offset>[];
    final List<SkyVector> directions = <SkyVector>[];
    for (final Map<String, dynamic> anchor
        in anchors.cast<Map<String, dynamic>>()) {
      final SkyStar? star = bright[anchor['hip']];
      if (star == null) return null;
      final List<dynamic> pixel = anchor['pos'] as List<dynamic>;
      points.add(ui.Offset((pixel[0] as num) / (size[0] as num),
          (pixel[1] as num) / (size[1] as num)));
      directions.add(star.direction);
    }
    final ui.Offset a = points[1] - points[0];
    final ui.Offset b = points[2] - points[0];
    final double determinant = a.dx * b.dy - a.dy * b.dx;
    if (determinant.abs() < 1e-8) return null;
    final SkyVector u = ((directions[1] - directions[0]) * b.dy -
            (directions[2] - directions[0]) * a.dy) *
        (1 / determinant);
    final SkyVector v = ((directions[2] - directions[0]) * a.dx -
            (directions[1] - directions[0]) * b.dx) *
        (1 / determinant);
    final SkyVector origin =
        directions[0] - u * points[0].dx - v * points[0].dy;
    return SkyArtwork((asset['file'] as String).split('/').last, origin, u, v);
  }
}

class SkyArtwork {
  const SkyArtwork(this.file, this.origin, this.u, this.v);
  final String file;
  final SkyVector origin;
  final SkyVector u;
  final SkyVector v;
  SkyVector direction(double x, double y) =>
      (origin + u * x + v * y).normalized;
}

class SkyTile {
  const SkyTile(this.index, this.center, this.radius);
  final int index;
  final SkyVector center;
  final double radius;

  bool inView(SkyProjection view) =>
      view.camera.forward.dot(center) >=
      math.cos(math.min(math.pi, view.capRadius + radius));
}

class SkyCatalogue {
  SkyCatalogue(this.bright, this.tiles, this.patterns, this._names,
      this._boundaries, this._edges, this._years);

  static Future<SkyCatalogue> open(AssetBundle bundle, DateTime utc) async {
    final double years = 8.75 +
        utc.difference(DateTime.utc(2000, 1, 1, 12)).inSeconds /
            (365.25 * 86400);
    final List<SkyStar> bright =
        _decode(await bundle.load('${_assets}bright.bin'), years);
    final List<dynamic> tileJson =
        jsonDecode(await bundle.loadString('${_assets}tiles.json'))
            as List<dynamic>;
    final Map<String, dynamic> map =
        jsonDecode(await bundle.loadString('${_assets}constellations.json'))
            as Map<String, dynamic>;
    final Map<String, dynamic> names =
        jsonDecode(await bundle.loadString('${_assets}star_names.json'))
            as Map<String, dynamic>;
    final String boundaries =
        await bundle.loadString('${_assets}boundaries.dat');
    final Map<String, dynamic> edges =
        jsonDecode(await bundle.loadString('${_assets}edges.json'))
            as Map<String, dynamic>;
    final List<SkyPattern> patterns = (map['constellations'] as List<dynamic>)
        .map((dynamic row) => SkyPattern(row as Map<String, dynamic>))
        .toList();
    return SkyCatalogue(<int, SkyStar>{
      for (final SkyStar star in bright) star.hip: star
    }, <SkyTile>[
      for (final List<dynamic> row in tileJson.cast<List<dynamic>>())
        SkyTile(
            row[0] as int,
            SkyVector((row[1] as num).toDouble(), (row[2] as num).toDouble(),
                (row[3] as num).toDouble()),
            (row[4] as num).toDouble())
    ], <String, SkyPattern>{
      for (final SkyPattern p in patterns) p.code: p
    }, names.cast<String, List<dynamic>>(), _readBoundaries(boundaries), edges,
        years);
  }

  final Map<int, SkyStar> bright;
  final List<SkyTile> tiles;
  final Map<String, SkyPattern> patterns;
  final Map<String, List<dynamic>> _names;
  String? nameOf(SkyStar star) => _names[star.hip.toString()]?[0] as String?;
  String? articleOf(SkyStar star) => _names[star.hip.toString()]?[1] as String?;
  final List<({double from, double to, double dec, String code})> _boundaries;
  final Map<String, dynamic> _edges;
  final Map<String, List<(SkyVector, SkyVector)>> _edgeCache =
      <String, List<(SkyVector, SkyVector)>>{};

  List<(SkyVector, SkyVector)> edges(String code) =>
      _edgeCache.putIfAbsent(code, () {
        final List<dynamic> coordinates =
            _edges[code] as List<dynamic>? ?? <dynamic>[];
        return <(SkyVector, SkyVector)>[
          for (final List<dynamic> edge in coordinates.cast<List<dynamic>>())
            (
              _edgePoint(edge[0] as num, edge[1] as num),
              _edgePoint(edge[2] as num, edge[3] as num)
            ),
        ];
      });

  SkyVector _edgePoint(num hours, num dec) {
    final SkyVector point =
        SkyVector.radec(hours * 15 * degrees, dec * degrees);
    double axis(int n) =>
        _b1875[0][n] * point.x +
        _b1875[1][n] * point.y +
        _b1875[2][n] * point.z;
    return SkyVector(axis(0), axis(1), axis(2));
  }

  final double _years;
  static final Matrix3 _b1875 = _precession1875();

  static Matrix3 _precession1875() {
    final (double a, double b, double c, double d) =
        precessionAngles2006(2405889.25855, 0);
    return fukushimaWilliamsMatrix(a, b, c, d);
  }

  String? constellation(SkyVector direction) {
    double axis(int n) =>
        _b1875[n][0] * direction.x +
        _b1875[n][1] * direction.y +
        _b1875[n][2] * direction.z;
    final double ra = (math.atan2(axis(1), axis(0)) / (15 * degrees)) % 24;
    final double dec = math.asin(axis(2).clamp(-1.0, 1.0)) / degrees;
    for (final ({double from, double to, double dec, String code}) row
        in _boundaries) {
      if (dec >= row.dec && ra >= row.from && ra < row.to) return row.code;
    }
    return null;
  }

  Future<List<SkyStar>> loadTile(AssetBundle bundle, SkyTile tile) async =>
      _decode(await bundle.load('${_assets}tiles/${tile.index}.bin'), _years);

  Future<ui.Image> loadImage(AssetBundle bundle, String file) =>
      loadTexture(bundle, 'art/$file');

  static Future<ui.Image> loadTexture(AssetBundle bundle, String file) async {
    final ByteData data = await bundle.load('$_assets$file');
    final ui.Codec codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  static List<({double from, double to, double dec, String code})>
      _readBoundaries(String source) {
    return <({double from, double to, double dec, String code})>[
      for (final String line in const LineSplitter().convert(source))
        if (line.trim().isNotEmpty && !line.startsWith('#'))
          _boundary(line.trim().split(RegExp(r'\s+'))),
    ];
  }

  static ({double from, double to, double dec, String code}) _boundary(
          List<String> values) =>
      (
        from: double.parse(values[0]),
        to: double.parse(values[1]),
        dec: double.parse(values[2]),
        code: values[3]
      );

  static List<SkyStar> _decode(ByteData bytes, double years) {
    const int stride = 28;
    const double mas = degrees / 3600000;
    return <SkyStar>[
      for (int at = 0; at < bytes.lengthInBytes; at += stride)
        _star(bytes, at, years * mas)
    ];
  }

  static SkyStar _star(ByteData bytes, int at, double motionScale) {
    double value(int offset) => bytes.getFloat32(at + offset, Endian.little);
    final double ra = value(8);
    final double dec = value(12);
    // The catalogue's RA motion includes cos(declination).
    final SkyVector raTangent = SkyVector(-math.sin(ra), math.cos(ra), 0);
    final SkyVector decTangent = SkyVector(-math.cos(ra) * math.sin(dec),
        -math.sin(ra) * math.sin(dec), math.cos(dec));
    final SkyVector direction = (SkyVector.radec(ra, dec) +
            raTangent * (value(16) * motionScale) +
            decTangent * (value(20) * motionScale))
        .normalized;
    return SkyStar(
        bytes.getUint32(at, Endian.little), value(4), direction, value(24));
  }
}
