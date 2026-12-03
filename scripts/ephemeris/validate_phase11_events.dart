import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:astr/core/engine/ephemeris/horizon_events.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/engine/ephemeris/topocentric.dart';
import 'package:crypto/crypto.dart';

typedef Json = Map<String, dynamic>;

const Duration _oneDay = Duration(days: 1);
const int _kernelBytes = 32701440;
const String _kernelSha256 =
    '54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c';
final DateTime _mjdZero = DateTime.utc(1858, 11, 17);

class _Window {
  _Window(this.json, this.kernel, this.ellipsoid)
      : start = DateTime.parse(json['startUtc'] as String),
        end = DateTime.parse(json['endUtc'] as String),
        target = json['target'] as int?,
        ut1Rows = <int, double>{
          for (final Json row
              in (json['ut1Rows'] as List<dynamic>).cast<Json>())
            row['mjd'] as int: (row['ut1MinusUtcSeconds'] as num).toDouble(),
        };

  final Json json;
  final SpkType2 kernel;
  final Json ellipsoid;
  final DateTime start;
  final DateTime end;
  final int? target;
  final Map<int, double> ut1Rows;

  String get name => '${json['name']} ${target ?? 'fixed direction'}';
  List<Json> get expected => (json['crossings'] as List<dynamic>).cast<Json>();

  double _ut1At(DateTime date) {
    final DateTime midnight = DateTime.utc(date.year, date.month, date.day);
    final int mjd = midnight.difference(_mjdZero).inDays;
    final double first = ut1Rows[mjd]!;
    double step = ut1Rows[mjd + 1]! - first;
    final int leap = step.abs() > 0.5 ? step.sign.toInt() : 0;
    step -= leap;
    return first +
        step *
            date.difference(midnight).inMicroseconds /
            (_oneDay.inMicroseconds + leap * 1000000);
  }

  double Function(DateTime) residual(
      {required bool useUtc, required double height}) {
    final ObservingSite site = ObservingSite(
      latitudeDegrees: (json['latitude'] as num).toDouble(),
      longitudeDegrees: (json['longitude'] as num).toDouble(),
      ellipsoidHeightMetres: height,
      equatorialRadiusKm: (ellipsoid['equatorialRadiusKm'] as num).toDouble(),
      flattening: (ellipsoid['flattening'] as num).toDouble(),
    );
    return (DateTime t) {
      final TopocentricFrame frame = TopocentricFrame(
        kernel: kernel,
        utc: t,
        utcTaiOffset: LeapSeconds.at(t).offset,
        ut1MinusUtcSeconds: useUtc ? 0 : _ut1At(t),
        site: site,
      );
      final int? id = target;
      if (id == null) {
        final Json fixed = json['fixedDirection'] as Json;
        return frame
                .direction(
                  (fixed['raDegrees'] as num).toDouble(),
                  (fixed['decDegrees'] as num).toDouble(),
                )
                .$1 -
            pointEventAltitudeDegrees;
      }
      final HorizontalPosition body = frame.body(id);
      return body.altitudeDegrees -
          switch (id) {
            10 => sunEventAltitudeDegrees,
            301 => moonEventAltitudeDegrees(body.distanceKm),
            _ => pointEventAltitudeDegrees,
          };
    };
  }

  HorizonSearchReport search(double Function(DateTime) at,
          [double threshold = 0]) =>
      searchHorizonEvents(
          altitudeAt: at,
          eventAltitude: (_) => threshold,
          start: start,
          end: end);

  bool negativeControl(double Function(DateTime) at) {
    const Duration oldStep = Duration(minutes: 10);
    if (json['formerEndpointSignChanges'] != 0 || expected.length != 2) {
      return false;
    }
    bool negative = at(start) < 0;
    for (DateTime t = start.add(oldStep); !t.isAfter(end); t = t.add(oldStep)) {
      final bool next = at(t) < 0;
      if (next != negative) return false;
      negative = next;
    }
    final List<int> bins = <int>[
      for (final Json entry in expected)
        DateTime.parse(entry['utc'] as String)
                .difference(start)
                .inMicroseconds ~/
            oldStep.inMicroseconds,
    ];
    return bins.first == bins.last;
  }
}

