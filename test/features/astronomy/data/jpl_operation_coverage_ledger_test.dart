// The Earth-rotation and time-scale ends are published coverage claims. The
// extension record (docs/data/astronomy-phase-19-extension.json) names the
// evidence behind them, so the constants must equal it (threat T-19-10).
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/features/astronomy/data/jpl_operation_coverage.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _json(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

void main() {
  final Map<String, dynamic> ledger = _json('docs/data/astronomy-phase-19-extension.json');
  final Map<String, dynamic> phase11 = _json('docs/data/astronomy-phase-11-qualification.json');

  test('rotationEndUtc and verifiedUntil equal the extension ledger', () {
    expect(JplOperationCoverage.rotationEndUtc, DateTime.parse(ledger['rotationEndUtc'] as String));
    expect(LeapSeconds.verifiedUntil, DateTime.parse(ledger['verifiedUntil'] as String));
    expect(ledger['decision'], containsPair('answer', 'bounded-utc-policy'));
  });

  test('the effective ends in the ledger follow from the two constants', () {
    final DateTime rotation = JplOperationCoverage.rotationEndUtc;
    final DateTime verified = LeapSeconds.verifiedUntil;
    final DateTime topocentric = rotation.isBefore(verified) ? rotation : verified;
    expect(topocentric, DateTime.parse(ledger['effectiveTopocentricEndUtc'] as String));
    expect(verified, DateTime.parse(ledger['effectiveGeocentricEndUtc'] as String));
  });

  test('the Earth-rotation end is not later than the end of the evidence', () {
    // The UTC rule that bounds |UT1 - UTC| at 0.9 s ends when continuous UTC
    // takes effect; the Phase 11 ledger records that date from the same source.
    final Map<String, dynamic> rotation = phase11['earthRotation'] as Map<String, dynamic>;
    final DateTime ruleEnds = DateTime.parse(rotation['preTransitionPolicyEndsUtc'] as String);
    expect(JplOperationCoverage.rotationEndUtc.isAfter(ruleEnds), isFalse);
    // The bound is a stated bound against limits declared before: check them.
    final Map<String, dynamic> bound = ledger['bound'] as Map<String, dynamic>;
    final Map<String, dynamic> limits = (phase11['operation'] as Map<String, dynamic>)['limits'] as Map<String, dynamic>;
    expect(bound['policyLimitSeconds'], rotation['maximumPolicyDut1Seconds']);
    expect(bound['extensionWindowLargestAbsUt1MinusUtcSeconds'] as num, lessThan(bound['policyLimitSeconds'] as num));
    expect(bound['hourAngleBoundArcsec'] as num, lessThanOrEqualTo(limits['utcVerifiedHeightArcsec'] as num));
    expect(bound['boundWithHeightBudgetArcsec'] as num, lessThanOrEqualTo(limits['utcFallbackArcsec'] as num));
    expect(bound['boundWithHeightBudgetArcsec'] as num, lessThanOrEqualTo(limits['productDisplayArcsec'] as num));
  });

  test('every source records a URL, retrieval date, byte count and SHA-256', () {
    final List<dynamic> sources = ledger['sources'] as List<dynamic>;
    expect(sources, isNotEmpty);
    for (final Map<String, dynamic> source in sources.cast<Map<String, dynamic>>()) {
      expect(source['url'] as String, startsWith('https://'));
      expect(source['retrieved'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
      expect(source['bytes'], isA<int>());
      expect(source['sha256'], matches(RegExp(r'^[0-9a-f]{64}$')));
    }
  });

  test('the Phase 11 ledger and the withdrawn kernel pin are preserved', () {
    final Map<String, dynamic> rotation = phase11['earthRotation'] as Map<String, dynamic>;
    expect(rotation['candidateEndExclusiveUtc'], '2027-02-27T00:00:00Z');
    expect((phase11['utcTai'] as Map<String, dynamic>)['endExclusiveUtc'], '2027-07-01T00:00:00Z');
    final String fixture = File('test/fixtures/ephemeris/phase11_topocentric_reference.json').readAsStringSync();
    expect(fixture, contains('28a5b236'));
  });
}
