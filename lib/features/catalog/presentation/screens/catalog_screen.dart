import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../domain/entities/celestial_type.dart';
import '../providers/catalog_notifier.dart';
import '../providers/catalogue_search_provider.dart';
import '../widgets/object_list_item.dart';

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Opens one object's own detail route. Editing, clearing and ranking never
  /// get here, so none of them can write a visit: the route's entry records it.
  void _open(CatalogueSearchHit hit) {
    // Coming back must not raise the keyboard again.
    FocusManager.instance.primaryFocus?.unfocus();
    context.push('/catalog/${hit.routeKey}');
  }

  @override
  Widget build(BuildContext context) {
    final CatalogState state = ref.watch(catalogNotifierProvider);
    final CatalogueSearch search = ref.watch(catalogueSearchProvider);
    final bool searching = _query.trim().isNotEmpty;
    return AstrScreen(
        header: const AstrScreenHeader(
            title: 'Celestial Objects', subtitle: 'Explore the cosmos'),
        // The header scrolls away; the field and the category chips stay at the top.
        scrollHeader: true,
        pinned: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AstrSpace.f21),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AstrSpace.f8,
                children: <Widget>[
                  AstrGlassTextField(
                      label: 'Search the catalogue',
                      hintText: 'Name, ID or designation',
                      helperText: 'Searches Popular objects',
                      icon: TablerIcons.search,
                      controller: _controller,
                      clearable: true,
                      clearIcon: TablerIcons.x,
                      onChanged: (String text) => setState(() => _query = text)),
                  if (!searching)
                    AstrChoiceGroup<CelestialType>(
                        scroll: true,
                        choices: CelestialType.values
                            .map((CelestialType t) => AstrChoice<CelestialType>(
                                value: t, label: t.displayName))
                            .toList(),
                        selected: state.selectedType,
                        onSelected: (CelestialType t) => ref
                            .read(catalogNotifierProvider.notifier)
                            .switchCategory(t)),
                ])),
        body: searching ? _results(context, search) : _browse(context, state));
  }

  Widget _results(BuildContext context, CatalogueSearch search) {
    switch (search.state) {
      case CataloguePopularState.loading:
        return const AstrStatus(kind: AstrStatusKind.loading, title: 'Loading objects');
      case CataloguePopularState.failed:
        return AstrStatus(kind: AstrStatusKind.error, title: 'Objects unavailable', detail: search.error);
      case CataloguePopularState.ready:
        break;
    }
    final List<CatalogueSearchGroup> groups = search.search(_query);
    if (groups.isEmpty) {
      return const AstrStatus(
          kind: AstrStatusKind.empty,
          title: 'No match',
          detail: 'Nothing matched in Popular objects. Try a designation such as M31 or NGC 224.');
    }
    return ListView(
        padding: AstrScreen.scrollPadding(context).copyWith(top: AstrSpace.f8),
        children: <Widget>[
          for (int i = 0; i < groups.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: AstrSpace.f21),
            AstrSectionHeader(groups[i].label),
            const SizedBox(height: AstrSpace.f8),
            for (int j = 0; j < groups[i].hits.length; j++) ...<Widget>[
              if (j > 0) const SizedBox(height: AstrSpace.f8),
              _HitRow(hit: groups[i].hits[j], onOpen: _open),
            ],
          ],
        ]);
  }

  Widget _browse(BuildContext context, CatalogState state) {
    if (state.isLoading) {
      return const AstrStatus(kind: AstrStatusKind.loading, title: 'Loading objects');
    }
    if (state.error != null) {
      return AstrStatus(kind: AstrStatusKind.error, title: 'Objects unavailable', detail: state.error);
    }
    if (state.objects.isEmpty) {
      return const AstrStatus(kind: AstrStatusKind.empty, title: 'No objects found');
    }
    return ListView.separated(
        padding: AstrScreen.scrollPadding(context).copyWith(top: AstrSpace.f8),
        itemCount: state.objects.length,
        separatorBuilder: (_, __) => const SizedBox(height: AstrSpace.f8),
        itemBuilder: (BuildContext context, int i) => ObjectListItem(
            object: state.objects[i],
            onTap: () => context.push('/catalog/${state.objects[i].id}')));
  }
}

/// One search result: the object's name, its designation and kind, and its
/// magnitude when known. A tap opens its detail route.
class _HitRow extends StatelessWidget {
  const _HitRow({required this.hit, required this.onOpen});

  final CatalogueSearchHit hit;
  final ValueChanged<CatalogueSearchHit> onOpen;

  @override
  Widget build(BuildContext context) {
    final String? icon = hit.iconPath;
    return AstrListRow(
        title: hit.name,
        subtitle: hit.subtitle,
        semanticLabel: hit.spoken,
        icon: icon == null ? TablerIcons.star : null,
        leading: icon == null
            ? null
            : Image.asset(icon,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Icon(TablerIcons.star)),
        trailing: hit.magnitude == null
            ? null
            : AstrPill('Mag ${hit.magnitude!.toStringAsFixed(1)}'),
        trailingIcon: TablerIcons.chevronRight,
        onPressed: () => onOpen(hit));
  }
}