double _difference(DateTime a, DateTime b) =>
    a.difference(b).inMicroseconds.abs() / 1e6;

String? _outcome(HorizonSearchReport report) {
  if (!report.isComplete) return null;
  if (report.crossings.isNotEmpty) return 'events';
  return switch (report.wholeWindowSide) {
    HorizonSide.above => 'alwaysAbove',
    HorizonSide.below => 'alwaysBelow',
    null => null,
  };
}

bool _sameTopology(HorizonSearchReport a, HorizonSearchReport b) =>
    _outcome(a) != null &&
    _outcome(a) == _outcome(b) &&
    a.crossings.length == b.crossings.length &&
    <bool>[
      for (int i = 0; i < a.crossings.length; i++)
        a.crossings[i].kind == b.crossings[i].kind,
    ].every((bool match) => match);

class _Results {
  _Results(this.limit);

  final double limit;
  int windows = 0;
  int crossings = 0;
  int mismatches = 0;
  final List<String> indeterminate = <String>[];
  double maxSeconds = 0;
  String? worst;

  void compare(_Window window, HorizonSearchReport report) {
    windows++;
    final List<Json> expected = window.expected;
    if (_outcome(report) != window.json['outcome'] ||
        report.crossings.length != expected.length) {
      mismatches++;
      stderr.writeln(
          '${window.name}: expected ${window.json['outcome']} ${expected.length}, '
          'got ${_outcome(report)} ${report.crossings.length}');
      return;
    }
    DateTime? previous;
    for (int i = 0; i < expected.length; i++) {
      final HorizonEvent found = report.crossings[i];
      final bool expectedRise =
          (expected[i]['slopeDegreesPerSecond'] as num) > 0;
      if (found.kind.name != expected[i]['kind'] ||
          (found.kind == HorizonEventKind.rise) != expectedRise ||
          found.utc.isBefore(window.start) ||
          !found.utc.isBefore(window.end) ||
          (previous != null && !found.utc.isAfter(previous))) {
        mismatches++;
        stderr.writeln(
            '${window.name}: invalid kind, membership or order at ${found.utc}');
        continue;
      }
      previous = found.utc;
      crossings++;
      final double seconds =
          _difference(found.utc, DateTime.parse(expected[i]['utc'] as String));
      if (seconds > maxSeconds) {
        maxSeconds = seconds;
        worst = '${window.name}, ${found.kind.name}';
      }
    }
  }

  bool get passed => mismatches == 0 && maxSeconds <= limit;

  Json toJson() => <String, dynamic>{
        'passed': passed,
        'windowsCompared': windows,
        'indeterminateWindows': indeterminate.length,
        'indeterminateCases': indeterminate,
        'crossingsCompared': crossings,
        'topologyMismatches': mismatches,
        'maxDifferenceSeconds': maxSeconds,
        'limitSeconds': limit,
        'worst': worst,
      };
}

bool _partialReportControl() {
  final DateTime start = DateTime.utc(2025);
  final HorizonSearchReport report = searchHorizonEvents(
    altitudeAt: (DateTime t) {
      final double seconds = t.difference(start).inMicroseconds / 1e6;
      return seconds >= 1600 && seconds <= 2200
          ? double.nan
          : (seconds - 240) * 0.001;
    },
    eventAltitude: (_) => 0,
    start: start,
    end: start.add(const Duration(minutes: 40)),
  );
  return report.crossings.length == 1 &&
      report.crossings.single.kind == HorizonEventKind.rise &&
      _difference(report.crossings.single.utc,
              start.add(const Duration(minutes: 4))) <=
          0.1 &&
      !report.isComplete &&
      report.unresolvedSpans.every((HorizonUnresolvedSpan span) =>
          span.cause == HorizonUnresolvedCause.invalidSample) &&
      report.wholeWindowSide == null;
}

