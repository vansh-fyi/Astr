// On-device capacity probe for the prototype catalogue core (plan 12-06, D-05, D-07).
//
// Owner-run only, on a physical phone, in a profile or release build. It
// downloads the prototype core from an https URL the owner supplies at run time,
// verifies its SHA-256, opens it read-only and times exact and prefix lookups.
// It prints exactly one line starting with `ASTR_CAPACITY_RESULT ` followed by
// JSON in the results schema that scripts/catalogue_capacity_check.py validates.
//
// There is deliberately no default URL: the harness never reaches an endpoint
// the owner did not name. Do not run it on a desktop, an emulator or a simulator
// and do not report any figure from such a run; the harness refuses to.
//
// Defines (all required):
//   ASTR_CORE_URL          https location of the prototype core (owner supplied)
//   ASTR_CORE_SHA256       expected SHA-256 of the core, lowercase hex
//   ASTR_DEVICE_DECLARED   JSON object the owner fills in: soc, ram_mb,
//                          storage_type, free_bytes, class, network {kind, note},
//                          thermal_battery

// The owner passes the URL and device facts as compile-time defines on purpose:
// nothing is compiled into the harness.
// ignore_for_file: do_not_use_environment
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

const String _coreUrl = String.fromEnvironment('ASTR_CORE_URL');
const String _coreSha256 = String.fromEnvironment('ASTR_CORE_SHA256');
const String _deviceDeclared = String.fromEnvironment('ASTR_DEVICE_DECLARED');

/// Shared recents limit (docs/data/catalogue-identity-vectors.json limits.recents_cap).
const int _recentsCapAssumed = 40;

/// Queries per pass.
const int _queryCount = 200;

/// Prefix stems are the first characters of the chosen alias keys.
const int _stemLength = 3;

/// Fields the owner must declare; none are guessed.
const List<String> _declaredFields = <String>[
  'soc',
  'ram_mb',
  'storage_type',
  'free_bytes',
  'class',
  'network',
  'thermal_battery',
];

