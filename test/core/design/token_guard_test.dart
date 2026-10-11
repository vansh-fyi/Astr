// Token guard (docs/next-steps.md A5): screens and shared widgets may use only
// the Astr tokens, roles and components. Raw colours, numeric font sizes and
// numeric insets or boxes fail here. Files not yet migrated are allow-listed;
// the list only shrinks: a migrated file must be removed from it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Files still carrying raw values. Remove a file when it is migrated (phase C).
const List<String> notYetMigrated = <String>[
  'lib/core/widgets/cosmic_loader.dart',
  'lib/core/widgets/glass_panel.dart',
  'lib/core/widgets/glass_toast.dart',
  'lib/core/widgets/red_mode_overlay.dart',
  'lib/features/catalog/presentation/screens/catalog_screen.dart',
  'lib/features/catalog/presentation/screens/object_detail_screen.dart',
  'lib/features/catalog/presentation/widgets/object_list_item.dart',
  'lib/features/catalog/presentation/widgets/visibility_graph_painter.dart',
  'lib/features/catalog/presentation/widgets/visibility_graph_widget.dart',
  'lib/features/context/presentation/widgets/location_sheet.dart',
  'lib/features/dashboard/presentation/home_screen.dart',
  'lib/features/dashboard/presentation/theme/graph_theme.dart',
  'lib/features/dashboard/presentation/widgets/altitude_graph.dart',
  'lib/features/dashboard/presentation/widgets/atmospherics_sheet.dart',
  'lib/features/dashboard/presentation/widgets/bortle_bar.dart',
  'lib/features/dashboard/presentation/widgets/celestial_detail_sheet.dart',
  'lib/features/dashboard/presentation/widgets/cloud_bar.dart',
  'lib/features/dashboard/presentation/widgets/cloud_cover_graph_painter.dart',
  'lib/features/dashboard/presentation/widgets/conditions_card.dart',
  'lib/features/dashboard/presentation/widgets/conditions_graph.dart',
  'lib/features/dashboard/presentation/widgets/darkness_card.dart',
  'lib/features/dashboard/presentation/widgets/dashboard_grid.dart',
  'lib/features/dashboard/presentation/widgets/dashboard_header.dart',
  'lib/features/dashboard/presentation/widgets/data_card.dart',
  'lib/features/dashboard/presentation/widgets/graph_legend_item.dart',
  'lib/features/dashboard/presentation/widgets/highlight_card.dart',
  'lib/features/dashboard/presentation/widgets/highlights_feed.dart',
  'lib/features/dashboard/presentation/widgets/hourly_forecast_list.dart',
  'lib/features/dashboard/presentation/widgets/moon_phase_card.dart',
  'lib/features/dashboard/presentation/widgets/nebula_background.dart',
  'lib/features/dashboard/presentation/widgets/sky_portal.dart',
  'lib/features/dashboard/presentation/widgets/sky_state_background.dart',
  'lib/features/dashboard/presentation/widgets/time_card.dart',
  'lib/features/dashboard/presentation/widgets/visibility_mini_card.dart',
  'lib/features/dashboard/presentation/widgets/weather_summary_card.dart',
  'lib/features/forecast/presentation/forecast_screen.dart',
  'lib/features/profile/presentation/profile_screen.dart',
  'lib/features/profile/presentation/screens/add_location_screen.dart',
  'lib/features/profile/presentation/screens/locations_screen.dart',
  'lib/features/profile/presentation/screens/tos_screen.dart',
  'lib/features/splash/presentation/splash_screen.dart',
];

final List<(String, RegExp)> rules = <(String, RegExp)>[
  ('hex colour', RegExp(r'Color\(0x')),
  ('Colors.* other than transparent', RegExp(r'\bColors\.(?!transparent\b)\w+')),
  ('numeric fontSize', RegExp(r'fontSize:\s*\d')),
  ('numeric EdgeInsets', RegExp(r'EdgeInsets\.\w+\([^)]*?[(:,]\s*\d')),
  ('numeric SizedBox', RegExp(r'SizedBox(?:\.\w+)?\([^)]*?(?:width|height|dimension):\s*\d')),
];

List<String> violations(String source) =>
    <String>[for (final (String name, RegExp rule) in rules) if (rule.hasMatch(source)) name];

void main() {
  final List<File> files = <String>['lib/features', 'lib/core/widgets']
      .expand((String root) => Directory(root).listSync(recursive: true))
      .whereType<File>()
      .where((File f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart') && !f.path.endsWith('.freezed.dart'))
      .toList();

  test('no raw colours or sizes outside the allow-list', () {
    final List<String> offenders = <String>[
      for (final File f in files)
        if (!notYetMigrated.contains(f.path) && violations(f.readAsStringSync()).isNotEmpty)
          '${f.path}: ${violations(f.readAsStringSync()).join(', ')}',
    ];
    expect(offenders, isEmpty, reason: 'Use AstrRoles, AstrText, the Astr scale and components.');
  });

  test('migrated files leave the allow-list', () {
    final List<String> clean = <String>[
      for (final String path in notYetMigrated)
        if (!File(path).existsSync() || violations(File(path).readAsStringSync()).isEmpty) path,
    ];
    expect(clean, isEmpty, reason: 'Remove these from notYetMigrated.');
  });

  test('the guard catches each rule', () {
    expect(violations('Color(0xFF000000)'), contains('hex colour'));
    expect(violations('Colors.red'), contains('Colors.* other than transparent'));
    expect(violations('Colors.transparent'), isEmpty);
    expect(violations('fontSize: 12'), contains('numeric fontSize'));
    expect(violations('EdgeInsets.symmetric(horizontal: AstrSpace.f8, vertical: 4)'), contains('numeric EdgeInsets'));
    expect(violations('const SizedBox(height: 8)'), contains('numeric SizedBox'));
    expect(violations('const SizedBox(height: AstrSpace.f8)'), isEmpty);
  });
}
