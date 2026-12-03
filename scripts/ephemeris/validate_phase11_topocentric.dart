import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:astr/core/engine/ephemeris/ephemeris_time.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/light_time.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/engine/ephemeris/topocentric.dart';
import 'package:crypto/crypto.dart';

import 'validate_topocentric.dart' show separationArcsec;

const String kernelSha256 =
    '54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c';
const Set<int> activeIds = <int>{10, 301, 199, 299, 4, 5, 6, 7, 8, 9};

double positionErrorArcsec(
  Map<String, dynamic> reference,
  double altitude,
  double azimuth,
) =>
    separationArcsec(
      altitude,
      azimuth,
      (reference['altitudeDegrees'] as num).toDouble(),
      (reference['azimuthDegrees'] as num).toDouble(),
    );

class _Differences {
  _Differences(this.arcsecLimit, [this.distanceLimit]);

  final num arcsecLimit;
  final num? distanceLimit;
  int cases = 0;
  double maxArcsec = 0;
  double maxDistanceKm = 0;
  String? worstCase;

  void add(Map<String, dynamic> reference, HorizontalPosition actual) {
    final double angle = positionErrorArcsec(
        reference, actual.altitudeDegrees, actual.azimuthDegrees);
    final double distance =
        (actual.distanceKm - (reference['distanceKm'] as num)).abs();
    if (!angle.isFinite || !distance.isFinite) {
      throw StateError('Non-finite position comparison: $reference');
    }
    cases++;
    if (angle > maxArcsec) {
      maxArcsec = angle;
      worstCase = <Object?>[
        reference['utc'],
        reference['site'],
        reference['target']
      ].join(' ');
    }
    maxDistanceKm = math.max(maxDistanceKm, distance);
  }

  bool get passed =>
      cases > 0 &&
      maxArcsec <= arcsecLimit &&
      (distanceLimit == null || maxDistanceKm <= distanceLimit!);

  Map<String, Object?> toJson() => <String, Object?>{
        'passed': passed,
        'cases': cases,
        'maxArcsec': maxArcsec,
        'maxDistanceKm': maxDistanceKm,
        'largestAngleCase': worstCase,
        'arcsecLimit': arcsecLimit,
        'distanceKmLimit': distanceLimit,
      };
}

bool _rejectsUncoveredState(void Function() calculate) {
  try {
    calculate();
  } on SpkCoverageException {
    return true;
  }
  return false;
}

