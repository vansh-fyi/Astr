import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../domain/entities/celestial_type.dart';
import '../../domain/repositories/i_catalog_repository.dart';
import '../providers/catalog_notifier.dart';
import '../providers/catalog_repository_provider.dart';
import '../widgets/object_list_item.dart';

class CatalogScreen extends ConsumerWidget {
  const CatalogScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CatalogState state = ref.watch(catalogNotifierProvider);
    return AstrScreen(
        header: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const AstrScreenHeader(
                  title: 'Celestial Objects', subtitle: 'Explore the cosmos'),
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AstrSpace.f21),
                  child: _IssLookup(
                      onOpen: (String id) => context.push('/catalog/$id'))),
            ]),
        // The header and lookup scroll away and the category chips stay at the top.
        scrollHeader: true,
        pinned: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AstrSpace.f21),
            child: AstrChoiceGroup<CelestialType>(
                scroll: true,
                choices: CelestialType.values
                    .map((CelestialType t) =>
                        AstrChoice<CelestialType>(value: t, label: t.displayName))
                    .toList(),
                selected: state.selectedType,
                onSelected: (CelestialType t) => ref
                    .read(catalogNotifierProvider.notifier)
                    .switchCategory(t))),
        body: state.isLoading
            ? const AstrStatus(
                kind: AstrStatusKind.loading, title: 'Loading objects')
            : state.error != null
                ? AstrStatus(
                    kind: AstrStatusKind.error,
                    title: 'Objects unavailable',
                    detail: state.error)
                : state.objects.isEmpty
                    ? const AstrStatus(
                        kind: AstrStatusKind.empty, title: 'No objects found')
                    : ListView.separated(
                        padding: AstrScreen.scrollPadding(context)
                            .copyWith(top: AstrSpace.f8),
                        itemCount: state.objects.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: AstrSpace.f8),
                        itemBuilder: (BuildContext context, int i) =>
                            ObjectListItem(
                                object: state.objects[i],
                                onTap: () => context
                                    .push('/catalog/${state.objects[i].id}'))));
  }
}

/// The one local lookup on Objects (Phase 17): an exact name of the
/// International Space Station opens its page at once and keeps a row to open it
/// again. Anything else is not searched and asks for nothing. The category list
/// under it is unaffected.
class _IssLookup extends ConsumerStatefulWidget {
  const _IssLookup({required this.onOpen});
  final ValueChanged<String> onOpen;

  @override
  ConsumerState<_IssLookup> createState() => _IssLookupState();
}

class _IssLookupState extends ConsumerState<_IssLookup> {
  String _query = '';

  /// Opens only when the text becomes a name: editing the spacing or the case of
  /// a name that already matches does not open the page a second time.
  void _onChanged(String query) {
    final ExactObjectMatch? Function(String) lookup = ref.read(exactObjectLookupProvider);
    final bool matched = lookup(_query) != null;
    final ExactObjectMatch? match = lookup(query);
    setState(() => _query = query);
    if (match != null && !matched) _open(match);
  }

  void _open(ExactObjectMatch match) {
    // Coming back must not raise the keyboard again.
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onOpen(match.id);
  }

  @override
  Widget build(BuildContext context) {
    final ExactObjectMatch? match = ref.watch(exactObjectLookupProvider)(_query);
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AstrSpace.f8,
        children: <Widget>[
          AstrGlassTextField(
              label: 'Find the ISS',
              hintText: 'ISS or NORAD 25544',
              helperText: match == null && _query.trim().isNotEmpty
                  ? 'No exact match'
                  : 'An exact name opens its page',
              icon: TablerIcons.search,
              clearable: true,
              clearIcon: TablerIcons.x,
              onChanged: _onChanged),
          if (match != null)
            AstrListRow(
                title: match.name,
                subtitle: match.designation,
                trailingIcon: TablerIcons.chevronRight,
                onPressed: () => _open(match)),
        ]);
  }
}