bool _midnightControl() {
  final DateTime midnight = DateTime.utc(2025);
  HorizonSearchReport day(DateTime start, DateTime end) => searchHorizonEvents(
        altitudeAt: (DateTime t) =>
            (t.difference(midnight).inMicroseconds / 1e9)
                .clamp(-1, 1)
                .toDouble(),
        eventAltitude: (_) => 0,
        start: start,
        end: end,
      );
  final HorizonSearchReport previous =
      day(midnight.subtract(_oneDay), midnight);
  final HorizonSearchReport current = day(midnight, midnight.add(_oneDay));
  return previous.isComplete &&
      previous.crossings.isEmpty &&
      previous.wholeWindowSide == HorizonSide.below &&
      current.isComplete &&
      current.crossings.length == 1 &&
      current.crossings.single.utc == midnight &&
      current.crossings.single.kind == HorizonEventKind.rise;
}

bool _separatedFromGrazing(
  double Function(DateTime) at,
  HorizonSearchReport nominal,
  HorizonSearchReport upper,
  HorizonSearchReport lower,
  double policyLimit,
  double rateAllowance,
) {
  if (!_sameTopology(nominal, upper) || !_sameTopology(nominal, lower)) {
    return false;
  }
  for (int i = 0; i < nominal.crossings.length; i++) {
    final DateTime centre = nominal.crossings[i].utc;
    final DateTime a = upper.crossings[i].utc;
    final DateTime b = lower.crossings[i].utc;
    final double width = _difference(a, b);
    if (width == 0 ||
        math.max(_difference(centre, a), _difference(centre, b)) >
            policyLimit) {
      return false;
    }
    final double secant = (at(a) - at(b)).abs() / width;
    // Bound the nominal derivative across the uncertain timing interval.
    if (secant <= 0.000002 * width / 2 + rateAllowance) return false;
  }
  return true;
}

bool _matrixControls(List<Json> windows) {
  final Set<int?> targetIds = <int?>{
    for (final Json w in windows) w['target'] as int?
  };
  final Set<int> hours = <int>{
    for (final Json w in windows)
      DateTime.parse(w['endUtc'] as String)
          .difference(DateTime.parse(w['startUtc'] as String))
          .inHours,
  };
  final Set<String> topology = <String>{
    for (final Json w in windows)
      '${w['outcome']}:${(w['crossings'] as List<dynamic>).length}',
  };
  return targetIds
          .containsAll(<int?>[null, 10, 301, 199, 299, 4, 5, 6, 7, 8, 9]) &&
      hours.containsAll(<int>[23, 24, 25]) &&
      topology.containsAll(<String>[
        'alwaysAbove:0',
        'alwaysBelow:0',
        'events:1',
        'events:2',
        'events:3'
      ]) &&
      windows.any((Json w) => w['orientation'] == 'predicted') &&
      windows.any((Json w) => w['windowClass'] == 'localNoon') &&
      windows.any((Json w) => w['longitude'] == 180);
}

