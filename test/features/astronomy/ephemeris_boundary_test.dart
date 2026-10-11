import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Swiss imports stay inside the temporary backend allow-list', () {
    const Set<String> legacy = <String>{
      'lib/features/astronomy/domain/services/astronomy_service.dart',
      'lib/features/astronomy/domain/services/astronomy_service_mobile.dart',
      'lib/features/astronomy/domain/services/astronomy_service_web.dart',
      'lib/features/astronomy/data/repositories/astro_engine_impl.dart',
      'lib/features/astronomy/data/repositories/legacy_swiss_body.dart',
    };
    final List<String> leaked = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((File file) => file.path.endsWith('.dart'))
        .where((File file) => file.readAsStringSync().contains('package:sweph/'))
        .map((File file) => file.path.replaceAll(Platform.pathSeparator, '/'))
        .where((String path) => !legacy.contains(path))
        .toList();
    expect(leaked, isEmpty,
        reason: 'New callers must use domain identities and engine interfaces. '
            'Shrink this allow-list as B6/D2 replaces the temporary backend.');
  });
}
