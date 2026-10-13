import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/catalog/presentation/widgets/object_list_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const CelestialObject object = CelestialObject(
      id: 'star',
      name: 'Star',
      type: CelestialType.star,
      iconPath: '',
      magnitude: 1.2);
  testWidgets('row states rise and set in words and activates once',
      (WidgetTester tester) async {
    int taps = 0;
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          riseSetProvider.overrideWith(
              (Ref ref, CelestialObject object) async => <String, DateTime?>{
                    'rise': DateTime(2025, 1, 1, 18, 40),
                    'set': DateTime(2025, 1, 2, 5, 12)
                  }),
          locationOffsetLabelProvider.overrideWithValue('UTC+1'),
        ],
        child: MaterialApp(
            home: Scaffold(
                body: ObjectListItem(object: object, onTap: () => taps++)))));
    await tester.pumpAndSettle();
    expect(find.text('Rises 18:40 · Sets 05:12 · UTC+1'), findsOneWidget);
    expect(find.text('Mag 1.2'), findsOneWidget);
    await tester.tap(find.text('Star'));
    expect(taps, 1);
  });
}