void main(List<String> args) {
  if (args.length != 2) {
    throw ArgumentError(
        'Usage: validate_phase11_topocentric.dart KERNEL FIXTURE');
  }
  final Uint8List bytes = File(args[0]).readAsBytesSync();
  final Map<String, dynamic> fixture =
      jsonDecode(File(args[1]).readAsStringSync()) as Map<String, dynamic>;
  final Map<String, dynamic> source = (fixture['sources']
      as Map<String, dynamic>)['kernel'] as Map<String, dynamic>;
  if (source['sha256'] != kernelSha256 ||
      bytes.length != source['bytes'] ||
      sha256.convert(bytes).toString() != kernelSha256) {
    throw StateError('Kernel differs from the bundled DE442s reference');
  }
  final SpkType2 kernel = SpkType2.view(ByteData.sublistView(bytes));
  final Map<String, dynamic> ellipsoid =
      fixture['ellipsoid'] as Map<String, dynamic>;
  final Map<String, dynamic> limits =
      fixture['tolerance'] as Map<String, dynamic>;
  final Map<String, dynamic> epochs =
      fixture['earthOrientation'] as Map<String, dynamic>;
  final List<dynamic> rows = fixture['cases'] as List<dynamic>;
  final num predictedLimit = limits['predictedComparisonArcsec'] as num;
  final Map<String, List<_Differences>> byQuality =
      <String, List<_Differences>>{
    'measured': <_Differences>[
      _Differences(limits['measuredUt1Arcsec'] as num,
          limits['measuredDistanceKm'] as num),
      _Differences(limits['utcVerifiedHeightArcsec'] as num,
          limits['utcVerifiedHeightDistanceKm'] as num),
      _Differences(limits['utcFallbackArcsec'] as num,
          limits['utcFallbackDistanceKm'] as num),
    ],
    'predicted': <_Differences>[
      _Differences(predictedLimit),
      _Differences(predictedLimit),
      _Differences(predictedLimit),
    ],
  };
  final Set<int> targets = <int>{};
  double maxTdbDeltaSeconds = 0;
  double largestPredictionSigmaSeconds = 0;
  double minimumReferenceRangeKm = double.infinity;
  for (final dynamic item in rows) {
    final Map<String, dynamic> row = item as Map<String, dynamic>;
    final DateTime utc = DateTime.parse(row['utc'] as String);
    final ({UtcTaiOffset offset, bool verified}) leap = LeapSeconds.at(utc);
    if (!leap.verified || leap.offset.seconds != row['taiMinusUtcSeconds']) {
      throw StateError('Fixture UTC offset differs at $utc');
    }
    final int target = row['target'] as int;
    targets.add(target);
    final double reception = (row['receptionTdbSeconds'] as num).toDouble();
    final double emission = (row['emissionTdbSeconds'] as num).toDouble();
    // The adapter also uses the Sun at emission for its geocentric metadata.
    kernel
      ..state(399, 0, reception)
      ..state(target, 0, emission)
      ..state(10, 0, emission);
    maxTdbDeltaSeconds = math.max(maxTdbDeltaSeconds,
        (EphemerisTime.utcToTdbSeconds(utc, leap.offset) - reception).abs());
    minimumReferenceRangeKm = math.min(
        minimumReferenceRangeKm, (row['distanceKm'] as num).toDouble());
    final Map<String, dynamic> epoch =
        epochs[row['utc']] as Map<String, dynamic>;
    final String quality = epoch['quality'] as String;
    final List<_Differences>? comparisons = byQuality[quality];
    if (comparisons == null) {
      throw StateError('Unknown Earth orientation quality at $utc');
    }
    final double height = (row['heightMetres'] as num).toDouble();
    HorizontalPosition at(double dut1, double heightMetres) =>
        topocentricHorizontal(
          kernel: kernel,
          target: target,
          utc: utc,
          utcTaiOffset: leap.offset,
          ut1MinusUtcSeconds: dut1,
          site: ObservingSite(
            latitudeDegrees: (row['latitude'] as num).toDouble(),
            longitudeDegrees: (row['longitude'] as num).toDouble(),
            ellipsoidHeightMetres: heightMetres,
            equatorialRadiusKm:
                (ellipsoid['equatorialRadiusKm'] as num).toDouble(),
            flattening: (ellipsoid['flattening'] as num).toDouble(),
          ),
        );
    comparisons[0]
        .add(row, at((epoch['ut1MinusUtcSeconds'] as num).toDouble(), height));
    comparisons[1].add(row, at(0, height));
    comparisons[2].add(row, at(0, 0));
    if (quality == 'predicted') {
      largestPredictionSigmaSeconds = math.max(largestPredictionSigmaSeconds,
          (epoch['maximumEndpointFormalUncertaintySeconds'] as num).toDouble());
    }
  }
  if (targets.length != activeIds.length || !activeIds.containsAll(targets)) {
    throw StateError(
        'Comparison must include exactly the active NAIF identities');
  }

  final List<Map<String, Object>> segments = kernel.inventory;
  final double startTdb = segments
      .map((Map<String, Object> s) => (s['startTdbSeconds']! as num).toDouble())
      .reduce(math.max);
  final double endTdb = segments
      .map((Map<String, Object> s) => (s['endTdbSeconds']! as num).toDouble())
      .reduce(math.min);
  final bool receptionOutsideRejected =
      _rejectsUncoveredState(() => kernel.state(399, 0, startTdb - 1)) &&
          _rejectsUncoveredState(() => kernel.state(399, 0, endTdb + 1));
  final bool emissionOutsideRejected =
      _rejectsUncoveredState(() => lightTimeCorrectedPosition(
            kernel: kernel,
            target: 10,
            observer: 399,
            receptionTdbSeconds: startTdb,
          ));
  final bool passed = receptionOutsideRejected &&
      emissionOutsideRejected &&
      maxTdbDeltaSeconds <= (limits['receptionTdbSeconds'] as num) &&
      minimumReferenceRangeKm >= 340000 &&
      byQuality.values
          .expand((List<_Differences> group) => group)
          .every((_Differences value) => value.passed);
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(<String, Object>{
    'passed': passed,
    'cases': rows.length,
    'comparisons': <String, Object>{
      for (final MapEntry<String, List<_Differences>> group
          in byQuality.entries)
        group.key: <String, Object?>{
          'iersUt1VerifiedHeight': group.value[0].toJson(),
          'utcVerifiedHeight': group.value[1].toJson(),
          'utcZeroHeight': group.value[2].toJson(),
        },
    },
    'maxTdbDeltaSeconds': maxTdbDeltaSeconds,
    'largestPredictionFormalUncertaintySeconds': largestPredictionSigmaSeconds,
    'minimumReferenceRangeKm': minimumReferenceRangeKm,
    'segments': <String, Object>{
      'commonStartTdbSeconds': startTdb,
      'commonEndTdbSeconds': endTdb,
      'receptionOutsideRejected': receptionOutsideRejected,
      'emissionOutsideRejectedAtFirstReception': emissionOutsideRejected,
    },
  }));
  if (!passed) exitCode = 1;
}
