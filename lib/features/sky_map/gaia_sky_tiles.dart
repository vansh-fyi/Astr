import 'dart:convert';
import 'dart:math' as math;

import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;

import 'sky_catalogue.dart';
import 'sky_geometry.dart';

/// Bounded Gaia DR3 viewport lookup. Credit: ESA/Gaia/DPAC.
class GaiaSkyTiles {
  GaiaSkyTiles({http.Client? client}) : _client = client ?? http.Client();

  static const int order = 6;
  static const double activationFov = 2 * degrees;
  static const int rowLimit = 430;
  static const String _box = 'skyGaiaDr3G115To155V1';
  final http.Client _client;
  Future<Box<String>>? _store;

  Future<List<SkyStar>> load(int tile, DateTime utc) async {
    final String key = '$tile';
    Box<String>? cache;
    if (Hive.isBoxOpen('prefs')) {
      try {
        cache = await (_store ??= Hive.openBox<String>(_box));
        // Hive reports box storage failures as HiveError.
        // ignore: avoid_catching_errors
      } on HiveError {
        _store = null;
      }
    }
    if (cache?.get(key) case final String saved) {
      try {
        return decode(saved, utc);
      } on FormatException {
        // A successful refresh below replaces unreadable cached data.
      }
    }

    final BigInt width = BigInt.one << (59 - 2 * order);
    final BigInt lower = BigInt.from(tile) * width;
    final Uri uri =
        Uri.https('gea.esac.esa.int', '/tap-server/tap/sync', <String, String>{
      'REQUEST': 'doQuery',
      'LANG': 'ADQL',
      'FORMAT': 'csv',
      'QUERY':
          'SELECT TOP $rowLimit source_id, ra, dec, phot_g_mean_mag, pmra, pmdec '
              'FROM gaiadr3.gaia_source WHERE source_id >= $lower '
              'AND source_id < ${lower + width} AND phot_g_mean_mag BETWEEN 11.5 AND 15.5 '
              'ORDER BY phot_g_mean_mag ASC, source_id ASC',
    });
    final http.Response response =
        await _client.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw const FormatException('Gaia tile unavailable');
    }
    final List<SkyStar> stars = decode(response.body, utc);
    if (cache != null) {
      try {
        await cache.put(key, response.body);
        while (cache.length > 128) {
          await cache.delete(cache.keys.first);
        }
        // Hive reports box storage failures as HiveError.
        // ignore: avoid_catching_errors
      } on HiveError {
        // Keep the fetched tile in memory if persistent storage is unavailable.
      }
    }
    return stars;
  }

  static List<SkyStar> decode(String csv, DateTime utc) {
    final List<String> rows = const LineSplitter().convert(csv.trim());
    if (rows.isEmpty ||
        rows.first.replaceAll('"', '').replaceAll(' ', '') !=
            'source_id,ra,dec,phot_g_mean_mag,pmra,pmdec') {
      throw const FormatException('Invalid Gaia tile header');
    }
    final double years = -16 +
        utc.difference(DateTime.utc(2000, 1, 1, 12)).inSeconds /
            (365.25 * 86400);
    final List<SkyStar> result = <SkyStar>[];
    for (final String row in rows.skip(1)) {
      final List<String> columns = row.split(',');
      if (columns.length != 6) throw const FormatException('Invalid Gaia row');
      final String id = columns[0];
      final double ra = double.parse(columns[1]) * degrees;
      final double dec = double.parse(columns[2]) * degrees;
      final double mag = double.parse(columns[3]);
      if ((BigInt.tryParse(id) ?? BigInt.zero) <= BigInt.zero ||
          !ra.isFinite ||
          !dec.isFinite ||
          dec.abs() > math.pi / 2 ||
          !mag.isFinite) {
        throw const FormatException('Invalid Gaia coordinates');
      }
      const double mas = degrees / 3600000;
      final SkyVector east = SkyVector(-math.sin(ra), math.cos(ra), 0);
      final SkyVector north = SkyVector(-math.cos(ra) * math.sin(dec),
          -math.sin(ra) * math.sin(dec), math.cos(dec));
      final double pmEast = double.tryParse(columns[4]) ?? 0;
      final double pmNorth = double.tryParse(columns[5]) ?? 0;
      final SkyVector direction = (SkyVector.radec(ra, dec) +
              east * (pmEast.isFinite ? pmEast * years * mas : 0) +
              north * (pmNorth.isFinite ? pmNorth * years * mas : 0))
          .normalized;
      result.add(SkyStar(0, mag, direction, 0.55, gaiaId: id));
    }
    return result;
  }

  /// Nested HEALPix indexes match the leading bits of a Gaia DR3 source ID.
  static int tileFor(SkyVector direction) {
    const int side = 1 << order;
    final double z = direction.z.clamp(-1.0, 1.0);
    final double absoluteZ = z.abs();
    final double longitude =
        (math.atan2(direction.y, direction.x) / (math.pi / 2)) % 4;
    final int face;
    final int x;
    final int y;
    if (absoluteZ <= 2 / 3) {
      final double a = side * (0.5 + longitude);
      final int p = (a - side * z * 0.75).floor();
      final int q = (a + side * z * 0.75).floor();
      final int i = p ~/ side;
      final int j = q ~/ side;
      face = i == j
          ? (i | 4)
          : i < j
              ? i
              : j + 8;
      x = q % side;
      y = side - p % side - 1;
    } else {
      final int quadrant = longitude.floor().clamp(0, 3);
      final double extent = side * math.sqrt(3 * (1 - absoluteZ));
      final int p =
          math.min(side - 1, ((longitude - quadrant) * extent).floor());
      final int q =
          math.min(side - 1, ((1 - longitude + quadrant) * extent).floor());
      face = z >= 0 ? quadrant : quadrant + 8;
      x = z >= 0 ? side - q - 1 : p;
      y = z >= 0 ? side - p - 1 : q;
    }
    int nested = 0;
    for (int bit = 0; bit < order; bit++) {
      nested |= ((x >> bit) & 1) << (bit * 2);
      nested |= ((y >> bit) & 1) << (bit * 2 + 1);
    }
    return face * side * side + nested;
  }

  void dispose() => _client.close();
}