Map<String, num> _percentiles(List<double> millis) {
  final List<double> sorted = List<double>.of(millis)..sort();
  double at(double q) {
    final int rank = (q * sorted.length).ceil().clamp(1, sorted.length);
    return sorted[rank - 1];
  }

  return <String, num>{'p50': at(0.5), 'p95': at(0.95), 'max': sorted.last};
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('catalogue capacity probe', () async {
    // 1. Refuse anything that is not a profile or release build on a phone.
    if (kDebugMode) {
      fail('Debug build refused: run with --profile or --release on a physical '
          'phone. Debug timings are never accepted.');
    }
    if (_coreUrl.isEmpty || Uri.tryParse(_coreUrl)?.scheme != 'https') {
      fail('ASTR_CORE_URL must be set to an https URL supplied by the owner '
          'with --dart-define. The harness has no built-in URL.');
    }
    if (_coreSha256.isEmpty) {
      fail('ASTR_CORE_SHA256 must be set; an unverified core is not measured.');
    }
    if (_deviceDeclared.isEmpty) {
      fail('ASTR_DEVICE_DECLARED must be a JSON object with: '
          '${_declaredFields.join(', ')}.');
    }
    final Object? declaredRaw = jsonDecode(_deviceDeclared);
    if (declaredRaw is! Map<String, dynamic>) {
      fail('ASTR_DEVICE_DECLARED must be a JSON object.');
    }
    final Map<String, dynamic> declared = declaredRaw;
    final List<String> missing = _declaredFields
        .where((String k) => declared[k] == null)
        .toList();
    if (missing.isNotEmpty) {
      fail('ASTR_DEVICE_DECLARED is missing: ${missing.join(', ')}.');
    }

    final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
    final String platform;
    final String model;
    final String osVersion;
    final bool isPhysical;
    if (Platform.isAndroid) {
      final AndroidDeviceInfo info = await deviceInfo.androidInfo;
      platform = 'android';
      model = '${info.manufacturer} ${info.model}';
      osVersion = 'Android ${info.version.release} (SDK ${info.version.sdkInt})';
      isPhysical = info.isPhysicalDevice;
    } else if (Platform.isIOS) {
      final IosDeviceInfo info = await deviceInfo.iosInfo;
      platform = 'ios';
      model = info.utsname.machine;
      osVersion = '${info.systemName} ${info.systemVersion}';
      isPhysical = info.isPhysicalDevice;
    } else {
      fail('Only physical iOS and Android phones are measured.');
    }
    if (!isPhysical) {
      fail('Emulator or simulator refused: only physical phones are measured.');
    }
    const String buildMode = kProfileMode ? 'profile' : 'release';

    // 2. Download the core, timing it, then verify the digest.
    final Directory docs = await getApplicationDocumentsDirectory();
    final String corePath = '${docs.path}${Platform.pathSeparator}astr-core-probe.db';
    final File coreFile = File(corePath);
    if (coreFile.existsSync()) coreFile.deleteSync();
    final Stopwatch downloadWatch = Stopwatch()..start();
    final HttpClient client = HttpClient();
    int downloadBytes = 0;
    try {
      final HttpClientRequest request = await client.getUrl(Uri.parse(_coreUrl));
      final HttpClientResponse response = await request.close();
      if (response.statusCode != 200) {
        fail('Core download returned status ${response.statusCode}.');
      }
      final IOSink sink = coreFile.openWrite();
      await for (final List<int> chunk in response) {
        downloadBytes += chunk.length;
        sink.add(chunk);
      }
      await sink.close();
    } finally {
      client.close();
    }
    downloadWatch.stop();
    final Digest digest = await sha256.bind(coreFile.openRead()).first;
    expect(digest.toString(), _coreSha256.toLowerCase(),
        reason: 'Downloaded core does not match ASTR_CORE_SHA256.');
    final int installedBytes = coreFile.lengthSync();

    // 3. Open read-only, timed.
    int peakRss = ProcessInfo.currentRss;
    void sampleRss() {
      peakRss = math.max(peakRss, math.max(ProcessInfo.currentRss, ProcessInfo.maxRss));
    }

    final Stopwatch openWatch = Stopwatch()..start();
    final Database db = await openDatabase(corePath, readOnly: true);
    openWatch.stop();
    sampleRss();

    // 4. Deterministic keys: every k-th alias key.
    final List<Map<String, Object?>> rows = await db.rawQuery(
        'SELECT DISTINCT alias_key FROM aliases ORDER BY alias_key');
    expect(rows.length, greaterThanOrEqualTo(_queryCount),
        reason: 'The core has too few alias keys for $_queryCount queries.');
    final int stride = rows.length ~/ _queryCount;
    final List<String> keys = <String>[
      for (int i = 0; i < _queryCount; i++)
        rows[i * stride]['alias_key']! as String,
    ];
    final List<String> stems = keys
        .map((String k) => k.length <= _stemLength ? k : k.substring(0, _stemLength))
        .toList();

    Future<List<double>> timeExact() async {
      final List<double> out = <double>[];
      for (final String key in keys) {
        final Stopwatch w = Stopwatch()..start();
        await db.rawQuery(
            'SELECT object_key FROM aliases WHERE alias_key=?', <Object?>[key]);
        w.stop();
        out.add(w.elapsedMicroseconds / 1000);
      }
      sampleRss();
      return out;
    }

    Future<List<double>> timePrefix() async {
      final List<double> out = <double>[];
      for (final String stem in stems) {
        final Stopwatch w = Stopwatch()..start();
        await db.rawQuery(
            'SELECT alias_key, object_key FROM aliases '
            'WHERE alias_key>=? AND alias_key<? ORDER BY alias_key LIMIT 50',
            <Object?>[stem, '$stem\u{10FFFF}']);
        w.stop();
        out.add(w.elapsedMicroseconds / 1000);
      }
      sampleRss();
      return out;
    }

    // The first pass is reported as cold: first pass after open; the operating
    // system cache is not dropped. The second pass is warm.
    final List<double> exactCold = await timeExact();
    final List<double> prefixCold = await timePrefix();
    final List<double> exactWarm = await timeExact();
    final List<double> prefixWarm = await timePrefix();
    await db.close();

    // 5. One result document in the validator schema.
    final String deviceClass = declared['class'].toString();
    final Map<String, dynamic> result = <String, dynamic>{
      'schema': 1,
      'low_end_class':
          deviceClass == 'low-end-reference' ? 'measured' : 'not-measured',
      'runs': <Map<String, dynamic>>[
        <String, dynamic>{
          'device': <String, dynamic>{
            'model': model,
            'platform': platform,
            'os_version': osVersion,
            'is_physical_device': isPhysical,
            'class': deviceClass,
            'soc': declared['soc'],
            'ram_mb': declared['ram_mb'],
            'storage_type': declared['storage_type'],
            'free_bytes': declared['free_bytes'],
          },
          'build_mode': buildMode,
          'network': declared['network'],
          'thermal_battery': declared['thermal_battery'],
          'core': <String, dynamic>{
            'download_bytes': downloadBytes,
            'download_ms': downloadWatch.elapsedMilliseconds,
            'installed_bytes': installedBytes,
            'sqlite_open_ms': openWatch.elapsedMicroseconds / 1000,
          },
          'queries': <String, dynamic>{
            'exact_cold_ms': _percentiles(exactCold),
            'exact_warm_ms': _percentiles(exactWarm),
            'prefix_cold_ms': _percentiles(prefixCold),
            'prefix_warm_ms': _percentiles(prefixWarm),
          },
          'peak_rss_bytes': peakRss,
          'recents_cap_assumed': _recentsCapAssumed,
          'timing_note': 'cold is the first pass after open (exact, then '
              'prefix); the operating system cache is not dropped; timings '
              'include the sqflite plugin channel',
        },
      ],
    };
    final String encoded = jsonEncode(result);
    File('${docs.path}${Platform.pathSeparator}astr-capacity-result.json')
        .writeAsStringSync(encoded);
    // ignore: avoid_print
    print('ASTR_CAPACITY_RESULT $encoded');
  }, timeout: const Timeout(Duration(minutes: 15)));
}
