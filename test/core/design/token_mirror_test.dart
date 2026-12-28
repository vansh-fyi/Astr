import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('app design tokens and glass components exactly mirror the website', () {
    for (final String name in <String>[
      'colors',
      'opacity',
      'gradients',
      'spacing',
      'type',
      'layout',
      'glass',
      'roles',
      'widgets',
      'nav',
      'theme',
      'screen',
      'list',
      'search',
      'guidance',
      'event',
      'forecast',
      'feedback',
      'graph',
      'sky_map',
      'time'
    ]) {
      expect(File('lib/core/design/astr_$name.dart').readAsBytesSync(),
          File('website/content/flutter/astr_$name.dart').readAsBytesSync(),
          reason: name);
    }
  });
}
