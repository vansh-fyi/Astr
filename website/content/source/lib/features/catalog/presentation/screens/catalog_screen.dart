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
import '../providers/catalogue_search_provider.dart';

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

/// The Objects screen: one search field, and under it the answer for what is
/// typed. With nothing typed the answer is the Recents ledger, newest first,
/// then every Popular family; the category browse is folded into that.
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
    final CatalogueSearch search = ref.watch(catalogueSearchProvider);
    return AstrScreen(
        header: const AstrScreenHeader(title: 'Objects', subtitle: 'Search the catalogue'),
        // The header scrolls away; the field stays at the top.
        scrollHeader: true,
        pinned: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AstrSpace.f21),
            child: AstrGlassTextField(
                label: 'Search the catalogue',
                hintText: 'Name, ID or designation',
                helperText: 'Searches Popular objects',
                icon: TablerIcons.search,
                controller: _controller,
                clearable: true,
                clearIcon: TablerIcons.x,
                onChanged: (String text) => setState(() => _query = text))),
        body: _body(context, search));
  }

  Widget _body(BuildContext context, CatalogueSearch search) {
    switch (search.state) {
      case CataloguePopularState.loading:
        return const AstrStatus(kind: AstrStatusKind.loading, title: 'Loading objects');
      case CataloguePopularState.failed:
        return AstrStatus(kind: AstrStatusKind.error, title: 'Objects unavailable', detail: search.error);
      case CataloguePopularState.ready:
        break;
    }
    if (_query.trim().isEmpty) {
      return _list(context, <Widget>[
        if (search.recents.isNotEmpty) ..._section('Recents', search.recents),
        const AstrSectionHeader('Popular'),
        for (final CatalogueSearchGroup group in search.popular) ..._section(group.label, group.hits),
      ]);
    }
    final List<CatalogueSearchGroup> groups = search.search(_query);
    if (groups.isEmpty) {
      return const AstrStatus(
          kind: AstrStatusKind.empty,
          title: 'No match',
          detail: 'Nothing matched in Popular objects. Try a designation such as M31 or NGC 224.');
    }
    return _list(context, <Widget>[
      for (final CatalogueSearchGroup group in groups) ..._section(group.label, group.hits),
    ]);
  }

  /// One heading and its rows, then the gap before the next section.
  List<Widget> _section(String label, List<CatalogueSearchHit> hits) => <Widget>[
        AstrSectionHeader(label),
        for (final CatalogueSearchHit hit in hits) _HitRow(hit: hit, onOpen: _open),
      ];

  Widget _list(BuildContext context, List<Widget> children) {
    // A heading takes f21 above it, a row f8: the sections stay apart and the
    // rows stay together.
    return ListView.builder(
        padding: AstrScreen.scrollPadding(context).copyWith(top: AstrSpace.f8),
        itemCount: children.length,
        itemBuilder: (BuildContext context, int i) {
          final Widget child = children[i];
          if (i == 0) return child;
          return Padding(
              padding: EdgeInsets.only(top: child is AstrSectionHeader ? AstrSpace.f21 : AstrSpace.f8),
              child: child);
        });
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
