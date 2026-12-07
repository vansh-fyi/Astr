// Capabilities (D-12): five independent capabilities per object, each either
// supported inside a stated limit or unsupported with a mandatory reason. The
// profiles come from the shared vectors in
// docs/data/catalogue-identity-vectors.json, the same table
// scripts/catalogue_identity_check.py reads. The profiles are illustrative
// contract cases, not scientific claims.
import 'package:astr/features/catalog/domain/identity/capability.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:flutter_test/flutter_test.dart';

import 'identity_fixtures.dart';

/// An exhaustive switch with no default arm: it stops compiling if a variant
/// is added or removed.
String describeStatus(CapabilityStatus status) => switch (status) {
      CapabilitySupported() => 'supported',
      CapabilityUnsupported() => 'unsupported',
    };

void main() {
  final Map<String, dynamic> profilesSuite = loadCapabilityProfilesSuite();
  final VectorCatalogLookup lookup = VectorCatalogLookup(loadLookupSuite());

  group('ObjectCapabilities', () {
    test('a missing capability is a construction error, never an implicit false', () {
      final Map<ObjectCapability, CapabilityStatus> fourOfFive = <ObjectCapability, CapabilityStatus>{
        for (final ObjectCapability c in ObjectCapability.values.take(4)) c: const CapabilitySupported(ValidityLimit(note: 'x')),
      };
      expect(() => ObjectCapabilities(fourOfFive), throwsAssertionError);
    });

    test('an unsupported capability carries its reason; orbit is familyUnsupported for fixed_direction', () {
      final ObjectCapabilities caps = profileCapabilities('fixed_direction');
      final CapabilityStatus orbit = caps.statusOf(ObjectCapability.orbit);

      expect(orbit, isA<CapabilityUnsupported>());
      expect((orbit as CapabilityUnsupported).reason, CapabilityAbsenceReason.familyUnsupported);
    });

    test('a centre point constellation supports position only as a centre point', () {
      final ObjectCapabilities caps = profileCapabilities('fixed_direction_centre_point');
      final CapabilityStatus position = caps.statusOf(ObjectCapability.position);

      expect(position, isA<CapabilitySupported>());
      expect((position as CapabilitySupported).validity.note, 'centre point only');
    });

    test('a switch over CapabilityStatus with no default arm tells supported from unsupported', () {
      final ObjectCapabilities caps = profileCapabilities('fixed_direction');

      expect(describeStatus(caps.statusOf(ObjectCapability.position)), 'supported');
      expect(describeStatus(caps.statusOf(ObjectCapability.orbit)), 'unsupported');
    });

    test('identity_only states a reason for all five capabilities', () {
      final ObjectCapabilities caps = profileCapabilities('identity_only');

      for (final ObjectCapability capability in ObjectCapability.values) {
        expect(caps.statusOf(capability), isA<CapabilityUnsupported>(), reason: capability.name);
      }
      expect((caps.statusOf(ObjectCapability.position) as CapabilityUnsupported).reason, CapabilityAbsenceReason.noPosition);
      expect((caps.statusOf(ObjectCapability.observingWindow) as CapabilityUnsupported).reason, CapabilityAbsenceReason.notModelledYet);
    });

    test('equal profiles are equal and different profiles are not', () {
      expect(profileCapabilities('fixed_direction'), profileCapabilities('fixed_direction'));
      expect(profileCapabilities('fixed_direction'), isNot(profileCapabilities('identity_only')));
    });
  });

  group('shared vectors', () {
    test('every object in the lookup suite resolves with all five capabilities stated', () async {
      expect(lookup.objects, isNotEmpty);
      for (final CatalogObject object in lookup.objects) {
        final CatalogLookup result = await lookup.resolveId(object.id);
        expect(result, isA<CatalogResolved>(), reason: object.id.value);
        final ObjectCapabilities caps = (result as CatalogResolved).object.capabilities;
        for (final ObjectCapability capability in ObjectCapability.values) {
          expect(caps.statusOf(capability), isNotNull, reason: '${object.id.value} ${capability.name}');
        }
      }
    });

    test('the vectors name exactly the Dart capabilities and absence reasons', () {
      expect(profilesSuite['capabilities'], <String>[for (final ObjectCapability c in ObjectCapability.values) c.name]);
      expect(profilesSuite['absence_reasons'], <String>[for (final CapabilityAbsenceReason r in CapabilityAbsenceReason.values) r.name]);
    });

    test('the profiles are labelled illustrative, not scientific claims', () {
      expect(profilesSuite['label'], contains('not scientific claims'));
    });

    test('deep-sky fixtures are fixed_direction, the comet identity_only, the constellation a centre point', () {
      final Map<String, dynamic> suite = loadLookupSuite();
      String profileOf(String id) =>
          (suite['objects'] as List<dynamic>).cast<Map<String, dynamic>>().firstWhere((Map<String, dynamic> o) => o['id'] == id)['profile'] as String;

      expect(profileOf('1FXT000000M31'), 'fixed_direction');
      expect(profileOf('1FXT00C2025R3'), 'identity_only');
      expect(profileOf('1FXT0000CNS01'), 'fixed_direction_centre_point');
      final Map<String, dynamic> constellation =
          (suite['objects'] as List<dynamic>).cast<Map<String, dynamic>>().firstWhere((Map<String, dynamic> o) => o['id'] == '1FXT0000CNS01');
      expect(constellation['synthetic'], isTrue);
      expect(constellation['name'], 'Constellation (synthetic)');
    });

    test('each object carries the capabilities of the profile it names', () {
      final Map<String, dynamic> suite = loadLookupSuite();
      for (final Map<String, dynamic> o in (suite['objects'] as List<dynamic>).cast<Map<String, dynamic>>()) {
        final CatalogObject object = lookup.objects.firstWhere((CatalogObject x) => x.id.value == o['id']);
        expect(object.capabilities, profileCapabilities(o['profile'] as String), reason: o['id'] as String);
      }
    });
  });
}