void main(List<String> args) {
  if (args.length != 2) {
    stderr.writeln('usage: validate_phase11_events.dart KERNEL FIXTURE');
    exit(64);
  }
  final Json fixture = jsonDecode(File(args[1]).readAsStringSync()) as Json;
  final Uint8List bytes = File(args[0]).readAsBytesSync();
  final Json source = (fixture['sources'] as Json)['kernel'] as Json;
  if (source['bytes'] != _kernelBytes ||
      source['sha256'] != _kernelSha256 ||
      bytes.length != _kernelBytes ||
      sha256.convert(bytes).toString() != _kernelSha256) {
    stderr.writeln('Kernel identity mismatch');
    exit(65);
  }
  final SpkType2 kernel = SpkType2(bytes);
  final Json ellipsoid = fixture['ellipsoid'] as Json;
  final Json limits = fixture['limits'] as Json;
  final double ordinaryLimit = (limits['likeForLikeSeconds'] as num).toDouble();
  final double narrowLimit =
      (limits['narrowLikeForLikeSeconds'] as num).toDouble();
  final double policyLimit = (limits['utcPolicySeconds'] as num).toDouble();
  final double allowance =
      (limits['utcPolicyResidualAllowanceDegrees'] as num).toDouble();
  final double rateAllowance =
      (limits['utcPolicyResidualRateAllowanceDegreesPerSecond'] as num)
          .toDouble();
  final List<Json> windows = (fixture['windows'] as List<dynamic>).cast<Json>();
  final Map<String, _Results> results = <String, _Results>{};
  bool negativeControl = false;
  double maxSampledRate = 0;
  double maxSampledCurvature = 0;
  for (final Json json in windows) {
    final Json sampledBounds = json['sampledBounds'] as Json;
    maxSampledRate = math.max(maxSampledRate,
        (sampledBounds['maxSampledRateDegreesPerSecond'] as num).toDouble());
    maxSampledCurvature = math.max(
      maxSampledCurvature,
      (sampledBounds['maxSampledNearHorizonCurvatureDegreesPerSecondSquared']
              as num)
          .toDouble(),
    );
    final _Window window = _Window(json, kernel, ellipsoid);
    final double height = (json['heightMetres'] as num).toDouble();
    final String orientation = json['orientation'] as String;
    final bool narrow = json['windowClass'] == 'tracer' ||
        window.expected.any((Json e) =>
            (e['slopeDegreesPerSecond'] as num).abs() <
            allowance / policyLimit);
    final double Function(DateTime) measuredAt =
        window.residual(useUtc: false, height: height);
    final HorizonSearchReport measured = window.search(measuredAt);
    results
        .putIfAbsent('${orientation}_${narrow ? 'narrow' : 'ordinary'}',
            () => _Results(narrow ? narrowLimit : ordinaryLimit))
        .compare(window, measured);
    if (json['windowClass'] == 'tracer') {
      negativeControl = window.negativeControl(measuredAt);
    }
    for (final bool assumedHeight in <bool>[false, true]) {
      final _Results policy = results.putIfAbsent(
        '${orientation}_${assumedHeight ? 'utcZeroHeight' : 'utcReferenceHeight'}',
        () => _Results(policyLimit),
      );
      final double Function(DateTime) model =
          window.residual(useUtc: true, height: assumedHeight ? 0 : height);
      // Reuse identical geometry when varying the threshold.
      final Map<DateTime, double> memo = <DateTime, double>{};
      double at(DateTime t) => memo.putIfAbsent(t, () => model(t));
      final HorizonSearchReport nominal = window.search(at);
      final HorizonSearchReport upper = window.search(at, allowance);
      final HorizonSearchReport lower = window.search(at, -allowance);
      if (!_separatedFromGrazing(
          at, nominal, upper, lower, policyLimit, rateAllowance)) {
        policy.indeterminate.add(window.name);
        continue;
      }
      policy.compare(window, nominal);
    }
  }
  final bool partialControl = _partialReportControl();
  final bool midnightControl = _midnightControl();
  final bool matrixControls = windows.length == 1 || _matrixControls(windows);
  final bool passed = negativeControl &&
      partialControl &&
      midnightControl &&
      matrixControls &&
      maxSampledRate <= 0.006 &&
      maxSampledCurvature <= 0.000002 &&
      results.values.every((_Results r) => r.passed);
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
    'passed': passed,
    'legacyEndpointControl': negativeControl,
    'separatedSpanControl': partialControl,
    'exactMidnightControl': midnightControl,
    'matrixControls': matrixControls,
    'referenceMaxSampledRateDegreesPerSecond': maxSampledRate,
    'referenceMaxSampledCurvatureDegreesPerSecondSquared': maxSampledCurvature,
    'classes': results.map((String name, _Results result) =>
        MapEntry<String, Json>(name, result.toJson())),
  }));
  if (!passed) exitCode = 1;
}
