// Token guard (docs/next-steps.md A5): the app may use only the Astr tokens,
// roles and components. Colour rules apply to every file in lib/; UI rules
// (type, lengths, alpha, Material bypasses) apply to the files that draw.
// Rules widened 2026-10-12 (quick 261012-p4h). The list only shrinks: each plan removes the files it migrates; plan 14 empties it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Files still carrying old-design debt. Remove a file when it is migrated.
const List<String> notYetMigrated = <String>[
  'lib/app/router/scaffold_with_nav_bar.dart',
  'lib/app/theme/app_theme.dart',
  'lib/core/design/app_colors.dart',
  'lib/core/design/app_spacing.dart',
  'lib/core/design/app_typography.dart',
  'lib/core/services/darkness_calculator.dart',
  'lib/core/services/qualitative/qualitative_condition_service.dart',
  'lib/core/services/toast_service.dart',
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
  'lib/features/dashboard/presentation/widgets/data_card.dart',
  'lib/features/dashboard/presentation/widgets/graph_legend_item.dart',
  'lib/features/dashboard/presentation/widgets/highlights_feed.dart',
  'lib/features/dashboard/presentation/widgets/hourly_forecast_list.dart',
  'lib/features/dashboard/presentation/widgets/moon_mini_card.dart',
  'lib/features/dashboard/presentation/widgets/moon_phase_card.dart',
  'lib/features/dashboard/presentation/widgets/nebula_background.dart',
  'lib/features/dashboard/presentation/widgets/sky_portal.dart',
  'lib/features/dashboard/presentation/widgets/summary_text.dart',
  'lib/features/dashboard/presentation/widgets/time_card.dart',
  'lib/features/dashboard/presentation/widgets/weather_summary_card.dart',
  'lib/features/forecast/presentation/forecast_screen.dart',
  'lib/features/profile/presentation/profile_screen.dart',
  'lib/features/profile/presentation/screens/add_location_screen.dart',
  'lib/features/profile/presentation/screens/locations_screen.dart',
  'lib/features/profile/presentation/screens/tos_screen.dart',
  'lib/features/splash/presentation/splash_screen.dart',
  'lib/my_app.dart',
];

/// Colour rules: every collected file in lib/.
final List<(String, RegExp)> colourRules = <(String, RegExp)>[
  ('hex colour', RegExp(r'Color\(0x')),
  ('hex literal', RegExp(r'\b0x[0-9A-Fa-f]{6,8}\b')),
  ('Colors.*', RegExp(r'\bColors\.\w+')),
  (
    'old design system',
    RegExp(r'\b(AppColors|AppSpacing|AppTypography|AppTheme|GraphTheme|GlassPanel|GlassToast|showGlassToast|CosmicLoader|NebulaBackground|ToastService)\b'),
  ),
];

/// UI rules: only files that draw (see [isUiPath]).
final List<(String, RegExp)> uiRules = <(String, RegExp)>[
  ('font size', RegExp(r'fontSize\s*:')),
  ('letter spacing', RegExp(r'letterSpacing\s*:')),
  ('hand-built text style', RegExp(r'\bTextStyle\(')),
  ('theme lookup', RegExp(r'Theme\.of\(')),
  ('numeric EdgeInsets', RegExp(r'EdgeInsets\.\w+\((?:[^)]*?[(:,])?\s*-?\d')),
  ('numeric SizedBox', RegExp(r'SizedBox(?:\.\w+)?\([^)]*?(?:width|height|dimension):\s*\d')),
  ('numeric radius', RegExp(r'Radius\.circular\(\s*\d')),
  ('numeric Size', RegExp(r'\bSize(?:\.\w+)?\((?:[^)]*?[(,])?\s*-?(?:[1-9]|0\.\d)')),
  (
    'numeric length',
    RegExp(r'\b(?:width|height|size|blurRadius|spreadRadius|strokeWidth|sigmaX|sigmaY|radius|thickness|indent|endIndent|spacing|runSpacing|mainAxisSpacing|crossAxisSpacing|elevation|minHeight|maxHeight|minWidth|maxWidth|top|bottom|left|right|horizontal|vertical|dimension|iconSize|itemExtent|childAspectRatio)\s*[:=]\s*-?(?:[1-9]|0\.\d)'),
  ),
  ('hand-picked alpha', RegExp(r'\b(?:alpha|opacity)\s*:\s*(?:\d*\.\d+|[2-9]\d*)')),
  ('withOpacity', RegExp(r'\.withOpacity\(')),
  (
    'Material component',
    RegExp(r'\b(?:ElevatedButton|TextButton|OutlinedButton|IconButton|FloatingActionButton|ListTile|SwitchListTile|Switch|Checkbox|Radio|ChoiceChip|FilterChip|ActionChip|InputChip|Chip|AlertDialog|SimpleDialog|SnackBar|AppBar|Card|Divider|CircularProgressIndicator|LinearProgressIndicator|RefreshIndicator|Dismissible|PopupMenuButton|DropdownButton|TextField|TextFormField)\('),
  ),
  ('Material route helper', RegExp(r'\b(?:showModalBottomSheet|showDialog|showDatePicker|showTimePicker|showMenu)\s*[<(]')),
  ('ScaffoldMessenger', RegExp(r'\bScaffoldMessenger\b')),
];

/// Files that draw: feature presentation (not its providers), shared widgets,
/// the app shell and the root widget.
bool isUiPath(String path) =>
    (path.startsWith('lib/features/') && path.contains('/presentation/') && !path.contains('/presentation/providers/')) ||
    path.startsWith('lib/core/widgets/') ||
    path.startsWith('lib/app/') ||
    path == 'lib/my_app.dart';

/// The names of the rules [source] breaks, given the file's [path].
List<String> violations(String path, String source) => <String>[
      for (final (String name, RegExp rule) in colourRules)
        if (rule.hasMatch(source)) name,
      if (isUiPath(path))
        for (final (String name, RegExp rule) in uiRules)
          if (rule.hasMatch(source)) name,
    ];

final RegExp _designSystemFile = RegExp(r'^lib/core/design/astr_[^/]*\.dart$');

void main() {
  final List<File> files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((File f) =>
          f.path.endsWith('.dart') &&
          !f.path.endsWith('.g.dart') &&
          !f.path.endsWith('.freezed.dart') &&
          !_designSystemFile.hasMatch(f.path))
      .toList();

  test('no raw colours or sizes outside the allow-list', () {
    final List<String> offenders = <String>[
      for (final File f in files)
        if (!notYetMigrated.contains(f.path) && violations(f.path, f.readAsStringSync()).isNotEmpty)
          '${f.path}: ${violations(f.path, f.readAsStringSync()).join(', ')}',
    ];
    expect(offenders, isEmpty, reason: 'Use AstrRoles, AstrText, the Astr scale and components.');
  });

  test('migrated files leave the allow-list', () {
    final List<String> clean = <String>[
      for (final String path in notYetMigrated)
        if (!File(path).existsSync() || violations(path, File(path).readAsStringSync()).isEmpty) path,
    ];
    expect(clean, isEmpty, reason: 'Remove these from notYetMigrated.');
  });

  test('the guard catches each rule', () {
    const String ui = 'lib/features/x/presentation/widgets/x.dart';
    const String logic = 'lib/core/services/x.dart';

    void flags(String source, String rule, {String path = ui}) =>
        expect(violations(path, source), contains(rule), reason: source);
    void passes(String source, String rule, {String path = ui}) =>
        expect(violations(path, source), isNot(contains(rule)), reason: source);

    // Colour rules, everywhere in lib/.
    flags('Color(0xFF000000)', 'hex colour', path: logic);
    passes('AstrColors.deepSpace[950]!', 'hex colour', path: logic);
    flags('const int ink = 0xFF0A0A0B;', 'hex literal', path: logic);
    passes('const int mask = 0xFF;', 'hex literal', path: logic);
    flags('Colors.red', 'Colors.*', path: logic);
    flags('Colors.transparent', 'Colors.*');
    passes('AstrRoles.ink.withValues(alpha: 0)', 'Colors.*');
    flags('AppColors.primary', 'old design system', path: logic);
    flags('showGlassToast(context)', 'old design system');
    flags('ToastService.show()', 'old design system');
    passes('AstrRoles.text', 'old design system');

    // UI rules.
    flags('fontSize: 12', 'font size');
    passes('AstrType.style(-1)', 'font size');
    flags('letterSpacing: 0.5', 'letter spacing');
    passes('AstrText.micro', 'letter spacing');
    flags('const TextStyle(color: x)', 'hand-built text style');
    passes('AstrText.body.copyWith(color: x)', 'hand-built text style');
    flags('Theme.of(context).textTheme', 'theme lookup');
    passes('AstrTheme.dark', 'theme lookup');
    flags('EdgeInsets.all(16)', 'numeric EdgeInsets');
    flags('EdgeInsets.symmetric(horizontal: AstrSpace.f8, vertical: 4)', 'numeric EdgeInsets');
    flags('EdgeInsets.fromLTRB(AstrSpace.f8, 0, 0, 0)', 'numeric EdgeInsets');
    passes('EdgeInsets.all(AstrSpace.f21)', 'numeric EdgeInsets');
    passes('EdgeInsets.only(left: AstrSpace.f8 + AstrSpace.f5)', 'numeric EdgeInsets');
    flags('const SizedBox(height: 8)', 'numeric SizedBox');
    passes('const SizedBox(height: AstrSpace.f8)', 'numeric SizedBox');
    flags('Radius.circular(12)', 'numeric radius');
    passes('Radius.circular(AstrRadius.f13)', 'numeric radius');
    flags('const Size(100, 50)', 'numeric Size');
    flags('Size(AstrSpace.f8, 3)', 'numeric Size');
    flags('Size.square(20)', 'numeric Size');
    passes('Size(AstrSpace.f144, AstrSpace.f89)', 'numeric Size');
    passes('Size(0, 0)', 'numeric Size');
    flags('width: 120', 'numeric length');
    flags('strokeWidth = 1.5', 'numeric length');
    flags('blurRadius: 0.5', 'numeric length');
    flags('left: 5', 'numeric length');
    passes('width: AstrSpace.f144', 'numeric length');
    passes('top: 0', 'numeric length');
    passes('width == 1', 'numeric length');
    flags('withValues(alpha: 0.5)', 'hand-picked alpha');
    flags('Opacity(opacity: 0.6)', 'hand-picked alpha');
    passes('withValues(alpha: Mag.m3)', 'hand-picked alpha');
    passes('withValues(alpha: 0)', 'hand-picked alpha');
    passes('Opacity(opacity: 1)', 'hand-picked alpha');
    flags('x.withOpacity(0.5)', 'withOpacity');
    passes('x.withValues(alpha: Mag.m5)', 'withOpacity');
    flags('TextField(controller: c)', 'Material component');
    flags('Card(child: x)', 'Material component');
    flags('IconButton(onPressed: f)', 'Material component');
    flags('const CircularProgressIndicator()', 'Material component');
    passes('AstrGlassTextField(controller: c)', 'Material component');
    passes('AstrGlassCard(child: x)', 'Material component');
    passes('AstrGlassButton(onPressed: f)', 'Material component');
    flags('showModalBottomSheet<void>(context: c)', 'Material route helper');
    flags('showDialog(context: c)', 'Material route helper');
    passes('showAstrSheet<void>(context: c)', 'Material route helper');
    passes('showAstrDialog(context: c)', 'Material route helper');
    flags('ScaffoldMessenger.of(context)', 'ScaffoldMessenger');
    passes('showAstrToast(context)', 'ScaffoldMessenger');

    // Scope: UI rules skip logic files; colour rules do not.
    passes('fontSize: 12', 'font size', path: logic);
    passes('fontSize: 12', 'font size', path: 'lib/features/x/presentation/providers/x.dart');
    flags('fontSize: 12', 'font size', path: 'lib/core/widgets/x.dart');
    flags('fontSize: 12', 'font size', path: 'lib/app/router/x.dart');
    flags('fontSize: 12', 'font size', path: 'lib/my_app.dart');
    flags('Color(0xFF000000)', 'hex colour', path: 'lib/features/x/presentation/providers/x.dart');
  });
}
